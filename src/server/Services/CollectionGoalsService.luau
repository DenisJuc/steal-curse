-- Collection goals (Dec 14): advances the tracks in Config.CollectionGoals from the Codex save,
-- pays each finished step (potions only) and sends the HUD the goals to show (GoalsState remote:
-- { Goals = { CollectionGoals.Goal }, Finished = { { Text, Reward, Items, Final } }? }). Steps are saved in
-- data.CollectionGoals[trackId] = steps done, so nothing pays twice.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionGoals = require(ReplicatedStorage.Shared.CollectionGoals)
local Config = require(ReplicatedStorage.Shared.Config)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local ItemService = require(script.Parent.ItemService)
local RemoteGuard = require(script.Parent.RemoteGuard)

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

local function send(player: Player, payload: { Goals: { CollectionGoals.Goal }, Finished: any? })
	local parts = {}
	for _, goal in payload.Goals do
		table.insert(parts, `{goal.TrackId}:{goal.Step}:{goal.Have}/{goal.Goal}`)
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
	if not active(player, data) then
		send(player, { Goals = {} })
		return
	end
	local saved = savedOf(data)
	local done, finished = CollectionGoals.advance(OPTIONS, saved, RelicConfig.Relics, data.CollectionGoals)
	local paid = {}
	if #finished > 0 then
		data.CollectionGoals = done
		for _, step in finished do
			local track = trackById[step.TrackId]
			local _, _, text = CollectionGoals.measure(track, step.Step, saved, RelicConfig.Relics)
			-- Silent: the HUD card celebrates the step and names the reward itself. Past the potion
			-- stack cap too (`paid`): the step is saved as done, so a capped reward would be lost.
			local given = ItemService.Grant(player, reward(step.Final), "Collection goal", true, true)
			local names = ItemService.Describe(given)
			table.insert(paid, {
				Text = text,
				Reward = if names ~= "" then names else "potion bag full",
				Items = given,
				Final = step.Final,
			})
		end
		DataService.RequestSave(player)
	end
	send(player, {
		Goals = CollectionGoals.shown(OPTIONS, saved, RelicConfig.Relics, data.CollectionGoals),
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
