-- Zone luck gates, this player's view (ZoneGateService is the authority). Every border between an
-- open and a locked cell (ZoneGates.borders for the replicated "GateLuck") gets a glowing seal line
-- on the ground and big "NEEDS xN LUCK" signs, built only on this client, so other players see
-- their own gates. When gate luck opens a cell its line flashes and sinks away and one banner says
-- the new zone (ZoneUnlockBanner; none on join). The server's push-back message shows here.
-- Each line also raises a seal wall: a shimmering, solid barrier (local to this player, so it only
-- stops the players it applies to) that you walk into instead of being teleported back. Bumping it
-- says what it needs. The server's push-back stays as the authority (spawns, teleports, exploits);
-- with the wall in place a player walking normally never reaches it. The wall only shows when you
-- are near it (fadeWalls); far off you see the seal line and the signs.
-- Dec 10 (Denis + GPT 6.2 map review: the red see-through panels folded over the ground "look
-- broken", and the neon ground lines showed on the horizon from town): the wall is invisible now and
-- a shrine barrier marks it instead, wooden posts with a straw rope and paper seals (shimenawa and
-- shide) and faint red sparks rising from the rope when you are near. The ground lines fade out with
-- distance (LINE_NEAR..LINE_FAR) so the town no longer sees them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local WorldLayout = require(ReplicatedStorage.Shared.WorldLayout)
local ZoneGates = require(ReplicatedStorage.Shared.ZoneGates)
local ZoneUnlockBanner = require(script.Parent.Parent.UI.ZoneUnlockBanner)
local GroundGuide = require(script.Parent.GroundGuide)
local Toasts = require(script.Parent.Parent.UI.Toasts)

local ZoneGateView = {}

local GATES = Config.ZoneGates
local CONTEXT: ZoneGates.Context = {
	Areas = Config.Areas,
	World = Config.World,
	Bands = Config.HuntStreak,
	Gates = GATES,
}
local SEGMENT = 10
local SIGN_EVERY = 110
local LINE_COLOR = Color3.fromRGB(GATES.LineColor[1], GATES.LineColor[2], GATES.LineColor[3])
local BAND_NAMES = { Edge = "Edge", Deep = "Deep", Heart = "Heart" }
-- Seal wall: height above the line, depth below it (so dips in the ground leave no gap under it),
-- and thickness. Taller than a jump.
local WALL_HEIGHT = 14
local WALL_DEPTH = 6
local WALL_THICKNESS = 1
-- Shrine barrier along a locked line: a post every POST_EVERY points (SEGMENT studs apart), the
-- rope at ROPE_HEIGHT between them, one paper seal hanging from each span.
local POST_EVERY = 3
local POST_HEIGHT = 6.5
local ROPE_HEIGHT = 5
local WOOD = Color3.fromRGB(96, 60, 42)
local ROPE = Color3.fromRGB(238, 214, 150)
local PAPER = Color3.fromRGB(246, 242, 232)
-- Ground lines (locked red and opened green) fade out between these distances from you.
local LINE_NEAR = 90
local LINE_FAR = 140
-- The barrier's red sparks run within WALL_FAR studs of you; the wall always blocks.
local WALL_FAR = 44
-- Dec 8 (Denis): an opened gate leaves a light green line and a faint green sheet (no collision), so
-- you can still see where the better-luck zones start. The sheet shows within OPEN_FAR studs.
local OPEN_COLOR = Color3.fromRGB(150, 235, 140)
local OPEN_HEIGHT = 7
local OPEN_SHEET_TRANSPARENCY = 0.88
local OPEN_NEAR = 40
local OPEN_FAR = 70
-- Gone when the camera is this close to a sheet, back by OPEN_CLOSE_FULL: looking through one
-- up close tinted the whole screen green (Dec 8 test).
local OPEN_CLOSE_GONE = 5
local OPEN_CLOSE_FULL = 16
-- Seconds between "needs xN LUCK" messages from bumping a wall.
local BUMP_GAP = Config.ZoneGates.MessageGap

local areaNames: { [string]: string } = {}
for _, area in Config.Areas do
	areaNames[area.Id] = area.Name
end

local function keyOf(border: ZoneGates.Border): string
	return `{border.Kind}:{border.Area}:{border.Band}:{math.floor((border.Radius or border.Angle or 0) * 10)}`
end

-- The ground only: terrain and the paving (Dec 10: lines used to climb up trees and landmarks).
local groundList: { Instance }? = nil
local function groundY(x: number, z: number, _folder: Instance): number
	-- Cached once the paving exists (GPT 6.2 review: a snapshot taken before the server built the
	-- map would leave the gates at terrain height for the whole session).
	local list = groundList
	if not list then
		local found: { Instance } = { workspace.Terrain }
		local map = workspace:FindFirstChild("Map")
		for _, part in if map then map:GetDescendants() else {} do
			if part:IsA("BasePart") and string.find(part.Name, "^Pave") then
				table.insert(found, part)
			end
		end
		if #found > 1 then
			groundList = found
		end
		list = found
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = list
	params.IgnoreWater = false
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	return if hit then hit.Position.Y else 0
end

local lastBump = 0

-- Every rope span with its sparks, switched on near you (pruned once destroyed).
type WallSegment = { Rope: BasePart, Sparks: ParticleEmitter, Middle: Vector3 }
local segments: { WallSegment } = {}
-- Every ground line part with its base transparency, faded by distance.
type GroundLine = { Part: BasePart, Base: number, Middle: Vector3 }
local groundLines: { GroundLine } = {}
-- Green sheets of opened gates, faded by distance like the walls.
type OpenSheet = { Sheet: BasePart, Middle: Vector3, A: Vector3, B: Vector3 }
local openSheets: { OpenSheet } = {}

-- Bumping a wall says what the zone needs (the server's message only comes on a push-back).
local function bumped(border: ZoneGates.Border)
	local now = os.clock()
	if now - lastBump < BUMP_GAP then
		return
	end
	lastBump = now
	local luck = Players.LocalPlayer:GetAttribute("GateLuck")
	local have = if type(luck) == "number" then ` (you: x{Format.numberDown(luck)})` else ""
	Toasts.Show(
		`{areaNames[border.Area] or border.Area} {BAND_NAMES[border.Band]} needs x{Format.numberUp(border.Required)} LUCK{have}`,
		"Error"
	)
end

local function wallPart(a: Vector3, b: Vector3, border: ZoneGates.Border, parent: Instance)
	local length = (b - a).Magnitude
	local wall = Instance.new("Part")
	wall.Name = "SealWall"
	wall.Anchored = true
	wall.CanCollide = true
	-- Not queryable: the camera, ground raycasts and VFX placement look straight through it.
	wall.CanQuery = false
	wall.CanTouch = true
	wall.CastShadow = false
	wall.Material = Enum.Material.ForceField
	wall.Color = LINE_COLOR
	wall.Transparency = 0
	-- Long enough to overlap its neighbours so corners leave no gap.
	wall.Size = Vector3.new(WALL_THICKNESS, WALL_HEIGHT + WALL_DEPTH, length + 1.5)
	wall.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, (WALL_HEIGHT - WALL_DEPTH) / 2, 0)
	wall.Touched:Connect(function(hit)
		local character = Players.LocalPlayer.Character
		if character and hit:IsDescendantOf(character) then
			bumped(border)
		end
	end)
	-- Invisible: the shrine barrier (barrier) is what you see.
	wall.Transparency = 1
	wall.Parent = parent
end

local function plainPart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

-- A wooden post with a dark cap, standing on the ground at `at`.
local function post(at: Vector3, parent: Instance)
	plainPart("BarrierPost", Vector3.new(0.9, POST_HEIGHT, 0.9), CFrame.new(at + Vector3.new(0, POST_HEIGHT / 2 - 0.3, 0)), WOOD, Enum.Material.Wood, parent)
	plainPart("BarrierCap", Vector3.new(1.3, 0.35, 1.3), CFrame.new(at + Vector3.new(0, POST_HEIGHT - 0.3, 0)), Color3.fromRGB(40, 26, 22), Enum.Material.Wood, parent)
end

-- Straw rope from post top `a` to `b` (rope height), a zig-zag paper seal hanging from its middle,
-- and red sparks that rise from the rope near you (fadeWalls).
local function ropeSpan(a: Vector3, b: Vector3, parent: Instance)
	local ropeA, ropeB = a + Vector3.new(0, ROPE_HEIGHT, 0), b + Vector3.new(0, ROPE_HEIGHT, 0)
	local length = (ropeB - ropeA).Magnitude
	local rope = plainPart(
		"BarrierRope",
		Vector3.new(length + 0.6, 0.55, 0.55),
		CFrame.lookAt((ropeA + ropeB) / 2, ropeB) * CFrame.Angles(0, math.rad(90), 0),
		ROPE,
		Enum.Material.Fabric,
		parent
	)
	rope.Shape = Enum.PartType.Cylinder
	local middle = (ropeA + ropeB) / 2
	local facing = CFrame.lookAt(middle, ropeB)
	-- Shide: two paper strips stepping down, then a seal slip with a red stamp.
	plainPart("Shide", Vector3.new(0.06, 0.9, 0.55), facing * CFrame.new(0, -0.7, -0.15), PAPER, Enum.Material.SmoothPlastic, parent)
	plainPart("Shide", Vector3.new(0.06, 0.9, 0.55), facing * CFrame.new(0, -1.45, 0.15), PAPER, Enum.Material.SmoothPlastic, parent)
	local slip = plainPart("Ofuda", Vector3.new(0.06, 1.5, 0.6), facing * CFrame.new(0, -2.55, -0.1), PAPER, Enum.Material.SmoothPlastic, parent)
	plainPart("OfudaStamp", Vector3.new(0.08, 0.35, 0.35), slip.CFrame * CFrame.new(0, 0.2, 0), LINE_COLOR, Enum.Material.SmoothPlastic, parent)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "SealSparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 120, 95), LINE_COLOR)
	sparks.LightEmission = 0.8
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	sparks.Lifetime = NumberRange.new(1.2, 2)
	sparks.Speed = NumberRange.new(0.6, 1.4)
	sparks.SpreadAngle = Vector2.new(10, 10)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Acceleration = Vector3.new(0, 1.2, 0)
	sparks.Rate = 3
	sparks.Enabled = false
	sparks.Parent = rope
	table.insert(segments, { Rope = rope, Sparks = sparks, Middle = middle })
end

-- Ground-plane distance from `point` to the segment a-b.
local function flatDistanceToSegment(point: Vector3, a: Vector3, b: Vector3): number
	local p = Vector2.new(point.X, point.Z)
	local u = Vector2.new(a.X, a.Z)
	local v = Vector2.new(b.X, b.Z)
	local along = v - u
	local lengthSq = along:Dot(along)
	local t = if lengthSq > 0 then math.clamp((p - u):Dot(along) / lengthSq, 0, 1) else 0
	return (p - (u + along * t)).Magnitude
end

-- Sparks on the rope spans near you, ground lines faded by distance, open sheets faded.
local function fadeWalls()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local at = if root and root:IsA("BasePart") then root.Position else nil
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	for index = #segments, 1, -1 do
		local segment = segments[index]
		if not segment.Rope.Parent or segment.Rope.Transparency > 0 then
			-- Destroyed, or dissolving.
			table.remove(segments, index)
			continue
		end
		local near = false
		if at then
			near = Vector2.new(at.X - segment.Middle.X, at.Z - segment.Middle.Z).Magnitude < WALL_FAR
		end
		if segment.Sparks.Enabled ~= near then
			segment.Sparks.Enabled = near
		end
	end
	for index = #groundLines, 1, -1 do
		local line = groundLines[index]
		if not line.Part.Parent or line.Part.CanTouch then
			-- Destroyed, or dissolving (dissolve marks it).
			table.remove(groundLines, index)
			continue
		end
		local hidden = 1
		if at then
			local d = Vector2.new(at.X - line.Middle.X, at.Z - line.Middle.Z).Magnitude
			hidden = math.clamp((d - LINE_NEAR) / (LINE_FAR - LINE_NEAR), 0, 1)
		end
		local transparency = line.Base + (1 - line.Base) * hidden
		if line.Part.Transparency ~= transparency then
			line.Part.Transparency = transparency
		end
	end
	for index = #openSheets, 1, -1 do
		local entry = openSheets[index]
		if not entry.Sheet.Parent then
			table.remove(openSheets, index)
			continue
		end
		local hidden = 1
		if at then
			local d = Vector2.new(at.X - entry.Middle.X, at.Z - entry.Middle.Z).Magnitude
			hidden = math.clamp((d - OPEN_NEAR) / (OPEN_FAR - OPEN_NEAR), 0, 1)
		end
		if eye then
			local close = flatDistanceToSegment(eye, entry.A, entry.B)
			local near = 1 - math.clamp((close - OPEN_CLOSE_GONE) / (OPEN_CLOSE_FULL - OPEN_CLOSE_GONE), 0, 1)
			hidden = math.max(hidden, near)
		end
		local transparency = OPEN_SHEET_TRANSPARENCY + (1 - OPEN_SHEET_TRANSPARENCY) * hidden
		if entry.Sheet.Transparency ~= transparency then
			entry.Sheet.Transparency = transparency
		end
	end
end

local function segmentPart(a: Vector3, b: Vector3, parent: Instance, color: Color3?)
	local part = Instance.new("Part")
	part.Name = "SealLine"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color or LINE_COLOR
	part.Transparency = if color then 0.3 else 0.15
	local length = (b - a).Magnitude
	part.Size = Vector3.new(0.6, 0.35, length + 0.4)
	part.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 0.15, 0)
	table.insert(groundLines, { Part = part, Base = part.Transparency, Middle = (a + b) / 2 })
	-- Starts hidden; fadeWalls shows it when you are near.
	part.Transparency = 1
	part.Parent = parent
end

local function sign(at: Vector3, border: ZoneGates.Border, parent: Instance)
	local anchor = Instance.new("Part")
	anchor.Name = "GateSign"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	-- Well above head height so it reads over characters and the HUD bubble.
	anchor.CFrame = CFrame.new(at + Vector3.new(0, 12, 0))
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(280, 90)
	-- Only from fairly near: from the wild landing spot the far Deep signs sat at the top of the
	-- screen under the travel bar.
	gui.MaxDistance = 45
	gui.LightInfluence = 0
	gui.Parent = anchor
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.62)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(240, 130, 115)
	title.TextStrokeTransparency = 0
	title.Text = `NEEDS x{Format.numberUp(border.Required)} LUCK`
	title.Parent = gui
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromScale(0, 0.62)
	sub.Size = UDim2.fromScale(1, 0.32)
	sub.Font = Enum.Font.FredokaOne
	sub.TextScaled = true
	sub.TextColor3 = Color3.fromRGB(235, 230, 240)
	sub.TextStrokeTransparency = 0.2
	sub.Text = `{areaNames[border.Area] or border.Area} · {BAND_NAMES[border.Band]}`
	sub.Parent = gui
	-- A small glowing post under the sign so it reads as a marker, not floating text.
	plainPart("GatePost", Vector3.new(0.9, 9, 0.9), CFrame.new(at + Vector3.new(0, 4.5, 0)), WOOD, Enum.Material.Wood, parent)
	local lamp = plainPart("GateLamp", Vector3.new(1.4, 1.4, 1.4), CFrame.new(at + Vector3.new(0, 9.4, 0)), LINE_COLOR, Enum.Material.Neon, parent)
	lamp.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = LINE_COLOR
	light.Range = 10
	light.Brightness = 1.2
	light.Parent = lamp
	anchor.Parent = parent
end

local function pointsOf(border: ZoneGates.Border, root: Instance): { Vector3 }
	local points: { Vector3 } = {}
	if border.Kind == "Arc" then
		local radius = border.Radius :: number
		local span = border.To - border.From
		local steps = math.max(2, math.ceil(math.rad(span) * radius / SEGMENT))
		for i = 0, steps do
			local x, z = WorldLayout.polar(border.From + span * i / steps, radius)
			table.insert(points, Vector3.new(x, 0, z))
		end
	else
		local angle = border.Angle :: number
		local length = border.To - border.From
		local steps = math.max(2, math.ceil(length / SEGMENT))
		for i = 0, steps do
			local x, z = WorldLayout.polar(angle, border.From + length * i / steps)
			table.insert(points, Vector3.new(x, 0, z))
		end
	end
	for index, point in points do
		points[index] = Vector3.new(point.X, groundY(point.X, point.Z, root), point.Z)
	end
	return points
end

-- An opened gate: green ground line plus a faint green sheet, nothing that blocks.
local function buildOpen(border: ZoneGates.Border, root: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Open:" .. keyOf(border)
	local points = pointsOf(border, root)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		segmentPart(a, b, model, OPEN_COLOR)
		local sheet = Instance.new("Part")
		sheet.Name = "OpenSheet"
		sheet.Anchored = true
		sheet.CanCollide = false
		sheet.CanQuery = false
		sheet.CanTouch = false
		sheet.CastShadow = false
		sheet.Material = Enum.Material.Neon
		sheet.Color = OPEN_COLOR
		sheet.Transparency = 1
		sheet.Size = Vector3.new(0.2, OPEN_HEIGHT, (b - a).Magnitude + 0.4)
		sheet.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, OPEN_HEIGHT / 2, 0)
		sheet.Parent = model
		table.insert(openSheets, { Sheet = sheet, Middle = (a + b) / 2, A = a, B = b })
	end
	model.Parent = root
	return model
end

local function build(border: ZoneGates.Border, root: Instance): Model
	local model = Instance.new("Model")
	model.Name = keyOf(border)
	local points = pointsOf(border, root)
	local walked = 0
	local nextSign = SIGN_EVERY / 2
	local lastPost = 1
	post(points[1], model)
	for i = 1, #points - 1 do
		segmentPart(points[i], points[i + 1], model)
		wallPart(points[i], points[i + 1], border, model)
		if (i + 1 - lastPost) >= POST_EVERY or i + 1 == #points then
			post(points[i + 1], model)
			ropeSpan(points[lastPost], points[i + 1], model)
			lastPost = i + 1
		end
		walked += (points[i + 1] - points[i]).Magnitude
		if walked >= nextSign then
			sign(points[i + 1], border, model)
			nextSign += SIGN_EVERY
		end
	end
	model.Parent = root
	return model
end

local function dissolve(model: Model)
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			-- Open at once: the wall stops blocking before it finishes fading. CanTouch marks a
			-- dissolving ground line so the distance fade leaves it alone.
			item.CanCollide = false
			item.CanTouch = item.Name == "SealLine" or item.CanTouch
		end
		if item:IsA("ParticleEmitter") then
			item.Enabled = false
		end
		if item:IsA("BasePart") and item.Transparency < 1 then
			item.Color = Color3.fromRGB(255, 240, 170)
			TweenService:Create(item, info, {
				Transparency = 1,
				CFrame = item.CFrame * CFrame.new(0, 3, 0),
			}):Play()
		elseif item:IsA("BillboardGui") then
			item.Enabled = false
		end
	end
	task.delay(0.9, function()
		model:Destroy()
	end)
end

-- Ground arrows to a newly opened cell (Dec 14 tester: "something to show or point to what zone i
-- unlocked cause im lost"): to the cell's near edge on its area's centre line, until the player gets
-- there or GUIDE_SECONDS pass. Never over a tutorial's arrows.
local GUIDE_SECONDS = 180
local GUIDE_ARRIVED = 30
local zoneGuide: (() -> Vector3?)? = nil

-- Dec 21 (Denis: players don't read banners; a tester followed the arrows without knowing why):
-- where the arrows end, a tall beam of light in the band's colour and a "NEW ZONE" sign with the
-- zone's name, seen from afar, so the arrows explain themselves. Removed with the arrows.
local MARKER_HEIGHT = 70
local function zoneMarker(area: string, band: string, target: Vector3, root: Instance): Model
	local bandInfo = Config.HuntStreak.Bands[band]
	local color = if bandInfo
		then Color3.fromRGB(bandInfo.Color[1], bandInfo.Color[2], bandInfo.Color[3])
		else Color3.fromRGB(255, 214, 120)
	local model = Instance.new("Model")
	model.Name = "NewZoneMarker"
	local function column(width: number, transparency: number): Part
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = transparency
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(MARKER_HEIGHT, width, width)
		part.CFrame = CFrame.new(target + Vector3.new(0, MARKER_HEIGHT / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		part.Parent = model
		return part
	end
	column(1.6, 0.15)
	local glow = column(5, 0.8)
	-- A gentle pulse on the outer glow so it reads as "go here", not as scenery.
	TweenService:Create(
		glow,
		TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.92, Size = Vector3.new(MARKER_HEIGHT, 7, 7) }
	):Play()

	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(target + Vector3.new(0, 14, 0))
	anchor.Parent = model
	local board = Instance.new("BillboardGui")
	board.Name = "NewZoneSign"
	board.Size = UDim2.fromOffset(260, 74)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.MaxDistance = 2000
	board.Adornee = anchor
	board.Parent = anchor
	local function label(text: string, y: number, height: number, textColor: Color3, size: number)
		local line = Instance.new("TextLabel")
		line.BackgroundTransparency = 1
		line.Position = UDim2.fromOffset(0, y)
		line.Size = UDim2.new(1, 0, 0, height)
		line.Font = Enum.Font.FredokaOne
		line.Text = text
		line.TextColor3 = textColor
		line.TextSize = size
		line.TextStrokeColor3 = Color3.fromRGB(30, 18, 50)
		line.TextStrokeTransparency = 0.2
		line.Parent = board
	end
	label("NEW ZONE", 0, 28, Color3.fromRGB(255, 214, 120), 26)
	local bandName = if bandInfo then bandInfo.Name else band
	label(`{areaNames[area] or area} \u{00B7} {bandName}`, 30, 40, color, 30)
	model.Parent = root
	return model
end

local function guideTo(area: string, band: string, root: Instance)
	-- A newer zone replaces an older zone's arrows; a tutorial's arrows are left alone.
	if GroundGuide.IsActive() and GroundGuide.Current() ~= zoneGuide then
		return
	end
	local angle = 0
	for _, each in Config.Areas do
		if each.Id == area then
			angle = each.AngleDegrees
		end
	end
	local inner = ZoneGates.bandRange(CONTEXT, band :: any)
	local x, z = WorldLayout.polar(angle, inner + 12)
	local target = Vector3.new(x, groundY(x, z, root), z)
	local function getter(): Vector3?
		return target
	end
	zoneGuide = getter
	GroundGuide.SetTarget(getter)
	local marker = zoneMarker(area, band, target, root)
	local player = Players.LocalPlayer
	task.spawn(function()
		local deadline = os.clock() + GUIDE_SECONDS
		while GroundGuide.Current() == getter and os.clock() < deadline do
			task.wait(0.5)
			local character = player.Character
			local hrp = character and character:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				-- Arrived: near the target and over the zone's edge (not just short of it).
				local position = hrp.Position
				local offset = position - target
				local radius = Vector2.new(position.X, position.Z).Magnitude
				if Vector2.new(offset.X, offset.Z).Magnitude < GUIDE_ARRIVED and radius >= inner then
					break
				end
			end
		end
		if GroundGuide.Current() == getter then
			GroundGuide.SetTarget(nil)
		end
		marker:Destroy()
	end)
end

function ZoneGateView.Start()
	local player = Players.LocalPlayer
	local root = Instance.new("Folder")
	root.Name = "ZoneGateLines"
	root.Parent = workspace
	local shown: { [string]: { Model: Model, Border: ZoneGates.Border } } = {}
	local openShown: { [string]: Model } = {}
	local first = true
	-- Every arc that is a gate at some luck (just under each cell's requirement).
	local function everyArc(): { [string]: ZoneGates.Border }
		local arcs = {}
		local lucks = { 0 }
		for _, area in Config.Areas do
			for _, band in ZoneGates.BANDS do
				local required = ZoneGates.required(CONTEXT, area.Id, band)
				if type(required) == "number" and required > 0 then
					table.insert(lucks, required * 0.999)
				end
			end
		end
		for _, luck in lucks do
			for _, border in ZoneGates.borders(CONTEXT, luck) do
				if border.Kind == "Arc" then
					arcs[keyOf(border)] = border
				end
			end
		end
		return arcs
	end
	local arcs: { [string]: ZoneGates.Border }? = nil

	local function refresh()
		local luck = player:GetAttribute("GateLuck")
		if type(luck) ~= "number" then
			return
		end
		local wanted = {}
		for _, border in ZoneGates.borders(CONTEXT, luck) do
			wanted[keyOf(border)] = border
		end
		local opened: { [string]: boolean } = {}
		for key, entry in shown do
			if not wanted[key] then
				shown[key] = nil
				if first then
					entry.Model:Destroy()
				else
					dissolve(entry.Model)
					-- The cell behind this line is open now (one banner per cell).
					if ZoneGates.allowedCell(CONTEXT, luck, entry.Border.Area, entry.Border.Band) then
						opened[`{entry.Border.Area}|{entry.Border.Band}`] = true
					end
				end
			end
		end
		for key, border in wanted do
			if not shown[key] then
				shown[key] = { Model = build(border, root), Border = border }
			end
		end
		arcs = arcs or everyArc()
		for key, border in arcs :: { [string]: ZoneGates.Border } do
			local open = wanted[key] == nil and ZoneGates.allowedCell(CONTEXT, luck, border.Area, border.Band)
			if open and not openShown[key] then
				openShown[key] = buildOpen(border, root)
			elseif not open and openShown[key] then
				openShown[key]:Destroy()
				openShown[key] = nil
			end
		end
		if not first then
			-- A big jump in luck opens several at once: one banner, not a queue of them.
			local zones = {}
			local guide: { Area: string, Band: string }? = nil
			for cell in opened do
				local area, band = string.match(cell, "^(.-)|(.*)$")
				table.insert(zones, { Name = areaNames[area :: string] or area :: string, Band = band :: string })
				guide = guide or { Area = area :: string, Band = band :: string }
			end
			ZoneUnlockBanner.Show(zones)
			if guide then
				guideTo(guide.Area, guide.Band, root)
			end
		end
		first = false
	end

	player:GetAttributeChangedSignal("GateLuck"):Connect(refresh)
	task.defer(refresh)
	task.spawn(function()
		while true do
			task.wait(0.15)
			fadeWalls()
		end
	end)

	local Blocked = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ZoneGateBlocked") :: RemoteEvent
	Blocked.OnClientEvent:Connect(function(info: any)
		if type(info) == "table" and type(info.Text) == "string" then
			local where = if type(info.Area) == "string" then `{info.Area} {BAND_NAMES[info.Band] or ""} ` else ""
			Toasts.Show(`{where}{info.Text}`, "Error")
		end
	end)
end

return ZoneGateView
