-- Codes and the group-join reward (Config.Codes, Config.Group). Both are one-time per player and
-- recorded in data.ItemRewards ("Code_<CODE>", "GroupJoin") like the other one-time rewards.
--   RedeemCode(code)    -> { Ok, Status, Text, CE? } (typed in Settings)
--   ClaimGroupReward()  -> { Ok, Status, Text }; also checked automatically when the profile loads.
-- The client shows the answer on the button itself (no toasts, Dec 5); Status is one of
-- "Granted", "Used", "Unknown", "Empty", "NotMember", "Loading", "Closed". The player attribute
-- GroupClaimed is set once the group reward is taken, so Settings and the join card can tell.

local GroupService = game:GetService("GroupService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SecretCodes = require(script.Parent.Parent.Data.SecretCodes)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local ItemService = require(script.Parent.ItemService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local TitleService = require(script.Parent.TitleService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RedeemCode = Remotes:WaitForChild("RedeemCode") :: RemoteFunction
local ClaimGroupReward = Remotes:WaitForChild("ClaimGroupReward") :: RemoteFunction

local CodeService = {}

local MAX_CODE_LENGTH = 32

local function inGroup(player: Player): boolean
	local groupId = Config.Group.GroupId
	if groupId <= 0 then
		return false
	end
	local ok, result = pcall(player.IsInGroup, player, groupId)
	if ok and result == true then
		return true
	end
	-- IsInGroup is cached for the session, so someone who joins from the in-game prompt still reads
	-- as a non-member there; the group list is fetched fresh.
	local fetched, groups = pcall(GroupService.GetGroupsAsync, GroupService, player.UserId)
	if fetched and type(groups) == "table" then
		for _, group in groups do
			if type(group) == "table" and group.Id == groupId then
				return true
			end
		end
	end
	return false
end

type Answer = { Ok: boolean, Status: string, Text: string, CE: number? }

local function answer(ok: boolean, status: string, text: string): Answer
	return { Ok = ok, Status = status, Text = text }
end

local function redeem(player: Player, raw: unknown): Answer
	if type(raw) ~= "string" then
		return answer(false, "Empty", "Type a code first")
	end
	local code = string.upper(string.gsub(string.sub(raw, 1, MAX_CODE_LENGTH), "%s", ""))
	if code == "" then
		return answer(false, "Empty", "Type a code first")
	end
	local reward = (Config.Codes :: any)[code] or (SecretCodes :: any)[code]
	if not reward then
		return answer(false, "Unknown", "Unknown code")
	end
	local data = DataService.Get(player)
	if not data then
		return answer(false, "Loading", "Still loading")
	end
	local key = `Code_{code}`
	if data.ItemRewards[key] then
		return answer(false, "Used", "Already used")
	end
	local result = answer(true, "Granted", "Redeemed!")
	data.ItemRewards[key] = os.time()
	local parts = {}
	if reward.CEMinutes then
		local amount =
			math.max(Config.Bounties.MinCE, math.floor(reward.CEMinutes * 60 * EconomyService.GetRewardIncomePerSec(player)))
		EconomyService.Add(player, amount)
		result.CE = amount
	end
	-- Potions show on the ItemPop reward pop by themselves.
	if reward.Potions then
		ItemService.Grant(player, reward.Potions, `code {code}`)
	end
	-- A title (the testers' "Tester"): saved like gift titles; the Wardrobe's fly-in card shows it.
	if reward.Title then
		data.ItemRewards[`Title_{reward.Title}`] = os.time()
		TitleService.Refresh(player)
		result.Text = `Title unlocked: {reward.Title}`
	end
	DataService.RequestSave(player)
	return result
end

local function claimGroup(player: Player): Answer
	if Config.Group.GroupId <= 0 then
		return answer(false, "Closed", "Not open yet")
	end
	local data = DataService.Get(player)
	if not data then
		return answer(false, "Loading", "Still loading")
	end
	if data.ItemRewards.GroupJoin then
		player:SetAttribute("GroupClaimed", true)
		return answer(false, "Used", "Claimed")
	end
	if not inGroup(player) then
		return answer(false, "NotMember", "Join first")
	end
	data.ItemRewards.GroupJoin = os.time()
	player:SetAttribute("GroupClaimed", true)
	-- The potions show on the ItemPop reward pop.
	ItemService.Grant(player, Config.Group.Reward, "group reward")
	DataService.RequestSave(player)
	return answer(true, "Granted", "Claimed!")
end

function CodeService.Init()
	RemoteGuard.Function(RedeemCode, redeem, "Settings")
	RemoteGuard.Function(ClaimGroupReward, claimGroup, "Settings")
	DataService.OnPlayerLoaded(function(player: Player)
		local data = DataService.Get(player)
		if data and data.ItemRewards.GroupJoin then
			player:SetAttribute("GroupClaimed", true)
		elseif data and inGroup(player) then
			claimGroup(player)
		end
	end)
end

return CodeService
