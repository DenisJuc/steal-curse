-- Codes and the group-join reward (Config.Codes, Config.Group). Both are one-time per player and
-- recorded in data.ItemRewards ("Code_<CODE>", "GroupJoin") like the other one-time rewards.
--   RedeemCode(code)    -> { Ok, Status, Text, CE? } (typed in Settings)
-- Tester grant codes (SecretCodes, only while Config.TesterGrants.Enabled): Passes = { names } are
-- saved and owned like bought passes; Product = a developer product given free, usable again.
--   ClaimGroupReward()  -> { Ok, Status, Text }; also checked automatically when the profile loads.
-- The client shows the answer on the button itself (no toasts, Dec 5); Status is one of
-- "Granted", "Used", "Unknown", "Empty", "NotMember", "Loading", "Closed". The player attribute
-- GroupClaimed is set once the group reward is taken, so Settings and the join card can tell.

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SecretCodes = require(script.Parent.Parent.Data.SecretCodes)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GamePassService = require(script.Parent.GamePassService)
local ItemService = require(script.Parent.ItemService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local ShopService = require(script.Parent.ShopService)
local TitleService = require(script.Parent.TitleService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RedeemCode = Remotes:WaitForChild("RedeemCode") :: RemoteFunction
local ClaimGroupReward = Remotes:WaitForChild("ClaimGroupReward") :: RemoteFunction

local CodeService = {}

local MAX_CODE_LENGTH = 32

-- Tester grant codes (Config.TesterGrants): passes saved as data.ItemRewards["TesterPass_<Name>"].
local TESTER_PASS = "TesterPass_"
local lastProduct: { [Player]: number } = {}

-- Gives the passes saved from tester codes, while tester grants are on.
local function applyTesterPasses(player: Player, data: any, purchased: boolean)
	if not Config.TesterGrants.Enabled then
		return
	end
	for key in data.ItemRewards do
		local name = string.match(key, `^{TESTER_PASS}(.+)$`)
		if name and Config.GamePasses[name] ~= nil then
			GamePassService.SetOwned(player, name, true, purchased)
		end
	end
end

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
	if not reward or ((reward.Passes or reward.Product) and not Config.TesterGrants.Enabled) then
		return answer(false, "Unknown", "Unknown code")
	end
	local data = DataService.Get(player)
	if not data then
		return answer(false, "Loading", "Still loading")
	end
	-- A tester product code: the product's grant for free, and it can be used again (a short wait
	-- between two).
	if reward.Product then
		local now = os.clock()
		if lastProduct[player] and now - lastProduct[player] < Config.TesterGrants.ProductCooldown then
			return answer(false, "Used", "Wait a moment")
		end
		lastProduct[player] = now
		local ok, given = pcall(ShopService.GrantFree, player, reward.Product)
		if not ok or given ~= true then
			warn(`[CodeService] Tester code {code} for {player.Name} failed: {given}`)
			return answer(false, "Unknown", "Could not give it")
		end
		DataService.RequestSave(player)
		return answer(true, "Granted", `{reward.Label or reward.Product} given`)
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
	-- Tester passes: saved, then owned for this session like a purchase (the Starter Pack hands out
	-- its gifts, Auto Equip switches itself on).
	if reward.Passes then
		for _, name in reward.Passes do
			data.ItemRewards[`{TESTER_PASS}{name}`] = os.time()
		end
		applyTesterPasses(player, data, true)
		result.Text = if #reward.Passes == 1 then `Pass unlocked: {reward.Label or reward.Passes[1]}` else "All passes unlocked"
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
	Players.PlayerRemoving:Connect(function(player)
		lastProduct[player] = nil
	end)
	DataService.OnPlayerLoaded(function(player: Player)
		local data = DataService.Get(player)
		if data then
			applyTesterPasses(player, data, false)
		end
		if data and data.ItemRewards.GroupJoin then
			player:SetAttribute("GroupClaimed", true)
		elseif data and inGroup(player) then
			claimGroup(player)
		end
	end)
end

return CodeService
