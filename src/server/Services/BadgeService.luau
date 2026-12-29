-- Awards Roblox badges (shared/Badges decides which are earned). Does nothing for a badge whose
-- Config.Badges id is still 0, so it is safe to ship before the badges exist. Checks on join and
-- after finds, captures, Codex claims, Rebirths, Showcase unlocks and hunt streak changes.
-- Awarded badges are remembered per session only, so Roblox is asked at most once per badge per
-- session. Owned badges are looked up first: awarding one again fails with an error, and that was
-- 224 of the 259 lines in the live error report of Dec 29.

local BadgeServiceRoblox = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Badges = require(ReplicatedStorage.Shared.Badges)
local Config = require(ReplicatedStorage.Shared.Config)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)

local BadgeService = {}

local context: Badges.Context = {
	tierOf = function(id: string): string?
		local relic = RelicConfig.ById[id]
		return relic and relic.Tier
	end,
	rankOf = RarityConfig.IndexById,
}

local awarded: { [Player]: { [string]: boolean } } = {}
local bestStreak: { [Player]: number } = {}

local function anyIds(): boolean
	for _, id in Config.Badges do
		if type(id) == "number" and id > 0 then
			return true
		end
	end
	return false
end

-- Marked awarded before the call so overlapping checks don't award twice; unmarked on failure.
local function award(player: Player, key: string)
	local id = (Config.Badges :: any)[key]
	local marks = awarded[player]
	if not marks then
		return
	end
	marks[key] = true
	local ok, result = pcall(function()
		return BadgeServiceRoblox:UserHasBadgeAsync(player.UserId, id) or BadgeServiceRoblox:AwardBadge(player.UserId, id)
	end)
	if not ok then
		if RunService:IsStudio() then
			-- Studio cannot award badges; say so once and leave it marked.
			warn(`[BadgeService] {key} ({id}) not awarded: {result}`)
		else
			-- A Roblox hiccup: try again at the next check.
			marks[key] = nil
		end
	end
end

-- Awards every earned badge not awarded yet this session.
function BadgeService.Check(player: Player)
	if not anyIds() or player.Parent ~= Players then
		return
	end
	awarded[player] = awarded[player] or {}
	local data = DataService.Get(player)
	if not data then
		return
	end
	local state: Badges.State = {
		Discovered = data.Discovered,
		Rebirths = data.Rebirths,
		ShowcasesOwned = data.Showcases.Owned,
		BestStreak = bestStreak[player] or 0,
	}
	for _, key in Badges.toAward(Badges.earned(state, context), Config.Badges :: any, awarded[player]) do
		-- task.spawn runs award up to its first yield, so the mark is set before the next check.
		task.spawn(award, player, key)
	end
end

local function track(player: Player)
	awarded[player] = {}
	bestStreak[player] = 0
	player:GetAttributeChangedSignal("HuntStreak"):Connect(function()
		local value = player:GetAttribute("HuntStreak")
		if type(value) == "number" and value > (bestStreak[player] or 0) then
			bestStreak[player] = value
			BadgeService.Check(player)
		end
	end)
end

function BadgeService.Init()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		awarded[player] = nil
		bestStreak[player] = nil
	end)
	DataService.OnPlayerLoaded(BadgeService.Check)
	for _, event in { "Discovery", "Captured", "CodexChanged", "Rebirthed", "ShowcaseGranted" } do
		GameEvents.On(event, function(player: Player)
			BadgeService.Check(player)
		end)
	end
end

return BadgeService
