-- Potions (Slice 12). Owns Items (counts) and Buffs (seconds left) in the saved data, applies the
-- buffs through MultiplierService (Luck "Potion" factor, Income "Potion" bonus) and the ScanService
-- interval hook (Haste), counts buffs down once per second while the player is online, and hands
-- out potions from the drop sources: hunt captures (a chance), claimed Codex milestones and the
-- first Legendary-or-rarer find. The client only asks to use a potion (ItemAction "Use").
-- Fortune Slips (ItemConfig.Slips) are kept in the same Items table: using one rolls a relic that can't
-- land below its rarity (RollService.RollSlip), and a Rebirth lifts the ones you hold (Config.SlipFloors).
-- Attributes for the UI: Item_<id> = count, BuffEnds_<id> = server time the buff ends.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GiftRewards = require(ReplicatedStorage.Shared.GiftRewards)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local DiscoveryPipeline = require(script.Parent.Parent.DiscoveryPipeline)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local MultiplierService = require(script.Parent.MultiplierService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local RollService = require(script.Parent.RollService)
local ScanService = require(script.Parent.ScanService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ItemAction = Remotes:WaitForChild("ItemAction") :: RemoteFunction
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent
local ItemPop = Remotes:WaitForChild("ItemPop") :: RemoteEvent

local ItemService = {}

local FIRST_RARE_INDEX = RarityConfig.IndexById[ItemConfig.Drops.FirstRareTier]

local online: { [Player]: boolean } = {}
local rng = Random.new()

local TIER_IDS = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end

local function buffsOf(player: Player): { [string]: number }
	local data = DataService.Get(player)
	return if data and data.Buffs then data.Buffs else {}
end

local function mirror(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local now = workspace:GetServerTimeNow()
	for _, item in ItemConfig.Items do
		player:SetAttribute(`Item_{item.Id}`, data.Items[item.Id] or 0)
		local left = data.Buffs[item.Id]
		player:SetAttribute(`BuffEnds_{item.Id}`, if left and left > 0 then now + left else nil)
	end
	for _, slip in ItemConfig.Slips do
		player:SetAttribute(`Item_{slip.Id}`, data.Items[slip.Id] or 0)
	end
end

-- The slip a reward's `Slip = tier` really is for this player: Rebirths lift its floor.
local function slipFor(data: any, tier: string): ItemConfig.Slip?
	return ItemConfig.SlipByTier[GiftRewards.slipTier(tier, data.Rebirths or 0, Config.SlipFloors, TIER_IDS)]
end

-- The slips held grow with your Rebirths too, up to the first NewOnly floor (Config.SlipFloors).
local function liftSlips(player: Player)
	local data = DataService.Get(player)
	if data and ItemConfig.liftSlips(data.Items, GiftRewards.slipTier(TIER_IDS[1], data.Rebirths or 0, Config.SlipFloors, TIER_IDS, true)) then
		mirror(player)
		DataService.RequestSave(player)
	end
end

local function effectsChanged(player: Player)
	MultiplierService.Refresh(player)
	ScanService.RefreshInterval(player)
end

local function describe(rewards: { [string]: number }): string
	local parts = {}
	for _, item in ItemConfig.Items do
		local count = rewards[item.Id]
		if count and count > 0 then
			table.insert(parts, if count > 1 then `{count}x {item.Name}` else item.Name)
		end
	end
	for _, slip in ItemConfig.Slips do
		local count = rewards[slip.Id]
		if count and count > 0 then
			table.insert(parts, if count > 1 then `{count}x {slip.Name}` else slip.Name)
		end
	end
	return table.concat(parts, ", ")
end

-- "2x Luck Potion, Haste Potion" for a reward table (callers that write their own message).
function ItemService.Describe(rewards: { [string]: number }): string
	return describe(rewards)
end

-- Adds potions (capped at ItemConfig.MaxStack each; Fortune Slips have no cap, a gift is claimed once
-- and must never pay nothing) and tells the player why, unless `silent`
-- (the caller already names them in its own single message).
-- `paid` (purchases and the Starter Pack) skips the cap: a player at MaxStack still gets what they paid for.
-- Returns what was actually added ({} when nothing fit).
function ItemService.Grant(
	player: Player,
	rewards: { [string]: number },
	reason: string?,
	silent: boolean?,
	paid: boolean?
): { [string]: number }
	local data = DataService.Get(player)
	if not data then
		return {}
	end
	local given: { [string]: number } = {}
	for id, count in rewards do
		if (ItemConfig.ById[id] or ItemConfig.SlipById[id]) and count > 0 then
			local before = data.Items[id] or 0
			local after = before + math.floor(count)
			if not paid and not ItemConfig.SlipById[id] then
				after = math.max(before, math.min(ItemConfig.MaxStack, after))
			end
			data.Items[id] = after
			given[id] = after - before
		end
	end
	-- The counts are in the save from here on: an error in telling anybody must not reach the caller,
	-- who would take it for "nothing given" and give it again (Starter Pack, on the next join).
	local ok, problem = pcall(function()
		if describe(given) == "" then
			return
		end
		mirror(player)
		DataService.RequestSave(player)
		-- Shown as potion icons flying into the Backpack (client UI/RewardPop), not a text line.
		if not silent then
			ItemPop:FireClient(player, { Potions = given, Reason = reason })
		end
	end)
	if not ok then
		warn(`[ItemService] items for {player.Name} were given, but not shown: {problem}`)
	end
	return given
end

-- What a reward's `Slip = tier` gives this player now (for callers that hand out or describe several
-- things at once: its Id goes into the same table as the potions).
function ItemService.SlipFor(player: Player, tier: string): ItemConfig.Slip?
	local data = DataService.Get(player)
	return data and slipFor(data, tier)
end

-- Puts a gift's Fortune Slip in the Backpack. Returns the slip given (nil: unknown tier).
function ItemService.GrantSlip(player: Player, tier: string): ItemConfig.Slip?
	local data = DataService.Get(player)
	local slip = data and slipFor(data, tier)
	if not slip then
		return nil
	end
	local given = ItemService.Grant(player, { [slip.Id] = 1 }, "gift", true)
	return if (given[slip.Id] or 0) > 0 then slip else nil
end

-- One free roll that can't land below the slip's rarity. The slip goes first and comes back only if
-- its relic never reached the Inventory. The client plays the roll for its Source.
local function useSlip(player: Player, slip: ItemConfig.Slip): { Ok: boolean, Message: string }
	local data = DataService.Get(player)
	if not data or (data.Items[slip.Id] or 0) <= 0 then
		return { Ok = false, Message = `You have no {slip.Name}.` }
	end
	data.Items[slip.Id] -= 1
	if data.Items[slip.Id] <= 0 then
		data.Items[slip.Id] = nil
	end
	local entry: DiscoveryPipeline.Entry? = nil
	local ok, problem = pcall(function()
		local result = RollService.RollSlip(player, slip.Tier)
		if result then
			local found: DiscoveryPipeline.Entry = { Id = result.Id, Mutation = result.Mutation, Source = "Fortune Slip" }
			entry = found
			DiscoveryPipeline.GrantBatch(player, { found })
		end
	end)
	local worked = entry ~= nil and (entry :: DiscoveryPipeline.Entry).Granted == true
	if not ok or not worked then
		warn(`[ItemService] {slip.Name} for {player.Name} failed ({if worked then "relic given" else "slip given back"}): {problem or "nothing granted"}`)
	end
	if not worked then
		data.Items[slip.Id] = (data.Items[slip.Id] or 0) + 1
	end
	mirror(player)
	DataService.RequestSave(player)
	return { Ok = worked, Message = if worked then slip.Name else "Try again in a moment." }
end

local function use(player: Player, itemId: string): { Ok: boolean, Message: string }
	local slip = ItemConfig.SlipById[itemId]
	if slip then
		return useSlip(player, slip)
	end
	local data = DataService.Get(player)
	local item = ItemConfig.ById[itemId]
	if not data or not item then
		return { Ok = false, Message = "Unknown item." }
	end
	if (data.Items[itemId] or 0) <= 0 then
		return { Ok = false, Message = `You have no {item.Name}.` }
	end
	local left, usable = ItemConfig.addTime(data.Buffs[itemId] or 0, item.DurationSeconds, ItemConfig.MaxBuffSeconds)
	if not usable then
		return { Ok = false, Message = `{item.Name} is already at the {ItemConfig.MaxBuffSeconds // 60} minute limit.` }
	end
	data.Items[itemId] -= 1
	if data.Items[itemId] <= 0 then
		data.Items[itemId] = nil
	end
	data.Buffs[itemId] = left
	mirror(player)
	effectsChanged(player)
	DataService.RequestSave(player)
	return { Ok = true, Message = `{item.Name}: {ItemConfig.formatTime(left)} left.` }
end

local function onAction(player: Player, action: unknown, itemId: unknown)
	if action == "Use" and type(itemId) == "string" then
		return use(player, itemId)
	end
	return { Ok = false, Message = "Unknown action." }
end

local function tickAll(dt: number)
	for player in online do
		local data = DataService.Get(player)
		if not data or not data.Buffs or next(data.Buffs) == nil then
			continue
		end
		local expired = ItemConfig.tick(data.Buffs, dt)
		if #expired > 0 then
			mirror(player)
			effectsChanged(player)
			for _, id in expired do
				Notify:FireClient(player, `{ItemConfig.ById[id].Name} wore off.`, "Item")
			end
		end
	end
end

function ItemService.Init()
	MultiplierService.Register("Luck", "Potion", function(player)
		return ItemConfig.luckFactor(buffsOf(player), Config.Luck.MaxConsumable)
	end)
	MultiplierService.Register("Income", "Potion", function(player)
		return ItemConfig.incomeBonus(buffsOf(player))
	end)
	ScanService.SetIntervalHook("Haste", function(player)
		return ItemConfig.intervalFactor(buffsOf(player))
	end)
	RemoteGuard.Function(ItemAction, onAction, "Inventory")

	DataService.OnPlayerLoaded(function(player)
		online[player] = true
		liftSlips(player)
		mirror(player)
		effectsChanged(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		online[player] = nil
	end)
	GameEvents.On("Rebirthed", liftSlips)
	GameEvents.On("DataReset", function(player: Player)
		mirror(player)
		effectsChanged(player)
	end)

	GameEvents.On("Captured", function(player: Player)
		local found: { [string]: number } = {}
		if rng:NextNumber() < ItemConfig.Drops.CaptureChance then
			found[ItemConfig.pickDrop(ItemConfig.Drops.Weights, rng:NextNumber())] = 1
		end
		if rng:NextNumber() < ItemConfig.Drops.SlipChance then
			local slip = ItemService.SlipFor(player, ItemConfig.Drops.Slip)
			if slip then
				found[slip.Id] = 1
			end
		end
		if next(found) then
			ItemService.Grant(player, found, "found while binding")
		end
	end)
	GameEvents.On("CodexClaimed", function(player: Player, claimed: { string })
		local rewards: { [string]: number } = {}
		for _, milestoneId in claimed do
			for id, count in ItemConfig.Drops.Milestones[milestoneId] or {} do
				rewards[id] = (rewards[id] or 0) + count
			end
		end
		if next(rewards) then
			ItemService.Grant(player, rewards, "Codex reward")
		end
	end)
	GameEvents.On("Discovery", function(player: Player, item: { Id: string })
		local data = DataService.Get(player)
		local relic = RelicConfig.ById[item.Id]
		if not data or not relic or data.ItemRewards.FirstRare then
			return
		end
		if (RarityConfig.IndexById[relic.Tier] or 0) >= FIRST_RARE_INDEX then
			data.ItemRewards.FirstRare = os.time()
			ItemService.Grant(player, ItemConfig.Drops.FirstRare, `first {ItemConfig.Drops.FirstRareTier} or rarer find`)
		end
	end)

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			tickAll(now - last)
			last = now
		end
	end)
end

-- Debug: clear every active buff.
function ItemService.ClearBuffs(player: Player)
	local data = DataService.Get(player)
	if data then
		table.clear(data.Buffs)
		mirror(player)
		effectsChanged(player)
	end
end

return ItemService
