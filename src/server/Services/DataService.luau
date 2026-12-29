-- Player data on ProfileStore (session-locked, autosaves every 5 minutes, saves on leave and on
-- server shutdown). Rare finds call RequestSave, which merges requests into at most one save
-- per Config.Save.MinSecondsBetweenSaves.
--
-- Crash window: a find made after the last completed save can be lost if the Roblox server
-- crashes hard (no leave/shutdown callback). Priority saves shrink that window for rare finds
-- to roughly MinSecondsBetweenSaves; nothing can close it completely.
--
-- Displayed stats are mirrored to player attributes so the UI never needs data tables.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ProfileStore = require(ServerStorage:WaitForChild("ServerPackages"):WaitForChild("ProfileStore"))
local DataTemplate = require(script.Parent.Parent.Data.DataTemplate)
local GameEvents = require(script.Parent.GameEvents)
local Migrations = require(script.Parent.Parent.Data.Migrations)
local CarriedSaves = require(script.Parent.Parent.Data.CarriedSaves)

local DataService = {}

export type Item = DataTemplate.Item
export type Data = DataTemplate.Data

type SaveState = {
	LastRequestedAt: number,
	Pending: boolean,
}

-- Backing store for the live DataStore name. In Studio we always session through .Mock so
-- playtests never read/write production PlayerData keys — even if API Services are enabled.
local backingStore = ProfileStore.New(Config.Save.StoreName, DataTemplate.Template)
local studioIsolated = RunService:IsStudio()
local store = if studioIsolated then backingStore.Mock else backingStore
-- After a launch wipe, the testers in Data/CarriedSaves keep their playtest store (Config.Launch).
local carryName = Config.Save.CarryStoreName
local carryBacking = if carryName and carryName ~= Config.Save.StoreName
	then ProfileStore.New(carryName, DataTemplate.Template)
	else nil
local carryStore = if carryBacking then (if studioIsolated then carryBacking.Mock else carryBacking) else nil
local profiles: { [Player]: any } = {}
local saveStates: { [Player]: SaveState } = {}
local loadedCallbacks: { (Player) -> () } = {}
local leavingCallbacks: { (Player) -> () } = {}

local function profileKey(player: Player): string
	return `Player_{player.UserId}`
end

-- True for a carried tester: their save is the playtest one, not the launch store.
function DataService.IsCarried(player: Player): boolean
	return carryStore ~= nil and CarriedSaves.has(player.UserId)
end

local function runLoadedCallbacks(player: Player)
	for _, callback in loadedCallbacks do
		task.spawn(callback, player)
	end
end

-- Migrate, then fill missing fields. Newer data is left untouched (never downgraded).
function DataService.PrepareProfile(profile: any): Migrations.Outcome
	local outcome = Migrations.run(profile.Data, DataTemplate.Version)
	if outcome ~= "Newer" then
		profile:Reconcile()
	end
	return outcome
end

local function load(player: Player)
	if profiles[player] then
		return
	end
	local from = if DataService.IsCarried(player) then carryStore :: any else store
	local profile = from:StartSessionAsync(profileKey(player), {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if not profile then
		-- Another server kept the lock, the player left, or Roblox services are down.
		if player.Parent == Players then
			player:Kick("Your relic data could not be loaded. Please rejoin.")
		end
		return
	end

	if DataService.PrepareProfile(profile) == "Newer" then
		profile:EndSession()
		player:Kick("This server is running an older version of the game. Please rejoin.")
		return
	end
	profile:AddUserId(player.UserId)

	profile.OnSessionEnd:Connect(function()
		if profiles[player] == profile then
			profiles[player] = nil
			saveStates[player] = nil
			player:Kick("Your relic data was opened on another server. Please rejoin.")
		end
	end)
	profile.OnAfterSave:Connect(function()
		if player.Parent == Players then
			player:SetAttribute("LastSavedAt", workspace:GetServerTimeNow())
		end
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	-- Studio video setup (Config.Debug.ShowcaseStart): a veteran-looking save before anything reads
	-- it, so no intro, no tutorial and no unlock banners (DebugCommands /showcase does the rest).
	if studioIsolated and Config.Debug.ShowcaseStart then
		local data = profile.Data
		data.IntroDone = true
		data.TotalScans = math.max(data.TotalScans or 0, 100)
		data.BeginnerLuck = { Rolls = 10, Done = true }
		data.Settings.AutoRoll = false
		data.Settings.Client.Hints = "Off"
		data.Settings.Client.AfkReports = "Off"
		data.Settings.Client.PotionTip = "Seen"
		data.Settings.Client.EquipTip = "Seen"
		data.Settings.Client.SpendTip = "Seen"
	end
	profiles[player] = profile
	saveStates[player] = { LastRequestedAt = -math.huge, Pending = false }
	DataService.MirrorAttributes(player)
	runLoadedCallbacks(player)
end

local function release(player: Player)
	local profile = profiles[player]
	if profile then
		-- Each runs up to its first yield before the save is gone (see OnPlayerLeaving).
		for _, callback in leavingCallbacks do
			task.spawn(callback, player)
		end
	end
	profiles[player] = nil
	saveStates[player] = nil
	if profile then
		profile:EndSession()
	end
end

function DataService.Init()
	if studioIsolated then
		print(
			`[DataService] Studio isolated ProfileStore.Mock — store="{Config.Save.StoreName}" (mock only; never touches production DataStores). ProfileStore API warnings about unavailable services are expected/safe.`
		)
	else
		print(`[DataService] Live ProfileStore — store="{Config.Save.StoreName}"`)
	end
	if carryStore then
		print(`[DataService] carried testers keep store="{carryName}"`)
	end
	Players.PlayerAdded:Connect(load)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
end

function DataService.Get(player: Player): Data?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

-- The live ProfileStore profile (ShopService waits on its saves for developer products).
function DataService.GetProfile(player: Player): any
	return profiles[player]
end

function DataService.IsLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

function DataService.Increment(player: Player, key: string, amount: number)
	local data = DataService.Get(player) :: any
	if not data then
		return
	end
	data[key] += amount
	DataService.MirrorAttributes(player)
end

-- Relics in the backpack: everything held except the ones on pedestals (those don't use slots).
-- `player` decides whether the Golden Pedestal counts (only with its pass, GamePassService's
-- "PassGoldenPedestal" attribute): before the pass check finishes its relic is in the backpack.
function DataService.BackpackCount(data: any, player: Player?): number
	local held = {}
	for _, item in data.Inventory do
		held[item.Uid] = true
	end
	local onPedestals = 0
	local all = table.clone(data.Pedestals)
	if type(data.GoldenPedestal) == "table" and player and player:GetAttribute("PassGoldenPedestal") == true then
		table.insert(all, data.GoldenPedestal)
	end
	for _, pedestal in all do
		if pedestal.Uid and held[pedestal.Uid] then
			onPedestals += 1
			-- Stacked copies sit on the pedestal too (only counted with a displayed relic).
			for _, uid in if type(pedestal.Stack) == "table" then pedestal.Stack else {} do
				if held[uid] and uid ~= pedestal.Uid then
					held[uid] = nil
					onPedestals += 1
				end
			end
		end
	end
	return #data.Inventory - onPedestals
end

function DataService.MirrorAttributes(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local discovered = 0
	for _ in data.Discovered do
		discovered += 1
	end
	player:SetAttribute("TotalScans", data.TotalScans)
	player:SetAttribute("TotalCaptures", data.TotalCaptures)
	player:SetAttribute("InventoryCount", DataService.BackpackCount(data, player))
	player:SetAttribute("DiscoveredCount", discovered)
end

-- Runs for players already loaded, then for every future load.
function DataService.OnPlayerLoaded(callback: (Player) -> ())
	table.insert(loadedCallbacks, callback)
	for player in profiles do
		task.spawn(callback, player)
	end
end

-- Runs as a player leaves, while their save can still be read (Dec 29: handlers that listened to
-- PlayerRemoving themselves ran after the save was released, so no comeback reminder was ever
-- queued and the last leaderboard score was lost). Read the save before the first yield; changes
-- made here are not guaranteed to be saved.
function DataService.OnPlayerLeaving(callback: (Player) -> ())
	table.insert(leavingCallbacks, callback)
end

-- Asks for a save soon. Requests inside the throttle window merge into one save at its end.
function DataService.RequestSave(player: Player)
	local profile = profiles[player]
	local state = saveStates[player]
	if not profile or not state or state.Pending then
		return
	end
	local delaySeconds = state.LastRequestedAt + Config.Save.MinSecondsBetweenSaves - os.clock()
	state.Pending = true
	task.delay(math.max(0, delaySeconds), function()
		state.Pending = false
		if profiles[player] ~= profile or not profile:IsActive() then
			return
		end
		state.LastRequestedAt = os.clock()
		profile:Save()
	end)
end

function DataService.IsSavePending(player: Player): boolean
	local state = saveStates[player]
	return state ~= nil and state.Pending
end

-- "Access" = real DataStores. Anything else = ProfileStore mock (nothing persists after Stop).
function DataService.GetStoreState(): string
	return ProfileStore.DataStoreState
end

-- Exposes the backing ProfileStore. PersistenceTests use .Mock explicitly.
-- Runtime sessions in Studio already go through backingStore.Mock (see `store` above).
function DataService.GetStore(): any
	return backingStore
end

function DataService.IsStudioIsolated(): boolean
	return studioIsolated
end

function DataService.Wipe(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Data = DataTemplate.fresh()
	DataService.MirrorAttributes(player)
	DataService.RequestSave(player)
	GameEvents.Fire("DataReset", player)
end

return DataService
