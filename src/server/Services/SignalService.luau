-- Personal hunt signals (GDD 4.2). Each player has their own 3-5 signals, stored only here and sent
-- only to the owner, so nobody else can see, lock or consume them. Signals carry no rarity: the relic
-- is rolled by BindService only at a validated capture.
-- Signals appear anywhere in the wild ring, on spawn-grid points NearMin..NearMax studs from the
-- player (from the nearest wild edge while the player is in the town). Walking RelocateDistance away
-- from all of them moves them near the player again (keeping ids; a signal being bound stays put).
-- The SignalArea attribute tells the HUD which area they are in.
-- Skittish spirits (Config.Skittish, SpiritFlee): stronger spirits bolt to a new spot when the
-- player comes close (checked every Skittish.CheckSeconds, and again when a bind begins). The
-- client reports its pulses (SpiritPulse) so a careful approach can be told from a rushed one. A
-- bolt goes out as one push with BoltFrom / Bolt on that signal, for the client's flight.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local SpiritFlee = require(ReplicatedStorage.Shared.SpiritFlee)
local WorldLayout = require(ReplicatedStorage.Shared.WorldLayout)
local SpiritTypes = require(ReplicatedStorage.Shared.SpiritTypes)
local CosmeticPerkService = require(script.Parent.CosmeticPerkService)
local DataService = require(script.Parent.DataService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local ZoneGateService = require(script.Parent.ZoneGateService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SignalsUpdated = Remotes:WaitForChild("SignalsUpdated") :: RemoteEvent
local SpiritPulse = Remotes:WaitForChild("SpiritPulse") :: RemoteEvent

local SignalService = {}

export type Signal = {
	Id: number,
	Position: Vector3,
	-- Lightning-struck until this server time (WildFindsService): its capture gives Lightning Luck.
	StruckUntil: number?,
	-- Spirit type (Config.Spirits): Wisp / Restless / Vengeful.
	Type: string?,
	-- Skittish spirits: how often it has bolted (SpiritFlee memory), and a bolt not yet sent.
	Chased: number?,
	Spooked: number?,
	BoltFrom: Vector3?,
	Bolt: string?,
}

export type SpawnPoint = { Position: Vector3, Area: string }

type State = {
	Owner: Player,
	Signals: { [number]: Signal },
	NextId: number,
	RegenAt: number?,
	-- When the running countdown started (a Spirit Lure rank bought mid-countdown shortens it).
	RegenFrom: number?,
	Rng: Random,
	Area: string,
}

local spawnPoints: { SpawnPoint } = {}
local states: { [Player]: State } = {}

-- Spirit Lure / Spirit Haven (Binding Arts): faster spawns and more spirits at once, per player.
local function skillRank(player: Player, nodeId: string): number
	local data = DataService.Get(player)
	return if data then data.Skills[nodeId] or 0 else 0
end

local function maxOf(state: State): number
	return SkillConfig.signalMax(skillRank(state.Owner, "SpiritHaven"))
end

local function regenOf(state: State): number
	-- A "Spirit spawns" lantern or title shortens it (Dec 15, CosmeticPerkService).
	local perk = CosmeticPerkService.SpawnFactor(state.Owner)
	return SkillConfig.signalRegenSeconds(skillRank(state.Owner, "SpiritLure")) * perk
end
-- BindService.PreviewTotalRolls (set from BindService to avoid a require cycle): the exact total
-- rolls each spirit's capture would give, shown on its tag. Last pushed values per player.
local rollPreview: ((Player, Signal) -> number?)? = nil
local pushedRolls: { [Player]: { [number]: number | false } } = {}
-- os.clock() of each player's last accepted pulse.
local lastPulse: { [Player]: number } = {}

local function countOf(state: State): number
	local count = 0
	for _ in state.Signals do
		count += 1
	end
	return count
end

local function previewRolls(player: Player, state: State): { [number]: number | false }
	local rolls = {}
	if rollPreview then
		for id, signal in state.Signals do
			rolls[id] = rollPreview(player, signal) or false
		end
	end
	return rolls
end

local function push(player: Player, state: State)
	local rolls = previewRolls(player, state)
	pushedRolls[player] = rolls
	local list = {}
	for _, signal in state.Signals do
		table.insert(list, {
			Id = signal.Id,
			Position = signal.Position,
			StruckUntil = signal.StruckUntil,
			Type = signal.Type,
			Rolls = rolls[signal.Id] or nil,
			BoltFrom = signal.BoltFrom,
			Bolt = signal.Bolt,
		})
		-- A bolt is sent once.
		signal.BoltFrom = nil
		signal.Bolt = nil
	end
	SignalsUpdated:FireClient(player, list)
	player:SetAttribute("SignalCount", #list)
	player:SetAttribute("SignalMax", maxOf(state))
	player:SetAttribute("NextSignalAt", state.RegenAt)
	player:SetAttribute("SignalArea", state.Area)
end

local function updateRegen(state: State, now: number)
	if countOf(state) >= maxOf(state) then
		state.RegenAt = nil
		state.RegenFrom = nil
	elseif not state.RegenAt then
		state.RegenFrom = now
		state.RegenAt = now + regenOf(state)
	end
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- Where new signals gather: the player in the wild, else the nearest wild edge (from the plot
-- before the character exists).
local function homePosition(player: Player): Vector3
	local plotIndex = player:GetAttribute("PlotIndex")
	local x, z = 0, 0
	if type(plotIndex) == "number" then
		x, z = WorldLayout.plotPosition(Config.Plots, plotIndex)
	end
	return Vector3.new(x, 0, z)
end

local function anchorOf(player: Player): Vector3
	local position = rootPosition(player) or homePosition(player)
	local x, z = position.X, position.Z
	if not WorldLayout.inWild(Config.World, x, z) then
		-- In town: gather past the street's wild gate, where the player walks out.
		x, z = WorldLayout.streetGate(Config.Plots, Config.World, Config.Travel.WildDepth)
	end
	-- Zone gates: gather signals in the nearest wild cell this player may enter.
	x, z = ZoneGateService.OpenWildNear(player, x, z)
	return Vector3.new(x, 0, z)
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

local function pickPosition(player: Player, state: State, anchor: Vector3): Vector3?
	local hover = Vector3.new(0, Config.Signals.HoverHeight, 0)
	local signals = Config.Signals
	local spaced, inBand = {}, {}
	local closest, closestDistance = nil, math.huge
	for _, point in spawnPoints do
		local distance = flatDistance(point.Position, anchor)
		if distance > signals.NearMax * 2 then
			continue
		end
		if not ZoneGateService.Allowed(player, point.Position.X, point.Position.Z) then
			continue
		end
		local position = point.Position + hover
		local taken, tooClose = false, false
		for _, signal in state.Signals do
			local gap = (signal.Position - position).Magnitude
			if gap < 0.5 then
				taken = true
			elseif gap < signals.MinSpacing then
				tooClose = true
			end
		end
		if taken then
			continue
		end
		if distance >= signals.NearMin and distance <= signals.NearMax then
			table.insert(inBand, position)
			if not tooClose then
				table.insert(spaced, position)
			end
		elseif distance < closestDistance then
			closest, closestDistance = position, distance
		end
	end
	local pool = if #spaced > 0 then spaced else inBand
	if #pool == 0 then
		return closest
	end
	return pool[state.Rng:NextInteger(1, #pool)]
end

local function spiritTypeAt(state: State, position: Vector3): string?
	if not Config.Spirits.Enabled then
		return nil
	end
	local radius = math.sqrt(position.X * position.X + position.Z * position.Z)
	return SpiritTypes.pick(radius, state.Rng:NextNumber(), Config.Spirits :: any)
end

local function addSignal(state: State, position: Vector3): Signal
	local signal = { Id = state.NextId, Position = position, Type = spiritTypeAt(state, position) }
	state.NextId += 1
	state.Signals[signal.Id] = signal
	return signal
end

local function areaOf(position: Vector3): string
	return (WorldLayout.areaAt(Config.Areas, Config.World, position.X, position.Z))
end

-- Moves every signal except the one being bound near the player, keeping ids.
local function relocate(player: Player, state: State)
	local bound = player:GetAttribute("BindSignalId")
	local moving = {}
	for id, signal in state.Signals do
		if id ~= bound then
			table.insert(moving, signal)
			state.Signals[id] = nil
		end
	end
	table.sort(moving, function(a, b)
		return a.Id < b.Id
	end)
	local anchor = anchorOf(player)
	state.Area = areaOf(anchor)
	for _, signal in moving do
		signal.Position = pickPosition(player, state, anchor) or signal.Position
		signal.Type = spiritTypeAt(state, signal.Position)
		signal.StruckUntil = nil
		-- A new spirit in a new place: it may bolt again.
		signal.Chased = nil
		signal.Spooked = nil
		state.Signals[signal.Id] = signal
	end
	push(player, state)
end

local function checkDistances()
	for player, state in states do
		local position = rootPosition(player)
		if not position or not WorldLayout.inWild(Config.World, position.X, position.Z) then
			continue
		end
		local bound = player:GetAttribute("BindSignalId")
		local nearest, others = math.huge, 0
		for id, signal in state.Signals do
			if id ~= bound then
				others += 1
				nearest = math.min(nearest, flatDistance(signal.Position, position))
			end
		end
		if others > 0 and nearest > Config.Signals.RelocateDistance then
			relocate(player, state)
		end
	end
end

-- Skittish spirits ---------------------------------------------------------------------------------

local function captures(player: Player): number
	local data = DataService.Get(player)
	return if data then data.TotalCaptures or 0 else 0
end

-- Moves `signal` to a spot away from `from` (the player). Returns false when no spot fits.
local function bolt(player: Player, state: State, signal: Signal, reaction: SpiritFlee.Reaction, from: Vector3): boolean
	local rules = Config.Skittish :: any
	local spots, positions = {}, {}
	for _, point in spawnPoints do
		local position = point.Position
		if flatDistance(position, signal.Position) > rules.Hop[2] then
			continue
		end
		if not ZoneGateService.Allowed(player, position.X, position.Z) then
			continue
		end
		local crowded = false
		for id, other in state.Signals do
			if id ~= signal.Id and flatDistance(other.Position, position) < Config.Signals.MinSpacing then
				crowded = true
				break
			end
		end
		if not crowded then
			table.insert(spots, { X = position.X, Z = position.Z })
			table.insert(positions, position)
		end
	end
	local index = SpiritFlee.pickSpot(rules, spots, signal.Position.X, signal.Position.Z, from.X, from.Z, state.Rng:NextNumber())
	if not index then
		return false
	end
	SpiritFlee.remember(signal :: any, reaction)
	signal.BoltFrom = signal.Position
	signal.Bolt = reaction
	signal.Position = positions[index] + Vector3.new(0, Config.Signals.HoverHeight, 0)
	return true
end

-- Lets each of `player`'s spirits react to where they stand. With `onlyId`, just that one.
-- Returns true when something bolted (and was pushed).
local function checkFlee(player: Player, state: State, onlyId: number?): boolean
	local rules = Config.Skittish :: any
	if not rules.Enabled or not Config.Spirits.Enabled then
		return false
	end
	local position = rootPosition(player)
	if not position or not WorldLayout.inWild(Config.World, position.X, position.Z) then
		return false
	end
	local count = captures(player)
	if count < rules.FromCaptures then
		return false
	end
	local bound = player:GetAttribute("BindSignalId")
	local sincePulse = os.clock() - (lastPulse[player] or -math.huge)
	local now = workspace:GetServerTimeNow()
	local moved = false
	for id, signal in state.Signals do
		if id == bound or (onlyId and id ~= onlyId) then
			continue
		end
		-- Lightning-struck spirits are stunned.
		if signal.StruckUntil and signal.StruckUntil > now then
			continue
		end
		local reaction = SpiritFlee.reaction(rules, signal.Type, signal :: any, (signal.Position - position).Magnitude, sincePulse, count)
		if reaction and bolt(player, state, signal, reaction, position) then
			moved = true
		end
	end
	if moved then
		push(player, state)
	end
	return moved
end

-- Pulses arrive from the client; one faster than the player's pulse cooldown allows is ignored.
local function onPulse(player: Player)
	local data = DataService.Get(player)
	local rank = if data then data.Skills.SpiritSight or 0 else 0
	local now = os.clock()
	if now - (lastPulse[player] or -math.huge) >= SkillConfig.pulseCooldown(rank) - 0.5 then
		lastPulse[player] = now
	end
end

function SignalService.Init(points: { SpawnPoint })
	spawnPoints = points
	RemoteGuard.Event(SpiritPulse, onPulse)

	DataService.OnPlayerLoaded(function(player)
		if states[player] or not player.Parent then
			return
		end
		local anchor = anchorOf(player)
		local state: State = {
			Owner = player,
			Signals = {},
			NextId = 1,
			RegenAt = nil,
			Rng = Random.new(),
			Area = areaOf(anchor),
		}
		states[player] = state
		for _ = 1, Config.Signals.StartCount do
			local position = pickPosition(player, state, anchor)
			if position then
				addSignal(state, position)
			end
		end
		updateRegen(state, workspace:GetServerTimeNow())
		push(player, state)
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		pushedRolls[player] = nil
		lastPulse[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(Config.Skittish.CheckSeconds)
			for player, state in states do
				checkFlee(player, state)
			end
		end
	end)

	-- Streak idle-end, zone events, skills and purification change the roll tags: re-push when any
	-- spirit's total differs from what the player last got.
	task.spawn(function()
		while true do
			task.wait(1)
			for player, state in states do
				local last = pushedRolls[player] or {}
				for id, rolls in previewRolls(player, state) do
					if last[id] ~= rolls then
						push(player, state)
						break
					end
				end
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.Signals.CheckSeconds)
			checkDistances()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = workspace:GetServerTimeNow()
			local CollectionService = require(script.Parent.CollectionService)
			for player, state in states do
				-- Both ways (GPT rev22): a spawn perk worn for a moment and taken off again must not leave the
				-- shorter countdown behind, so the timer always follows what is worn now.
				if state.RegenAt and state.RegenFrom and math.abs(state.RegenFrom + regenOf(state) - state.RegenAt) > 0.01 then
					state.RegenAt = state.RegenFrom + regenOf(state)
					push(player, state)
				end
				if state.RegenAt and now >= state.RegenAt then
					state.RegenAt = nil
					local anchor = anchorOf(player)
					local position = pickPosition(player, state, anchor)
					if position then
						addSignal(state, position)
						state.Area = areaOf(anchor)
					end
					updateRegen(state, now)
					push(player, state)
				end
				-- A Spirit Haven rank bought while full: start the next spawn and show the new cap.
				if not state.RegenAt and countOf(state) < maxOf(state) then
					updateRegen(state, now)
					push(player, state)
				elseif player:GetAttribute("SignalMax") ~= maxOf(state) then
					push(player, state)
				end
				CollectionService.TryFreeSignal(player)
			end
		end
	end)
end

function SignalService.SetRollPreview(preview: (Player, Signal) -> number?)
	rollPreview = preview
end

-- Re-sends the player's signals (with fresh roll totals).
function SignalService.Refresh(player: Player)
	local state = states[player]
	if state then
		push(player, state)
	end
end

-- A bind is starting on `signalId`: a skittish spirit gets its chance to bolt first (the distance
-- loop may not have run since the player arrived). True = it bolted, the bind must not start.
function SignalService.CheckFlee(player: Player, signalId: number): boolean
	local state = states[player]
	return state ~= nil and checkFlee(player, state, signalId)
end

function SignalService.Get(player: Player, signalId: number): Signal?
	local state = states[player]
	return if state then state.Signals[signalId] else nil
end

-- Removes a signal after a validated capture. Returns false if it was already gone.
function SignalService.Consume(player: Player, signalId: number): boolean
	local state = states[player]
	if not state or not state.Signals[signalId] then
		return false
	end
	state.Signals[signalId] = nil
	updateRegen(state, workspace:GetServerTimeNow())
	push(player, state)
	return true
end

-- A random signal spot between minDistance and maxDistance (flat) from `from`, or nil.
-- With `player`, only spots that player's zone gates allow.
function SignalService.RandomPoint(
	from: Vector3,
	minDistance: number,
	maxDistance: number,
	rng: Random,
	player: Player?
): SpawnPoint?
	local pool = {}
	for _, point in spawnPoints do
		if player and not ZoneGateService.Allowed(player, point.Position.X, point.Position.Z) then
			continue
		end
		local distance = flatDistance(point.Position, from)
		if distance >= minDistance and distance <= maxDistance then
			table.insert(pool, point)
		end
	end
	return if #pool > 0 then pool[rng:NextInteger(1, #pool)] else nil
end

-- Lightning hits `ground`: every signal within `radius` is struck until `untilTime`. With none
-- there, a struck signal appears at the strike (a new one, or the farthest one moved there when at
-- the cap). Returns the struck ids.
function SignalService.Strike(player: Player, ground: Vector3, radius: number, untilTime: number): { number }
	local state = states[player]
	if not state then
		return {}
	end
	local bound = player:GetAttribute("BindSignalId")
	local struck = {}
	for id, signal in state.Signals do
		if id ~= bound and flatDistance(signal.Position, ground) <= radius then
			signal.StruckUntil = untilTime
			table.insert(struck, id)
		end
	end
	if #struck == 0 then
		local at = ground + Vector3.new(0, Config.Signals.HoverHeight, 0)
		-- At the cap, the farthest signal (not the one being bound) jumps to the strike instead.
		local farthest, farthestDistance = nil, -1
		if countOf(state) >= maxOf(state) then
			for id, signal in state.Signals do
				local distance = flatDistance(signal.Position, ground)
				if id ~= bound and distance > farthestDistance then
					farthest, farthestDistance = signal, distance
				end
			end
		end
		local signal = farthest or addSignal(state, at)
		signal.Position = at
		signal.StruckUntil = untilTime
		table.insert(struck, signal.Id)
		updateRegen(state, workspace:GetServerTimeNow())
	end
	push(player, state)
	return struck
end

-- A struck spirit was sealed: the rest of that strike (signals struck until the same time) goes
-- back to normal, so one bolt pays out once (Dec 6 playtest: "lightning spirits stay after
-- sealing"). The client's auras and the scorch fade with the update.
function SignalService.EndStrike(player: Player, untilTime: number)
	local state = states[player]
	if not state then
		return
	end
	local changed = false
	for _, signal in state.Signals do
		if signal.StruckUntil == untilTime then
			signal.StruckUntil = nil
			changed = true
		end
	end
	if changed then
		push(player, state)
	end
end

-- Debug: spawn a signal at a given position, ignoring the cap.
function SignalService.SpawnAt(player: Player, position: Vector3): Signal?
	local state = states[player]
	if not state then
		return nil
	end
	local signal = addSignal(state, position)
	updateRegen(state, workspace:GetServerTimeNow())
	push(player, state)
	return signal
end

-- Debug: refill to the maximum immediately, near the player.
function SignalService.FillToMax(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local anchor = anchorOf(player)
	while countOf(state) < maxOf(state) do
		local position = pickPosition(player, state, anchor)
		if not position then
			break
		end
		addSignal(state, position)
	end
	updateRegen(state, workspace:GetServerTimeNow())
	push(player, state)
end

-- Debug: move every signal near the player now.
function SignalService.Relocate(player: Player)
	local state = states[player]
	if state then
		relocate(player, state)
	end
end

return SignalService
