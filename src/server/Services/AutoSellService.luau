-- Auto-sell pipeline stage (GDD 9.2, 9.3). Runs on the new finds of a batch (and skips any that
-- are already on a pedestal). The rule order lives in the pure AutoSell.decide (unit-tested);
-- since Dec 8 the one selling rule is "weak": Equip Best would not place the find.
-- Then the capacity check: scans pause at the limit (ScanService), so this only catches other
-- sources (signal captures, debug grants). If the inventory is full, a kept find is sold too,
-- unless it is a first discovery or rare (Config.Inventory overflow rules), kept over the limit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoSell = require(ReplicatedStorage.Shared.AutoSell)
local Config = require(ReplicatedStorage.Shared.Config)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicIncome = require(ReplicatedStorage.Shared.RelicIncome)
local DataService = require(script.Parent.DataService)
local PedestalService = require(script.Parent.PedestalService)
local SellService = require(script.Parent.SellService)

local AutoSellService = {}

export type Sale = { Earned: number, Reason: string }

local TIER_IDS = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end
local DEFAULTS = AutoSell.defaults(TIER_IDS)

local KEEP_TIER = RarityConfig.IndexById[Config.Inventory.OverflowKeepTier]
local KEEP_MUTATED_TIER = RarityConfig.IndexById[Config.Inventory.OverflowKeepMutatedTier]

local function tierIndex(relicId: string): number
	local relic = RelicConfig.ById[relicId]
	return if relic then RarityConfig.IndexById[relic.Tier] or 1 else 1
end

-- Finds that may go over the inventory limit instead of being sold.
-- Sized stamps only overflow-keep when they are the first owned copy of that identity
-- (excess Huge/Titanic sell under InventoryFull so the bag cannot brick acquisitions).
-- Exclusive variants (Starter Pack, 7-day login relic) are one-time and always kept.
function AutoSellService.KeepsOnOverflow(item: any, first: boolean, sizedDuplicate: boolean?): boolean
	local index = tierIndex(item.Id)
	local sized = item.Size == "Huge" or item.Size == "Titanic"
	local keepSized = sized and not sizedDuplicate
	return first
		or MutationConfig.isExclusive(item.Mutation)
		or keepSized
		or index >= KEEP_TIER
		or (item.Mutation ~= nil and index >= KEEP_MUTATED_TIER)
end

function AutoSellService.Rules(player: Player): AutoSell.Rules
	local data = DataService.Get(player)
	return AutoSell.sanitize(if data then data.Settings.AutoSell else nil, TIER_IDS, DEFAULTS)
end

function AutoSellService.SetRules(player: Player, raw: any): boolean
	local data = DataService.Get(player)
	if not data or type(raw) ~= "table" then
		return false
	end
	data.Settings.AutoSell = AutoSell.sanitize(raw, TIER_IDS, AutoSellService.Rules(player)) :: any
	return true
end

function AutoSellService.BaseOneIn(relicId: string): number
	return RelicIncome.oneIn(relicId)
end

-- Pipeline stage. `items` are the batch's new items (already in the inventory, in grant order),
-- `firsts[uid]` marks first Codex discoveries, `shown[uid]` marks items now on a pedestal and
-- `variants[uid]` the first copy of a relic + mutation (a new Codex variant; always kept).
-- Returns the auto-sold items: [uid] = { Earned, Reason }.
function AutoSellService.Apply(
	player: Player,
	items: { any },
	firsts: { [number]: boolean },
	shown: { [number]: boolean },
	variants: { [number]: boolean }?
): { [number]: Sale }
	local sales: { [number]: Sale } = {}
	local data = DataService.Get(player)
	if not data or #items == 0 then
		return sales
	end
	local rules = AutoSellService.Rules(player)
	-- Weak = Equip Best would not place it, with every unlocked pedestal already filled (Dec 8).
	-- The batch is already in the inventory, so a find that beats the board counts as placed.
	local placed, boardFull = PedestalService.WouldPlace(player)

	local inBatch = {}
	for _, item in items do
		inBatch[item.Uid] = true
	end
	-- Identity counts for keep-1 sized stamps on overflow (backpack + pedestal), and `held`
	-- counts backpack slots only: relics on pedestals don't use them.
	local identityHeld: { [string]: number } = {}
	local held = 0
	for _, item in data.Inventory do
		if not inBatch[item.Uid] or shown[item.Uid] then
			if not PedestalService.IsDisplayed(player, item.Uid) then
				held += 1
			end
			local ikey = AutoSell.favoriteKey(item.Id, item.Mutation, item.Size)
			identityHeld[ikey] = (identityHeld[ikey] or 0) + 1
		end
	end

	local reasons: { [number]: string } = {}
	for _, item in items do
		if shown[item.Uid] then
			continue
		end
		local relic = RelicConfig.ById[item.Id]
		local first = firsts[item.Uid] == true
		local newVariant = variants ~= nil and variants[item.Uid] == true
		local ikey = AutoSell.favoriteKey(item.Id, item.Mutation, item.Size)
		local sized = item.Size == "Huge" or item.Size == "Titanic"
		local sizedDuplicate = sized and (identityHeld[ikey] or 0) >= 1
		local sell, reason = AutoSell.decide(rules, {
			First = first,
			NewVariant = newVariant,
			Favorite = data.Favorites[ikey] == true,
			Mutated = item.Mutation ~= nil,
			Sized = sized,
			KeepTier = AutoSell.keepsTier(rules, if relic then relic.Tier else "Common", TIER_IDS),
			Weak = boardFull and not placed[item.Uid],
		})
		local finalReason: string = reason
		if
			not sell
			and held + 1 > Config.Inventory.Capacity
			and not AutoSellService.KeepsOnOverflow(item, first or newVariant, sizedDuplicate)
		then
			sell, finalReason = true, "InventoryFull"
		end
		if sell then
			reasons[item.Uid] = finalReason
		else
			held += 1
			identityHeld[ikey] = (identityHeld[ikey] or 0) + 1
		end
	end

	if next(reasons) == nil then
		return sales
	end
	local _, _, values = SellService.SellWhere(player, function(item)
		return reasons[item.Uid] ~= nil
	end)
	local Analytics = require(script.Parent.PlaytestAnalyticsService)
	for uid, value in values do
		local reason = reasons[uid]
		sales[uid] = { Earned = value, Reason = reason }
		if reason == "Weak" then
			Analytics.RecordDuplicateSell(player)
		end
	end
	return sales
end

return AutoSellService
