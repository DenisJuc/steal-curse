-- Shrine pedestals (GDD 6.3, 6.4): buy slots 4-6 with CE, per-slot levels, manual display,
-- slot locks and Equip Best (a free button). Auto-equip is the "AutoEquip" game pass: with the pass
-- and the toggle on (Settings.AutoEquip, off by default, switched on when the pass is bought) Equip
-- Best also runs after new finds (DiscoveryPipeline), slot purchases and upgrades; locked pedestals
-- keep their relic, which is how a player keeps a hand-placed one. A displayed relic stays in the
-- inventory; the pedestal only points at it by Uid, so swapping never loses an item. It is not in
-- the backpack, though (InventoryService hides it, and it uses no backpack slot).
-- "Grab" (hold E on a pedestal) floats its relic beside the player while it STAYS on the pedestal
-- and keeps earning (Dec 14, Denis: taking the best relic off let Auto Equip put a worse one there).
-- Equip Best treats a floating relic like any other; see Grab for placing and swapping.
--
-- Copy stacks (Dec 5): a relic + mutation is shown on ONE pedestal. Extra copies stack onto it
-- (pedestal.Stack, up to Config.Economy.PedestalStackMax copies in all); each extra earns
-- PedestalStackShare of its own income. Equip Best still maximises income under that rule, and
-- the pedestal shows the stack (x2 / x3 badge and rings, PedestalVisuals).
--
-- Collect pads: a pedestal's income is not paid straight to CE. Each tick (EconomyService) splits
-- the earned CE over the pedestals by their share and stores it on the pedestal (saved with the
-- data, so nothing is lost on leave). The owner walks onto the pedestal's collect pad to claim it;
-- IncomeCollected tells their client to play the coin burst. Visitors can't collect.
--
-- Golden Pedestal (game pass "GoldenPedestal", Dec 9): a 7th slot (Config.Plots.GoldenSlot) at the
-- level of the player's best pedestal, with no upgrades of its own; what it shows earns
-- Config.Shop.GoldenIncomeFactor times as much (Dec 29). Saved apart from the bought slots
-- (data.GoldenPedestal) so slots 4-6 still unlock in order; boardOf() lists it with them.
--
-- The Starter Pack's relic (MutationConfig MatchBest, Dec 29) earns as much as the best other relic
-- its owner has, on show or in the backpack: incomeFor() is what a relic earns for one player,
-- relicIncome() what it is worth by itself (its sell value).
--
-- Client intents arrive on ShrineAction (action name + arguments); every argument is validated and
-- every handler is synchronous, so rapid clicks are processed one at a time against current CE.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local FirstUpgrade = require(ReplicatedStorage.Shared.FirstUpgrade)
local Format = require(ReplicatedStorage.Shared.Format)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicIncome = require(ReplicatedStorage.Shared.RelicIncome)
local CosmeticEquipService = require(script.Parent.CosmeticEquipService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.GameEvents)
local GamePassService = require(script.Parent.GamePassService)
local PlotService = require(script.Parent.PlotService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local PedestalVisuals = require(script.Parent.Parent.World.PedestalVisuals)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ShrineAction = Remotes:WaitForChild("ShrineAction") :: RemoteEvent
local ShrineState = Remotes:WaitForChild("ShrineState") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local IncomeCollected = Remotes:WaitForChild("IncomeCollected") :: RemoteEvent

local PedestalService = {}

local settings = Config.Economy

-- slot -> displayed inventory item (same table as in data.Inventory).
local displayed: { [Player]: { [number]: any } } = {}
-- slot -> extra copies stacked on that slot's relic (same tables as in data.Inventory).
local stacked: { [Player]: { [number]: { any } } } = {}
-- The best relic's income the shrine was last drawn with, while a relic that follows it is on show.
local followed: { [Player]: number } = {}

local function relicIncome(item: any): number
	return RelicIncome.of(item.Id, item.Mutation, item.Size)
end
PedestalService.RelicIncome = relicIncome

-- The most any of the player's relics earns by itself, leaving out the ones that follow the best.
local function bestIncome(player: Player): number
	local data = DataService.Get(player)
	local best = 0
	for _, item in if data then data.Inventory else {} do
		if not MutationConfig.matchShare(item.Mutation) then
			best = math.max(best, relicIncome(item))
		end
	end
	return best
end

-- What a relic earns for this player, before its pedestal: its own income, or the best relic's for
-- the Starter Pack's. (Looks through the backpack only for that one relic.)
local function incomeFor(player: Player, item: any): number
	local share = MutationConfig.matchShare(item.Mutation)
	return Economy.matchedIncome(relicIncome(item), if share then bestIncome(player) else 0, share)
end
PedestalService.IncomeFor = incomeFor

local GOLDEN = Config.Plots.GoldenSlot

local function ownsGolden(player: Player): boolean
	return GamePassService.Owns(player, "GoldenPedestal")
end

local function bestLevel(data: any): number
	local best = 1
	for _, pedestal in data.Pedestals do
		best = math.max(best, tonumber(pedestal.Level) or 1)
	end
	return best
end

-- Every pedestal the player can use, by slot: the bought ones, plus the Golden one with the pass
-- (its level kept equal to the best bought pedestal's).
local function boardOf(player: Player, data: any): { [number]: any }
	local board: { [number]: any } = table.clone(data.Pedestals)
	if ownsGolden(player) then
		local golden = data.GoldenPedestal
		if type(golden) ~= "table" then
			golden = { Level = 1, Locked = false }
			data.GoldenPedestal = golden
		end
		golden.Level = bestLevel(data)
		board[GOLDEN] = golden
	end
	return board
end

-- CE waiting on all of a player's pads, as the "StoredCE" attribute (Dec 14, Denis approved: the
-- HUD shows what is waiting at home; collecting stays manual).
local function mirrorStored(player: Player, data: any)
	local total = 0
	for _, pedestal in boardOf(player, data) do
		total += tonumber(pedestal.Stored) or 0
	end
	total = Economy.safeCE(total)
	if player:GetAttribute("StoredCE") ~= total then
		player:SetAttribute("StoredCE", total)
	end
end

-- Copies that stack together: same relic, mutation and size. Huge and Titanic copies stack only
-- with copies of their own size, never with Normal ones (Dec 5, Denis).
local function groupOf(item: any): string
	local size = if item.Size == "Huge" or item.Size == "Titanic" then item.Size else ""
	return `{item.Id}|{item.Mutation or ""}|{size}`
end
PedestalService.GroupOf = groupOf

local function stackMax(): number
	return math.max(1, math.floor(settings.PedestalStackMax or 1))
end

local function stackShare(): number
	return settings.PedestalStackShare or 0
end

-- Copies of one relic (same variant and size), so what each is worth by itself decides.
local function byIncomeDesc(a: any, b: any): boolean
	local ia, ib = relicIncome(a), relicIncome(b)
	if ia ~= ib then
		return ia > ib
	end
	return a.Uid < b.Uid
end

local function extrasOf(player: Player, slot: number): { any }
	local slots = stacked[player]
	return slots and slots[slot] or {}
end

-- A slot's CE/sec before its pedestal multiplier: the relic plus its stacked share.
local function stackBase(player: Player, slot: number, item: any): number
	local extras = {}
	for _, extra in extrasOf(player, slot) do
		table.insert(extras, incomeFor(player, extra))
	end
	return Economy.stackIncome(incomeFor(player, item), extras, stackShare())
end

-- What a slot multiplies its relic by: its level, and the Golden Pedestal's own bonus.
local function slotMultiplier(slot: number, pedestal: any): number
	local mult = Economy.pedestalMultiplier(settings, pedestal.Level)
	return if slot == GOLDEN then mult * Config.Shop.GoldenIncomeFactor else mult
end

local function fail(player: Player, text: string)
	Notify:FireClient(player, text, "Error")
end

-- Repairs saved pedestal data and resolves displayed Uids (after load or a data reset).
local function rebuild(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	while #data.Pedestals < Config.Plots.StartingPedestals do
		table.insert(data.Pedestals, { Level = 1, Locked = false })
	end
	while #data.Pedestals > Config.Plots.MaxPedestals do
		table.remove(data.Pedestals)
	end

	local byUid = {}
	for _, item in data.Inventory do
		byUid[item.Uid] = item
	end
	local cache = {}
	local used = {}
	local board = boardOf(player, data)
	for slot, pedestal in board do
		pedestal.Level = math.clamp(math.floor(tonumber(pedestal.Level) or 1), 1, settings.PedestalMaxLevel)
		pedestal.Locked = pedestal.Locked == true
		pedestal.Stored = math.max(0, Economy.safeCE(tonumber(pedestal.Stored) or 0))
		local item = pedestal.Uid and byUid[pedestal.Uid]
		if item and not used[item.Uid] then
			cache[slot] = item
			used[item.Uid] = true
		else
			pedestal.Uid = nil
		end
	end
	-- Stacks after every main relic, so a Uid shown as a main never also sits in a stack.
	local stacks = {}
	for slot, pedestal in board do
		local main = cache[slot]
		local list, uids = {}, {}
		if main and type(pedestal.Stack) == "table" then
			for _, uid in pedestal.Stack do
				local item = byUid[uid]
				if item and not used[uid] and groupOf(item) == groupOf(main) and #list < stackMax() - 1 then
					used[uid] = true
					table.insert(list, item)
					table.insert(uids, uid)
				end
			end
		end
		pedestal.Stack = if #uids > 0 then uids else nil
		stacks[slot] = list
	end
	displayed[player] = cache
	stacked[player] = stacks
end

-- Slot -> CE/sec before the global income multiplier.
local function contributionsBySlot(player: Player): { [number]: number }
	local data = DataService.Get(player)
	local cache = displayed[player]
	local list = {}
	if not data or not cache then
		return list
	end
	local mastery = BalanceTrials.pedestalMasteryIncomeMult(data.Skills.PedestalMastery or 0)
	for slot, pedestal in boardOf(player, data) do
		local item = cache[slot]
		if item then
			-- Mastery is Studio Phase 3+ only (×1 live).
			list[slot] = stackBase(player, slot, item) * slotMultiplier(slot, pedestal) * mastery
		end
	end
	return list
end

function PedestalService.Contributions(player: Player): { number }
	local list = {}
	for _, value in contributionsBySlot(player) do
		table.insert(list, value)
	end
	return list
end

function PedestalService.IsDisplayed(player: Player, uid: number): boolean
	for _, item in displayed[player] or {} do
		if item.Uid == uid then
			return true
		end
	end
	for _, extras in stacked[player] or {} do
		for _, item in extras do
			if item.Uid == uid then
				return true
			end
		end
	end
	-- Until Roblox has answered whether the player owns the Golden Pedestal, the relics saved on it
	-- count as placed: otherwise they look like backpack copies for the first moments of a join and
	-- Sell weak, Sell all or auto-sell could take them (Dec 11 review).
	if not GamePassService.Known(player, "GoldenPedestal") then
		local data = DataService.Get(player)
		local golden = data and data.GoldenPedestal
		if type(golden) == "table" then
			if golden.Uid == uid then
				return true
			end
			if type(golden.Stack) == "table" and table.find(golden.Stack, uid) then
				return true
			end
		end
	end
	return false
end

-- The slot showing a relic + mutation group, if any.
-- The pedestal a copy is shown on (on top or stacked), if any.
local function slotOf(player: Player, uid: number): number?
	for slot, item in displayed[player] or {} do
		if item.Uid == uid then
			return slot
		end
	end
	for slot, extras in stacked[player] or {} do
		for _, item in extras do
			if item.Uid == uid then
				return slot
			end
		end
	end
	return nil
end

local function slotOfGroup(player: Player, group: string): number?
	for slot, item in displayed[player] or {} do
		if groupOf(item) == group then
			return slot
		end
	end
	return nil
end

function PedestalService.Snapshot(player: Player): { [string]: any }?
	local data = DataService.Get(player)
	local cache = displayed[player]
	if not data or not cache then
		return nil
	end
	local slots = {}
	local rebirths = data.Rebirths or 0
	local levelCap = Economy.maxLevel(settings, rebirths)
	local board = boardOf(player, data)
	for slot = 1, GOLDEN do
		local pedestal = board[slot]
		local golden = slot == GOLDEN
		if golden and not pedestal then
			-- Not owned: the pass card (PassId 0 = not on sale yet).
			table.insert(slots, { Slot = slot, Owned = false, Golden = true, PassId = Config.GamePasses.GoldenPedestal })
		elseif slot > Config.Plots.MaxPedestals and not golden then
			continue
		elseif pedestal then
			local item = cache[slot]
			local mult = slotMultiplier(slot, pedestal)
			table.insert(slots, {
				Slot = slot,
				Owned = true,
				Level = pedestal.Level,
				Locked = pedestal.Locked,
				Multiplier = mult,
				Id = item and item.Id,
				Mutation = item and item.Mutation,
				Size = item and item.Size,
				-- Copies on this pedestal (1 = just the relic) and the most it can hold.
				Stack = if item then 1 + #extrasOf(player, slot) else 0,
				StackMax = stackMax(),
				IncomePerSec = if item then stackBase(player, slot, item) * mult else 0,
				Stored = pedestal.Stored or 0,
				-- The Golden Pedestal: no upgrades, its level follows the best pedestal.
				Golden = golden or nil,
				-- MaxLevel = this Rebirth's cap; a Rebirth raises it until HardMaxLevel.
				MaxLevel = levelCap,
				HardMaxLevel = settings.PedestalMaxLevel,
				-- Levels the next Rebirth adds (economy step 7: the step shrinks in the late game).
				CapPerRebirth = Economy.maxLevel(settings, rebirths + 1) - levelCap,
				UpgradeCost = if not golden and pedestal.Level < levelCap
					then Economy.upgradeCost(settings, pedestal.Level, slot)
					else nil,
			})
		else
			table.insert(slots, {
				Slot = slot,
				Owned = false,
				Price = settings.SlotPrices[slot],
				IsNext = slot == #data.Pedestals + 1,
				-- Rebirths needed before this slot can be bought (0 = none), and whether that's still ahead.
				NeedsRebirths = Economy.slotRebirths(settings, slot),
				Gated = Economy.slotRebirths(settings, slot) > rebirths,
			})
		end
	end
	return {
		Slots = slots,
		IncomePerSec = EconomyService.GetIncomePerSec(player),
		IncomeMultiplier = EconomyService.GetIncomeMultiplier(player),
		AutoEquip = PedestalService.AutoEquipOn(player),
		AutoEquipOwned = GamePassService.Owns(player, "AutoEquip"),
	}
end

-- The best relic's income while a relic that follows it (the Starter Pack's) is on show, else nil.
local function followedBest(player: Player): number?
	for _, item in displayed[player] or {} do
		if MutationConfig.matchShare(item.Mutation) then
			return bestIncome(player)
		end
	end
	return nil
end

-- Sends the new state to the owner, updates the physical shrine and the income attribute.
function PedestalService.Refresh(player: Player)
	local snapshot = PedestalService.Snapshot(player)
	if not snapshot then
		return
	end
	followed[player] = followedBest(player) :: any
	local refreshed = DataService.Get(player)
	if refreshed then
		mirrorStored(player, refreshed)
	end
	ShrineState:FireClient(player, snapshot)
	PedestalVisuals.Apply(PlotService.GetPlot(player), snapshot.Slots)
	EconomyService.Mirror(player)
	DataService.MirrorAttributes(player)
	-- The next-goal line reads pedestal occupancy — refresh Collection attributes.
	if BalanceTrials.collectionEnabled() then
		GameEvents.Fire("CollectionChanged", player)
	end
end

-- After relics came in or were sold: redraws the shrine when the best relic changed and the Starter
-- Pack's relic (which earns as much as it) is on show, even if nothing moved on the pedestals.
function PedestalService.RefreshFollowed(player: Player)
	if followed[player] ~= followedBest(player) then
		PedestalService.Refresh(player)
	end
end

-- Tick income (EconomyService): split `earned` over the pedestals by their share of the income.
function PedestalService.StoreIncome(player: Player, earned: number)
	local data = DataService.Get(player)
	if not data or not displayed[player] or not (earned > 0) then
		return
	end
	local shares = contributionsBySlot(player)
	local total = 0
	for _, value in shares do
		total += value
	end
	if not (total > 0) then
		return
	end
	local plot = PlotService.GetPlot(player)
	local board = boardOf(player, data)
	for slot, value in shares do
		local pedestal = board[slot]
		if pedestal then
			pedestal.Stored = Economy.safeCE((pedestal.Stored or 0) + earned * value / total)
			PedestalVisuals.SetStored(plot, slot, pedestal.Stored)
		end
	end
	mirrorStored(player, data)
end

-- Pays a pedestal's stored CE to its owner. Returns the amount (0 when empty).
function PedestalService.Collect(player: Player, slot: number): number
	local data = DataService.Get(player)
	local pedestal = data and boardOf(player, data)[slot]
	if not pedestal then
		return 0
	end
	local amount = pedestal.Stored or 0
	-- Below a hundredth there is nothing worth a burst (the HUD shows two decimals at most).
	if amount < 0.01 then
		return 0
	end
	pedestal.Stored = 0
	-- Fired before the CE changes so the client can aim the HUD coin flight from the pad.
	IncomeCollected:FireClient(player, slot, amount)
	EconomyService.Add(player, amount)
	PedestalVisuals.SetStored(PlotService.GetPlot(player), slot, 0)
	mirrorStored(player, data :: any)
	return amount
end

-- Every pad on the server, wired once: the touching character must belong to the plot's owner.
local lastCollect: { [Player]: { [number]: number } } = {}
local COLLECT_GAP = 0.4

local function wirePlot(plot: Model)
	local folder = plot:FindFirstChild("Pedestals")
	if not folder or plot:GetAttribute("CollectWired") then
		return
	end
	plot:SetAttribute("CollectWired", true)
	for _, pedestal in folder:GetChildren() do
		local slot = pedestal:GetAttribute("Slot")
		local trigger = pedestal:FindFirstChild("CollectTrigger")
		if type(slot) ~= "number" or not trigger or not trigger:IsA("BasePart") then
			continue
		end
		trigger.Touched:Connect(function(hit: BasePart)
			local character = hit.Parent
			local player = character and Players:GetPlayerFromCharacter(character)
			if not player or plot:GetAttribute("OwnerUserId") ~= player.UserId then
				return
			end
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if not humanoid or humanoid.Health <= 0 then
				return
			end
			local now = os.clock()
			local times = lastCollect[player] or {}
			lastCollect[player] = times
			if now - (times[slot] or -math.huge) < COLLECT_GAP then
				return
			end
			times[slot] = now
			PedestalService.Collect(player, slot)
		end)
	end
end

-- Pedestals the player emptied on purpose this session (Clear, Grab): FillEmpty leaves them alone
-- until something is placed there again.
local keptEmpty: { [Player]: { [number]: boolean } } = {}

-- Shows `item` on `slot` with `extras` stacked on it (copies of the same group; nil = none).
-- The slot's previous relic and stack go back to the backpack.
local function setDisplay(player: Player, slot: number, item: any?, extras: { any }?)
	if item and keptEmpty[player] then
		keptEmpty[player][slot] = nil
	end
	local list = if item and extras then table.clone(extras) else {}
	local data = DataService.Get(player) :: any
	local uids = {}
	for _, extra in list do
		table.insert(uids, extra.Uid)
	end
	local pedestal = boardOf(player, data)[slot]
	pedestal.Uid = if item then item.Uid else nil
	pedestal.Stack = if #uids > 0 then uids else nil
	displayed[player][slot] = item
	stacked[player] = stacked[player] or {}
	stacked[player][slot] = list
	-- (A floating relic may sit on a pedestal too, Dec 14: placing it no longer ends the float.)
	CosmeticEquipService.MirrorSlot(player)
end

-- An empty, unlocked pedestal other than `except` that the player did not empty on purpose, best
-- level first.
local function emptySlot(player: Player, data: any, except: number): number?
	local best, topLevel = nil, -1
	for slot, pedestal in boardOf(player, data) do
		local level = tonumber(pedestal.Level) or 1
		if
			slot ~= except
			and not displayed[player][slot]
			and not pedestal.Locked
			and not (keptEmpty[player] and keptEmpty[player][slot])
			and level > topLevel
		then
			best, topLevel = slot, level
		end
	end
	return best
end

-- Adds a copy to the stack on `slot` (the best copy stays on top). False when the stack is full.
local function addToStack(player: Player, slot: number, item: any): boolean
	local main = displayed[player][slot]
	if not main or groupOf(main) ~= groupOf(item) then
		return false
	end
	local all = table.clone(extrasOf(player, slot))
	if 1 + #all >= stackMax() then
		return false
	end
	table.insert(all, main)
	table.insert(all, item)
	table.sort(all, byIncomeDesc)
	setDisplay(player, slot, table.remove(all, 1), all)
	return true
end

-- What Equip Best would do right now: the plan for unlocked pedestals, their stacks, the candidate
-- items by uid, and the top-ups for locked pedestals (copies of their relic, best first).
local function planBoard(player: Player, data: any)
	local cache = displayed[player] or {}
	local views, lockedUids, lockedGroups, topUps = {}, {}, {}, {}
	for slot, pedestal in boardOf(player, data) do
		views[slot] = { Locked = pedestal.Locked, Multiplier = slotMultiplier(slot, pedestal), Prefer = slot == GOLDEN }
		local main = cache[slot]
		if pedestal.Locked and main then
			lockedUids[main.Uid] = true
			lockedGroups[groupOf(main)] = slot
			topUps[slot] = table.clone(extrasOf(player, slot))
			for _, extra in topUps[slot] do
				lockedUids[extra.Uid] = true
			end
		end
	end
	local candidates, byUid = {}, {}
	for _, item in data.Inventory do
		if lockedUids[item.Uid] then
			continue
		end
		local lockedSlot = lockedGroups[groupOf(item)]
		if lockedSlot then
			table.insert(topUps[lockedSlot], item)
			continue
		end
		byUid[item.Uid] = item
		table.insert(candidates, {
			Key = item.Uid,
			Income = incomeFor(player, item),
			Shown = PedestalService.IsDisplayed(player, item.Uid),
			Group = groupOf(item),
		})
	end
	local plan, stacks = Economy.equipBest(views, candidates, { Max = stackMax(), Share = stackShare() })
	return plan, stacks, byUid, topUps
end

-- Dec 8 (auto-sell "weak" rule): the uids Equip Best would have on the board right now (locked
-- pedestals keep theirs), and whether every unlocked pedestal would get a relic. A copy outside
-- this set, with no pedestal left empty, is weak: it would never be shown. The third result is only
-- the main relic of each pedestal (not the stacked copies): a find there beats the board (Dec 9,
-- the centre reveal card is only for those and for new relics).
function PedestalService.WouldPlace(player: Player): ({ [number]: boolean }, boolean, { [number]: boolean })
	local data = DataService.Get(player)
	local placed: { [number]: boolean } = {}
	local mains: { [number]: boolean } = {}
	if not data or not displayed[player] then
		return placed, false, mains
	end
	local plan, stacks, _, topUps = planBoard(player, data)
	local full = true
	for slot, pedestal in boardOf(player, data) do
		if pedestal.Locked then
			local main = displayed[player][slot]
			if main then
				placed[main.Uid] = true
				mains[main.Uid] = true
				local copies = topUps[slot] or {}
				table.sort(copies, byIncomeDesc)
				for index = 1, math.min(stackMax() - 1, #copies) do
					placed[copies[index].Uid] = true
				end
			end
		else
			local uid = plan[slot]
			if uid then
				placed[uid] = true
				mains[uid] = true
				for _, key in stacks[slot] or {} do
					placed[key] = true
				end
			else
				full = false
			end
		end
	end
	return placed, full, mains
end

-- Equip Best (GDD 6.4): fills every unlocked pedestal with the best relics the player holds,
-- best relic on the highest-level pedestal. Locked pedestals and their relics are never touched.
-- Returns the CE/sec gained and how many pedestals changed relic.
function PedestalService.EquipBest(player: Player): (number, number, { number })
	local data = DataService.Get(player)
	local cache = displayed[player]
	if not data or not cache then
		return 0, 0, {}
	end
	local before = EconomyService.GetIncomePerSec(player)
	-- Locked pedestals keep their relic; copies of a locked relic top up that pedestal's stack
	-- instead of taking a second pedestal.
	local plan, stacks, byUid, topUps = planBoard(player, data)
	local changed = 0
	-- The slots whose relic or stack changed (the client lights each one up).
	local changedSlots = {}
	for slot, pedestal in boardOf(player, data) do
		local extras = {}
		if pedestal.Locked then
			local main = cache[slot]
			if main then
				table.sort(topUps[slot], byIncomeDesc)
				for index = 1, math.min(stackMax() - 1, #topUps[slot]) do
					table.insert(extras, topUps[slot][index])
				end
				if #extras ~= #extrasOf(player, slot) then
					changed += 1
					table.insert(changedSlots, slot)
				end
				setDisplay(player, slot, main, extras)
			end
		else
			local uid = plan[slot]
			for _, key in stacks[slot] or {} do
				table.insert(extras, byUid[key])
			end
			if pedestal.Uid ~= uid or #extras ~= #extrasOf(player, slot) then
				changed += 1
				table.insert(changedSlots, slot)
			end
			setDisplay(player, slot, if uid then byUid[uid] else nil, extras)
		end
	end
	player:SetAttribute("BetterWaiting", false)
	return EconomyService.GetIncomePerSec(player) - before, changed, changedSlots
end

-- Free for everyone: an EMPTY unlocked pedestal takes the best of this batch's NEW finds, so income
-- starts with the first rolls. Only new finds, so a pedestal the player emptied on purpose isn't
-- refilled with the relic they just took off, and backpack relics never move by themselves. It
-- never swaps a displayed relic (that stays with Auto Equip / Equip Best). Returns the CE/sec gained.
function PedestalService.FillEmpty(player: Player, newItems: { any }): number
	local data = DataService.Get(player)
	local cache = displayed[player]
	if not data or not cache then
		return 0
	end
	local empty = {}
	local board = boardOf(player, data)
	for slot, pedestal in board do
		if not pedestal.Locked and not cache[slot] and not (keptEmpty[player] and keptEmpty[player][slot]) then
			table.insert(empty, slot)
		end
	end
	local inInventory = {}
	for _, item in data.Inventory do
		inInventory[item.Uid] = true
	end
	local candidates = {}
	for _, item in newItems do
		if
			inInventory[item.Uid]
			and not PedestalService.IsDisplayed(player, item.Uid)
		then
			table.insert(candidates, { Item = item, Income = incomeFor(player, item) })
		end
	end
	if #candidates == 0 then
		return 0
	end
	table.sort(candidates, function(a, b)
		return a.Income > b.Income
	end)
	-- Best relic on the best empty pedestal.
	table.sort(empty, function(a, b)
		local ma, mb = slotMultiplier(a, board[a]), slotMultiplier(b, board[b])
		if ma ~= mb then
			return ma > mb
		end
		-- The Golden Pedestal wins ties: the best relic goes on the showpiece.
		if (a == GOLDEN) ~= (b == GOLDEN) then
			return a == GOLDEN
		end
		return a < b
	end)
	local before = EconomyService.GetIncomePerSec(player)
	local nextEmpty = 1
	for _, pick in candidates do
		-- A new copy of a relic already on show joins its stack (if there's room); never a
		-- second pedestal.
		local shownAt = slotOfGroup(player, groupOf(pick.Item))
		if shownAt then
			addToStack(player, shownAt, pick.Item)
		elseif empty[nextEmpty] then
			setDisplay(player, empty[nextEmpty], pick.Item)
			nextEmpty += 1
		end
	end
	return EconomyService.GetIncomePerSec(player) - before
end

function PedestalService.AutoEquipOn(player: Player): boolean
	local data = DataService.Get(player)
	return data ~= nil and data.Settings.AutoEquip == true and GamePassService.Owns(player, "AutoEquip")
end

-- Equip Best by itself: when Auto-equip is on, and for a new player until the free first upgrade is
-- taken (Dec 29: 43% of new players never put their best relic on show, and earned about 4x less).
-- Returns the CE/sec gained (0 when off).
function PedestalService.AutoEquip(player: Player): number
	local data = DataService.Get(player)
	if not data then
		return 0
	end
	local gift = FirstUpgrade.state(data.TotalScans or 0, data.Rebirths or 0, data.Skills)
	if not PedestalService.AutoEquipOn(player) and not FirstUpgrade.autoPlaces(gift, data.Pedestals) then
		return 0
	end
	return (PedestalService.EquipBest(player))
end

-- "BetterWaiting": a relic in the Backpack would earn more than one on show (`mains`, from
-- WouldPlace). The Equip Best tip waits for it (Onboarding).
function PedestalService.MirrorBetter(player: Player, mains: { [number]: boolean })
	local waiting = false
	for uid in mains do
		if not PedestalService.IsDisplayed(player, uid) then
			waiting = true
			break
		end
	end
	player:SetAttribute("BetterWaiting", waiting)
end

local function validSlot(player: Player, data: any, slot: any): number?
	if type(slot) ~= "number" or slot ~= math.floor(slot) or boardOf(player, data)[slot] == nil then
		return nil
	end
	return slot
end

local function validGroup(relicId: any, mutationId: any, sizeId: any?): boolean
	if type(relicId) ~= "string" or not RelicConfig.ById[relicId] then
		return false
	end
	if not (mutationId == nil or (type(mutationId) == "string" and MutationConfig.ById[mutationId] ~= nil)) then
		return false
	end
	return sizeId == nil or sizeId == "" or sizeId == "Huge" or sizeId == "Titanic"
end

local function sizeMatch(itemSize: any, want: any): boolean
	local a = if itemSize == "Huge" or itemSize == "Titanic" then itemSize else nil
	local b = if want == "Huge" or want == "Titanic" then want else nil
	return a == b
end

-- A backpack copy of a relic + mutation + size, preferring one that isn't floating.
local function spareCopy(player: Player, data: any, relicId: string, mutationId: string?, sizeId: string?): any?
	local floating = nil
	for _, item in data.Inventory do
		if
			item.Id == relicId
			and item.Mutation == mutationId
			and sizeMatch(item.Size, sizeId)
			and not PedestalService.IsDisplayed(player, item.Uid)
		then
			if not CosmeticEquipService.IsFloating(player, item.Uid) then
				return item
			end
			floating = item
		end
	end
	return floating
end

local ACTIONS: { [string]: (Player, any, ...any) -> () } = {
	BuyPedestal = function(player, data)
		local Analytics = require(script.Parent.PlaytestAnalyticsService)
		local slot = #data.Pedestals + 1
		local price = settings.SlotPrices[slot]
		if slot > Config.Plots.MaxPedestals or not price then
			local msg = "All pedestal slots are already unlocked."
			Analytics.RecordPurchase(player, {
				System = "Pedestal",
				Item = "Slot",
				RankBefore = #data.Pedestals,
				RankAfter = #data.Pedestals,
				Ok = false,
				Reason = msg,
				Kind = "Failed",
			})
			fail(player, msg)
			return
		end
		local needs = Economy.slotRebirths(settings, slot)
		if (data.Rebirths or 0) < needs then
			local msg = `Pedestal {slot} unlocks at Rebirth {needs}.`
			Analytics.RecordPurchase(player, {
				System = "Pedestal",
				Item = `Slot{slot}`,
				RankBefore = slot - 1,
				RankAfter = slot - 1,
				Price = price,
				Ok = false,
				Reason = msg,
				Kind = "Failed",
			})
			fail(player, msg)
			return
		end
		if not EconomyService.TrySpend(player, price) then
			local msg = `Pedestal {slot} costs {Format.number(price)} CE.`
			Analytics.RecordPurchase(player, {
				System = "Pedestal",
				Item = `Slot{slot}`,
				RankBefore = slot - 1,
				RankAfter = slot - 1,
				Price = price,
				Ok = false,
				Reason = msg,
				Kind = "Failed",
			})
			fail(player, msg)
			return
		end
		table.insert(data.Pedestals, { Level = 1, Locked = false })
		PedestalService.AutoEquip(player)
		DataService.RequestSave(player)
		Analytics.RecordPurchase(player, {
			System = "Pedestal",
			Item = `Slot{slot}`,
			RankBefore = slot - 1,
			RankAfter = slot,
			Price = price,
			Ok = true,
			Kind = "Unlock",
		})
	end,

	Upgrade = function(player, data, slotArg, mode)
		local Analytics = require(script.Parent.PlaytestAnalyticsService)
		local slot = validSlot(player, data, slotArg)
		if not slot or (mode ~= "One" and mode ~= "Ten" and mode ~= "Max") then
			return
		end
		if slot == GOLDEN then
			fail(player, "The Golden Pedestal is always at your best pedestal's level.")
			return
		end
		local pedestal = data.Pedestals[slot]
		local levelCap = Economy.maxLevel(settings, data.Rebirths or 0)
		if pedestal.Level >= levelCap then
			local msg = if levelCap < settings.PedestalMaxLevel
				then `Level {levelCap} is the cap for now. Rebirth to raise it.`
				else "This pedestal is already at max level."
			Analytics.RecordPurchase(player, {
				System = "Pedestal",
				Item = `Upgrade{slot}`,
				RankBefore = pedestal.Level,
				RankAfter = pedestal.Level,
				Ok = false,
				Reason = msg,
				Kind = "Failed",
			})
			fail(player, msg)
			return
		end
		local before = pedestal.Level
		local levels, cost
		if mode == "One" then
			levels, cost = 1, Economy.upgradeCost(settings, pedestal.Level, slot)
		elseif mode == "Ten" then
			-- Up to ten levels at their normal prices, all or nothing (TrySpend refuses if short).
			levels, cost = Economy.bulkUpgrades(settings, pedestal.Level, 10, slot, levelCap)
		else
			levels, cost = Economy.maxAffordableUpgrades(settings, pedestal.Level, data.CE, slot, levelCap)
		end
		if levels <= 0 or not EconomyService.TrySpend(player, cost) then
			local msg = `Next level costs {Format.number(Economy.upgradeCost(settings, pedestal.Level, slot))} CE.`
			Analytics.RecordPurchase(player, {
				System = "Pedestal",
				Item = `Upgrade{slot}`,
				RankBefore = before,
				RankAfter = before,
				Price = Economy.upgradeCost(settings, pedestal.Level, slot),
				Ok = false,
				Reason = msg,
				Kind = "Failed",
			})
			fail(player, msg)
			return
		end
		pedestal.Level += levels
		PedestalService.AutoEquip(player)
		Analytics.RecordPurchase(player, {
			System = "Pedestal",
			Item = `Upgrade{slot}`,
			RankBefore = before,
			RankAfter = pedestal.Level,
			Price = cost,
			Ok = true,
			Kind = "Routine",
		})
		Analytics.RecordClientActivity(player, "Pedestal")
	end,

	DisplayGroup = function(player, data, slotArg, relicId, mutationId, sizeId)
		local slot = validSlot(player, data, slotArg)
		if not slot or not validGroup(relicId, mutationId, sizeId) then
			return
		end
		local item = spareCopy(player, data, relicId, mutationId, sizeId)
		if not item then
			fail(player, "You have no spare copy of that relic.")
			return
		end
		-- A relic shows on one pedestal: another copy stacks where it already is.
		local shownAt = slotOfGroup(player, groupOf(item))
		if shownAt then
			if not addToStack(player, shownAt, item) then
				fail(player, `That relic's stack on pedestal {shownAt} is full (x{stackMax()}).`)
			end
			return
		end
		setDisplay(player, slot, item)
	end,

	-- From the Relics menu: one spare copy goes on the unlocked pedestal where it adds the most CE/sec.
	EquipGroup = function(player, data, relicId, mutationId, sizeId)
		if not validGroup(relicId, mutationId, sizeId) then
			return
		end
		local item = spareCopy(player, data, relicId, mutationId, sizeId)
		if not item then
			fail(player, "Every copy of that relic is already on a pedestal.")
			return
		end
		local shownAt = slotOfGroup(player, groupOf(item))
		if shownAt then
			if not addToStack(player, shownAt, item) then
				fail(player, `That relic's stack on pedestal {shownAt} is full (x{stackMax()}).`)
			end
			return
		end
		local cache = displayed[player]
		local views = {}
		for slot, pedestal in boardOf(player, data) do
			local current = cache[slot]
			views[slot] = {
				Locked = pedestal.Locked,
				Income = if current then stackBase(player, slot, current) else 0,
				Multiplier = slotMultiplier(slot, pedestal),
			}
		end
		local slot = Economy.bestDisplaySlot(views, incomeFor(player, item))
		if not slot then
			fail(player, "Your unlocked pedestals already hold better relics. Use Choose in the Shrine to place it anyway.")
			return
		end
		setDisplay(player, slot, item)
	end,

	-- Hold E on a pedestal (Dec 14, Denis chose "option A": floating must never cost income):
	--   * nothing floating: its relic floats beside you AND stays on the pedestal, still earning;
	--   * on the pedestal of the relic that floats: it stops floating (stays put);
	--   * the floating relic sits on another pedestal: the two pedestals swap what they show
	--     (stacks included), and the float ends;
	--   * the floating relic is a backpack copy: place it here (empty), stack it, or swap it with
	--     what is here (that one goes back to the backpack and floats), as before.
	Grab = function(player, data, slotArg)
		local slot = validSlot(player, data, slotArg)
		if not slot then
			return
		end
		local current = displayed[player][slot]
		local floating = CosmeticEquipService.FloatingItem(player)
		if not current and not floating then
			fail(player, "Nothing to place. Float a relic from your Backpack first.")
			return
		end
		if not floating then
			CosmeticEquipService.Float(player, current.Uid)
			Notify:FireClient(
				player,
				`{CosmeticEquipService.DisplayName(current)} floats beside you and keeps earning here. Hold E here again to stop.`
			)
			return
		end
		local home = slotOf(player, floating.Uid)
		if home == slot then
			CosmeticEquipService.Stop(player)
			return
		end
		local extras = table.clone(extrasOf(player, slot))
		if home then
			local homeMain = displayed[player][home]
			local homeExtras = table.clone(extrasOf(player, home))
			setDisplay(player, slot, homeMain, homeExtras)
			setDisplay(player, home, current, extras)
			if not current then
				keptEmpty[player] = keptEmpty[player] or {}
				keptEmpty[player][home] = true
			end
			CosmeticEquipService.Stop(player)
			return
		end
		local group = groupOf(floating)
		local shownAt = slotOfGroup(player, group)
		if current and groupOf(current) == group then
			-- Same relic: stack the floating copy here, or swap it with the top copy if full.
			if addToStack(player, slot, floating) then
				CosmeticEquipService.Stop(player)
				return
			end
			setDisplay(player, slot, floating, extras)
			CosmeticEquipService.Float(player, current.Uid)
			return
		elseif shownAt then
			fail(player, `That relic is already on pedestal {shownAt}. Hold E there to stack it.`)
			return
		end
		setDisplay(player, slot, floating)
		if current then
			-- The relic that was here floats in its place. Its whole stack moves to an empty pedestal
			-- if there is one (still earning, GPT 6.3 review Dec 14); else it goes back to the backpack.
			local spare = emptySlot(player, data, slot)
			if spare then
				setDisplay(player, spare, current, extras)
			end
			CosmeticEquipService.Float(player, current.Uid)
		else
			CosmeticEquipService.Stop(player)
		end
	end,

	Clear = function(player, data, slotArg)
		local slot = validSlot(player, data, slotArg)
		if slot then
			setDisplay(player, slot, nil)
			keptEmpty[player] = keptEmpty[player] or {}
			keptEmpty[player][slot] = true
		end
	end,

	Lock = function(player, data, slotArg, locked)
		local slot = validSlot(player, data, slotArg)
		if slot and type(locked) == "boolean" then
			boardOf(player, data)[slot].Locked = locked
		end
	end,

	EquipBest = function(player, data)
		local gained, changed, slots = PedestalService.EquipBest(player)
		-- Found the button: its tip is never needed again.
		if data.Settings.Client.EquipTip == "Due" then
			require(script.Parent.SettingsService).SetClient(player, "EquipTip", "Seen")
		end
		-- No toast either way (Dec 5, Denis: "i dont like those toasts at all"). The client's
		-- EquipFlourish lights up each changed pedestal and the button; with nothing to change the
		-- button just nods. Kind "EquipBest" text: "<slot,slot,...>|<gain>".
		if gained <= 1e-9 and changed == 0 then
			Notify:FireClient(player, "", "EquipBestNone")
		else
			local list = {}
			for _, slot in slots do
				table.insert(list, tostring(slot))
			end
			-- No gain (only stacks reshuffled): the pillars play but no "+0/s" rises.
			local gain = if gained > 1e-9 then Format.rate(gained) else ""
			Notify:FireClient(player, `{table.concat(list, ",")}|{gain}`, "EquipBest")
		end
	end,

	SetAutoEquip = function(player, data, on)
		if type(on) ~= "boolean" then
			return
		end
		if on and not GamePassService.Owns(player, "AutoEquip") then
			fail(player, "Auto-equip is part of the Auto-equip game pass. Equip Best is free.")
			return
		end
		data.Settings.AutoEquip = on
		if on then
			PedestalService.EquipBest(player)
		end
	end,
}

local function onAction(player: Player, action: any, ...: any)
	local data = DataService.Get(player)
	local handler = type(action) == "string" and ACTIONS[action]
	if not data or not displayed[player] or not handler then
		return
	end
	handler(player, data, ...)
	PedestalService.Refresh(player)
end

function PedestalService.Init()
	CosmeticEquipService.SetLocator(slotOf)
	EconomyService.SetIncomeProvider(PedestalService.Contributions)
	EconomyService.SetIncomeStore(PedestalService.StoreIncome)
	RemoteGuard.Event(ShrineAction, onAction, "Shrine")

	DataService.OnPlayerLoaded(function(player)
		rebuild(player)
		local plot = PlotService.GetPlot(player)
		if plot then
			wirePlot(plot)
		end
		PedestalService.AutoEquip(player)
		PedestalService.Refresh(player)
	end)
	GameEvents.On("DataReset", function(player: Player)
		rebuild(player)
		PedestalService.Refresh(player)
	end)
	GameEvents.On("Rebirthed", function(player: Player)
		-- Rebirth resets CE, so CE waiting on the pads goes with it.
		local data = DataService.Get(player)
		if data then
			for _, pedestal in boardOf(player, data) do
				pedestal.Stored = 0
			end
			-- Also when the pass check hasn't finished yet (GPT 6.2 review).
			if type(data.GoldenPedestal) == "table" then
				data.GoldenPedestal.Stored = 0
			end
		end
		PedestalService.AutoEquip(player)
		PedestalService.Refresh(player)
	end)
	GameEvents.On("PlotAssigned", function(player: Player, plot: Model)
		wirePlot(plot)
		PedestalService.Refresh(player)
	end)
	-- Buying the pass switches Auto-equip on straight away. A pass found at join keeps the saved
	-- toggle (Dec 8 review: it used to switch a saved "off" back on whenever the ownership check
	-- finished after the profile loaded).
	GameEvents.On("GamePassChanged", function(player: Player, name: string, on: boolean, purchased: boolean?)
		local data = DataService.Get(player)
		if name == "GoldenPedestal" and data and displayed[player] then
			-- The 7th pedestal joins (or leaves) the board; bought just now, it fills straight away.
			rebuild(player)
			if on and purchased then
				PedestalService.EquipBest(player)
			else
				PedestalService.AutoEquip(player)
			end
			PedestalService.Refresh(player)
			return
		end
		if name ~= "AutoEquip" or not data then
			return
		end
		if on and purchased then
			data.Settings.AutoEquip = true
		end
		if displayed[player] then
			PedestalService.AutoEquip(player)
			PedestalService.Refresh(player)
		end
	end)
	GameEvents.On("MultipliersChanged", function(player: Player)
		PedestalService.Refresh(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		displayed[player] = nil
		stacked[player] = nil
		followed[player] = nil
		keptEmpty[player] = nil
		lastCollect[player] = nil
	end)
end

-- Debug: set a pedestal's level directly.
function PedestalService.SetLevel(player: Player, slot: number, level: number): boolean
	local data = DataService.Get(player)
	if not data or not validSlot(player, data, slot) or slot == GOLDEN then
		return false
	end
	data.Pedestals[slot].Level = math.clamp(math.floor(level), 1, settings.PedestalMaxLevel)
	PedestalService.Refresh(player)
	return true
end

return PedestalService
