-- Titles over players' heads (PlayerTitles). Earned from purified zones (Curse), zone mastery
-- (ZoneMastery), Codex milestones, the Starter Pack (Config.Shop.Starter, ShopService) and free gifts
-- (a gift's Title part, saved as data.ItemRewards["Title_<name>"] by PlaytimeService); the player picks one at the Spirit Wardrobe in the hub
-- (SetTitle remote: an earned title, "Auto" for the best one or "Off"). Mirrored as:
--   Title          the title shown (nil = none)
--   TitleChoice    the saved choice
--   TitlesEarned   earned titles joined with "\n" (for the Wardrobe)
-- GetTitles returns every title with how it is earned and the progress (Titles.catalog).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionGoals = require(ReplicatedStorage.Shared.CollectionGoals)
local Codex = require(ReplicatedStorage.Shared.Codex)
local CodexBook = require(ReplicatedStorage.Shared.CodexBook)
local CodexConfig = require(ReplicatedStorage.Shared.CodexConfig)
local ClientSettings = require(ReplicatedStorage.Shared.ClientSettings)
local Config = require(ReplicatedStorage.Shared.Config)
local Curse = require(ReplicatedStorage.Shared.Curse)
local Feats = require(ReplicatedStorage.Shared.Feats)
local Titles = require(ReplicatedStorage.Shared.Titles)
local WildLayout = require(ReplicatedStorage.Shared.WildLayout)
local ZoneMastery = require(ReplicatedStorage.Shared.ZoneMastery)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local LanternService = require(script.Parent.LanternService)
local SecretCodes = require(script.Parent.Parent.Data.SecretCodes)
local RemoteGuard = require(script.Parent.RemoteGuard)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SetTitle = Remotes:WaitForChild("SetTitle") :: RemoteEvent
local GetTitles = Remotes:WaitForChild("GetTitles") :: RemoteFunction
local WardrobeSeen = Remotes:WaitForChild("WardrobeSeen") :: RemoteEvent

-- Wardrobe "seen" ids: at most this many per message and kept in all.
local SEEN_PER_CALL = 100
local SEEN_MAX = 300
local SEEN_ID_LENGTH = 64
local SEEN_OPENED = "_opened"
local LOOK_OPTIONS: { string } = (ClientSettings.ByKey.RebirthLook :: any).Options

local TitleService = {}

-- Feats are checked on these events and every FEAT_CHECK_SECONDS (Cursed Energy and rolls climb
-- without one).
local FEAT_CHECK_SECONDS = 15
local featList: { Feats.Feat } = Config.Feats :: any
local featsDone: { [Player]: number } = {}

-- Titles from codes (Config.Codes[..].Title, e.g. the testers' "Tester"): saved like gift titles
-- and only listed once earned.
local codeTitles: { string } = {}
for _, codes in { Config.Codes :: any, SecretCodes :: any } do
	for _, reward in codes do
		if reward.Title and not table.find(codeTitles, reward.Title) then
			table.insert(codeTitles, reward.Title)
		end
	end
end
table.sort(codeTitles)
-- Public code titles say which code gave them; the testers' secret ones stay a thank-you.
local codeTitleSources: { [string]: string } = {}
for code, reward in Config.Codes :: any do
	if reward.Title then
		codeTitleSources[reward.Title] = `Redeemed the code {code}`
	end
end

-- Titles given by free gifts, with where they come from (Wardrobe "how to earn" line).
local giftTitles: { { Title: string, Source: string } } = {}
for _, gift in Config.PlaytimeGifts do
	if gift.Title then
		table.insert(giftTitles, { Title = gift.Title, Source = `Claim the {gift.Minutes}-minute playtime gift` })
	end
end
for day, gift in Config.LoginCalendar do
	if gift.Title then
		table.insert(giftTitles, { Title = gift.Title, Source = `Claim day {day} of the login calendar` })
	end
end

local function giftTitleEarned(data: any, title: string): boolean
	return data.ItemRewards[`Title_{title}`] ~= nil
end

local areaOrder: { string } = {}
local areaNames: { [string]: string } = {}
for _, area in Config.Areas do
	table.insert(areaOrder, area.Id)
	areaNames[area.Id] = area.Name
end

-- Collection goal tracks that end in a title or lantern (Dec 15, Config.CollectionGoals Final):
-- for each, the track and how many of its steps are done.
local function goalFinals(data: any): { { Track: any, Done: number, Steps: number } }
	local list = {}
	local done = if type(data.CollectionGoals) == "table" then data.CollectionGoals else {}
	for _, track in Config.CollectionGoals.Tracks :: { any } do
		if track.Final then
			local steps = CollectionGoals.stepCount(track)
			local at = math.clamp(math.floor(tonumber(done[track.Id]) or 0), 0, steps)
			table.insert(list, { Track = track, Done = at, Steps = steps })
		end
	end
	return list
end

local function goalSource(track: any): string
	return `Codex goal: finish {track.Name or track.Id} (Codex > Goals)`
end

-- Every title with its source and progress (Wardrobe), earned ones first.
local function catalogOf(data: any): { Titles.Entry }
	local purify, mastery, codex = {}, {}, {}
	for _, area in areaOrder do
		local name = areaNames[area] or area
		local curseZone = (Config.Curse.Zones :: any)[area]
		if curseZone then
			local done, total = Curse.progress(data.Cleansed, WildLayout.CursedShrines, area)
			table.insert(purify, {
				Title = curseZone.Title,
				Source = `Purify the {name} (cleanse its Cursed Shrines)`,
				Have = done,
				Need = total,
				Unit = "shrines",
				Earned = total > 0 and done >= total,
			})
		end
		local masteryZone = (Config.Mastery.Zones :: any)[area]
		if masteryZone then
			local need = Config.Mastery.TitleAt
			local level = ZoneMastery.level(data.Mastery[area] or 0, Config.Mastery :: any)
			table.insert(mastery, {
				Title = masteryZone.Title,
				Source = `Reach {name} mastery {need} (capture signals there)`,
				Have = math.min(level, need),
				Need = need,
				Unit = "levels",
				Earned = level >= need,
			})
		end
	end
	local state = { Discovered = data.Discovered, Mutations = data.CodexMutations }
	-- Several milestones can give one title (any family's set gives "Archivist"): the one that is
	-- claimed, else the closest, stands for it.
	local codexAt: { [string]: number } = {}
	local function better(a: Titles.Entry, b: Titles.Entry): boolean
		if a.Earned ~= b.Earned then
			return a.Earned
		end
		return a.Have / math.max(a.Need, 1) > b.Have / math.max(b.Need, 1)
	end
	for _, milestone in CodexBook.Milestones do
		if milestone.Title then
			local claimed = data.CodexMilestones[milestone.Id] ~= nil
			local have = Codex.progress(milestone, state)
			local ready = not claimed and have >= milestone.Need
			local entry: Titles.Entry = {
				Title = milestone.Title,
				Source = if ready
					then "Ready: claim it in the Codex"
					else `Codex: {Codex.goalText(CodexBook, milestone)}`,
				Have = math.min(have, milestone.Need),
				Need = milestone.Need,
				Unit = "relics",
				Earned = claimed,
			}
			local at = codexAt[milestone.Title]
			if not at then
				table.insert(codex, entry)
				codexAt[milestone.Title] = #codex
			elseif better(entry, codex[at]) then
				codex[at] = entry
			end
		end
	end
	local stats = Feats.stats(data)
	local feats = {}
	for _, feat in featList do
		if feat.Title then
			table.insert(feats, {
				Title = feat.Title,
				Source = Feats.text(feat),
				Have = Feats.have(feat, stats),
				Need = feat.Need,
				Unit = Feats.unit(feat),
				Earned = Feats.done(feat, stats),
			})
		end
	end
	local special = {}
	for _, title in codeTitles do
		if giftTitleEarned(data, title) then
			local source = codeTitleSources[title] or "A thank-you for testing the game"
			table.insert(special, { Title = title, Source = source, Have = 1, Need = 1, Unit = "", Earned = true })
		end
	end
	local goals = {}
	for _, entry in goalFinals(data) do
		if entry.Track.Final.Title then
			table.insert(goals, {
				Title = entry.Track.Final.Title,
				Source = goalSource(entry.Track),
				Have = entry.Done,
				Need = entry.Steps,
				Unit = "steps",
				Earned = entry.Steps > 0 and entry.Done >= entry.Steps,
			})
		end
	end
	local starter = Config.Shop.Starter
	local bought = data.ItemRewards[starter.Name] ~= nil
	local pack = {
		{
			Title = starter.RewardTitle,
			Source = "Starter Pack in the Shop",
			Have = if bought then 1 else 0,
			Need = 1,
			Unit = "pack",
			Earned = bought,
		},
	}
	local gifts = {}
	for _, entry in giftTitles do
		local earned = giftTitleEarned(data, entry.Title)
		table.insert(gifts, {
			Title = entry.Title,
			Source = entry.Source,
			Have = if earned then 1 else 0,
			Need = 1,
			Unit = "gift",
			Earned = earned,
		})
	end
	return Titles.catalog({ special, purify, mastery, codex, goals, pack, gifts, feats })
end

-- How every lantern colour is earned, with progress, for the Wardrobe:
-- { [id] = { Source, Have, Need, Unit } }.
local function lanternsOf(data: any): { [string]: { Source: string, Have: number, Need: number, Unit: string } }
	local info = {}
	for _, area in areaOrder do
		local name = areaNames[area] or area
		local masteryZone = (Config.Mastery.Zones :: any)[area]
		if masteryZone then
			local level = ZoneMastery.level(data.Mastery[area] or 0, Config.Mastery :: any)
			for _, lantern in masteryZone.Lanterns do
				info[lantern.Id] = {
					Source = `Reach {name} mastery {lantern.Level}`,
					Have = math.min(level, lantern.Level),
					Need = lantern.Level,
					Unit = "levels",
				}
			end
		end
		local curseZone = (Config.Curse.Zones :: any)[area]
		if curseZone then
			local done, total = Curse.progress(data.Cleansed, WildLayout.CursedShrines, area)
			info[curseZone.Lantern] = {
				Source = `Purify the {name} (cleanse its Cursed Shrines)`,
				Have = done,
				Need = math.max(total, 1),
				Unit = "shrines",
			}
		end
	end
	for _, id in Config.Offerings.Lanterns do
		info[id] = { Source = "A rare find in Sacred Offerings", Have = 0, Need = 1, Unit = "" }
	end
	local stats = Feats.stats(data)
	for _, feat in featList do
		if feat.Lantern then
			info[feat.Lantern] = {
				Source = Feats.text(feat),
				Have = Feats.have(feat, stats),
				Need = feat.Need,
				Unit = Feats.unit(feat),
			}
		end
	end
	for _, entry in goalFinals(data) do
		local lantern = entry.Track.Final.Lantern
		if lantern then
			info[lantern] = { Source = goalSource(entry.Track), Have = entry.Done, Need = entry.Steps, Unit = "steps" }
		end
	end
	local starter = Config.Shop.Starter
	info[starter.Lantern] = {
		Source = "Starter Pack in the Shop",
		Have = if data.ItemRewards[starter.Name] ~= nil then 1 else 0,
		Need = 1,
		Unit = "",
	}
	for _, gift in Config.PlaytimeGifts do
		if gift.Lantern then
			info[gift.Lantern] = { Source = `Claim the {gift.Minutes}-minute playtime gift`, Have = 0, Need = 1, Unit = "" }
		end
	end
	for code, reward in Config.Codes :: any do
		if reward.Lantern then
			info[reward.Lantern] = { Source = `Redeem the code {code} (Settings)`, Have = 0, Need = 1, Unit = "" }
		end
	end
	return info
end

function TitleService.MirrorSeen(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local list = {}
	for id in data.WardrobeSeen do
		table.insert(list, id)
	end
	table.sort(list)
	player:SetAttribute("WardrobeSeen", table.concat(list, "\n"))
end

local function earnedOf(data: any): { string }
	local purifiedByArea = Curse.titles(data.Cleansed, WildLayout.CursedShrines, Config.Curse :: any)
	local purified = {}
	for _, area in areaOrder do
		if purifiedByArea[area] then
			table.insert(purified, purifiedByArea[area])
		end
	end
	local levels = {}
	for area, xp in data.Mastery do
		levels[area] = (ZoneMastery.level(xp, Config.Mastery :: any))
	end
	local starter = Config.Shop.Starter
	local fromGifts = {}
	for _, entry in giftTitles do
		if giftTitleEarned(data, entry.Title) then
			table.insert(fromGifts, entry.Title)
		end
	end
	local fromCodes = {}
	for _, title in codeTitles do
		if giftTitleEarned(data, title) then
			table.insert(fromCodes, title)
		end
	end
	return Titles.earned({
		fromCodes,
		purified,
		ZoneMastery.titles(levels, areaOrder, Config.Mastery :: any),
		Codex.titles(CodexBook, data.CodexMilestones),
		(
			CollectionGoals.finalRewards(
				Config.CollectionGoals :: any,
				if type(data.CollectionGoals) == "table" then data.CollectionGoals else {}
			)
		),
		if data.ItemRewards[starter.Name] ~= nil then { starter.RewardTitle } else {},
		fromGifts,
		-- Feats last: easy ones (Reborn, Charm Weaver) shouldn't push a bought or gifted title off
		-- "Best title".
		Feats.titles(featList, Feats.stats(data)),
	})
end

-- True if this player owns what the id names, so the Seen list only ever holds real, earned
-- items: bounded by the catalog and safe to save (no client-made strings reach the profile).
local function ownsSeenId(data: any, id: string): boolean
	if id == SEEN_OPENED then
		return true
	end
	local kind, value = string.match(id, "^(%a+):(.+)$")
	if kind == "Title" then
		return table.find(earnedOf(data), value) ~= nil
	elseif kind == "Lantern" then
		return data.Lanterns.Owned[value] ~= nil
	elseif kind == "Look" then
		return table.find(LOOK_OPTIONS, value) ~= nil
			and (data.Rebirths or 0) >= 1
			and ClientSettings.allowed("RebirthLook", value, data.Rebirths)
	end
	return false
end

local function onSeen(player: Player, ids: any)
	local data = DataService.Get(player)
	if not data or type(ids) ~= "table" then
		return
	end
	local count = 0
	for _ in data.WardrobeSeen do
		count += 1
	end
	local added = false
	for index, id in ids do
		if type(index) ~= "number" or index > SEEN_PER_CALL then
			break
		end
		if
			type(id) == "string"
			and #id <= SEEN_ID_LENGTH
			and utf8.len(id) ~= nil
			and not data.WardrobeSeen[id]
			and ownsSeenId(data, id)
		then
			if count >= SEEN_MAX then
				break
			end
			data.WardrobeSeen[id] = true
			count += 1
			added = true
		end
	end
	if added then
		TitleService.MirrorSeen(player)
		DataService.RequestSave(player)
	end
end

-- Recomputes the earned titles and the shown one (call after anything that can earn a title).
function TitleService.Refresh(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local earned = earnedOf(data)
	-- The four "<Family> Archivist" titles became one "Archivist" (Dec 14): keep a saved one worn.
	if type(data.TitleChoice) == "string" and string.find(data.TitleChoice, " Archivist$") then
		data.TitleChoice = CodexConfig.Themes.CompletionTitle
	end
	local choice = if Titles.valid(data.TitleChoice, earned) then data.TitleChoice else Titles.Auto
	player:SetAttribute("TitlesEarned", table.concat(earned, "\n"))
	player:SetAttribute("TitleChoice", choice)
	player:SetAttribute("Title", Titles.shown(choice, earned))
end

local function onSet(player: Player, choice: any)
	local data = DataService.Get(player)
	if not data or not Titles.valid(choice, earnedOf(data)) then
		return
	end
	data.TitleChoice = choice
	TitleService.Refresh(player)
	DataService.RequestSave(player)
end

-- Grants feat lanterns and refreshes titles when a feat was newly reached. Lanterns are granted
-- silently: the Wardrobe's fly-in card shows them (no toasts, Dec 5).
function TitleService.CheckFeats(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local stats = Feats.stats(data)
	local done = Feats.doneCount(featList, stats)
	if featsDone[player] == done then
		return
	end
	local first = featsDone[player] == nil
	featsDone[player] = done
	for _, id in Feats.lanterns(featList, stats) do
		LanternService.Grant(player, id, "feat", false, true)
	end
	if not first then
		TitleService.Refresh(player)
	end
end

function TitleService.Init()
	RemoteGuard.Event(SetTitle, onSet, "Settings")
	RemoteGuard.Function(GetTitles, function(player: Player)
		local data = DataService.Get(player)
		if not data then
			return nil
		end
		return catalogOf(data), lanternsOf(data)
	end, "Settings")
	RemoteGuard.Event(WardrobeSeen, onSeen, "Settings")
	DataService.OnPlayerLoaded(TitleService.Refresh)
	DataService.OnPlayerLoaded(TitleService.MirrorSeen)
	GameEvents.On("DataReset", TitleService.Refresh)
	GameEvents.On("DataReset", TitleService.MirrorSeen)
	GameEvents.On("CodexClaimed", function(player: Player)
		TitleService.Refresh(player)
	end)
	DataService.OnPlayerLoaded(TitleService.CheckFeats)
	GameEvents.On("DataReset", function(player: Player)
		featsDone[player] = nil
		TitleService.CheckFeats(player)
	end)
	for _, event in { "Discovery", "Captured", "Rebirthed" } do
		GameEvents.On(event, function(player: Player)
			TitleService.CheckFeats(player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		featsDone[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(FEAT_CHECK_SECONDS)
			for _, player in Players:GetPlayers() do
				TitleService.CheckFeats(player)
			end
		end
	end)
end

return TitleService
