-- The single path every relic grant goes through (passive scans, captures, bonus rolls, debug).
-- Stages (GDD 9.3 order):
--   store item -> Codex discovery (base relic id) + seen mutation -> rare history
--   -> auto-equip (Equip Best, with the AutoEquip game pass and its toggle on) -> auto-sell (rules, then capacity)
--   -> Codex milestones -> AFK log -> priority save -> notify owner -> server announcement.
-- Finds that auto-equip puts on a pedestal are never auto-sold.
-- The Codex is written before auto-sell, so a first find counts even if it is sold right away.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local AutoSellService = require(script.Parent.Services.AutoSellService)
local CodexService = require(script.Parent.Services.CodexService)
local DataService = require(script.Parent.Services.DataService)
local GameEvents = require(script.Parent.Services.GameEvents)
local PedestalService = require(script.Parent.Services.PedestalService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DiscoveryResult = Remotes:WaitForChild("DiscoveryResult") :: RemoteEvent
local Announce = Remotes:WaitForChild("Announce") :: RemoteEvent

local DiscoveryPipeline = {}

export type Entry = {
	Id: string,
	Mutation: string?,
	Size: string?,
	Source: string,
	-- Set once the relic is in the Inventory. An error after that (a pedestal, a message) must not be
	-- paid back: the player has the relic.
	Granted: boolean?,
}

export type Result = {
	Uid: number,
	Id: string,
	Mutation: string?,
	Size: string?,
	Source: string,
	First: boolean,
	NewVariant: boolean,
	NewSize: boolean,
	-- Set when the find was auto-sold: CE earned and why.
	Sold: number?,
	SoldReason: string?,
}

local PRIORITY_INDEX = RarityConfig.IndexById[Config.Save.PriorityTier]
local PRIORITY_MUTATED_INDEX = RarityConfig.IndexById[Config.Save.PriorityMutatedTier]
local HISTORY_INDEX = RarityConfig.IndexById[Config.Save.RareHistoryTier]
local ANNOUNCE_INDEX = RarityConfig.IndexById[Config.Announce.MinTier]
local ANNOUNCE_MUTATED_INDEX = RarityConfig.IndexById[Config.Announce.MutatedMinTier]

local function tierIndex(relicId: string): number
	local relic = RelicConfig.ById[relicId]
	return if relic then RarityConfig.IndexById[relic.Tier] or 1 else 1
end

-- Records an exclusive variant find (Moonlit, Sunlit) for its Codex page.
function DiscoveryPipeline.MarkExclusive(data: any, relicId: string, mutationId: string, now: number)
	if type(data.CodexExclusive) ~= "table" then
		data.CodexExclusive = {}
	end
	local seen = data.CodexExclusive[relicId]
	if not seen then
		seen = {}
		data.CodexExclusive[relicId] = seen
	end
	if seen[mutationId] == nil then
		seen[mutationId] = now
	end
end

-- Applies one entry. Returns item, first base discovery, priority save, new mutation stamp, new size
-- stamp, new size x mutation pairing.
function DiscoveryPipeline.ApplyEntry(
	data: any,
	entry: Entry,
	now: number
): (any, boolean, boolean, boolean, boolean, boolean)
	local size = SizeConfig.normalize(entry.Size)
	local item = {
		Uid = data.NextUid,
		Id = entry.Id,
		Mutation = entry.Mutation,
		Size = size,
		At = now,
		Source = entry.Source,
	}
	data.NextUid += 1
	table.insert(data.Inventory, item)
	entry.Granted = true

	-- An exclusive relic is not one of the Codex's 109: its variant's own page records it (below).
	local first = data.Discovered[entry.Id] == nil and not RelicConfig.isExclusive(entry.Id)
	if first then
		data.Discovered[entry.Id] = now
	end

	-- Exclusive variants (Starter Pack, events) are not Codex variants: they would count toward
	-- mutated milestones that everyone else has to roll for.
	local newVariant = false
	-- A size x variant pairing not seen before (Huge Corrupted after Normal Corrupted).
	local newCombo = false
	if entry.Mutation and MutationConfig.isExclusive(entry.Mutation) then
		-- Their own Codex page instead (CodexPanel's Moonlit / Sunlit filters), Dec 11.
		DiscoveryPipeline.MarkExclusive(data, entry.Id, entry.Mutation, now)
	elseif entry.Mutation then
		local seen = data.CodexMutations[entry.Id]
		if not seen then
			seen = {}
			data.CodexMutations[entry.Id] = seen
		end
		if seen[entry.Mutation] == nil then
			seen[entry.Mutation] = now
			newVariant = true
		end
		newCombo = CodexService.MarkVariant(data, entry.Id, size, entry.Mutation, now)
	end

	local newSize = false
	if size then
		if type(data.CodexSizes) ~= "table" then
			data.CodexSizes = {}
		end
		local seenSizes = data.CodexSizes[entry.Id]
		if not seenSizes then
			seenSizes = {}
			data.CodexSizes[entry.Id] = seenSizes
		end
		if seenSizes[size] == nil then
			seenSizes[size] = now
			newSize = true
		end
	end

	local index = tierIndex(entry.Id)
	local mutatedRare = entry.Mutation ~= nil and index >= PRIORITY_MUTATED_INDEX
	local sizedRare = size ~= nil
	if (index >= HISTORY_INDEX or mutatedRare or sizedRare) and not RelicConfig.isExclusive(entry.Id) then
		table.insert(data.RareHistory, 1, {
			Id = entry.Id,
			Mutation = entry.Mutation,
			Size = size,
			At = now,
			Source = entry.Source,
		})
		while #data.RareHistory > Config.Save.RareHistoryMax do
			table.remove(data.RareHistory)
		end
	end

	local priority = first or index >= PRIORITY_INDEX or mutatedRare or sizedRare
	return item, first, priority, newVariant, newSize, newCombo
end

-- Grants every entry as one batch: one data update, at most one save request, one client message.
function DiscoveryPipeline.GrantBatch(player: Player, entries: { Entry }): { Result }
	local data = DataService.Get(player)
	if not data or #entries == 0 then
		return {}
	end

	local now = os.time()
	local results = {}
	local items = {}
	local firsts: { [number]: boolean } = {}
	-- First copy of a relic + mutation: auto-sell always keeps it (AutoSell "NewVariant"). Exclusive
	-- variants (shop packs, events) aren't in the Codex, so `newVariant` is never set for them; they
	-- are never rolled either, so every copy counts and is kept.
	local variants: { [number]: boolean } = {}
	local needsSave, codexChanged = false, false
	local newCombos = 0
	for _, entry in entries do
		local item, first, priority, newVariant, newSize, newCombo = DiscoveryPipeline.ApplyEntry(data, entry, now)
		if newCombo then
			newCombos += 1
		end
		needsSave = needsSave or priority
		codexChanged = codexChanged or first or newVariant or newSize or newCombo
		firsts[item.Uid] = first
		if newVariant or MutationConfig.isExclusive(item.Mutation) then
			variants[item.Uid] = true
		end
		table.insert(items, item)
		table.insert(results, {
			Uid = item.Uid,
			Id = item.Id,
			Mutation = item.Mutation,
			Size = item.Size,
			Source = item.Source,
			First = first,
			NewVariant = newVariant,
			NewSize = newSize,
		})
		-- An exclusive relic is given, not found: no bounty, first-Rare gift or find count for it.
		if not RelicConfig.isExclusive(item.Id) then
			GameEvents.Fire("Discovery", player, item, first)
		end
		-- SoftCap_P4 MutationLedger: first mutated sighting of this relic id this life (not lifetime Codex).
		if entry.Mutation and not MutationConfig.isExclusive(entry.Mutation) then
			local CollectionService = require(script.Parent.Services.CollectionService)
			CollectionService.GrantPursuitMutEssence(player, entry.Id)
		end
	end
	-- Nothing else tells an open Codex about a new pairing (its size and mutation may both be known).
	if newCombos > 0 then
		player:SetAttribute("CodexCombos", (player:GetAttribute("CodexCombos") or 0) + newCombos)
	end

	local shown: { [number]: boolean } = {}
	local equipped = PedestalService.AutoEquip(player) > 1e-9
	-- Without the pass, empty pedestals still fill themselves (never a swap).
	if not equipped then
		equipped = PedestalService.FillEmpty(player, items) > 1e-9
	end
	if equipped then
		for _, item in items do
			if PedestalService.IsDisplayed(player, item.Uid) then
				shown[item.Uid] = true
			end
		end
	end
	local sold = AutoSellService.Apply(player, items, firsts, shown, variants)
	-- Finds that now head a pedestal, or would with Equip Best: the client gives only these (and
	-- new relics) the centre reveal card; the rest get their line in the top feed (Dec 9, Denis).
	local _, _, mains = PedestalService.WouldPlace(player)
	PedestalService.MirrorBetter(player, mains)
	local afk = data.AfkLog
	for _, result in results do
		result.Upgrade = mains[result.Uid] == true and not sold[result.Uid]
		local sale = sold[result.Uid]
		if sale then
			result.Sold = sale.Earned
			result.SoldReason = sale.Reason
		end
		if afk.Active then
			afk.Discoveries += 1
			if sale then
				afk.Sold += 1
				afk.SoldCE += sale.Earned
			end
		end
	end

	if codexChanged then
		CodexService.Evaluate(player)
	end
	if equipped then
		PedestalService.Refresh(player)
	else
		PedestalService.RefreshFollowed(player)
	end
	DataService.MirrorAttributes(player)
	if needsSave then
		DataService.RequestSave(player)
	end
	DiscoveryResult:FireClient(player, results)
	DiscoveryPipeline.AnnounceBest(player, results)
	return results
end

-- One chat line (and a banner for everyone else) for the rarest qualifying find of a batch (never more per batch).
-- An exclusive relic was bought or given: never announced as a find.
function DiscoveryPipeline.AnnounceBest(player: Player, given: { Result })
	local results = {}
	for _, result in given do
		if not RelicConfig.isExclusive(result.Id) then
			table.insert(results, result)
		end
	end
	-- The Rare Finds chat tab (this server and every other one) has its own, wider rule.
	require(script.Parent.Services.RareFeedService).PostBatch(player, results :: any)
	if not Config.Announce.Enabled then
		return
	end
	local best: Result? = nil
	local bestScore = -math.huge
	for _, result in results do
		local index = tierIndex(result.Id)
		local mutated = result.Mutation ~= nil
		local score = Presentation.score(index, mutated)
		if Presentation.announces(index, mutated, ANNOUNCE_INDEX, ANNOUNCE_MUTATED_INDEX) and score > bestScore then
			best, bestScore = result, score
		end
	end
	if best then
		for _, other in Players:GetPlayers() do
			Announce:FireClient(
				other,
				{ Name = player.DisplayName, UserId = player.UserId, Id = best.Id, Mutation = best.Mutation, Size = best.Size }
			)
		end
	end
end

function DiscoveryPipeline.Grant(player: Player, relicIds: { string }, source: string): { Result }
	local entries = table.create(#relicIds)
	for index, relicId in relicIds do
		entries[index] = { Id = relicId, Source = source }
	end
	return DiscoveryPipeline.GrantBatch(player, entries)
end

return DiscoveryPipeline
