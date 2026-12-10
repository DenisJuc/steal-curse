-- 3D relic renders for menus (Backpack cards and detail panel). A ViewportFrame holding the
-- relic's model (RelicModels) framed by its own camera. Cards share a small cache so only about
-- MaxLive renders exist at once: scrolling reuses the least recently used one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicModels = require(ReplicatedStorage.Shared.RelicModels)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local UIKit = require(script.Parent.UIKit)

local RelicViewport = {}

local VIEW_ANGLE = CFrame.Angles(math.rad(-12), math.rad(28), 0)
-- Facing (Dec 5 review 2: "some of the models just don't look at you"). Imported relics face -Z in
-- their display frame, but the menu camera sits on +Z, so masks, caps, badges and cards showed
-- their backs: every render turns half way round first. Then a thin relic seen edge-on (a blade
-- whose flat side points sideways) turns a quarter more so its broad side faces the camera.
local FACE_CAMERA = CFrame.Angles(0, math.pi, 0)
local BROADSIDE_RATIO = 2
-- Per-relic menu fixes (degrees X, Y, Z in the display frame), after the turns above.
local MENU_TURN: { [string]: { number } } = {
	MahoragasWheel = { 90, 0, 0 }, -- lies flat on pedestals; stood up to face the camera here
	-- These few were modelled facing +Z: turn them back (checked in Studio, Dec 5).
	VivraCard = { 90, 180, 0 }, -- lies flat: stood up so the paper faces the camera
	StendDisc = { 0, 180, 0 },
	OniSpineNaginata = { 0, 180, 0 }, -- Gaara's Gourd: strap and seal to the front
	InverseSpearOfHeaven = { 0, 180, 0 },
	Kamutoki = { 0, 180, 0 },
	-- Straight blades whose flat side points sideways but too wide at the guard for the auto turn.
	DemonSlayingSword = { 0, 90, 0 },
	SoulSplitKatana = { 0, 90, 0 },
}

-- How much of the frame the relic fills, by size (2026-11-09: the camera used to fit every model
-- the same way, so a Titanic looked no bigger than a Normal one). Titanic spills past the edges.
local FILL = { Normal = 0.72, Huge = 0.95, Titanic = 1.2 }

-- Points the viewport camera at `part` so it fills `fill` of the frame.
local function frame(viewport: ViewportFrame, part: BasePart, fill: number?)
	local camera = viewport.CurrentCamera or Instance.new("Camera")
	camera.FieldOfView = 30
	-- Halfway between the box's diagonal (always fits, but leaves squat relics small) and its longest
	-- side (fills the frame): relics read bigger without clipping their corners.
	local extent = part.Size
	local size = (extent.Magnitude + math.max(extent.X, extent.Y, extent.Z)) / 2
	local distance = size / (2 * math.tan(math.rad(camera.FieldOfView / 2))) * 1.05 * 0.95 / (fill or FILL.Normal)
	camera.CFrame = CFrame.lookAt(part.Position + Vector3.new(0, size * 0.12, distance), part.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

-- A new viewport showing `relicId` (unparented). `props` are applied to the ViewportFrame.
function RelicViewport.new(relicId: string, props: { [string]: any }?, sizeId: string?): ViewportFrame
	local viewport = UIKit.create("ViewportFrame", {
		Name = "Render",
		BackgroundTransparency = 1,
		-- Bright, slightly warm key light from the front-top-left plus a high ambient: dark relics
		-- (rings, masks, headbands) used to vanish on dark cards (Dec 5 review).
		Ambient = Color3.fromRGB(228, 224, 236),
		LightColor = Color3.fromRGB(255, 246, 232),
		LightDirection = Vector3.new(0.6, -1, -0.8),
		ZIndex = 2,
		Size = UDim2.fromScale(1, 1),
	})
	for key, value in props or {} do
		(viewport :: any)[key] = value
	end
	RelicViewport.show(viewport, relicId, sizeId)
	return viewport
end

-- Replaces the relic shown in `viewport`. Optional sizeId scales Huge/Titanic.
function RelicViewport.show(viewport: ViewportFrame, relicId: string, sizeId: string?)
	for _, child in viewport:GetChildren() do
		if child:IsA("BasePart") then
			child:Destroy()
		end
	end
	local scale = SizeConfig.scaleOf(sizeId)
	local part = RelicModels.build(relicId, FACE_CAMERA, scale)
	if part then
		-- How wide the relic is across the view (X) against its depth (Z), from its turned box.
		local box = part.Size
		local function extent(axis: Vector3): number
			local r = part.CFrame
			return math.abs(r.RightVector:Dot(axis)) * box.X
				+ math.abs(r.UpVector:Dot(axis)) * box.Y
				+ math.abs(r.LookVector:Dot(axis)) * box.Z
		end
		local turn = CFrame.identity
		if extent(Vector3.zAxis) > extent(Vector3.xAxis) * BROADSIDE_RATIO then
			turn = CFrame.Angles(0, math.rad(90), 0)
		end
		local fix = MENU_TURN[relicId]
		if fix then
			turn = CFrame.Angles(math.rad(fix[1]), math.rad(fix[2]), math.rad(fix[3])) * turn
		end
		part.CFrame = VIEW_ANGLE * turn * part.CFrame.Rotation
	end
	if part and part:GetAttribute("ModelNeeded") then
		-- No model yet: a dark silhouette tinted with the rarity color reads as "relic", not as a
		-- white block.
		local relic = RelicConfig.ById[relicId]
		local tint = if relic then UIKit.tierColor(relic.Tier) else UIKit.Colors.SubText
		part.Color = tint:Lerp(Color3.fromRGB(20, 14, 30), 0.55)
		part.Material = Enum.Material.SmoothPlastic
	end
	if part then
		part.Parent = viewport
		frame(viewport, part, FILL[SizeConfig.normalize(sizeId) or "Normal"])
	end
	viewport:SetAttribute("RelicId", relicId)
	viewport:SetAttribute("Size", sizeId or "")
end

-- Re-frames the relic already shown in `viewport` so it fills `fill` of the frame (menus that
-- size their render box per relic size, like the Codex, pick their own fill).
function RelicViewport.refit(viewport: ViewportFrame, fill: number)
	local part = viewport:FindFirstChildWhichIsA("BasePart")
	if part then
		frame(viewport, part, fill)
	end
end

-- Turns the shown relic around its vertical axis (detail panel spin).
function RelicViewport.spin(viewport: ViewportFrame, radians: number)
	local part = viewport:FindFirstChildWhichIsA("BasePart")
	if part then
		part.CFrame = CFrame.Angles(0, radians, 0) * part.CFrame
	end
end

export type Cache = {
	-- `key` tells apart copies that share a model (e.g. "<relicId>|<mutation>|<size>").
	Get: (key: string, relicId: string, sizeId: string?) -> ViewportFrame,
	-- The render already made for `key`, if any (nothing is created).
	Peek: (key: string) -> ViewportFrame?,
	DetachAll: () -> (),
}

-- Least-recently-used pool of renders. Only unparented renders are evicted.
function RelicViewport.cache(maxLive: number): Cache
	local entries: { [string]: { Viewport: ViewportFrame, Used: number } } = {}
	local count = 0
	local clock = 0

	local function evictOne()
		local oldestId, oldest = nil, math.huge
		for id, entry in entries do
			if entry.Viewport.Parent == nil and entry.Used < oldest then
				oldestId, oldest = id, entry.Used
			end
		end
		if oldestId then
			entries[oldestId].Viewport:Destroy()
			entries[oldestId] = nil
			count -= 1
		end
	end

	return {
		Get = function(key: string, relicId: string, sizeId: string?): ViewportFrame
			clock += 1
			local entry = entries[key]
			if entry then
				entry.Used = clock
				return entry.Viewport
			end
			if count >= maxLive then
				evictOne()
			end
			local viewport = RelicViewport.new(relicId, nil, sizeId)
			entries[key] = { Viewport = viewport, Used = clock }
			count += 1
			return viewport
		end,
		Peek = function(key: string): ViewportFrame?
			local entry = entries[key]
			return if entry then entry.Viewport else nil
		end,
		-- Unparents every render (before the cards holding them are destroyed).
		DetachAll = function()
			for _, entry in entries do
				entry.Viewport.Parent = nil
			end
		end,
	}
end

return RelicViewport
