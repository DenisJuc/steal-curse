-- Phase 2 collection prototype. Fusion and its Board were removed Dec 5; Essence, Attune, Resonance
-- and Mutation Goals were retired Dec 8 (EXTRAS_RETIRED). What still runs: the next-goal line.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoSell = require(ReplicatedStorage.Shared.AutoSell)
local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local CollectionConfig = require(ReplicatedStorage.Shared.CollectionConfig)
local CollectionMath = require(ReplicatedStorage.Shared.CollectionMath)
local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local ProgressObjective = require(ReplicatedStorage.Shared.ProgressObjective)
local Rebirth = require(ReplicatedStorage.Shared.Rebirth)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.GameEvents)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent

local CollectionService = {}

-- The Fusion-era extras (Essence, Attune tickets, Resonance/Pursuit, Binder/Seeker/Collector perks
-- and the Mutation Goals with their "GOAL ... unlocked" banners) are retired (Dec 8, Denis: goal
-- pop-ups about Targeted Attune kept showing with no menu to use them). Every gameplay function
-- below acts as if collection were off. BalanceTrials.collectionEnabled() itself stays on: the
-- size rates and the HUD's next-goal line (mirror) still read it.
local EXTRAS_RETIRED = true

local function enabled(): boolean
	return not EXTRAS_RETIRED and BalanceTrials.collectionEnabled()
end

-- How many CE shop buys (skills + pedestal levels/slots) the player can afford right now.
local function affordableShopBuys(player: Player, data: any): number
	local buys = 0
	local budget = data.CE or 0
	local rebirths = data.Rebirths or 0
	for _, node in SkillConfig.Nodes do
		if not BalanceTrials.skillNodeEnabled(node.Id) then
			continue
		end
		local rank = data.Skills[node.Id] or 0
		local cap = BalanceTrials.skillMaxRank(node.Id, rebirths)
		if rank >= cap then
			continue
		end
		local override = if node.Id == "CoreLuck" then BalanceTrials.coreLuckCostOverride() else nil
		local n = SkillConfig.affordable(node, rank, budget, 1, override, rebirths)
		if n > 0 then
			buys += 1
		end
	end
	local eco = Config.Economy
	local levelCap = Economy.maxLevel(eco, rebirths)
	for slot, pedestal in data.Pedestals do
		local level = pedestal.Level or 1
		if level < levelCap then
			local cost = Economy.upgradeCost(eco, level, slot)
			if cost and budget + 1e-9 >= cost then
				buys += 1
			end
		end
	end
	local slot = #data.Pedestals + 1
	local slotPrice = eco.SlotPrices and eco.SlotPrices[slot]
	if type(slotPrice) == "number" and budget + 1e-9 >= slotPrice and rebirths >= Economy.slotRebirths(eco, slot) then
		buys += 1
	end
	return buys
end

local function collection(data: any): CollectionMath.CollectionState
	data.Collection = CollectionMath.sanitize(data.Collection)
	return data.Collection
end

function CollectionService.Enabled(): boolean
	return enabled()
end

function CollectionService.Get(player: Player): CollectionMath.CollectionState?
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	return collection(data)
end

function CollectionService.OwnedCopies(player: Player, relicId: string): number
	local data = DataService.Get(player)
	if not data then
		return 0
	end
	local n = 0
	for _, item in data.Inventory do
		if item.Id == relicId and item.Mutation == nil then
			n += 1
		end
	end
	return n
end

function CollectionService.OwnedMutatedCopies(player: Player, relicId: string): number
	local data = DataService.Get(player)
	if not data then
		return 0
	end
	local n = 0
	for _, item in data.Inventory do
		if item.Id == relicId and item.Mutation ~= nil then
			n += 1
		end
	end
	return n
end

function CollectionService.GrantEssence(player: Player, amount: number)
	if not enabled() or amount <= 0 then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	state.Essence += amount
	player:SetAttribute("Essence", state.Essence)
	local Analytics = require(script.Parent.PlaytestAnalyticsService)
	Analytics.RecordEssenceEarn(player, amount)
end

function CollectionService.HasUnlock(player: Player, unlockId: string): boolean
	if not enabled() then
		return false
	end
	local data = DataService.Get(player)
	if not data then
		return false
	end
	return CollectionMath.hasUnlockFlag(collection(data), unlockId)
end

function CollectionService.GrantEssenceFromSale(player: Player, relicId: string)
	if not enabled() then
		return
	end
	local relic = RelicConfig.ById[relicId]
	if not relic then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	-- Rare- auto-essence; Epic pays Essence only after First Bloodmoon (matches Salvage boost unlock).
	local epicSalvage = relic.Tier == "Epic" and CollectionService.HasUnlock(player, "EpicSalvageBoost")
	if not CollectionMath.autoEssenceAllowed(relic.Tier) and not epicSalvage then
		return
	end
	local amount = CollectionMath.essenceFromSale(relic.Tier, state.ResonanceStacks, false, nil)
	if epicSalvage then
		amount = math.floor(amount * (CollectionConfig.EpicSalvageEssenceMult or 1.5) + 1e-9)
	end
	local pursuit = CollectionMath.pursuitConfig(state.ActivePursuit)
	if
		pursuit
		and type(pursuit.EpicDupeEssenceMult) == "number"
		and relic.Tier == "Epic"
		and pursuit.EpicDupeEssenceMult > 1
	then
		amount = math.floor(amount * pursuit.EpicDupeEssenceMult + 1e-9)
	end
	CollectionService.GrantEssence(player, amount)
end

-- familyMatchCount: always 0 since the Hunt Charm went with Fusion (kept for the call site).
function CollectionService.GrantHuntEssence(player: Player, familyMatchCount: number?)
	if not enabled() then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	local amount = CollectionMath.huntCaptureEssenceAmount(
		familyMatchCount or 0,
		state.ResonanceStacks.Collector or 0,
		state.ActivePursuit
	)
	if amount > 0 then
		CollectionService.GrantEssence(player, amount)
	end
end

-- MutationLedger pursuit: +Essence the first time each relic id is seen mutated this life.
function CollectionService.GrantPursuitMutEssence(player: Player, relicId: string, _isFirstUniqueMut: boolean?)
	if not enabled() then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	local pursuit = CollectionMath.pursuitConfig(state.ActivePursuit)
	if not pursuit or type(pursuit.NewUniqueMutEssence) ~= "number" then
		return
	end
	if type(relicId) ~= "string" or relicId == "" then
		return
	end
	if not state.PursuitMutSeen then
		state.PursuitMutSeen = {}
	end
	if state.PursuitMutSeen[relicId] then
		return
	end
	state.PursuitMutSeen[relicId] = true
	local amount = math.floor(pursuit.NewUniqueMutEssence)
	if amount > 0 then
		CollectionService.GrantEssence(player, amount)
	end
end

function CollectionService.BinderHoldBonus(player: Player): number
	if not enabled() then
		return 0
	end
	local data = DataService.Get(player)
	if not data then
		return 0
	end
	return CollectionMath.binderHoldBonus(collection(data).ResonanceStacks.Binder or 0)
end

function CollectionService.SeekerSightBonus(player: Player): number
	if not enabled() then
		return 0
	end
	local data = DataService.Get(player)
	if not data then
		return 0
	end
	return CollectionMath.seekerSightBonus(collection(data).ResonanceStacks.Seeker or 0)
end

function CollectionService.CraftTargetedAttune(player: Player, tierId: string): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	if not CollectionService.HasUnlock(player, "TargetedAttune") then
		return false, "Complete Five Unique Mutated first."
	end
	local cost = CollectionConfig.TargetedAttuneEssence
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local state = collection(data)
	if state.Essence < cost then
		return false, `Need {cost} Essence.`
	end
	if type(tierId) ~= "string" or tierId == "" then
		return false, "Pick a Focus tier."
	end
	state.Essence -= cost
	state.TargetedAttuneTier = tierId
	state.AttuneScansLeft += CollectionConfig.TargetedAttuneScans
	player:SetAttribute("Essence", state.Essence)
	player:SetAttribute("AttuneScansLeft", state.AttuneScansLeft)
	player:SetAttribute("RarityFocus", tierId)
	data.Settings.RarityFocus = tierId
	DataService.RequestSave(player)
	GameEvents.Fire("CollectionChanged", player)
	local RollService = require(script.Parent.RollService)
	RollService.RefreshAttributes(player)
	return true, `Targeted Attune: {CollectionConfig.TargetedAttuneScans} Focused {tierId} scans.`
end

function CollectionService.SetFamilyAttune(player: Player, familyId: string): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	if not CollectionService.HasUnlock(player, "FamilyAttune") then
		return false, "Complete First Divine first."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local state = collection(data)
	local cost = CollectionConfig.FamilyAttuneEssence or 0
	if cost > 0 and state.Essence < cost then
		return false, `Need {cost} Essence.`
	end
	if cost > 0 then
		state.Essence -= cost
		player:SetAttribute("Essence", state.Essence)
	end
	state.FamilyAttune = familyId
	DataService.RequestSave(player)
	GameEvents.Fire("CollectionChanged", player)
	return true, `Family Attune set: {familyId}.`
end

function CollectionService.CraftMutationFocus(player: Player): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	if not CollectionService.HasUnlock(player, "MutationFocus") then
		return false, "Complete Fifteen Unique Mutated first."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local state = collection(data)
	local cost = CollectionConfig.MutationFocusEssence
	if state.Essence < cost then
		return false, `Need {cost} Essence.`
	end
	if state.MutationFocusScansLeft > 0 then
		return false, "Mutation Focus already active."
	end
	state.Essence -= cost
	state.MutationFocusScansLeft = CollectionConfig.MutationFocusScans
	player:SetAttribute("Essence", state.Essence)
	player:SetAttribute("MutationFocusScansLeft", state.MutationFocusScansLeft)
	DataService.RequestSave(player)
	GameEvents.Fire("CollectionChanged", player)
	return true, `Mutation Focus: next {CollectionConfig.MutationFocusScans} scans.`
end

function CollectionService.ConsumeMutationFocus(player: Player): boolean
	if not enabled() then
		return false
	end
	local data = DataService.Get(player)
	if not data then
		return false
	end
	local state = collection(data)
	if state.MutationFocusScansLeft <= 0 then
		return false
	end
	state.MutationFocusScansLeft -= 1
	player:SetAttribute("MutationFocusScansLeft", state.MutationFocusScansLeft)
	return true
end

function CollectionService.UpgradeAttuneCap(player: Player): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	if not CollectionService.HasUnlock(player, "AttuneTicketRecipe") then
		return false, "Unlock Attune tickets first."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local state = collection(data)
	local hard = CollectionConfig.MaxAttuneChargesHardCap or 8
	if state.AttuneChargeCap >= hard then
		return false, "Attune charge cap maxed."
	end
	local cost = CollectionConfig.AttuneChargeUpgradeEssence
	if state.Essence < cost then
		return false, `Need {cost} Essence.`
	end
	state.Essence -= cost
	state.AttuneChargeCap += 1
	player:SetAttribute("Essence", state.Essence)
	DataService.RequestSave(player)
	GameEvents.Fire("CollectionChanged", player)
	return true, `Attune charge cap is now {state.AttuneChargeCap}.`
end

function CollectionService.ChooseResonance(player: Player, resonanceId: string, pursuitId: string?): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	if not CollectionConfig.Resonances[resonanceId] then
		return false, "Unknown Resonance."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local state = collection(data)
	if not state.PendingResonance then
		return false, "No Resonance choice pending."
	end
	local pursuit = if type(pursuitId) == "string" and pursuitId ~= "" then pursuitId else "FamilyHunt"
	if not CollectionMath.pursuitConfig(pursuit) then
		return false, "Unknown Rebirth Pursuit."
	end
	if not CollectionMath.pursuitAvailable(pursuit, function(unlockId)
		return CollectionService.HasUnlock(player, unlockId)
	end) then
		return false, "That Pursuit is locked — pick Family Hunt or Mutation Ledger."
	end
	state.ResonanceStacks[resonanceId] = (state.ResonanceStacks[resonanceId] or 0) + 1
	state.PendingResonance = false
	state.ActivePursuit = pursuit
	local stacks = state.ResonanceStacks[resonanceId]
	local unlocks = CollectionMath.resonanceUnlocked(resonanceId, stacks)
	if table.find(unlocks, "PostRebirthAttune") and stacks == 3 then
		state.AttuneScansLeft += CollectionConfig.AttuneScanCount
		player:SetAttribute("AttuneScansLeft", state.AttuneScansLeft)
	end
	DataService.RequestSave(player)
	GameEvents.Fire("CollectionChanged", player)
	local pursuitRow = CollectionMath.pursuitConfig(pursuit)
	local extra = if #unlocks > 0 then ` Unlocked: {table.concat(unlocks, ", ")}.` else ""
	local pursuitName = if pursuitRow then pursuitRow.Name else pursuit
	return true, `{CollectionConfig.Resonances[resonanceId].Name} ×{stacks}. This life: {pursuitName}.{extra}`
end

function CollectionService.OnRebirth(player: Player)
	if not enabled() then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	-- Core Loop presentation: skip Resonance / Pursuit prompts (Collection UX hidden).
	if BalanceTrials.coreLoopPresentation() then
		state.PendingResonance = false
		state.ActivePursuit = nil
		DataService.RequestSave(player)
		return
	end
	state.PendingResonance = true
	state.ActivePursuit = nil
	state.PursuitMutSeen = {}
	if CollectionService.HasUnlock(player, "PostRebirthAttune") then
		state.AttuneScansLeft += CollectionConfig.AttuneScanCount
		Notify:FireClient(player, `Seeker Attune: next {CollectionConfig.AttuneScanCount} scans Focus Common.`, "Jade")
	end
	Notify:FireClient(player, "Choose Resonance + this life's Pursuit in Collection Advanced.", "Jade")
	DataService.RequestSave(player)
end

function CollectionService.TrySalvage(player: Player, relicId: string, mutationId: string?): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	if not CollectionService.HasUnlock(player, "SalvageFocus") then
		return false, "Need Collector Resonance ×2 (Salvage Focus)."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local fav = data.Favorites[AutoSell.favoriteKey(relicId, mutationId)] == true
	if fav then
		return false, "Favourites can't be salvaged."
	end
	local relic = RelicConfig.ById[relicId]
	if not relic then
		return false, "Unknown relic."
	end
	local SellService = require(script.Parent.SellService)
	local soldCount = SellService.Sell(player, relicId, mutationId, 1)
	if soldCount < 1 then
		return false, "Nothing to salvage."
	end
	-- Sell already ran GrantEssenceFromSale (Rare- auto; Epic after First Bloodmoon).
	-- Salvage only tops up tiers that sale still skips (Legendary+ / pre-Bloodmoon Epic).
	local state = collection(data)
	local amount = CollectionMath.essenceFromSale(relic.Tier, state.ResonanceStacks, false)
	local epicBoosted = CollectionService.HasUnlock(player, "EpicSalvageBoost") and relic.Tier == "Epic"
	if epicBoosted then
		amount = math.floor(amount * (CollectionConfig.EpicSalvageEssenceMult or 1.5) + 1e-9)
	end
	local pursuit = CollectionMath.pursuitConfig(state.ActivePursuit)
	if
		pursuit
		and type(pursuit.EpicDupeEssenceMult) == "number"
		and relic.Tier == "Epic"
		and pursuit.EpicDupeEssenceMult > 1
	then
		amount = math.floor(amount * pursuit.EpicDupeEssenceMult + 1e-9)
	end
	if CollectionMath.autoEssenceAllowed(relic.Tier) or epicBoosted then
		-- Already paid via Sell → GrantEssenceFromSale.
		return true, `Salvaged for {amount} Essence.`
	end
	CollectionService.GrantEssence(player, amount)
	return true, `Salvaged for {amount} Essence.`
end

function CollectionService.CraftAttune(player: Player): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	if not CollectionService.HasUnlock(player, "AttuneTicketRecipe") then
		return false, "Complete Three Unique Mutated first."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local state = collection(data)
	local cap = state.AttuneChargeCap or CollectionConfig.MaxAttuneCharges
	if state.AttuneCharges >= cap then
		return false, "Attune charge cap reached."
	end
	local cost = CollectionConfig.AttuneTicketEssenceCost
	if state.Essence < cost then
		return false, `Need {cost} Essence.`
	end
	state.Essence -= cost
	state.AttuneCharges += 1
	player:SetAttribute("Essence", state.Essence)
	DataService.RequestSave(player)
	GameEvents.Fire("CollectionChanged", player)
	return true, "Crafted 1 Attune ticket."
end

function CollectionService.ActivateAttune(player: Player): (boolean, string)
	if not enabled() then
		return false, "Collection prototype is off."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Data loading."
	end
	local state = collection(data)
	if state.AttuneCharges <= 0 then
		return false, "No Attune charges."
	end
	state.AttuneCharges -= 1
	state.AttuneScansLeft += CollectionConfig.AttuneScanCount
	state.TargetedAttuneTier = nil
	data.Settings.RarityFocus = "Common"
	player:SetAttribute("RarityFocus", "Common")
	player:SetAttribute("AttuneScansLeft", state.AttuneScansLeft)
	DataService.RequestSave(player)
	GameEvents.Fire("CollectionChanged", player)
	local RollService = require(script.Parent.RollService)
	RollService.RefreshAttributes(player)
	return true, `Attune active: {CollectionConfig.AttuneScanCount} Focused Common scans.`
end

-- Called after each AFK/scan roll while Attune is active.
function CollectionService.ConsumeAttuneScan(player: Player): string?
	if not enabled() then
		return nil
	end
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local state = collection(data)
	if state.AttuneScansLeft <= 0 then
		return nil
	end
	state.AttuneScansLeft -= 1
	player:SetAttribute("AttuneScansLeft", state.AttuneScansLeft)
	local tier = state.TargetedAttuneTier or "Common"
	if state.AttuneScansLeft <= 0 then
		state.TargetedAttuneTier = nil
	end
	return tier
end

function CollectionService.AttuneFocusOverride(player: Player): string?
	if not enabled() then
		return nil
	end
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local state = collection(data)
	if state.AttuneScansLeft > 0 then
		return state.TargetedAttuneTier or "Common"
	end
	return nil
end

function CollectionService.FamilyAttuneBonus(player: Player): string?
	if not enabled() or not CollectionService.HasUnlock(player, "FamilyAttune") then
		return nil
	end
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	return collection(data).FamilyAttune
end

function CollectionService.TryQuickBind(player: Player): boolean
	if not enabled() or not CollectionService.HasUnlock(player, "QuickBind") then
		return false
	end
	local data = DataService.Get(player)
	if not data then
		return false
	end
	local state = collection(data)
	local now = workspace:GetServerTimeNow()
	if now < (state.QuickBindReadyAt or 0) then
		return false
	end
	state.QuickBindReadyAt = now + CollectionConfig.QuickBindCooldownSeconds
	player:SetAttribute("QuickBindActive", true)
	return true
end

function CollectionService.QuickBindHoldFactor(player: Player): number
	if player:GetAttribute("QuickBindActive") == true then
		player:SetAttribute("QuickBindActive", nil)
		return CollectionConfig.QuickBindHoldFactor
	end
	return 1
end

function CollectionService.TryFreeSignal(player: Player)
	if not enabled() or not CollectionService.HasUnlock(player, "FreeSignal") then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	local now = workspace:GetServerTimeNow()
	if now < (state.FreeSignalAt or 0) then
		return
	end
	local SignalService = require(script.Parent.SignalService)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local point = SignalService.RandomPoint(root.Position, 40, 120, Random.new(), player)
	if point and SignalService.SpawnAt(player, point.Position) then
		state.FreeSignalAt = now + CollectionConfig.FreeSignalEverySeconds
		Notify:FireClient(player, "Binder Free Signal nearby.", "Jade")
	end
end

function CollectionService.TryDailyAttune(player: Player)
	if not enabled() or not CollectionService.HasUnlock(player, "DailyAttune") then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	local day = math.floor(workspace:GetServerTimeNow() / 86400)
	if state.LastDailyAttuneDay == day then
		return
	end
	local cap = state.AttuneChargeCap or CollectionConfig.MaxAttuneCharges
	if state.AttuneCharges >= cap then
		return
	end
	state.LastDailyAttuneDay = day
	state.AttuneCharges += 1
	Notify:FireClient(player, "Daily Collector Attune ticket.", "Jade")
	GameEvents.Fire("CollectionChanged", player)
end

function CollectionService.TryClaimMutationGoals(player: Player)
	if not enabled() then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state = collection(data)
	local uniqueMutated = 0
	local byMutation: { [string]: number } = {}
	for _, mutations in data.CodexMutations do
		if type(mutations) == "table" then
			local any = false
			for mutId in mutations do
				any = true
				byMutation[mutId] = (byMutation[mutId] or 0) + 1
			end
			if any then
				uniqueMutated += 1
			end
		end
	end
	local catalysts = 0
	for _ in state.EpicCatalysts do
		catalysts += 1
	end
	local now = workspace:GetServerTimeNow()
	for _, goal in CollectionConfig.MutationGoals do
		if state.MutationGoalsClaimed[goal.Id] then
			continue
		end
		local progress = 0
		local required = goal.UniqueRequired or goal.EpicCatalystsRequired or 1
		if goal.EpicCatalystsRequired then
			progress = catalysts
		elseif goal.AnyMutation then
			progress = uniqueMutated
		elseif goal.MutationId then
			progress = byMutation[goal.MutationId] or 0
		end
		if progress >= required then
			state.MutationGoalsClaimed[goal.Id] = now
			if goal.Unlock == "AttuneTicketRecipe" then
				state.AttuneCharges += 1
			end
			Notify:FireClient(player, `{goal.Name} unlocked — {goal.Summary}`, "Milestone")
			GameEvents.Fire("CollectionChanged", player)
		end
	end
end

-- Player attributes the HUD reads: Essence, Resonance bonuses and the next-goal line.
local function mirror(player: Player)
	local state = CollectionService.Get(player)
	if not state then
		return
	end
	local on = enabled()
	local objectives = BalanceTrials.collectionEnabled()
	player:SetAttribute("Essence", if on then state.Essence else nil)
	player:SetAttribute(
		"SeekerSightBonus",
		if on then CollectionMath.seekerSightBonus(state.ResonanceStacks.Seeker or 0) else nil
	)
	player:SetAttribute("PendingResonance", if on and state.PendingResonance then true else nil)
	player:SetAttribute("AttuneScansLeft", if on then state.AttuneScansLeft else nil)
	player:SetAttribute(
		"MutationTint",
		if on and CollectionService.HasUnlock(player, "MutationTint") then true else nil
	)
	if not objectives then
		player:SetAttribute("NextObjectiveText", nil)
		player:SetAttribute("NextObjectiveDetail", nil)
		return
	end
	local data = DataService.Get(player)
	local discoveredCount = 0
	if data and type(data.Discovered) == "table" then
		for _ in data.Discovered do
			discoveredCount += 1
		end
	end
	local obj = ProgressObjective.pick({
		DiscoveredCount = discoveredCount,
		CodexTotal = #RelicConfig.Relics,
		CE = if data then data.CE else nil,
		RebirthCost = if data then Rebirth.cost(BalanceTrials.rebirthSettings(Config.Rebirth), data.Rebirths or 0) else nil,
		Rebirths = if data then data.Rebirths or 0 else nil,
		IncomePerSec = EconomyService.GetIncomePerSec(player),
		AffordableShopBuys = if data then affordableShopBuys(player, data) else nil,
	})
	player:SetAttribute("NextObjectiveText", if obj then obj.Text else nil)
	player:SetAttribute("NextObjectiveDetail", if obj and obj.Detail then obj.Detail else nil)
end

function CollectionService.Init()
	GameEvents.On("Rebirthed", function(player: Player)
		CollectionService.OnRebirth(player)
		mirror(player)
	end)
	GameEvents.On("Discovery", function(player: Player, _item: any, first: boolean?)
		CollectionService.TryClaimMutationGoals(player)
		-- A new Codex entry changes the HUD's "Index n/92" objective.
		if first then
			mirror(player)
		end
	end)
	GameEvents.On("CollectionChanged", function(player: Player)
		mirror(player)
	end)
	DataService.OnPlayerLoaded(function(player)
		CollectionService.TryDailyAttune(player)
		mirror(player)
	end)
end

return CollectionService
