-- Home / Hub / Wild quick travel, plus "Shrine:<id>" for Cursed Shrines the player has cleansed.
-- The client only names a destination; the server picks the spot, applies the cooldown and
-- refuses while a bind or a cleansing is in progress (a capture must be walked to).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WildLayout = require(ReplicatedStorage.Shared.WildLayout)
local WorldLayout = require(ReplicatedStorage.Shared.WorldLayout)
local ZoneGates = require(ReplicatedStorage.Shared.ZoneGates)
local CurseService = require(script.Parent.CurseService)
local PlotService = require(script.Parent.PlotService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local ZoneGateService = require(script.Parent.ZoneGateService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Teleport = Remotes:WaitForChild("Teleport") :: RemoteEvent
local Notify = Remotes:WaitForChild("Notify") :: RemoteEvent

local TravelService = {}

local lastTravel: { [Player]: number } = {}

local function groundAt(x: number, z: number, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local ray = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), params)
	return if ray then ray.Position.Y else 0
end

local function destination(player: Player, character: Model, root: BasePart, where: string): (CFrame?, string?)
	if where == "Home" then
		local home = PlotService.HomeCFrame(player)
		return home, if home then nil else "You have no shrine yet."
	elseif where == "Hub" then
		local x, z = WorldLayout.fromHub(Config.Plots, Config.Travel.HubSpot[1], Config.Travel.HubSpot[2])
		local hx, hz = WorldLayout.hubPosition(Config.Plots)
		local position = Vector3.new(x, groundAt(x, z, { character }) + 4, z)
		return CFrame.lookAt(position, Vector3.new(hx, position.Y, hz)), nil
	elseif where == "Wild" then
		-- Dec 15 (Denis: "clicking wild should automatically put you in the best zone you have
		-- unlocked"): the entrance of the open zone that needs the most luck (Forest Edge for a new
		-- player), from town or from anywhere in the wild.
		local ctx = ZoneGateService.Context
		local area, band = ZoneGates.bestCell(ctx, ZoneGateService.Luck(player))
		local here = root.Position
		local hereArea, hereBand = ZoneGates.cellAt(ctx, here.X, here.Z)
		if hereArea == area and hereBand == band then
			return nil, "You are already in your best zone."
		end
		local x, z = ZoneGates.cellEntrance(ctx, area, band, Config.Travel.WildDepth)
		x, z = ZoneGateService.OpenWildNear(player, x, z)
		local position = Vector3.new(x, groundAt(x, z, { character }) + 4, z)
		local outward = Vector3.new(x * 2, position.Y, z * 2)
		return CFrame.lookAt(position, outward), nil
	elseif string.sub(where, 1, 7) == "Shrine:" then
		local id = string.sub(where, 8)
		local shrine = WildLayout.ShrineById[id]
		if not shrine or not CurseService.IsCleansed(player, id) then
			return nil, "Cleanse that shrine first."
		end
		-- In front of the shrine, on the side facing the hub.
		local sx, sz = WildLayout.shrinePosition(shrine)
		local inward = Vector3.new(-sx, 0, -sz).Unit
		local spot = Vector3.new(sx, 0, sz) + inward * (WildLayout.ShrineSize / 2 + 5)
		if not ZoneGateService.Allowed(player, spot.X, spot.Z) then
			return nil, "That shrine's zone is locked for your luck."
		end
		local position = Vector3.new(spot.X, groundAt(spot.X, spot.Z, { character }) + 4, spot.Z)
		return CFrame.lookAt(position, Vector3.new(sx, position.Y, sz)), nil
	end
	return nil, nil
end

local function onTeleport(player: Player, where: unknown)
	if type(where) ~= "string" or (where ~= "Home" and where ~= "Hub" and where ~= "Wild" and string.sub(where, 1, 7) ~= "Shrine:") then
		return
	end
	if player:GetAttribute("CleanseShrine") ~= nil then
		Notify:FireClient(player, "Finish or cancel the cleansing before traveling.", "Error")
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end
	if player:GetAttribute("BindSignalId") ~= nil then
		Notify:FireClient(player, "Finish or cancel the bind before traveling.", "Error")
		return
	end
	local now = os.clock()
	local last = lastTravel[player]
	if last and now - last < Config.Travel.CooldownSeconds then
		return
	end
	local target, reason = destination(player, character, root, where :: string)
	if not target then
		if reason then
			Notify:FireClient(player, reason, "Error")
		end
		return
	end
	lastTravel[player] = now
	player:SetAttribute("TravelReadyAt", workspace:GetServerTimeNow() + Config.Travel.CooldownSeconds)
	character:PivotTo(target)
end

function TravelService.Init()
	RemoteGuard.Event(Teleport, onTeleport, "Settings")
	Players.PlayerRemoving:Connect(function(player)
		lastTravel[player] = nil
	end)
end

return TravelService
