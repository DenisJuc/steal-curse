-- Collection goals (Dec 14): advances the tracks in Config.CollectionGoals from the Codex save,
-- pays each finished step (potions) and sends the HUD the goals to show (GoalsState remote:
-- { Goals = { CollectionGoals.Goal }, All = { CollectionGoals.Status }, Locked = boolean,
-- Finished = { { Text, Reward, Extra?, Items, Final } }? }). Steps are saved in
-- data.CollectionGoals[trackId] = steps done, so nothing pays twice.
-- Dec 15 (Codex Goals tab): All carries every track for the Codex; finishing a whole track also
-- gives its Final title (TitleService reads the steps done) or lantern colour (granted here, and
-- again on load for a track finished before the lantern existed).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionGoals = require(ReplicatedStorage.Shared.CollectionGoals)
local Config = require(ReplicatedStorage.Shared.Config)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local ItemService = require(script.Parent.ItemService)
local LanternService = require(script.Parent.LanternService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local TitleService = require(script.Parent.TitleService)

local GoalsState = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GoalsState") :: RemoteEvent

local CollectionGoalsService = {}

local OPTIONS = Config.CollectionGoals
local trackById: { [string]: any } = {}
for _, track in OPTIONS.Tracks do
	trackById[track.Id] = track
end
local rng = Random.new()
local pending: { [Player]: boolean } = {}
-- Last goals sent per player: rolls fire Discovery every second, the HUD only needs changes.
local lastSent: { [Player]: string } = {}

local function send(player: Player, payload: { Goals: { CollectionGoals.Goal }, All: { CollectionGoals.Status }, Locked: boolean, Finished: any? })
	local parts = { if payload.Locked then "locked" else "open" }
	for _, goal in payload.Goals do
		table.insert(parts, `{goal.TrackId}:{goal.Step}:{goal.Have}/{goal.Goal}`)
	end
	for _, status in payload.All do
		table.insert(parts, `{status.TrackId}={status.Done}:{status.Have}/{status.Goal}`)
	end
	local key = table.concat(parts, ",")
	if payload.Finished == nil and lastSent[player] == key then
		return
	end
	lastSent[player] = key
	GoalsState:FireClient(player, payload)
end

local function savedOf(data: any): CollectionGoals.Saved
	return { Discovered = data.Discovered, CodexSizes = data.CodexSizes, CodexMutations = data.CodexMutations }
end

local function reward(final: boolean): { [string]: number }
	local spec = if final then OPTIONS.Rewards.Final else OPTIONS.Rewards.Step
	local potions: { [string]: number } = if spec.Potions then table.clone(spec.Potions) else {}
	if spec.Potion then
		local list = Config.Bounties.Potions
		local id = list[rng:NextInteger(1, #list)]
		potions[id] = (potions[id] or 0) + 1
	end
	return potions
end

local function active(player: Player, data: any): boolean
	return OPTIONS.Enabled and (data.Rebirths or 0) >= OPTIONS.MinRebirths and player.Parent ~= nil
end

function CollectionGoalsService.Evaluate(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	if type(data.CollectionGoals) ~= "table" then
		data.CollectionGoals = {}
	end
	local saved = savedOf(data)
	if not active(player, data) then
		-- The Codex still lists the tracks (greyed, "from Rebirth N"); nothing advances or pays.
		send(player, {
			Goals = {},
			All = CollectionGoals.statuses(OPTIONS, saved, RelicConfig.Relics, data.CollectionGoals),
			Locked = true,
		})
		return
	end
	local done, finished = CollectionGoals.advance(OPTIONS, saved, RelicConfig.Relics, data.CollectionGoals)
	local paid = {}
	local newTitle = false
	if #finished > 0 then
		data.CollectionGoals = done
		for _, step in finished do
			local track = trackById[step.TrackId]
			local _, _, text = CollectionGoals.measure(track, step.Step, saved, RelicConfig.Relics)
			-- Silent: the HUD card celebrates the step and names the reward itself. Past the potion
			-- stack cap too (`paid`): the step is saved as done, so a capped reward would be lost.
			local given = ItemService.Grant(player, reward(step.Final), "Collection goal", true, true)
			local names = ItemService.Describe(given)
			local extras = {}
			local final = step.Final and track.Final
			if final and final.Title then
				newTitle = true
				table.insert(extras, `the {final.Title} title`)
			end
			if final and final.Lantern then
				table.insert(extras, `the {LanternService.NameOf(final.Lantern)} lantern`)
			end
			local parts = {}
			if names ~= "" then
				table.insert(parts, names)
			elseif #extras == 0 then
				table.insert(parts, "potion bag full")
			end
			for _, extra in extras do
				table.insert(parts, extra)
			end
			table.insert(paid, {
				Text = text,
				Reward = table.concat(parts, ", "),
				-- The end reward alone (the card shows the potions as icons beside it).
				Extra = if #extras > 0 then table.concat(extras, ", ") else nil,
				Items = given,
				Final = step.Final,
			})
		end
		DataService.RequestSave(player)
	end
	-- Lanterns of finished tracks (silent: the card names it, or it was finished before this update).
	local _, lanterns = CollectionGoals.finalRewards(OPTIONS, data.CollectionGoals)
	for _, id in lanterns do
		LanternService.Grant(player, id, "Collection goal", false, true)
	end
	if newTitle then
		TitleService.Refresh(player)
	end
	send(player, {
		Goals = CollectionGoals.shown(OPTIONS, saved, RelicConfig.Relics, data.CollectionGoals),
		All = CollectionGoals.statuses(OPTIONS, saved, RelicConfig.Relics, data.CollectionGoals),
		Locked = false,
		Finished = if #paid > 0 then paid else nil,
	})
end

-- Many finds can land in one frame (bulk rolls): evaluate once after them.
local function queue(player: Player)
	if pending[player] then
		return
	end
	pending[player] = true
	task.delay(0.5, function()
		pending[player] = nil
		if player.Parent then
			CollectionGoalsService.Evaluate(player)
		end
	end)
end

function CollectionGoalsService.Init()
	DataService.OnPlayerLoaded(queue)
	-- The HUD asks once it listens (the first send can land before the client is ready).
	RemoteGuard.Event(GoalsState, function(player: Player)
		lastSent[player] = nil
		queue(player)
	end, "Settings")
	for _, event in { "Discovery", "Rebirthed", "DataReset", "CodexChanged" } do
		GameEvents.On(event, function(player: Player)
			if typeof(player) == "Instance" and player:IsA("Player") then
				queue(player)
			end
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		lastSent[player] = nil
	end)
end

return CollectionGoalsService
