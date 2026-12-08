-- Tester notes (Config.Feedback): the client's Notes box calls SendFeedback(category, text, device).
-- Each note is saved as its own entry in the TesterFeedback data store, keyed
-- "<unix time>_<userId>_<n>" so they list in order, with who sent it, where they stood and their
-- progress, so a note like "this is confusing" can be placed. Only the developer reads them
-- (Creator Hub > Data Stores, or tools/fetch_feedback.py); they are never shown to other players.
-- Studio: printed to the output and kept in ServerStorage.TesterFeedback, not saved.
--   SendFeedback(category, text, device) -> { Ok, Status, Text }
--   Status: "Sent", "Empty", "TooFast", "Limit", "Off", "Failed"

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldLayout = require(ReplicatedStorage.Shared.WorldLayout)
local DataService = require(script.Parent.DataService)
local RemoteGuard = require(script.Parent.RemoteGuard)

local SendFeedback = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SendFeedback") :: RemoteFunction

local FeedbackService = {}

local options = Config.Feedback
local isStudio = RunService:IsStudio()
local store: DataStore? = nil

local sent: { [Player]: number } = {}
local lastAt: { [Player]: number } = {}

type Answer = { Ok: boolean, Status: string, Text: string }

local function answer(ok: boolean, status: string, text: string): Answer
	return { Ok = ok, Status = status, Text = text }
end

local function round(value: number, places: number): number
	local factor = 10 ^ places
	return math.floor(value * factor + 0.5) / factor
end

-- Where the player is and how far they've got.
local function context(player: Player): { [string]: any }
	local info: { [string]: any } = {}
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local p = root.Position
		info.Position = `{math.floor(p.X)}, {math.floor(p.Y)}, {math.floor(p.Z)}`
		info.InWild = WorldLayout.inWild(Config.World, p.X, p.Z)
		if info.InWild then
			info.Area = WorldLayout.areaAt(Config.Areas, Config.World, p.X, p.Z)
		end
	end
	local data = DataService.Get(player)
	if data then
		local discovered = 0
		for _ in data.Discovered do
			discovered += 1
		end
		info.Rebirths = data.Rebirths
		info.CE = math.floor(data.CE)
		info.Rolls = data.TotalScans
		info.Captures = data.TotalCaptures
		info.Discovered = discovered
		info.IntroDone = data.IntroDone
		info.PlaytimeTodayMin = math.floor((data.Playtime.Seconds or 0) / 60)
	end
	local luck = player:GetAttribute("FullLuck")
	if type(luck) == "number" then
		info.Luck = round(luck, 2)
	end
	info.SessionMin = math.floor((os.clock() - (player:GetAttribute("JoinedClock") or os.clock())) / 60)
	return info
end

-- The client's own report of its screen: touch or not, and the viewport size. Only short plain values.
local function deviceOf(raw: unknown): { [string]: any }
	local device: { [string]: any } = {}
	if type(raw) ~= "table" then
		return device
	end
	local tbl = raw :: { [any]: any }
	if type(tbl.Touch) == "boolean" then
		device.Touch = tbl.Touch
	end
	if type(tbl.Keyboard) == "boolean" then
		device.Keyboard = tbl.Keyboard
	end
	if type(tbl.ViewportX) == "number" and type(tbl.ViewportY) == "number" then
		device.Viewport = `{math.floor(math.clamp(tbl.ViewportX, 0, 10000))}x{math.floor(math.clamp(tbl.ViewportY, 0, 10000))}`
	end
	return device
end

local function send(player: Player, rawCategory: unknown, rawText: unknown, rawDevice: unknown): Answer
	if not options.Enabled then
		return answer(false, "Off", "Notes are off")
	end
	if type(rawText) ~= "string" then
		return answer(false, "Empty", "Write a note first")
	end
	local text = string.sub(rawText, 1, options.MaxChars)
	text = string.gsub(string.gsub(text, "^%s+", ""), "%s+$", "")
	if text == "" or not utf8.len(text) then
		return answer(false, "Empty", "Write a note first")
	end
	local category = "Other"
	if type(rawCategory) == "string" and table.find(options.Categories, rawCategory) then
		category = rawCategory
	end
	local now = os.clock()
	if lastAt[player] and now - lastAt[player] < options.CooldownSeconds then
		return answer(false, "TooFast", "Wait a moment")
	end
	local count = (sent[player] or 0) + 1
	if count > options.MaxPerSession then
		return answer(false, "Limit", "That's plenty, thanks!")
	end
	lastAt[player] = now

	local entry = {
		UserId = player.UserId,
		Name = player.Name,
		DisplayName = player.DisplayName,
		Category = category,
		Text = text,
		Time = os.time(),
		PlaceVersion = game.PlaceVersion,
		Server = game.JobId,
		Context = context(player),
		Device = deviceOf(rawDevice),
	}
	local key = `{entry.Time}_{player.UserId}_{count}`

	if isStudio then
		local folder = ServerStorage:FindFirstChild("TesterFeedback")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "TesterFeedback"
			folder.Parent = ServerStorage
		end
		local value = Instance.new("StringValue")
		value.Name = key
		value.Value = HttpService:JSONEncode(entry)
		value.Parent = folder
		print(`[Feedback] {player.Name} ({category}): {text}`)
	else
		local target = store
		if not target then
			return answer(false, "Failed", "Couldn't send, try again")
		end
		local ok, err = pcall(function()
			target:SetAsync(key, entry, { player.UserId })
		end)
		if not ok then
			lastAt[player] = nil
			warn(`[Feedback] save failed for {player.Name}: {err}`)
			return answer(false, "Failed", "Couldn't send, try again")
		end
	end
	sent[player] = count
	return answer(true, "Sent", "Sent, thanks!")
end

function FeedbackService.Init()
	-- Off for the public launch: no remote handler and no data store, so nothing can write notes.
	if not options.Enabled then
		return
	end
	if not isStudio then
		local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, options.StoreName)
		if ok then
			store = result
		else
			warn(`[Feedback] no data store: {result}`)
		end
	end
	RemoteGuard.Function(SendFeedback, send, "Feedback")
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("JoinedClock", os.clock())
	end)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("JoinedClock") == nil then
			player:SetAttribute("JoinedClock", os.clock())
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		sent[player] = nil
		lastAt[player] = nil
	end)
end

return FeedbackService
