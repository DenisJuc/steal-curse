-- Social features (Config.Social, Shared/SocialRules), Dec 13 launch prep. (Named so it doesn't
-- clash with Roblox's own SocialService.)
--   Friend invites   A friend who joins through an invite (GetJoinData().ReferredByPlayerId) on a
--                    brand-new save gets InviteeReward once, after the intro; the inviter, if in
--                    this server, gets InviterReward per friend up to MaxInviterRewards. Both pay
--                    like gifts (PlaytimeService.PayGift). The invite prompt itself is client-side.
--   Favorite prompt  once, a few seconds after the player's first own find of Favorite.MinTier+.
--   Notifications    the opt-in prompt after a login-calendar claim; with Send on (and Denis's
--                    notification strings + API key Secret), a player who leaves is queued in a
--                    MemoryStore sorted map ("shrine full", "day N gift ready"); every server sends
--                    the due ones; rejoining clears the player's queue. Nothing is sent from Studio.
-- SocialPrompt (server -> client): "Favorite" or "Notify" asks the client to show Roblox's prompt.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Format = require(ReplicatedStorage.Shared.Format)
local LoginCalendar = require(ReplicatedStorage.Shared.LoginCalendar)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local SocialRules = require(ReplicatedStorage.Shared.SocialRules)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.GameEvents)
local PlaytimeService = require(script.Parent.PlaytimeService)

local SocialPrompt = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SocialPrompt") :: RemoteEvent
local ItemPop = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemPop") :: RemoteEvent

local SocialFeatures = {}

local social = Config.Social
local DAY = 86400
-- ItemRewards keys (saved): the welcome gift was paid, who invited this player (their user id),
-- how many inviter gifts were paid, the favorite prompt was shown.
local INVITED_KEY = "InviteWelcome"
local INVITED_BY_KEY = "InvitedBy"
local INVITER_COUNT_KEY = "InviteRewards"
local FAVORITE_KEY = "FavoritePrompt"
local NOTICE_KINDS = { "ShrineFull", "DailyGift" }
local FAVORITE_INDEX = RarityConfig.IndexById[social.Favorite.MinTier] or math.huge

local notifyPrompted: { [Player]: boolean } = {}
local pendingFavorite: { [Player]: boolean } = {}

local function ownSource(source: string?): boolean
	return source == "Scan" or source == "Capture" or source == "Bonus"
end

-- Friend invites ----------------------------------------------------------------------------------

-- ReferredByPlayerId can take a moment to arrive after the join (as launch data does).
local function referrerOf(player: Player): number?
	for _ = 1, 10 do
		local ok, joinData = pcall(player.GetJoinData, player)
		local id = ok and type(joinData) == "table" and joinData.ReferredByPlayerId
		if type(id) == "number" and id > 0 then
			return id
		end
		task.wait(1)
		if not player.Parent then
			return nil
		end
	end
	return nil
end

-- Pays an invite reward and shows it (nobody pressed Claim, so the answer has to be sent).
local function payAndShow(player: Player, gift: any, kind: string)
	ItemPop:FireClient(player, PlaytimeService.PayGift(player, gift, kind).Reward)
end

-- The inviter's save may still be loading when the friend arrives right behind them.
local function rewardInviter(referrerId: number)
	local inviter, data
	for _ = 1, 20 do
		inviter = Players:GetPlayerByUserId(referrerId)
		data = inviter and DataService.Get(inviter)
		if data or not inviter then
			break
		end
		task.wait(1)
	end
	if not inviter or not data then
		return
	end
	local count = data.ItemRewards[INVITER_COUNT_KEY] or 0
	if not SocialRules.inviterEligible(count, social.Invite.MaxInviterRewards) then
		return
	end
	data.ItemRewards[INVITER_COUNT_KEY] = count + 1
	payAndShow(inviter, social.Invite.InviterReward, "Friend invite")
	GameEvents.Fire("FriendInvited", inviter)
end

-- The invited friend's welcome gift, once the intro is over (its own relic and roll come first).
-- Saved as owed (INVITED_BY_KEY) at the first join, so leaving before it is paid only delays it.
local function welcomeInvitee(player: Player)
	while player.Parent and player:GetAttribute("IntroDone") ~= true do
		task.wait(1)
	end
	task.wait(3)
	local data = player.Parent and DataService.Get(player)
	if not data or data.ItemRewards[INVITED_KEY] then
		return
	end
	data.ItemRewards[INVITED_KEY] = os.time()
	payAndShow(player, social.Invite.InviteeReward, "Invited by a friend")
end

local function onInviteJoin(player: Player, wasNew: boolean)
	if not social.Invite.Enabled then
		return
	end
	local data = DataService.Get(player)
	if not data then
		return
	end
	-- First join through an invite: remember who invited (saved at once, so rejoining through the
	-- invite again can't pay the inviter twice) and pay the inviter.
	if data.ItemRewards[INVITED_BY_KEY] == nil then
		local referrerId = referrerOf(player)
		data = DataService.Get(player)
		if not data or not referrerId then
			return
		end
		if not SocialRules.inviteeEligible(referrerId, player.UserId, wasNew, data.ItemRewards[INVITED_BY_KEY] ~= nil) then
			return
		end
		data.ItemRewards[INVITED_BY_KEY] = referrerId
		DataService.RequestSave(player)
		task.spawn(rewardInviter, referrerId)
	end
	if data.ItemRewards[INVITED_KEY] == nil then
		welcomeInvitee(player)
	end
end

-- Return notifications ----------------------------------------------------------------------------

local noticeMap: MemoryStoreSortedMap? = nil
local apiKey: any = nil

local function sending(): boolean
	return noticeMap ~= nil and apiKey ~= nil
end

local function noticeKey(kind: string, userId: number): string
	return `{kind}_{userId}`
end

local function leaveInfo(player: Player, data: any): SocialRules.LeaveInfo
	local settings = table.clone(Config.Offline)
	settings.CapSeconds = SkillConfig.offlineCapSeconds(data.Skills.SpiritReservoir or 0)
	local income = EconomyService.GetIncomePerSec(player)
	local calendar = data.LoginCalendar
	local today = os.time() // DAY
	return {
		ShrineFullCE = Economy.offlineEarnings(settings :: any, income, settings.CapSeconds),
		CapSeconds = settings.CapSeconds,
		LoginClaimedToday = calendar ~= nil and not LoginCalendar.ready(calendar, today),
		NextLoginDay = if calendar then LoginCalendar.nextDay(calendar) else 1,
	}
end

local function queueNotices(player: Player)
	local data = DataService.Get(player)
	local map = noticeMap
	if not sending() or not data or not map then
		return
	end
	local now = os.time()
	local notices = SocialRules.leaveNotices(now, leaveInfo(player, data), social.Notifications, Format.ce)
	local userId = player.UserId
	task.spawn(function()
		for _, notice in notices do
			if social.Notifications.MessageIds[notice.Kind] ~= "" then
				-- Token: a claim only takes the exact notice it read (a newer leave replaces it).
				local value = { UserId = userId, Kind = notice.Kind, Params = notice.Params, Token = HttpService:GenerateGUID(false), Tries = 0 }
				-- Kept two days past due (a quiet game may have no server running at that moment).
				local expiry = math.clamp(notice.DueAt - now + 2 * DAY, 60, 45 * DAY)
				local ok, err = pcall(map.SetAsync, map, noticeKey(notice.Kind, userId), value, expiry, notice.DueAt)
				if not ok then
					warn(`[SocialFeatures] queue {notice.Kind} failed: {err}`)
				end
			end
		end
	end)
end

local function clearNotices(player: Player)
	local map = noticeMap
	if not sending() or not map then
		return
	end
	for _, kind in NOTICE_KINDS do
		pcall(map.RemoveAsync, map, noticeKey(kind, player.UserId))
	end
end

local function send(value: any): boolean
	local messageId = social.Notifications.MessageIds[value.Kind]
	if type(messageId) ~= "string" or messageId == "" then
		return false
	end
	local parameters = {}
	for name, text in value.Params or {} do
		parameters[name] = { string_value = tostring(text) }
	end
	local body = HttpService:JSONEncode({
		source = { universe = `universes/{social.Notifications.UniverseId}` },
		payload = {
			message_id = messageId,
			type = "MOMENT",
			parameters = parameters,
			join_experience = { launch_data = `notice:{value.Kind}` },
			analytics_data = { category = value.Kind },
		},
	})
	local ok, response = pcall(HttpService.RequestAsync, HttpService, {
		Url = `https://apis.roblox.com/cloud/v2/users/{value.UserId}/notifications`,
		Method = "POST",
		Headers = { ["x-api-key"] = apiKey, ["Content-Type"] = "application/json" },
		Body = body,
	})
	if not ok then
		warn(`[SocialFeatures] notification failed: {response}`)
		return false
	end
	if not response.Success then
		warn(`[SocialFeatures] notification {value.Kind}: HTTP {response.StatusCode} {response.Body}`)
	end
	return response.Success
end

-- Claims each due notice (only one server can) and sends it. A claimed notice is not removed: it
-- stays marked Claimed and expires in CLAIM_SECONDS, so a newer notice written meanwhile (another
-- leave) is never deleted by mistake; a failed send goes back in the queue a little later.
local CLAIM_SECONDS = 300
-- Hours apart, so Roblox's one-a-day limit for a player can reset between tries.
local RETRY_SECONDS = 6 * 3600
local MAX_TRIES = 3

local function sendDue()
	local map = noticeMap
	if not map then
		return
	end
	local now = os.time()
	local ok, items = pcall(map.GetRangeAsync, map, Enum.SortDirection.Ascending, 20, nil, { sortKey = now })
	if not ok or type(items) ~= "table" then
		warn(`[SocialFeatures] reading due notices failed: {items}`)
		return
	end
	for _, item in items do
		local read = item.value
		if type(read) ~= "table" or read.Claimed then
			continue
		end
		-- UpdateAsync is atomic: a second server sees Claimed and gives up, so only one sends.
		local claimOk, value = pcall(map.UpdateAsync, map, item.key, function(old: any, sortKey: any)
			if type(old) ~= "table" or old.Claimed or old.Token ~= read.Token or (sortKey or math.huge) > now then
				return nil
			end
			local new = table.clone(old)
			new.Claimed = game.JobId
			-- Moved past the due window so claimed notices don't fill the next polls' first page.
			return new, now + 10 * DAY
		end, CLAIM_SECONDS)
		if claimOk and type(value) == "table" and value.Claimed == game.JobId then
			local sent = Players:GetPlayerByUserId(value.UserId) ~= nil or send(value)
			if not sent and (value.Tries or 0) + 1 < MAX_TRIES then
				pcall(map.UpdateAsync, map, item.key, function(old: any)
					if type(old) ~= "table" or old.Token ~= value.Token then
						return nil
					end
					local retry = table.clone(old)
					retry.Claimed = nil
					retry.Tries = (old.Tries or 0) + 1
					return retry, os.time() + RETRY_SECONDS
				end, RETRY_SECONDS + 2 * DAY)
			end
		end
	end
end

local function startSending()
	local notifications = social.Notifications
	if not notifications.Send or RunService:IsStudio() then
		return
	end
	local anyMessage = false
	for _, id in notifications.MessageIds do
		anyMessage = anyMessage or id ~= ""
	end
	local ok, secret = pcall(HttpService.GetSecret, HttpService, notifications.SecretName)
	if not anyMessage or not ok then
		warn(`[SocialFeatures] notifications off: {if anyMessage then "no Secret " .. notifications.SecretName else "no MessageIds"}`)
		return
	end
	local mapOk, map = pcall(MemoryStoreService.GetSortedMap, MemoryStoreService, "ReturnNotices_v1")
	if not mapOk then
		warn(`[SocialFeatures] notifications off: {map}`)
		return
	end
	apiKey = secret
	noticeMap = map
	task.spawn(function()
		while true do
			task.wait(notifications.CheckSeconds + math.random() * 10)
			sendDue()
		end
	end)
end

-- Init ----------------------------------------------------------------------------------------------

function SocialFeatures.Init()
	startSending()

	DataService.OnPlayerLoaded(function(player: Player)
		local data = DataService.Get(player)
		if not data then
			return
		end
		-- Brand new: never rolled and never finished the intro.
		local wasNew = (data.TotalScans or 0) == 0 and not data.IntroDone
		task.spawn(clearNotices, player)
		-- Again a little later: the server this player just left may still be writing their notices.
		task.delay(30, function()
			if player.Parent then
				clearNotices(player)
			end
		end)
		task.spawn(onInviteJoin, player, wasNew)
	end)

	DataService.OnPlayerLeaving(queueNotices)
	Players.PlayerRemoving:Connect(function(player: Player)
		notifyPrompted[player] = nil
		pendingFavorite[player] = nil
	end)

	GameEvents.On("Discovery", function(player: Player, item: any)
		if not social.Favorite.Enabled or not item or not ownSource(item.Source) then
			return
		end
		local relic = RelicConfig.ById[item.Id]
		local index = relic and RarityConfig.IndexById[relic.Tier]
		local data = DataService.Get(player)
		if not index or index < FAVORITE_INDEX or not data or data.ItemRewards[FAVORITE_KEY] then
			return
		end
		if pendingFavorite[player] then
			return
		end
		pendingFavorite[player] = true
		task.delay(social.Favorite.DelaySeconds, function()
			pendingFavorite[player] = nil
			local now = player.Parent and DataService.Get(player)
			if now and not now.ItemRewards[FAVORITE_KEY] then
				now.ItemRewards[FAVORITE_KEY] = os.time()
				SocialPrompt:FireClient(player, "Favorite")
			end
		end)
	end)

	GameEvents.On("GiftClaimed", function(player: Player, kind: string)
		if not social.Notifications.PromptOptIn or notifyPrompted[player] then
			return
		end
		if type(kind) == "string" and string.find(kind, "^Login day") then
			notifyPrompted[player] = true
			task.delay(4, function()
				if player.Parent then
					SocialPrompt:FireClient(player, "Notify")
				end
			end)
		end
	end)
end

-- Studio check (/socialtest): the leave notices this player would get now.
function SocialFeatures.PreviewNotices(player: Player): { SocialRules.Notice }
	local data = DataService.Get(player)
	if not data then
		return {}
	end
	return SocialRules.leaveNotices(os.time(), leaveInfo(player, data), social.Notifications, Format.ce)
end

return SocialFeatures
