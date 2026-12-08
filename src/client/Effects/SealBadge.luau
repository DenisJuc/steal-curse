-- Seal on every character's back (Config.SealLadder by the replicated "LastingLuck" attribute).
-- Dec 8 (Denis: the pill-looking thing on everyone's back needs to look better): a small ofuda
-- talisman instead of the old flat disc. A paper slip hangs from a cord across the shoulders; its
-- border, the round hanko stamp with the 封 glyph and the cord take the tier's colour, the face glows
-- more as the tier rises, and from Spirit Seal up it sheds a few sparkles. Built on this client for
-- every character (cosmetic only). Your own rank-up plays the seal banner (SealUpBanner); joining
-- never does.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local SealLadder = require(ReplicatedStorage.Shared.SealLadder)
local SealUpBanner = require(script.Parent.Parent.UI.SealUpBanner)

local SealBadge = {}

local NAME = "SealBadge"
local SLIP = Vector3.new(0.72, 1.12, 0.05)
local PAPER = Color3.fromRGB(240, 232, 212)
local INK = Color3.fromRGB(34, 28, 36)
-- A classic red hanko for the light tiers, whose own colour would vanish on the paper.
local HANKO = Color3.fromRGB(196, 46, 50)
local GLYPH = "封"

type Entry = { Part: BasePart, Tier: number, Torso: BasePart }

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function lastingOf(player: Player): number?
	local value = player:GetAttribute("LastingLuck")
	return if type(value) == "number" and value == value then value else nil
end

-- Light tier colours (paper, silver, eternal) get dark ink on the stamp; the rest get paper.
local function isLight(color: Color3): boolean
	return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B > 0.72
end

-- The paper face: sheet, tier border, top band and the hanko stamp with the glyph.
local function face(slip: BasePart): SurfaceGui
	local surface = Instance.new("SurfaceGui")
	surface.Name = "Face"
	-- The slip shares the torso's orientation, so +Z (Back) faces away from the character.
	surface.Face = Enum.NormalId.Back
	surface.CanvasSize = Vector2.new(100, 158)
	surface.Parent = slip
	local sheet = Instance.new("Frame")
	sheet.Name = "Sheet"
	sheet.BorderSizePixel = 0
	sheet.Size = UDim2.fromScale(1, 1)
	sheet.BackgroundColor3 = PAPER
	sheet.Parent = surface
	local border = Instance.new("Frame")
	border.Name = "Border"
	border.BackgroundTransparency = 1
	border.Position = UDim2.fromOffset(7, 7)
	border.Size = UDim2.new(1, -14, 1, -14)
	border.ZIndex = 2
	border.Parent = surface
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Thickness = 4
	stroke.Parent = border
	local band = Instance.new("Frame")
	band.Name = "Band"
	band.BorderSizePixel = 0
	band.Position = UDim2.fromOffset(7, 7)
	band.Size = UDim2.new(1, -14, 0, 16)
	band.ZIndex = 2
	band.Parent = surface
	local stamp = Instance.new("Frame")
	stamp.Name = "Stamp"
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Position = UDim2.fromScale(0.5, 0.56)
	stamp.Size = UDim2.fromOffset(66, 66)
	stamp.ZIndex = 3
	stamp.Parent = surface
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = stamp
	local ring = Instance.new("UIStroke")
	ring.Name = "Ring"
	ring.Thickness = 3
	ring.Color = INK
	ring.Transparency = 0.55
	ring.Parent = stamp
	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.BackgroundTransparency = 1
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromScale(0.78, 0.78)
	glyph.Font = Enum.Font.GothamBlack
	glyph.Text = GLYPH
	glyph.TextScaled = true
	glyph.ZIndex = 4
	glyph.Parent = stamp
	return surface
end

local function style(slip: BasePart, index: number)
	local tier = Config.SealLadder[index]
	local color = rgb(tier.Color)
	local light = isLight(color)
	local surface = slip:FindFirstChild("Face") :: SurfaceGui
	-- Higher tiers ignore the scene light and glow a little.
	surface.LightInfluence = 1 - tier.Glow * 0.85
	surface.Brightness = 1 + tier.Glow * 1.6
	local border = surface:FindFirstChild("Border") :: Frame
	local stroke = border:FindFirstChild("Stroke") :: UIStroke
	stroke.Color = if light then INK else color
	local band = surface:FindFirstChild("Band") :: Frame
	band.BackgroundColor3 = if light then INK else color
	local stamp = surface:FindFirstChild("Stamp") :: Frame
	stamp.BackgroundColor3 = if light then HANKO else color
	local glyph = stamp:FindFirstChild("Glyph") :: TextLabel
	glyph.TextColor3 = PAPER
	local cord = slip:FindFirstChild("Cord") :: BasePart?
	if cord then
		cord.Color = if light then Color3.fromRGB(196, 50, 50) else color
		cord.Material = if tier.Glow >= 0.35 then Enum.Material.Neon else Enum.Material.Fabric
	end
	local pointLight = slip:FindFirstChildOfClass("PointLight")
	if tier.Glow > 0 then
		pointLight = pointLight or Instance.new("PointLight")
		assert(pointLight, "light")
		pointLight.Color = color
		pointLight.Brightness = 0.4 + tier.Glow * 1.2
		pointLight.Range = 3 + tier.Glow * 5
		pointLight.Shadows = false
		pointLight.Parent = slip
	elseif pointLight then
		pointLight:Destroy()
	end
	local emitter = slip:FindFirstChildOfClass("ParticleEmitter")
	if tier.Particle then
		emitter = emitter or Instance.new("ParticleEmitter")
		assert(emitter, "emitter")
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(color)
		emitter.LightEmission = 1
		emitter.Rate = 3 + tier.Glow * 4
		emitter.Lifetime = NumberRange.new(0.8, 1.4)
		emitter.Speed = NumberRange.new(0.3, 0.8)
		emitter.SpreadAngle = Vector2.new(30, 30)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		emitter.Acceleration = Vector3.new(0, 1.5, 0)
		emitter.Parent = slip
	elseif emitter then
		emitter:Destroy()
	end
end

local function cosmetic(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
end

local function make(torso: BasePart, index: number): BasePart
	local slip = Instance.new("Part")
	slip.Name = NAME
	slip.Size = SLIP
	slip.Color = PAPER
	slip.Material = Enum.Material.SmoothPlastic
	cosmetic(slip)
	-- Hangs from the top of the back (above most bag accessories), leaning out a little so it
	-- never clips the torso.
	local back = torso.Size.Z / 2 + SLIP.Z / 2 + 0.06
	local top = torso.Size.Y / 2 - SLIP.Y / 2 - 0.04
	slip.CFrame = torso.CFrame * CFrame.new(0, top, back) * CFrame.Angles(math.rad(-6), 0, 0)
	face(slip)
	-- The cord across the shoulders the slip hangs from (Cylinder axis is X: left to right).
	local cord = Instance.new("Part")
	cord.Name = "Cord"
	cord.Shape = Enum.PartType.Cylinder
	cord.Size = Vector3.new(SLIP.X + 0.22, 0.07, 0.07)
	cosmetic(cord)
	cord.CFrame = slip.CFrame * CFrame.new(0, SLIP.Y / 2 + 0.02, 0)
	cord.Parent = slip
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = slip
	weld.Parent = slip
	local cordWeld = Instance.new("WeldConstraint")
	cordWeld.Part0 = slip
	cordWeld.Part1 = cord
	cordWeld.Parent = cord
	style(slip, index)
	slip.Parent = torso.Parent
	return slip
end

function SealBadge.Start()
	local shown: { [Player]: Entry } = {}
	local ownTier: number? = nil
	-- Sources load one after another on join (Codex, Showcases...): rises in the first seconds
	-- after the first value are part of joining, not a rank-up.
	local quietUntil = 0
	Players.PlayerRemoving:Connect(function(player)
		local entry = shown[player]
		if entry then
			entry.Part:Destroy()
		end
		shown[player] = nil
	end)
	local check = 0
	RunService.Heartbeat:Connect(function(dt)
		check += dt
		if check < 0.5 then
			return
		end
		check = 0
		for _, player in Players:GetPlayers() do
			local lasting = lastingOf(player)
			local character = player.Character
			local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
			local entry = shown[player]
			if lasting and player == Players.LocalPlayer then
				local index = SealLadder.tierFor(Config.SealLadder, lasting)
				-- The first value after join is silent; only a real rank-up gets a banner.
				if not ownTier then
					quietUntil = os.clock() + 8
				elseif index > ownTier and os.clock() > quietUntil then
					SealUpBanner.Show(index)
				end
				ownTier = index
			end
			if not lasting or not (torso and torso:IsA("BasePart")) then
				if entry then
					entry.Part:Destroy()
					shown[player] = nil
				end
				continue
			end
			assert(torso and torso:IsA("BasePart"), "torso")
			local index = SealLadder.tierFor(Config.SealLadder, lasting)
			if not entry or entry.Torso ~= torso or not entry.Part.Parent then
				if entry then
					entry.Part:Destroy()
				end
				shown[player] = { Part = make(torso, index), Tier = index, Torso = torso }
			elseif entry.Tier ~= index then
				style(entry.Part, index)
				entry.Tier = index
			end
		end
	end)
end

return SealBadge
