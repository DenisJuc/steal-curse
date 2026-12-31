-- Playtime gifts (Config.PlaytimeGifts): each step of today's play time unlocks one gift, claimed
-- with ClaimPlaytimeGift(index). Saved in data.Playtime (UTC day, seconds played, claimed steps), so
-- rejoining keeps the clock and the claims; a new UTC day starts over. AFK time counts.
-- Mirrors PlaytimeStart (server time the day's play "started", now - seconds) and PlaytimeClaimed
-- ("1,3" = claimed indices) for the HUD button, plus LoginNext / LoginReady for the calendar and
-- LoginRelicDone once the week-one Sunlit relic (Config.LoginRelic) is given.
-- Gift parts (GiftRewards): potions, CE as minutes of income, a Fortune Slip (an item in the Backpack,
-- ItemService.GrantSlip), a Mystery outcome, a lantern and a title (data.ItemRewards["Title_<name>"],
-- read by TitleService).
-- A claim answers { Text, Reward }: Reward is the RewardPop summary.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoSell = require(ReplicatedStorage.Shared.AutoSell)
local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local GiftRewards = require(ReplicatedStorage.Shared.GiftRewards)
local DiscoveryPipeline = require(script.Parent.Parent.DiscoveryPipeline)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.GameEvents)
local ItemService = require(script.Parent.ItemService)
local LanternService = require(script.Parent.LanternService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local TitleService = require(script.Parent.TitleService)

local ClaimPlaytimeGift = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimPlaytimeGift") :: RemoteFunction
local ClaimLoginDay = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimLoginDay") :: RemoteFunction
local LoginCalendar = require(ReplicatedStorage.Shared.LoginCalendar)

local PlaytimeService = {}

local TICK_SECONDS = 1
local MIRROR_SECONDS = 15
local SECONDS_PER_DAY = 86400

local rng = Random.new()

local function today(): number
	return os.time() // SECONDS_PER_DAY
end

-- Today's playtime record (reset on a new day; the second value says that it just was).
local function record(player: Player): (any?, boolean)
	local data = DataService.Get(player)
	if not data then
		return nil, false
	end
	local playtime = data.Playtime
	local fresh = playtime.Day ~= today()
	if fresh then
		playtime.Day = today()
		playtime.Seconds = 0
		playtime.Claimed = {}
	end
	return playtime, fresh
end

local function mirror(player: Player)
	local playtime = record(player)
	if not playtime then
		return
	end
	local list = {}
	for index in playtime.Claimed do
		table.insert(list, index)
	end
	table.sort(list)
	player:SetAttribute("PlaytimeStart", workspace:GetServerTimeNow() - playtime.Seconds)
	player:SetAttribute("PlaytimeClaimed", table.concat(list, ","))
	-- Login calendar: the next day's gift (1-7) and whether it can be claimed today.
	local data = DataService.Get(player)
	local calendar = data and data.LoginCalendar
	if calendar then
		player:SetAttribute("LoginNext", LoginCalendar.nextDay(calendar))
		player:SetAttribute("LoginReady", LoginCalendar.ready(calendar, today()))
		player:SetAttribute("LoginRelicDone", data.ItemRewards.LoginRelic ~= nil)
	end
end

export type Paid = {
	Parts: { string },
	-- RewardPop summary: { CE, Potions, Lantern, Title, Slips = item ids of the Fortune Slips (a code's
	-- own and one out of its Mystery gift) }.
	Reward: { [string]: any },
	-- Relics given outright (the week-one Sunlit relic), granted last.
	Relics: { { Id: string, Mutation: string?, Source: string } },
}

-- Pays one gift's parts into `paid` (a Mystery pays the outcome it draws).
local function pay(player: Player, gift: GiftRewards.Gift, paid: Paid)
	if gift.Mystery then
		local pool = (Config.MysteryGifts :: any)[gift.Mystery]
		if pool then
			local outcome = GiftRewards.pick(pool, function()
				return rng:NextNumber()
			end)
			pay(player, outcome, paid)
		end
	end
	if gift.Potions then
		-- The pop shows what fit (potions stop at ItemConfig.MaxStack), not the configured count.
		local given = ItemService.Grant(player, gift.Potions, "gift", true)
		local potions = paid.Reward.Potions or {}
		local any = false
		for id, count in given do
			if count > 0 then
				potions[id] = (potions[id] or 0) + count
				any = true
			end
		end
		paid.Reward.Potions = potions
		table.insert(paid.Parts, if any then ItemService.Describe(given) else "potions (your stacks are full)")
	end
	if gift.CEMinutes then
		local amount =
			math.max(Config.Bounties.MinCE, math.floor(gift.CEMinutes * 60 * EconomyService.GetRewardIncomePerSec(player)))
		EconomyService.Add(player, amount)
		table.insert(paid.Parts, `{Format.ce(amount)} CE`)
		paid.Reward.CE = (paid.Reward.CE or 0) + amount
	end
	if gift.Lantern and LanternService.Grant(player, gift.Lantern, "Playtime gift", false, true) then
		table.insert(paid.Parts, `the {LanternService.NameOf(gift.Lantern)} lantern`)
		paid.Reward.Lantern = gift.Lantern
	end
	if gift.Title then
		local data = DataService.Get(player)
		local key = `Title_{gift.Title}`
		if data and not data.ItemRewards[key] then
			data.ItemRewards[key] = os.time()
			TitleService.Refresh(player)
			table.insert(paid.Parts, `the {gift.Title} title`)
			paid.Reward.Title = gift.Title
		end
	end
	if gift.Slip then
		-- Into the Backpack (Dec 30), lifted by Rebirths (Config.SlipFloors); used from there.
		local slip = ItemService.GrantSlip(player, gift.Slip)
		if slip then
			paid.Reward.Slips = paid.Reward.Slips or {}
			table.insert(paid.Reward.Slips, slip.Id)
			table.insert(paid.Parts, `{if string.find(slip.Name, "^[AEIOU]") then "an" else "a"} {slip.Name}`)
		else
			warn(`[PlaytimeService] no Fortune Slip for tier {gift.Slip}`)
		end
	end
end

-- Grants the relics, saves and answers. Relics are granted before the save is asked for; the one-time week-one relic gives its claim
-- back if its grant fails, so the next day-7 claim retries it (Dec 11 review).
local function finish(player: Player, paid: Paid, kind: string): { [string]: any }
	for _, entry in paid.Relics do
		local relic: DiscoveryPipeline.Entry = { Id = entry.Id, Mutation = entry.Mutation, Source = entry.Source }
		local ok, granted = pcall(DiscoveryPipeline.GrantBatch, player, { relic })
		if not relic.Granted and entry.Source == "Login Gift" then
			local data = DataService.Get(player)
			if data then
				data.ItemRewards.LoginRelic = nil
			end
			warn(`[PlaytimeService] week-one relic for {player.Name} failed, kept for the next day 7: {if ok then "nothing granted" else granted}`)
		end
	end
	DataService.RequestSave(player)
	mirror(player)
	-- The playtest log (PlaytestAnalyticsService) records which gifts get claimed and when.
	GameEvents.Fire("GiftClaimed", player, kind, table.concat(paid.Parts, " + "))
	return {
		Text = `Gift: {table.concat(paid.Parts, " + ")}!`,
		Reward = paid.Reward,
	}
end

local function newPaid(): Paid
	return { Parts = {}, Reward = {}, Relics = {} }
end

-- The week-one Sunlit relic, once (the first day-7 claim): favourited, granted by `finish`.
local function giveLoginRelic(data: any, paid: Paid)
	local relic = Config.LoginRelic
	if not relic or data.ItemRewards.LoginRelic ~= nil then
		return
	end
	data.ItemRewards.LoginRelic = os.time()
	data.Favorites[AutoSell.favoriteKey(relic.Id, relic.Mutation, nil)] = true
	table.insert(paid.Relics, { Id = relic.Id, Mutation = relic.Mutation, Source = "Login Gift" })
	table.insert(paid.Parts, `a {relic.Mutation} relic`)
end

-- Pays a gift that isn't a playtime or login gift (a code, CodeService): every part.
-- Answers like a claim: { Text, Reward }. `kind` names it in the playtest log.
function PlaytimeService.PayGift(player: Player, gift: GiftRewards.Gift, kind: string): { [string]: any }
	local paid = newPaid()
	pay(player, gift, paid)
	return finish(player, paid, kind)
end

local function claim(player: Player, index: unknown): any
	local playtime, fresh = record(player)
	if fresh then
		mirror(player)
	end
	local gift = type(index) == "number" and Config.PlaytimeGifts[index]
	if not playtime or not gift then
		return "Try again in a moment."
	end
	local key = tostring(index)
	if playtime.Claimed[key] then
		return "Already claimed today."
	end
	local left = gift.Minutes * 60 - playtime.Seconds
	if left > 0 then
		return `Ready in {Format.duration(math.ceil(left))}.`
	end
	playtime.Claimed[key] = true
	local paid = newPaid()
	pay(player, gift, paid)
	return finish(player, paid, `Playtime {index}`)
end

local function claimLogin(player: Player): any
	local data = DataService.Get(player)
	local calendar = data and data.LoginCalendar
	if not calendar then
		return "Try again in a moment."
	end
	local day = LoginCalendar.claim(calendar, today())
	if not day then
		return "Come back tomorrow for the next gift."
	end
	local paid = newPaid()
	pay(player, Config.LoginCalendar[day], paid)
	if day == #Config.LoginCalendar then
		giveLoginRelic(data, paid)
	end
	return finish(player, paid, `Login day {day}`)
end

function PlaytimeService.Init()
	RemoteGuard.Function(ClaimPlaytimeGift, claim, "Settings")
	RemoteGuard.Function(ClaimLoginDay, claimLogin, "Settings")
	DataService.OnPlayerLoaded(mirror)
	task.spawn(function()
		local sinceMirror = 0
		while true do
			task.wait(TICK_SECONDS)
			sinceMirror += TICK_SECONDS
			for _, player in Players:GetPlayers() do
				local playtime, fresh = record(player)
				if playtime then
					playtime.Seconds += TICK_SECONDS
					if sinceMirror >= MIRROR_SECONDS or fresh then
						mirror(player)
					end
				end
			end
			if sinceMirror >= MIRROR_SECONDS then
				sinceMirror = 0
			end
		end
	end)
end

-- Studio /gifts command: add `minutes` of play time today.
function PlaytimeService.Skip(player: Player, minutes: number)
	local playtime = record(player)
	if playtime then
		playtime.Seconds += minutes * 60
		mirror(player)
	end
end

-- Studio /login command: the login calendar stands at `day` (1-7), ready to claim. `fresh` also takes
-- back the note that the week-one relic was given.
function PlaytimeService.SetLogin(player: Player, day: number, fresh: boolean)
	local data = DataService.Get(player)
	local calendar = data and data.LoginCalendar
	if calendar then
		calendar.Streak = math.clamp(day, 1, LoginCalendar.Days) - 1
		calendar.LastDay = today() - 1
		if fresh then
			data.ItemRewards.LoginRelic = nil
		end
		mirror(player)
	end
end

return PlaytimeService
