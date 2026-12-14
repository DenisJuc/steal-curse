-- Hub plaza (GDD 4.1): obelisk (or the imported HubTemple), stone lanterns, the spawn, a signpost
-- pointing at the three wild areas, and kiosks that open the Codex, Skills, Luck, Relics,
-- Bounties and Wardrobe menus via proximity prompts (the client opens the menu named by the prompt's OpensMenu
-- attribute).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldLayout = require(ReplicatedStorage.Shared.WorldLayout)
local BuildUtil = require(script.Parent.BuildUtil)
local MapPropConfig = require(ReplicatedStorage.Shared.MapPropConfig)
local MapProps = require(script.Parent.MapProps)

local HubBuilder = {}

local SPIRIT = Color3.fromRGB(185, 150, 245) -- spirit violet, docs/ART_STYLE.md
local WOOD = Color3.fromRGB(64, 48, 42)
local KIOSK_COLORS = {
	Codex = Color3.fromRGB(255, 205, 90),
	Skills = Color3.fromRGB(150, 120, 255),
	Luck = Color3.fromRGB(120, 235, 140),
	Relics = Color3.fromRGB(190, 130, 255),
	Bounties = Color3.fromRGB(255, 150, 90),
	Wardrobe = Color3.fromRGB(255, 170, 210),
}
-- Beside the hub spawn, out of the view from the street to the temple (Dec 11).
local SIGNPOST_AT = Vector3.new(26, 0, -25)
-- Shrine Court (Dec 11, Denis picked it; GPT 6.2 + Claude): the plaza was one dark slab with a
-- glowing disc under the temple and kiosks at the far edges. The slab stays the walking surface
-- (the street and the side paths join it at the same height); the front half is the arrival
-- court and the walks to the side paths, the back half a garden: gravel beds either side of the
-- temple holding the champion monuments' plinths, moss lawn behind, and paved bays for three
-- kiosks. The temple stands on a stone footing.
local FOOTING = { X = 17, Front = -20, Back = 17, H = 0.6 }
local MOSS = Color3.fromRGB(50, 64, 46)
local GRAVEL = Color3.fromRGB(110, 105, 109)
local STONE_EDGE = Color3.fromRGB(167, 151, 134)
-- The back garden pieces, {x0, x1, z0, z1} in hub space (each side mirrored): gravel either side
-- of the temple, moss behind the kiosk bays, behind the temple and in the front corners.
local GRAVEL_BEDS = { { 21, 55, 2, 36 } }
local MOSS_BEDS = { { 55, 95, 26, 42 }, { 74, 95, -42, -20 } }

-- Champion monument plinths (Config.Hub.Monuments): a step, a dark drum and a pale lip. Hub-space
-- height of the lip's top, where ChampionMonuments stands the relic and the statue.
local MONUMENT_STEP = { Size = 18, H = 1 }
local MONUMENT_DRUM = { Size = 12, H = 3 }
local MONUMENT_LIP = 0.4
HubBuilder.MonumentTop = 1 + MONUMENT_STEP.H + MONUMENT_DRUM.H + MONUMENT_LIP
HubBuilder.MonumentDrumHalf = MONUMENT_DRUM.Size / 2

local function buildCenter(hub: Model)
	local size = Config.Hub.PlazaSize
	local halfW, halfD = size[1] / 2, size[2] / 2
	BuildUtil.part(hub, {
		Name = "Plaza",
		Size = Vector3.new(size[1], 1, size[2]),
		CFrame = CFrame.new(0, 0.5, 0),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(92, 88, 104),
	})
	-- Dark kerb around the plaza edge.
	for _, edge in { { 0, -halfD, size[1], 1.2 }, { 0, halfD, size[1], 1.2 }, { -halfW, 0, 1.2, size[2] }, { halfW, 0, 1.2, size[2] } } do
		BuildUtil.part(hub, {
			Name = "PlazaKerb",
			Size = Vector3.new(edge[3], 0.3, edge[4]),
			CFrame = CFrame.new(edge[1], 1.15, edge[2]),
			Material = Enum.Material.Basalt,
			Color = Color3.fromRGB(44, 40, 54),
		})
	end
	-- The temple's footing (it replaced a 30-stud glowing violet disc).
	local footTop = 1 + FOOTING.H
	local footing = BuildUtil.part(hub, {
		Name = "TempleFooting",
		Size = Vector3.new(FOOTING.X * 2, FOOTING.H, FOOTING.Back - FOOTING.Front),
		CFrame = CFrame.new(0, 1 + FOOTING.H / 2, (FOOTING.Front + FOOTING.Back) / 2),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(75, 67, 87),
	})
	-- A pale stone lip on its front edge and a warm lamp at the steps (GPT 6.2: the doorway sank
	-- into the dark paving), so the way in reads from the street.
	BuildUtil.part(hub, {
		Name = "FootingLip",
		Size = Vector3.new(FOOTING.X * 2 + 0.4, FOOTING.H + 0.1, 1.2),
		CFrame = CFrame.new(0, 1 + (FOOTING.H + 0.1) / 2, FOOTING.Front + 0.4),
		Material = Enum.Material.Slate,
		Color = STONE_EDGE,
	})
	local doorway = Instance.new("Attachment")
	doorway.Name = "DoorwayLamp"
	doorway.Position = Vector3.new(0, 4, FOOTING.Front - (FOOTING.Front + FOOTING.Back) / 2 + 3)
	doorway.Parent = footing
	local doorLight = Instance.new("PointLight")
	doorLight.Color = Color3.fromRGB(255, 176, 104)
	doorLight.Range = 14
	doorLight.Brightness = 1.4
	doorLight.Shadows = false
	doorLight.Parent = doorway
	-- The back garden: raised a little above the paving, so the walks read as walks.
	local function bed(name: string, x0: number, x1: number, z0: number, z1: number, height: number, material: Enum.Material, color: Color3)
		BuildUtil.part(hub, {
			Name = name,
			Size = Vector3.new(x1 - x0, height, z1 - z0),
			CFrame = CFrame.new((x0 + x1) / 2, 1 + height / 2, (z0 + z1) / 2),
			Material = material,
			Color = color,
		})
	end
	for _, side in { -1, 1 } do
		for _, b in GRAVEL_BEDS do
			local x0, x1 = side * b[1], side * b[2]
			bed("CourtGravel", math.min(x0, x1), math.max(x0, x1), b[3], b[4], 0.2, Enum.Material.Pebble, GRAVEL)
		end
		for _, b in MOSS_BEDS do
			local x0, x1 = side * b[1], side * b[2]
			bed("CourtMoss", math.min(x0, x1), math.max(x0, x1), b[3], b[4], 0.25, Enum.Material.Grass, MOSS)
		end
	end
	-- Each gravel bed holds a champion monument's plinth (Dec 11, Denis: the beds became the
	-- leaderboards' monuments; ChampionMonuments builds the relic and the statue on top).
	for _, spot in Config.Hub.Monuments do
		local x, z = spot[1], spot[2]
		local y = 1
		for _, layer in {
			{ "MonumentStep", MONUMENT_STEP.Size, MONUMENT_STEP.H, Enum.Material.Slate, Color3.fromRGB(75, 67, 87) },
			{ "MonumentDrum", MONUMENT_DRUM.Size, MONUMENT_DRUM.H, Enum.Material.Basalt, Color3.fromRGB(44, 40, 54) },
			{ "MonumentLip", MONUMENT_DRUM.Size + 0.8, MONUMENT_LIP, Enum.Material.Slate, STONE_EDGE },
		} do
			local size, height = layer[2] :: number, layer[3] :: number
			BuildUtil.part(hub, {
				Name = layer[1] :: string,
				Size = Vector3.new(size, height, size),
				CFrame = CFrame.new(x, y + height / 2, z),
				Material = layer[4] :: Enum.Material,
				Color = layer[5] :: Color3,
			})
			y += height
		end
	end
	-- Behind the temple and the gravel beds: one strip, and the temple's back yard.
	bed("CourtMoss", -55, 55, 36, 42, 0.25, Enum.Material.Grass, MOSS)
	bed("CourtMoss", -FOOTING.X, FOOTING.X, FOOTING.Back, 36, 0.25, Enum.Material.Grass, MOSS)

	local crystalHeight = 30
	if MapProps.has("HubTemple") then
		MapProps.build(hub, "HubTemple", CFrame.new(0, footTop, 0))
		local _, templeHeight = MapPropConfig.size("HubTemple")
		crystalHeight = templeHeight + footTop + 5
	else
		BuildUtil.part(hub, {
			Name = "ObeliskBase",
			Size = Vector3.new(10, 3, 10),
			CFrame = CFrame.new(0, 2.5, 0),
			Material = Enum.Material.Slate,
			Color = Color3.fromRGB(60, 56, 72),
		})
		BuildUtil.part(hub, {
			Name = "Obelisk",
			Size = Vector3.new(5, 22, 5),
			CFrame = CFrame.new(0, 15, 0),
			Material = Enum.Material.Basalt,
			Color = Color3.fromRGB(36, 32, 48),
		})
	end
	local crystal = BuildUtil.part(hub, {
		Name = "HubCrystal",
		Size = Vector3.new(4, 6, 4),
		CFrame = CFrame.new(0, crystalHeight, 0) * CFrame.Angles(0, math.rad(45), 0),
		Material = Enum.Material.Neon,
		Color = SPIRIT,
	})
	if MapProps.has("HubTemple") then
		-- Over the pagoda the neon block read as a plain white cube floating off the spire (Dec 5
		-- audit): only its glow and the name stay, at the spire tip (the sparkles went Dec 11).
		crystal.Transparency = 1
	end
	BuildUtil.decor(crystal)
	BuildUtil.light(crystal, SPIRIT, 40, 3)
	BuildUtil.billboard(crystal, Config.GameName, 40, 5, 9, Color3.fromRGB(235, 215, 255))

	-- Lanterns around the edge: both sides, the back, and the front except the street mouth.
	local spacing = Config.Hub.LanternSpacing
	local inset = 4
	local spots = {}
	local countX = math.max(1, math.floor((size[1] - inset * 2) / spacing))
	for i = 0, countX do
		local x = -halfW + inset + i * (size[1] - inset * 2) / countX
		table.insert(spots, Vector3.new(x, 1, halfD - inset))
		if math.abs(x) > Config.Plots.Street.HalfWidth + 6 then
			table.insert(spots, Vector3.new(x, 1, -halfD + inset))
		end
	end
	local countZ = math.max(1, math.floor((size[2] - inset * 2) / spacing))
	for i = 1, countZ - 1 do
		local z = -halfD + inset + i * (size[2] - inset * 2) / countZ
		table.insert(spots, Vector3.new(-halfW + inset, 1, z))
		table.insert(spots, Vector3.new(halfW - inset, 1, z))
	end
	-- None near where a town path leaves the plaza (measured from the path's centre line where it
	-- crosses the plaza edge; the paths are 12 wide).
	local frame = HubBuilder.CFrame()
	local exits = {}
	for _, path in WorldLayout.townPaths(Config.Plots, Config.World, Config.Areas, size) do
		table.insert(exits, frame:PointToObjectSpace(Vector3.new(path[1][1], frame.Y, path[1][2])))
	end
	for index = #spots, 1, -1 do
		for _, exit in exits do
			local d = Vector3.new(spots[index].X - exit.X, 0, spots[index].Z - exit.Z).Magnitude
			if d < 9 then
				table.remove(spots, index)
				break
			end
		end
	end
	-- None in front of the leaderboard tablets (Dec 14, Denis: "take decorations in front of
	-- leaderboards out"): a lantern stood 6 studs before each one.
	for index = #spots, 1, -1 do
		for _, board in Config.Hub.Leaderboards do
			local d = Vector3.new(spots[index].X - board[1], 0, spots[index].Z - board[2]).Magnitude
			if d < 12 then
				table.remove(spots, index)
				break
			end
		end
	end
	local glow = Config.Plots.Street.LanternLight
	for _, position in spots do
		local lantern = MapProps.build(hub, "MossLantern", CFrame.lookAt(position, Vector3.new(0, 1, 0)))
		for _, descendant in if lantern then lantern:GetDescendants() else {} do
			if descendant:IsA("PointLight") then
				descendant.Range = glow.Range
				descendant.Brightness = glow.Brightness
			end
		end
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, 1.05, -22)
	spawn.Material = Enum.Material.Slate
	spawn.Color = Color3.fromRGB(80, 76, 94)
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = hub
end

local function buildKiosk(parent: Instance, kiosk: { Menu: string, Label: string, At: { number }, Face: { number }?, Prop: string? })
	local position = Vector3.new(kiosk.At[1], 0, kiosk.At[2])
	-- Front (-Z) faces the plaza's middle line, where players walk, or the kiosk's Face point.
	local face = kiosk.Face or { 0, kiosk.At[2] }
	local base = CFrame.lookAt(position + Vector3.new(0, 1, 0), Vector3.new(face[1], 1, face[2]))
	local color = KIOSK_COLORS[kiosk.Menu] or SPIRIT

	local model = Instance.new("Model")
	model.Name = kiosk.Menu .. "Kiosk"
	BuildUtil.part(model, {
		Name = "KioskFloor",
		Size = Vector3.new(8, 0.4, 6),
		CFrame = base * CFrame.new(0, 0.2, 0),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(86, 66, 56),
	})
	local counter = BuildUtil.part(model, {
		Name = "Counter",
		Size = Vector3.new(6.4, 3.4, 2.2),
		CFrame = base * CFrame.new(0, 2.1, -1.4),
		Material = Enum.Material.Wood,
		Color = WOOD,
	})
	for _, side in { -1, 1 } do
		BuildUtil.part(model, {
			Name = "KioskPost",
			Size = Vector3.new(0.6, 9, 0.6),
			CFrame = base * CFrame.new(side * 3.6, 4.9, 2.6),
			Material = Enum.Material.Wood,
			Color = WOOD,
		})
	end
	BuildUtil.part(model, {
		Name = "KioskRoof",
		Size = Vector3.new(8.6, 0.6, 6.6),
		CFrame = base * CFrame.new(0, 9.6, -0.2) * CFrame.Angles(math.rad(-10), 0, 0),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(56, 48, 66),
	})
	local sign = BuildUtil.part(model, {
		Name = "KioskSign",
		Size = Vector3.new(7, 1.6, 0.3),
		CFrame = base * CFrame.new(0, 8.2, -2.9),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(40, 32, 30),
	})
	BuildUtil.surfaceText(sign, Enum.NormalId.Front, kiosk.Label, color)
	-- Each kiosk glows in its own colour under the roof, so the plaza reads as a lit market. Dec 11
	-- (Shrine Court, GPT 6.2): the floating neon cube on each counter is gone (five identical cubes
	-- outshone the signs and props); the sign light stays.
	BuildUtil.light(sign, color, 16, 1.5).Shadows = false

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "KioskPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = kiosk.Label
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpensMenu", kiosk.Menu)
	prompt.Parent = counter

	if kiosk.Prop then
		MapProps.build(model, kiosk.Prop, base * CFrame.new(5.8, 0, -0.5))
	end
	model.Parent = parent
end

local function buildSignpost(parent: Instance, frame: CFrame)
	local model = Instance.new("Model")
	model.Name = "AreaSignpost"
	BuildUtil.part(model, {
		Name = "SignPole",
		Size = Vector3.new(0.7, 11, 0.7),
		CFrame = CFrame.new(SIGNPOST_AT + Vector3.new(0, 6.5, 0)),
		Material = Enum.Material.Wood,
		Color = WOOD,
	})
	local paths = WorldLayout.townPaths(Config.Plots, Config.World, Config.Areas, Config.Hub.PlazaSize)
	for index, district in Config.Areas do
		-- Point each arm along that area's town path (its first leg out of the plaza).
		local path = paths[district.Id]
		local target = frame:PointToObjectSpace(Vector3.new(path[2][1], 0, path[2][2]))
		local direction = (Vector3.new(target.X, 0, target.Z) - SIGNPOST_AT).Unit
		local height = 10.4 - index * 1.6
		local center = SIGNPOST_AT + direction * 3.6 + Vector3.new(0, height, 0)
		local arm = BuildUtil.part(model, {
			Name = "SignArm",
			Size = Vector3.new(0.3, 1.3, 6.4),
			CFrame = CFrame.lookAt(center, center + direction),
			Material = Enum.Material.WoodPlanks,
			Color = Color3.fromRGB(96, 74, 58),
		})
		for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
			BuildUtil.surfaceText(arm, face, district.Name, Color3.fromRGB(255, 236, 200))
		end
	end
	model.Parent = parent
end

-- Where the hub stands: the near end of Shrine Street, hub -Z pointing down the street.
function HubBuilder.CFrame(): CFrame
	local x, z, fx, fz = WorldLayout.hubFrame(Config.Plots)
	-- Raised so the plaza slab (top at 1) sits level with the smoothed town terrain (~2.2).
	local y = 1.2
	return CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(x + fx, y, z + fz))
end

function HubBuilder.Build(parent: Instance)
	local hub = Instance.new("Model")
	hub.Name = "Hub"
	local frame = HubBuilder.CFrame()
	-- Built around the origin in hub space, then moved to the street's end.
	buildCenter(hub)
	buildSignpost(hub, frame)
	for _, kiosk in Config.Hub.Kiosks do
		buildKiosk(hub, kiosk)
	end
	hub.WorldPivot = CFrame.new()
	hub:PivotTo(frame)
	hub.Parent = parent
end

return HubBuilder
