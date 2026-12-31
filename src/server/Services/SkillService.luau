-- Skill tree purchases (GDD 6.6). Every rank is bought with CE; the server checks the node, the
-- rank cap and every intermediate cost before spending (bulk buy = several single ranks in a
-- row, stopping at the first one the player can't afford). Remote: SkillAction ("Get", or
-- "Buy", nodeId, 1..SkillConfig.MaxBuy | "Max") returns { Ranks, Message } so the menu redraws from server truth.
-- The one free rank: "ClaimFirst", a new player's gift after the third roll (Shared/FirstUpgrade).
-- Effects are read where they apply (ScanService, BindService, EconomyService, client Spirit
-- Sight); this service registers the Income/Sell bonuses, sets the character's walk speed (Swift
-- Step) and mirrors ranks as Skill_<Id>.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local FirstUpgrade = require(ReplicatedStorage.Shared.FirstUpgrade)
local Format = require(ReplicatedStorage.Shared.Format)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.GameEvents)
local MultiplierService = require(script.Parent.MultiplierService)
local PedestalService = require(script.Parent.PedestalService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local ScanService = require(script.Parent.ScanService)

local SkillAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SkillAction") :: RemoteFunction

local SkillService = {}

function SkillService.Rank(player: Player, nodeId: string): number
	local data = DataService.Get(player)
	return if data then data.Skills[nodeId] or 0 else 0
end

local function mirror(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	for _, node in SkillConfig.Nodes do
		player:SetAttribute(`Skill_{node.Id}`, data.Skills[node.Id] or 0)
	end
end

local function applyWalkSpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and character then
		local speed = SkillConfig.walkSpeed(SkillService.Rank(player, "SwiftStep"))
		-- The client's SprintController runs on top of this base.
		character:SetAttribute("BaseWalkSpeed", speed)
		humanoid.WalkSpeed = speed
	end
end

-- Everything that depends on a rank refreshes after a change (purchase, debug, data reset).
local function applied(player: Player, nodeId: string)
	mirror(player)
	MultiplierService.Refresh(player)
	if nodeId == "ScanSpeed" then
		ScanService.Restart(player)
	elseif nodeId == "Kindred" then
		require(script.Parent.FriendService).Refresh(player)
	end
	applyWalkSpeed(player)
	EconomyService.Mirror(player)
end

local function state(player: Player)
	local data = DataService.Get(player)
	return if data then { Ranks = table.clone(data.Skills), CE = data.CE } else nil
end

local function buy(player: Player, nodeId: any, amount: any): string?
	local data = DataService.Get(player)
	local node = type(nodeId) == "string" and SkillConfig.ById[nodeId]
	if not data or not node then
		return nil
	end
	local Analytics = require(script.Parent.PlaytestAnalyticsService)
	if not BalanceTrials.skillNodeEnabled(node.Id) then
		local msg = `{node.Name} is not available in this build.`
		Analytics.RecordPurchase(player, {
			System = "Skill",
			Item = node.Id,
			RankBefore = data.Skills[node.Id] or 0,
			RankAfter = data.Skills[node.Id] or 0,
			Price = 0,
			Ok = false,
			Reason = msg,
			Kind = "Failed",
		})
		return msg
	end
	local rebirths = data.Rebirths or 0
	local maxRank = BalanceTrials.skillMaxRank(node.Id, rebirths)
	local limit
	if amount == "Max" then
		limit = maxRank
	elseif type(amount) == "number" and amount % 1 == 0 and amount >= 1 and amount <= SkillConfig.MaxBuy then
		limit = amount
	else
		return nil
	end
	local rank = data.Skills[node.Id] or 0
	if not SkillConfig.unlocked(node.Id, data.Skills) then
		local required = SkillConfig.ById[node.Requires :: string]
		return `Unlock {if required then required.Name else "the node above"} first.`
	end
	if rank >= maxRank then
		-- A Rebirth gate (Core Luck caps, late attunement ranks): name the Rebirth that lifts it.
		local raisesAt = nil
		if maxRank < node.MaxRank then
			for r = rebirths + 1, rebirths + 30 do
				if BalanceTrials.skillMaxRank(node.Id, r) > maxRank then
					raisesAt = r
					break
				end
			end
		end
		local msg = if raisesAt
			then `{node.Name} caps at rank {maxRank} for now. Rebirth {raisesAt} raises it.`
			else `{node.Name} is already maxed.`
		Analytics.RecordPurchase(player, {
			System = "Skill",
			Item = node.Id,
			RankBefore = rank,
			RankAfter = rank,
			Price = 0,
			Ok = false,
			Reason = msg,
			Kind = "Failed",
		})
		return msg
	end
	-- Bulk buy must not cross the trial cap.
	limit = math.min(limit, maxRank - rank)
	local costOverride = if node.Id == "CoreLuck" then BalanceTrials.coreLuckCostOverride() else nil
	local ranks, cost = SkillConfig.affordable(node, rank, data.CE, limit, costOverride, rebirths)
	if ranks == 0 then
		local nextCost = SkillConfig.cost(node, rank, costOverride, rebirths) or 0
		local msg = `{node.Name} rank {rank + 1} costs {Format.number(nextCost)} CE.`
		Analytics.RecordPurchase(player, {
			System = "Skill",
			Item = node.Id,
			RankBefore = rank,
			RankAfter = rank,
			Price = nextCost,
			Ok = false,
			Reason = msg,
			Kind = "Failed",
		})
		-- The price is on the button and it shakes; no toast.
		return nil
	end
	if not EconomyService.TrySpend(player, cost) then
		local msg = "Not enough CE."
		Analytics.RecordPurchase(player, {
			System = "Skill",
			Item = node.Id,
			RankBefore = rank,
			RankAfter = rank,
			Price = cost,
			Ok = false,
			Reason = msg,
			Kind = "Failed",
		})
		return msg
	end
	data.Skills[node.Id] = rank + ranks
	applied(player, node.Id)
	DataService.RequestSave(player)
	Analytics.RecordPurchase(player, {
		System = "Skill",
		Item = node.Id,
		RankBefore = rank,
		RankAfter = rank + ranks,
		Price = cost,
		Ok = true,
		Kind = if rank == 0 then "Unlock" else "Routine",
	})
	-- No message on success: the tree's own burst and rank number show it.
	return nil
end

-- The first Luck rank, free, once. True when it was given.
local function claimFirst(player: Player): boolean
	local data = DataService.Get(player)
	local nodeId = FirstUpgrade.NodeId
	if
		not data
		or FirstUpgrade.state(data.TotalScans or 0, data.Rebirths or 0, data.Skills) ~= "Ready"
		or not BalanceTrials.skillNodeEnabled(nodeId)
	then
		return false
	end
	-- One last time (it stops once the rank is in): the board is at its best when the player takes over.
	PedestalService.AutoEquip(player)
	data.Skills[nodeId] = 1
	applied(player, nodeId)
	PedestalService.Refresh(player)
	DataService.RequestSave(player)
	require(script.Parent.PlaytestAnalyticsService).RecordPurchase(player, {
		System = "Skill",
		Item = nodeId,
		RankBefore = 0,
		RankAfter = 1,
		Price = 0,
		Ok = true,
		Kind = "Unlock",
	})
	GameEvents.Fire("FreeUpgrade", player)
	return true
end

local function onAction(player: Player, action: any, ...: any)
	if not DataService.Get(player) then
		return nil
	end
	local message, ok = nil, nil
	if action == "Buy" then
		-- Ok says whether THIS buy raised the rank: the ranks in State can also hold an earlier buy
		-- (a double-click), so the client can't tell from them alone.
		local data = DataService.Get(player)
		local nodeId = ...
		local before = if type(nodeId) == "string" then data.Skills[nodeId] or 0 else 0
		message = buy(player, ...)
		ok = type(nodeId) == "string" and (data.Skills[nodeId] or 0) > before
	elseif action == "ClaimFirst" then
		ok = claimFirst(player)
	elseif action ~= "Get" then
		return nil
	end
	return { State = state(player), Message = message, Ok = ok }
end

-- Debug: set a rank directly (clamped to the node's range).
function SkillService.SetRank(player: Player, nodeId: string, rank: number): number?
	local data = DataService.Get(player)
	local node = SkillConfig.ById[nodeId]
	if not data or not node then
		return nil
	end
	local maxRank = BalanceTrials.skillMaxRank(nodeId, data.Rebirths or 0)
	if maxRank <= 0 and not BalanceTrials.skillNodeEnabled(nodeId) then
		data.Skills[nodeId] = 0
		applied(player, nodeId)
		return 0
	end
	data.Skills[nodeId] = math.clamp(math.floor(rank), 0, math.max(maxRank, node.MaxRank))
	-- Still clamp to node MaxRank for save safety; trial caps only gate purchases.
	data.Skills[nodeId] = math.clamp(data.Skills[nodeId], 0, node.MaxRank)
	applied(player, nodeId)
	return data.Skills[nodeId]
end

function SkillService.Init()
	MultiplierService.Register("Income", "EnergyConduction", function(player)
		return SkillConfig.incomeBonus(SkillService.Rank(player, "EnergyConduction"))
	end)
	MultiplierService.Register("Sell", "SpiritMerchant", function(player)
		return SkillConfig.sellBonus(SkillService.Rank(player, "SpiritMerchant"))
	end)
	RemoteGuard.Function(SkillAction, onAction, "Shrine")
	DataService.OnPlayerLoaded(function(player)
		mirror(player)
		applyWalkSpeed(player)
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid", 10)
			applyWalkSpeed(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	GameEvents.On("DataReset", function(player: Player)
		applied(player, "")
	end)
	-- Rebirth sets every rank to 0, Scan Speed included.
	GameEvents.On("Rebirthed", function(player: Player)
		applied(player, "ScanSpeed")
	end)
end

return SkillService
