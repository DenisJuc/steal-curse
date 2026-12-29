-- Leaderboards. Reads saved data only (never writes it):
--   Player list   leaderstats "Seals" (TotalScans) and "Best Find" (1 in N of the best find ever,
--                 at base luck: the relic x its size x its mutation, BestFind) for everyone in the
--                 server. Dec 14 (Denis): was the rarest base relic only, now e.g. a Huge Divine.
--   Town boards   two stone tablets in the hub, Most Seals and Best Find, top 10 from global
--                 OrderedDataStores. Scores are written every WRITE_SECONDS and on leave, the boards
--                 re-read every READ_SECONDS. In Studio (or when the store is unavailable) nothing is
--                 written and the boards rank the players in this server instead.
--   Monuments     each board's #1 also stands in the Shrine Court (ChampionMonuments): the rarest
--                 find itself and a statue of the top Seals player. The board only holds a score
--                 (BestFind.encode of the 1 in N), so each player's best find ("relic|size|mutation")
--                 is saved too, keyed by their user id (BestFind store), and read back for the #1.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local BestFind = require(ReplicatedStorage.Shared.BestFind)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local RollMath = require(ReplicatedStorage.Shared.RollMath)
local RollRules = require(ReplicatedStorage.Shared.RollRules)
local BuildUtil = require(script.Parent.Parent.World.BuildUtil)
local ChampionMonuments = require(script.Parent.Parent.World.ChampionMonuments)
local HubBuilder = require(script.Parent.Parent.World.HubBuilder)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local CarriedSaves = require(script.Parent.Parent.Data.CarriedSaves)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)

local LeaderboardService = {}

local WRITE_SECONDS = 300
local STAT_SECONDS = 2
local ROWS = 10
local GOLD = Color3.fromRGB(255, 205, 90)
local SPIRIT = Color3.fromRGB(185, 150, 245) -- spirit violet, docs/ART_STYLE.md

type Board = { Key: string, Title: string, Store: OrderedDataStore?, Rows: { TextLabel }, Format: (number) -> string }
-- One ranked row. Find: the find behind a Rarest score, when known.
type Entry = { UserId: number, Name: string, Value: number, Find: BestFind.Find? }

local live = not RunService:IsStudio()

-- Accounts never ranked on the public boards or monuments (their save is untouched): the owner
-- (Dec 23, Denis: "take me out of the leaderboards") and, while Config.Launch.CarriedOnBoards is
-- off, the carried testers. Studio still ranks everyone, so the boards can be tested.
local HIDDEN: { [number]: boolean } = { [153530464] = true }
if Config.Save.CarryStoreName and not Config.Launch.CarriedOnBoards then
	for _, userId in CarriedSaves.ids() do
		HIDDEN[userId] = true
	end
end
local hiddenCount = 0
for _ in HIDDEN do
	hiddenCount += 1
end
local function isHidden(userId: number): boolean
	return live and HIDDEN[userId] == true
end

-- Studio ranks only this server, so it can refresh often.
local READ_SECONDS = if live then 120 else 15
local boards: { Board } = {}
-- What was last saved per player: board scores by key, and BestFindText (the packed find).
local written: { [Player]: { [string]: any } } = {}
local names: { [number]: string } = {}
-- Each board's #1 after the last read, for the monuments.
local tops: { [string]: Entry? } = {}
-- Each player's best find ("relic|size|mutation"), keyed by user id (live only).
local bestFinds: DataStore? = nil
-- "<userId>:<score>" -> the find read back from bestFinds.
local findOfTop: { [string]: BestFind.Find } = {}

-- 1 in N at base luck for one relic (cached; the rules never change mid-server).
local oneInCache: { [string]: number } = {}
local baseContext: RollMath.Context? = nil
local function oneIn(relicId: string): number
	local cached = oneInCache[relicId]
	if cached then
		return cached
	end
	if not baseContext then
		baseContext = RollMath.contextFor(RollRules, {
			FullLuck = 1,
			RarityFocus = "MaxLuck",
			Frequency = "All",
			FrequencyRank = 0,
			MutationRank = 0,
			Sampler = BalanceTrials.raritySampler(),
		})
	end
	local p = RollMath.itemProbability(baseContext :: RollMath.Context, relicId)
	local value = if p > 0 then math.floor(1 / p + 0.5) else 0
	oneInCache[relicId] = value
	return value
end

-- A mutation's share of a relic's finds with every mutation unlocked (rolling mutations only).
local mutationContext: RollMath.Context? = nil
local function mutationChance(relicId: string, mutationId: string): number?
	if not MutationConfig.ById[mutationId] or MutationConfig.ById[mutationId].Exclusive then
		return nil
	end
	if not mutationContext then
		mutationContext = RollMath.contextFor(RollRules, {
			FullLuck = 1,
			RarityFocus = "MaxLuck",
			Frequency = "All",
			FrequencyRank = 0,
			MutationRank = MutationConfig.MaxRank,
			Sampler = BalanceTrials.raritySampler(),
		})
	end
	local relic = RelicConfig.ById[relicId]
	return RollMath.mutationProbabilities(mutationContext :: RollMath.Context, relic and relic.Tier)[mutationId]
end

local odds: BestFind.Odds = {
	OneIn = oneIn,
	SizeChance = function(relicId: string, size: string): number?
		local relic = RelicConfig.ById[relicId]
		local row = relic and SizeConfig.enabled() and SizeConfig.ChanceByTier[relic.Tier]
		if not row then
			return nil
		end
		if size == "Normal" then
			-- Whatever the bigger sizes leave.
			local other = 0
			for id, chance in row do
				if id ~= "Normal" then
					other += chance
				end
			end
			return math.max(0, 1 - other)
		end
		return row[size]
	end,
	MutationChance = mutationChance,
}

type Scores = { Seals: number, Rarest: number, Find: BestFind.Find? }

local function scores(player: Player): Scores?
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local find = BestFind.best({ Discovered = data.Discovered, Sizes = data.CodexSizes, Variants = data.CodexVariants }, odds)
	return {
		Seals = math.floor(data.TotalScans or 0),
		Rarest = if find then BestFind.encode(find.OneIn) else 0,
		Find = find,
	}
end

-- A Best Find score as "1 in N".
local function rarestText(score: number): string
	return if score > 0 then `1 in {Format.number(BestFind.decode(score))}` else "-"
end

local function setupStats(player: Player)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local seals = Instance.new("IntValue")
	seals.Name = "Seals"
	seals.Parent = folder
	local rarest = Instance.new("StringValue")
	rarest.Name = "Best Find"
	rarest.Value = "-"
	rarest.Parent = folder
	folder.Parent = player
end

local function refreshStats(player: Player)
	local folder = player:FindFirstChild("leaderstats")
	local now = scores(player)
	if not folder or not now then
		return
	end
	(folder:FindFirstChild("Seals") :: IntValue).Value = now.Seals;
	(folder:FindFirstChild("Best Find") :: StringValue).Value = rarestText(now.Rarest)
end

local function nameOf(userId: number): string
	local cached = names[userId]
	if cached then
		return cached
	end
	local player = Players:GetPlayerByUserId(userId)
	local name = if player then player.DisplayName else nil
	if not name then
		local ok, result = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		name = if ok then result else `Player {userId}`
	end
	names[userId] = name :: string
	return name :: string
end

local function writeScores(player: Player)
	if not live then
		return
	end
	if isHidden(player.UserId) then
		return
	end
	local now = scores(player)
	if not now then
		return
	end
	local last = written[player] or {}
	written[player] = last
	-- Which find that score is, under the player's own user id (tagged for erasure). Saved before
	-- the rank goes up, so whoever reads a new #1 can find what is behind it.
	local findStore = bestFinds
	local packed = if now.Find then BestFind.pack(now.Find) else nil
	local findSaved = true
	if findStore and packed and last.BestFindText ~= packed then
		local ok, err = pcall(findStore.SetAsync, findStore, tostring(player.UserId), packed, { player.UserId })
		if ok then
			last.BestFindText = packed
		else
			findSaved = false
			warn(`[LeaderboardService] best find write failed: {err}`)
		end
	end
	for _, board in boards do
		local value = (now :: any)[board.Key] :: number
		-- No new score without its find: a #1 would show an empty plinth. Retried next write.
		if board.Key == "Rarest" and not findSaved then
			continue
		end
		local store = board.Store
		if store and value > 0 and last[board.Key] ~= value then
			local ok, err = pcall(store.SetAsync, store, tostring(player.UserId), value)
			if ok then
				last[board.Key] = value
			else
				warn(`[LeaderboardService] {board.Key} write failed: {err}`)
			end
		end
	end
end

local function showRows(board: Board, entries: { Entry })
	for index, row in board.Rows do
		local entry = entries[index]
		row.Text = if entry then `{index}.  {entry.Name}  ·  {board.Format(entry.Value)}` else ""
	end
end

local function readBoard(board: Board)
	local store = board.Store
	if live and store then
		-- A few extra, so a hidden account still in the store never leaves a gap in the top 10.
		local ok, pages = pcall(store.GetSortedAsync, store, false, ROWS + hiddenCount)
		if ok then
			local entries: { Entry } = {}
			for _, item in pages:GetCurrentPage() do
				local userId = tonumber(item.key)
				if userId and not isHidden(userId) then
					table.insert(entries, { UserId = userId, Name = nameOf(userId), Value = item.value })
				end
			end
			showRows(board, entries)
			tops[board.Key] = entries[1]
			return
		end
		-- Keep the last global rows and champions; never crown this server's players instead.
		warn(`[LeaderboardService] {board.Key} read failed: {pages}`)
		return
	end
	-- Studio / store down: rank this server's players.
	local entries: { Entry } = {}
	for _, player in Players:GetPlayers() do
		local now = scores(player)
		local value = if now then (now :: any)[board.Key] :: number else 0
		if now and value > 0 and not isHidden(player.UserId) then
			table.insert(entries, {
				UserId = player.UserId,
				Name = player.DisplayName,
				Value = value,
				Find = if board.Key == "Rarest" then now.Find else nil,
			})
		end
	end
	table.sort(entries, function(a, b)
		return a.Value > b.Value
	end)
	showRows(board, entries)
	tops[board.Key] = entries[1]
end

-- What the Best Find #1 found: their saved find (cached when it matches the board's score; one
-- that doesn't, saved a moment before or after the score, is still theirs and is read again next
-- time). Nil when nothing is saved yet: the plinth waits.
local function findOf(entry: Entry): BestFind.Find?
	if entry.Find then
		return entry.Find
	end
	local key = `{entry.UserId}:{entry.Value}`
	local known = findOfTop[key]
	if known then
		return known
	end
	-- Only a saved find is cached; a guess from the score is read again next time.
	local store = bestFinds
	if store then
		local ok, value = pcall(store.GetAsync, store, tostring(entry.UserId))
		if ok and type(value) == "string" then
			local relicId, size, mutation = BestFind.unpack(value)
			if relicId and RelicConfig.ById[relicId] then
				local n = BestFind.oneIn(relicId, size, mutation, odds)
				local find = { RelicId = relicId, Size = size, Mutation = mutation, OneIn = n }
				if BestFind.encode(n) == entry.Value then
					findOfTop[key] = find
				end
				return find
			end
		end
	end
	return nil
end

-- Puts both boards' #1 on the Shrine Court monuments.
local function updateMonuments()
	local seals = tops.Seals
	ChampionMonuments.SetSeals(if seals then { UserId = seals.UserId, Name = seals.Name, Seals = seals.Value } else nil)
	local rarest = tops.Rarest
	local find = if rarest then findOf(rarest) else nil
	ChampionMonuments.SetRarest(if rarest and find
		then {
			UserId = rarest.UserId,
			Name = rarest.Name,
			RelicId = find.RelicId,
			Size = find.Size,
			Mutation = find.Mutation,
			OneIn = find.OneIn,
		}
		else nil)
end

-- One tablet: dark slab on a plinth, gold title, ten rows on a SurfaceGui facing the plaza.
local function buildTablet(parent: Instance, base: CFrame, title: string): { TextLabel }
	BuildUtil.part(parent, {
		Name = "Plinth",
		Size = Vector3.new(11, 1.2, 3),
		CFrame = base * CFrame.new(0, 0.6, 0),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(60, 56, 72),
	})
	local slab = BuildUtil.part(parent, {
		Name = "Tablet",
		Size = Vector3.new(10, 12, 1.2),
		CFrame = base * CFrame.new(0, 7.2, 0),
		Material = Enum.Material.Basalt,
		Color = Color3.fromRGB(30, 26, 40),
	})
	BuildUtil.decor(BuildUtil.part(parent, {
		Name = "Trim",
		Size = Vector3.new(10.4, 0.3, 1.4),
		CFrame = base * CFrame.new(0, 13.3, 0),
		Material = Enum.Material.Neon,
		Color = SPIRIT,
		Transparency = 0.3,
	}))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = slab
	local titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.fromScale(1, 0.14)
	titleLabel.Position = UDim2.fromScale(0, 0.03)
	titleLabel.FontFace = Font.fromEnum(Enum.Font.Fantasy)
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = GOLD
	titleLabel.Text = title
	titleLabel.Parent = gui
	local rows = {}
	for index = 1, ROWS do
		local row = Instance.new("TextLabel")
		row.BackgroundTransparency = 1
		row.Size = UDim2.fromScale(0.88, 0.07)
		row.Position = UDim2.fromScale(0.06, 0.2 + (index - 1) * 0.078)
		row.FontFace = Font.fromEnum(Enum.Font.GothamMedium)
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = if index <= 3 then GOLD:Lerp(Color3.new(1, 1, 1), 0.3) else Color3.fromRGB(220, 214, 235)
		row.Text = ""
		row.Parent = gui
		table.insert(rows, row)
	end
	BuildUtil.light(slab, SPIRIT, 14, 0.8)
	return rows
end

local function buildBoards()
	local model = Instance.new("Model")
	model.Name = "Leaderboards"
	-- One tablet each side of the street mouth (Config.Hub.Leaderboards, hub space). Front (-Z)
	-- carries the SurfaceGui and faces down the street, toward everyone walking to the hub.
	local hub = HubBuilder.CFrame()
	local spots = Config.Hub.Leaderboards
	local defs = {
		{ Key = "Seals", Title = "MOST SEALS", Format = Format.number },
		{ Key = "Rarest", Title = "BEST FIND", Format = rarestText },
	}
	for _, def in defs do
		local store: OrderedDataStore? = nil
		if live then
			-- The Best Find board (Dec 14) keeps scores, not the old Rarest 1-in-N: its own store.
			local key = if def.Key == "Rarest" then "BestFind" else def.Key
			local ok, result = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, `Leaderboard_{key}_v{Config.Save.LeaderboardVersion or 1}`)
			store = if ok then result else nil
		end
		local spot = spots[def.Key]
		local at = Vector3.new(spot[1], 1, spot[2])
		local rows = buildTablet(model, hub * CFrame.lookAt(at, at - Vector3.new(0, 0, 1)), def.Title)
		table.insert(boards, { Key = def.Key, Title = def.Title, Store = store, Rows = rows, Format = def.Format })
	end
	model.Parent = workspace
end

function LeaderboardService.Init()
	buildBoards()
	ChampionMonuments.Init()
	if live then
		local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, `BestFind_v{Config.Save.LeaderboardVersion or 1}`)
		bestFinds = if ok then result else nil
		-- Scores a hidden account saved before it was hidden are taken back off the boards (and its
		-- saved find), on every server start.
		task.spawn(function()
			for userId in HIDDEN do
				local key = tostring(userId)
				for _, board in boards do
					if board.Store then
						pcall(board.Store.RemoveAsync, board.Store, key)
					end
				end
				if bestFinds then
					pcall(bestFinds.RemoveAsync, bestFinds, key)
				end
			end
		end)
	end

	Players.PlayerAdded:Connect(setupStats)
	for _, player in Players:GetPlayers() do
		if not player:FindFirstChild("leaderstats") then
			setupStats(player)
		end
	end
	DataService.OnPlayerLoaded(refreshStats)
	DataService.OnPlayerLeaving(function(player: Player)
		writeScores(player)
		written[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		written[player] = nil
	end)

	-- Scans arrive many times a second with auto roll: refresh the player list on a short timer.
	local dirty: { [Player]: boolean } = {}
	GameEvents.On("Discovery", function(player: Player)
		dirty[player] = true
	end)
	GameEvents.On("DataReset", function(player: Player)
		dirty[player] = true
	end)
	task.spawn(function()
		while true do
			task.wait(STAT_SECONDS)
			for player in dirty do
				dirty[player] = nil
				if player.Parent then
					refreshStats(player)
				end
			end
		end
	end)

	task.spawn(function()
		local sinceWrite = WRITE_SECONDS
		while true do
			if sinceWrite >= WRITE_SECONDS then
				sinceWrite = 0
				for _, player in Players:GetPlayers() do
					writeScores(player)
				end
			end
			for _, board in boards do
				readBoard(board)
			end
			updateMonuments()
			task.wait(READ_SECONDS)
			sinceWrite += READ_SECONDS
		end
	end)
end

return LeaderboardService
