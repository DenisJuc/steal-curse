-- Server-side look of a plot's six pedestals, so visitors see the same shrine as the owner.
-- Owned: solid stand, glow brightens with level, the relic's model (RelicModels) + info billboard.
-- Not bought yet (2026-11-08): no stand at all, only the square dais and its ring, with the price
-- over it (white and gold for the next buyable slot, grey after). Buying one makes the stand rise
-- out of the floor (clients animate it, PedestalRise).
-- Copy stacks (Dec 5): a pedestal holding 2-3 copies of its relic shows gold seal rings around
-- the relic's foot (one per extra copy) and an "x2" / "x3" chip beside the level chip.
-- Each pedestal model mirrors Owned / RelicName / IncomePerSec attributes for the owner's prompt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicModels = require(ReplicatedStorage.Shared.RelicModels)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local BuildUtil = require(script.Parent.BuildUtil)

local PedestalVisuals = {}

-- Info billboard height above the pedestal top: clear of the relic's aura (more for bigger sizes).
local INFO_OFFSET = 10
local INFO_OFFSET_PER_SCALE = 4
local EMPTY_INFO_OFFSET = 6.5
local UNBOUGHT_INFO_OFFSET = 3.2
local WHITE = Color3.fromRGB(245, 240, 255)
local GREY = Color3.fromRGB(182, 170, 158)
local GOLD = Color3.fromRGB(240, 194, 104)
local INK = Color3.fromRGB(17, 13, 24)
-- Palette violet #BE96F0 (Dec 5: 170/110/255 bloomed magenta on the brighter levels).
local SPIRIT = Color3.fromRGB(190, 150, 240)
-- Relics on pedestals show larger than their base display size so they fill the 7.5-stud stand.
local DISPLAY_SCALE = 1.7
local RIM_COLOR = Color3.fromRGB(190, 215, 255)
local KEY_COLOR = Color3.fromRGB(255, 225, 190)
-- Pedestal-top local offsets (studs) of the rim light (behind) and the key light (gate side).
local RIM_OFFSET = Vector3.new(0, 5, 5)
local KEY_OFFSET = Vector3.new(2, 8, -5)

export type SlotState = {
	Slot: number,
	Owned: boolean,
	Level: number?,
	Locked: boolean?,
	Id: string?,
	Mutation: string?,
	Size: string?,
	IncomePerSec: number?,
	Stored: number?,
	Price: number?,
	IsNext: boolean?,
	NeedsRebirths: number?,
	Gated: boolean?,
	-- Copies on the pedestal (1 = just the relic; PedestalService stacks).
	Stack: number?,
	-- The Golden Pedestal pass slot.
	Golden: boolean?,
}

-- Stack rings: radius and height above the stand's top face, one per extra copy.
local STACK_RINGS = { { Radius = 2.9, Lift = 0.45 }, { Radius = 2.4, Lift = 1.05 } }
-- Dec 11 review: segments are replicated parts on every plot (was 48 per ring, 40 per rim: a full
-- server of stacked, mutated pedestals could add several thousand parts). 20 / 16 still read round.
local STACK_SEGMENTS = 20
-- Stacked copies: this much of the main relic's size, circling this far from its center, floating
-- this far over the stand's face.
local STACK_COPY_SCALE = 0.5
local STACK_COPY_RADIUS = 1.9
local STACK_COPY_HOVER = 0.35
-- Variant rim: a thin neon ring tracing the stand's top edge (segments, like the stack rings).
local RING_SEGMENTS = 16
local RING_OUTSET = 0.06
local RING_WIDTH = 0.14
local RING_THICKNESS = 0.08
local RING_LIFT = 0.04
local RING_TRANSPARENCY = 0.35

-- A spot on an attachment of the pedestal `top` (the relic turns and bobs on clients, so the
-- lights stay on the stand), placed at `offset` in the plot's axes and aimed at the relic.
local function addSpot(part: BasePart, top: BasePart, frame: CFrame, name: string, offset: Vector3, color: Color3, brightness: number)
	local holder = Instance.new("Attachment")
	holder.Name = name
	holder:SetAttribute("RelicLight", true)
	holder.Parent = top
	holder.WorldCFrame = CFrame.lookAt(frame:PointToWorldSpace(offset), part.Position)
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Color = color
	spot.Brightness = brightness
	spot.Range = 16
	spot.Angle = 40
	spot.Shadows = false
	spot.Parent = holder
end

-- Night shrine lighting: a warm key from the gate side, a cool rim from behind (plot +Z) that
-- edges the relic against the dark, and a tier-coloured glow pooling on the pedestal and floor.
local function addRimLight(part: BasePart, top: BasePart, relicId: string)
	-- Top is a cylinder (BuildUtil.cylinder rolls it 90 degrees); unroll to get the plot's axes.
	local frame = top.CFrame * CFrame.Angles(0, 0, math.rad(-90))
	addSpot(part, top, frame, "KeyLight", KEY_OFFSET, KEY_COLOR, 4)
	addSpot(part, top, frame, "RimLight", RIM_OFFSET, RIM_COLOR, 10)

	local relic = RelicConfig.ById[relicId]
	local tier = relic and RarityConfig.Get(relic.Tier)
	local glow = Instance.new("PointLight")
	glow.Name = "TierGlow"
	glow.Color = if tier then Color3.fromHex(tier.Color) else WHITE
	glow.Brightness = 2
	glow.Range = 8
	glow.Shadows = false
	glow.Parent = part
end

local function buildDisplay(pedestal: Model, top: BasePart, relicId: string, mutationId: string?, sizeId: string?)
	local scale = SizeConfig.scaleOf(sizeId) * DISPLAY_SCALE
	local yLift = 2.4 + (scale - 1) * 0.9
	local part = RelicModels.build(relicId, CFrame.new(top.Position + Vector3.new(0, yLift, 0)), scale)
	if not part then
		return
	end
	part.Name = "RelicDisplay"
	-- Read by the client's PedestalAuras.
	part:SetAttribute("RelicId", relicId)
	part:SetAttribute("Size", SizeConfig.normalize(sizeId))
	part:SetAttribute("DisplayScale", scale) -- PedestalAuras sizes absolute effect tweaks by it
	part:SetAttribute("Mutation", mutationId) -- exclusive variants wear their own aura (PedestalAuras)
	part.Parent = pedestal
	addRimLight(part, top, relicId)

	local mutation = mutationId and MutationConfig.ById[mutationId]
	if mutation then
		local mutationColor = Color3.fromHex(mutation.Color)
		BuildUtil.sparkles(part, mutationColor, 10)
		BuildUtil.light(part, mutationColor, 10, 2)
		-- Dec 8 (Denis: "make mutations look better, actually worth it"): a glowing rim in the
		-- mutation's colour around the pedestal top and soft wisps rising off the relic.
		-- Dec 9 (Denis: "what are these ugly looking discs"): the rim was a neon disc sized from the
		-- top's world bounding box, so on turned plots it stuck out past the stand as a big glowing
		-- plate. It is now a thin ring of segments on the stand's real top edge.
		local cf = top.CFrame
		-- The stand top is a cylinder: its height is the axis nearest world up, its width the others.
		local axes = {
			{ Dot = math.abs(cf.RightVector.Y), Size = top.Size.X },
			{ Dot = math.abs(cf.UpVector.Y), Size = top.Size.Y },
			{ Dot = math.abs(cf.LookVector.Y), Size = top.Size.Z },
		}
		table.sort(axes, function(a, b)
			return a.Dot > b.Dot
		end)
		local face = top.Position.Y + axes[1].Size / 2
		local radius = math.min(axes[2].Size, axes[3].Size) / 2 + RING_OUTSET
		local length = 2 * math.pi * radius / RING_SEGMENTS + 0.03
		local ring = Instance.new("Model")
		ring.Name = "MutationRing"
		for i = 1, RING_SEGMENTS do
			local angle = (i - 0.5) / RING_SEGMENTS * math.pi * 2
			local at = Vector3.new(top.Position.X + math.cos(angle) * radius, face + RING_LIFT, top.Position.Z + math.sin(angle) * radius)
			BuildUtil.decor(BuildUtil.part(ring, {
				Name = "RingSegment",
				Size = Vector3.new(length, RING_THICKNESS, RING_WIDTH),
				CFrame = CFrame.new(at) * CFrame.Angles(0, -angle + math.pi / 2, 0),
				Color = mutationColor,
				Material = Enum.Material.Neon,
				Transparency = RING_TRANSPARENCY,
			}))
		end
		ring.Parent = part
		local wisps = Instance.new("ParticleEmitter")
		wisps.Name = "MutationWisps"
		wisps.Color = ColorSequence.new(mutationColor)
		wisps.LightEmission = 0.8
		wisps.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9 * scale), NumberSequenceKeypoint.new(1, 0) })
		wisps.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
		wisps.Lifetime = NumberRange.new(1.2, 2)
		wisps.Speed = NumberRange.new(1, 2)
		wisps.SpreadAngle = Vector2.new(25, 25)
		wisps.Acceleration = Vector3.new(0, 1.5, 0)
		wisps.Rate = 7
		wisps.Parent = part
	end
	local size = SizeConfig.normalize(sizeId)
	if size == "Titanic" then
		BuildUtil.sparkles(part, Color3.fromRGB(255, 210, 90), 14)
		BuildUtil.light(part, Color3.fromRGB(255, 200, 80), 14, 3)
	elseif size == "Huge" then
		BuildUtil.sparkles(part, Color3.fromRGB(180, 220, 255), 8)
		BuildUtil.light(part, Color3.fromRGB(160, 200, 255), 8, 2)
	end
end

-- A stacked pedestal shows its copies: each extra copy is a small model of the same relic circling
-- the main one low over the stand (the client's PedestalFloat turns them; Dec 5, Denis: "show them
-- on the pedestal as 2 or 3"), plus a gold seal ring per copy around the relic's foot.
local function showStack(pedestal: Model, top: BasePart, state: SlotState?, copies: number)
	local key = if state and state.Id and copies > 1
		then `{state.Id}|{state.Mutation or ""}|{state.Size or ""}|{copies}`
		else ""
	if pedestal:GetAttribute("StackShown") == key then
		return
	end
	pedestal:SetAttribute("StackShown", key)
	for _, name in { "StackRings", "StackCopies" } do
		local old = pedestal:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	if key == "" or not state or not state.Id then
		return
	end
	local rings = Instance.new("Model")
	rings.Name = "StackRings"
	-- Top is a cylinder rolled 90 degrees: its height runs along X.
	local face = top.Position.Y + top.Size.X / 2
	for index = 1, math.min(copies - 1, #STACK_RINGS) do
		local ring = STACK_RINGS[index]
		local length = 2 * math.pi * ring.Radius / STACK_SEGMENTS + 0.02
		for i = 1, STACK_SEGMENTS do
			local angle = (i - 0.5) / STACK_SEGMENTS * math.pi * 2
			local offset = Vector3.new(math.cos(angle) * ring.Radius, face + ring.Lift - top.Position.Y, math.sin(angle) * ring.Radius)
			BuildUtil.decor(BuildUtil.part(rings, {
				Name = "StackRing",
				Size = Vector3.new(length, 0.05, 0.07),
				CFrame = CFrame.new(top.Position + offset) * CFrame.Angles(0, -angle + math.pi / 2, 0),
				Color = GOLD,
				Material = Enum.Material.Neon,
				-- The top copy's ring is the brighter one.
				Transparency = if index == copies - 1 then 0.5 else 0.72,
			}))
		end
	end
	rings.Parent = pedestal

	local holder = Instance.new("Model")
	holder.Name = "StackCopies"
	local scale = SizeConfig.scaleOf(state.Size) * DISPLAY_SCALE * STACK_COPY_SCALE
	local extra = copies - 1
	for index = 1, extra do
		local part = RelicModels.build(state.Id, CFrame.new(top.Position), scale)
		if not part then
			continue
		end
		-- Resting low over the stand, its bottom just above the face.
		local center = Vector3.new(top.Position.X, face + STACK_COPY_HOVER + part.Size.Y / 2, top.Position.Z)
		local phase = (index - 1) / extra * math.pi * 2
		part.Name = "StackCopy"
		part.CFrame = CFrame.new(center + Vector3.new(math.cos(phase), 0, math.sin(phase)) * STACK_COPY_RADIUS)
			* part.CFrame.Rotation
		-- Read by the client's PedestalFloat, which circles the copy around the main relic.
		part:SetAttribute("OrbitCenter", center)
		part:SetAttribute("OrbitRadius", STACK_COPY_RADIUS)
		part:SetAttribute("OrbitPhase", phase)
		local mutation = state.Mutation and MutationConfig.ById[state.Mutation]
		if mutation then
			BuildUtil.sparkles(part, Color3.fromHex(mutation.Color), 4)
		end
		part.Parent = holder
	end
	holder.Parent = pedestal
end

local function round(instance: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = instance
end

local function textLabel(name: string, parent: Instance, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Parent = parent
	return label
end

-- Label range: owned pedestals only when you're close, the next one to buy from further away.
local NEAR_INFO_DISTANCE = 42
local FAR_INFO_DISTANCE = 70

-- The billboard over a pedestal (sizes are in studs): relic name in its tier color, then
-- coin + income per second and a level chip, then a small tag line (locked / how to unlock).
local function buildInfo(top: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "Info"
	-- Half studs, half pixels: readable from across the plot without filling the screen up close.
	gui.Size = UDim2.new(2, 130, 0.75, 49)
	gui.StudsOffset = Vector3.new(0, EMPTY_INFO_OFFSET, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 70

	textLabel("Name", gui, WHITE).Size = UDim2.fromScale(1, 0.4)

	local stats = Instance.new("Frame")
	stats.Name = "Stats"
	stats.BackgroundTransparency = 1
	stats.Position = UDim2.fromScale(0, 0.44)
	stats.Size = UDim2.fromScale(1, 0.34)
	stats.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.02, 0)
	layout.Parent = stats

	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.LayoutOrder = 1
	coin.Size = UDim2.fromScale(0.1, 0.85)
	coin.BackgroundColor3 = GOLD
	coin.BorderSizePixel = 0
	coin.Parent = stats
	round(coin, UDim.new(1, 0))
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.DominantAxis = Enum.DominantAxis.Height
	aspect.Parent = coin
	local rim = Instance.new("UIStroke")
	rim.Color = Color3.fromRGB(110, 70, 20)
	rim.Thickness = 2
	rim.Parent = coin
	local hole = Instance.new("Frame")
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.fromScale(0.3, 0.3)
	hole.BackgroundColor3 = INK
	hole.BorderSizePixel = 0
	hole.Parent = coin

	local amount = textLabel("Amount", stats, GOLD)
	amount.LayoutOrder = 2
	amount.Size = UDim2.fromScale(0.42, 1)
	amount.TextXAlignment = Enum.TextXAlignment.Left

	local level = Instance.new("Frame")
	level.Name = "Level"
	level.LayoutOrder = 3
	level.Size = UDim2.fromScale(0.24, 0.9)
	level.BackgroundColor3 = INK
	level.BackgroundTransparency = 0.15
	level.Parent = stats
	round(level, UDim.new(0.35, 0))
	local edge = Instance.new("UIStroke")
	edge.Color = GOLD
	edge.Thickness = 1.5
	edge.Transparency = 0.3
	edge.Parent = level
	local levelText = textLabel("Text", level, WHITE)
	levelText.AnchorPoint = Vector2.new(0.5, 0.5)
	levelText.Position = UDim2.fromScale(0.5, 0.5)
	levelText.Size = UDim2.fromScale(0.8, 0.8)

	-- "x2" / "x3": copies stacked on this pedestal (hidden for one copy).
	local stack = Instance.new("Frame")
	stack.Name = "Stack"
	stack.LayoutOrder = 4
	stack.Size = UDim2.fromScale(0.16, 0.9)
	stack.BackgroundColor3 = GOLD
	stack.BackgroundTransparency = 0.05
	stack.Visible = false
	stack.Parent = stats
	round(stack, UDim.new(0.35, 0))
	local stackText = textLabel("Text", stack, INK)
	stackText.TextStrokeTransparency = 1
	stackText.AnchorPoint = Vector2.new(0.5, 0.5)
	stackText.Position = UDim2.fromScale(0.5, 0.5)
	stackText.Size = UDim2.fromScale(0.8, 0.8)

	local tag = textLabel("Tag", gui, GOLD)
	tag.Position = UDim2.fromScale(0, 0.8)
	tag.Size = UDim2.fromScale(1, 0.2)

	gui.Parent = top
	return gui
end

local function relicLook(state: SlotState): (string, Color3)
	local relic = state.Id and RelicConfig.ById[state.Id]
	local name = if relic then relic.Name else (state.Id or "")
	local size = SizeConfig.normalize(state.Size)
	if size then
		name = `{SizeConfig.Label[size]} {name}`
	end
	local mutation = state.Mutation and MutationConfig.ById[state.Mutation]
	if mutation then
		return MutationConfig.prefix(state.Mutation) .. name, Color3.fromHex(mutation.Color)
	end
	if size == "Titanic" then
		return name, GOLD
	elseif size == "Huge" then
		return name, Color3.fromRGB(160, 210, 255)
	end
	local tier = relic and RarityConfig.Get(relic.Tier)
	return name, if tier then Color3.fromHex(tier.Color) else WHITE
end

-- Dec 8 (Denis: "give Huge/Titanic a title to identify", mutations "not just dots"): badges over a
-- filled pedestal, readable from across the plot: HUGE / TITANIC and the mutation with its income
-- multiplier ("GOLDEN x1.5").
local HUGE_BLUE = Color3.fromRGB(160, 210, 255)
-- Studs the badge plate sits toward the camera, by relic size (a Titanic display is ~8 studs wide).
local BADGE_PULL = { Normal = 2.5, Huge = 3.5, Titanic = 5 }

local function pill(parent: Instance, name: string, order: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.LayoutOrder = order
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.Size = UDim2.fromScale(0, 1)
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = parent
	round(frame, UDim.new(0.5, 0))
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 9)
	padding.PaddingRight = UDim.new(0, 9)
	padding.Parent = frame
	local edge = Instance.new("UIStroke")
	edge.Color = INK
	edge.Thickness = 2
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = frame
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Size = UDim2.fromScale(0, 1)
	text.Font = Enum.Font.FredokaOne
	text.TextSize = 18
	text.TextColor3 = INK
	text.Parent = frame
	return frame
end

local function buildBadges(top: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "Badges"
	gui.Size = UDim2.fromOffset(260, 26)
	gui.LightInfluence = 0
	-- Huge / Titanic relics cover the spot under them: updateBadges pulls the plate toward the
	-- camera instead of AlwaysOnTop (AlwaysOnTop plates did not draw at all in the Dec 8 test).
	gui.MaxDistance = FAR_INFO_DISTANCE
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = gui
	pill(gui, "SizePill", 1)
	pill(gui, "MutationPill", 2)
	gui.Parent = top
	return gui
end

local function multiplierText(value: number): string
	return "x" .. string.format("%g", value)
end

local function updateBadges(top: BasePart, state: SlotState)
	local size = if state.Owned and state.Id then SizeConfig.normalize(state.Size) else nil
	local mutation = if state.Owned and state.Id and state.Mutation then MutationConfig.ById[state.Mutation] else nil
	local gui = top:FindFirstChild("Badges") :: BillboardGui?
	if not size and not mutation then
		if gui then
			gui.Enabled = false
		end
		return
	end
	gui = gui or buildBadges(top)
	local badges = gui :: BillboardGui
	badges.Enabled = true
	-- A nameplate between the pedestal top and the relic (the name line above only shows up close).
	-- Camera-space Z pulls it in front of the relic, more for the bigger sizes.
	badges.StudsOffset = Vector3.new(0, 0.9, BADGE_PULL[size or "Normal"] or BADGE_PULL.Normal)
	local sizePill = badges:FindFirstChild("SizePill") :: Frame
	local mutationPill = badges:FindFirstChild("MutationPill") :: Frame
	sizePill.Visible = size ~= nil
	if size then
		sizePill.BackgroundColor3 = if size == "Titanic" then GOLD else HUGE_BLUE
		local text = sizePill:FindFirstChild("Text") :: TextLabel
		local relic = state.Id and RelicConfig.ById[state.Id]
		text.Text = `{string.upper(size)} {multiplierText(SizeConfig.incomeMult(size, relic and relic.Tier))}`
	end
	mutationPill.Visible = mutation ~= nil
	if mutation then
		mutationPill.BackgroundColor3 = Color3.fromHex(mutation.Color)
		local text = mutationPill:FindFirstChild("Text") :: TextLabel
		text.Text = `{string.upper(mutation.Name)} {MutationConfig.incomeTag(mutation.Id)}`
	end
end

local function updateInfo(top: BasePart, state: SlotState)
	local gui = (top:FindFirstChild("Info") or buildInfo(top)) :: BillboardGui
	local name = gui:FindFirstChild("Name") :: TextLabel
	local stats = gui:FindFirstChild("Stats") :: Frame
	local amount = stats:FindFirstChild("Amount") :: TextLabel
	local level = stats:FindFirstChild("Level") :: Frame
	local stack = stats:FindFirstChild("Stack") :: Frame
	local tag = gui:FindFirstChild("Tag") :: TextLabel
	local copies = if state.Owned and state.Id then state.Stack or 1 else 0
	local stackText = stack:FindFirstChild("Text") :: TextLabel
	stack.Visible = copies > 1
	stackText.Text = `x{copies}`
	local height = if state.Owned and state.Id
		then INFO_OFFSET + (SizeConfig.scaleOf(state.Size) - 1) * INFO_OFFSET_PER_SCALE
		elseif state.Owned then EMPTY_INFO_OFFSET
		else UNBOUGHT_INFO_OFFSET
	gui.StudsOffset = Vector3.new(0, height, 0)
	updateBadges(top, state)

	if not state.Owned and state.Golden then
		-- The pass slot: a gold dais with its name up close, never a price.
		gui.Enabled = true
		gui.MaxDistance = NEAR_INFO_DISTANCE
		stats.Visible = false
		name.Text, name.TextColor3 = "Golden Pedestal", GOLD
		level.Visible = false
		tag.Text = `Game pass: its relic earns +{math.round((Config.Shop.GoldenIncomeFactor - 1) * 100)}%`
		return
	end
	if not state.Owned then
		local isNext = state.IsNext == true
		-- Only the next pedestal to buy shows a label (2026-11-09: every sealed slot showing its
		-- price crowded a new player's view).
		gui.Enabled = state.Price ~= nil and isNext
		-- The next pedestal to buy stays readable from across the plot.
		gui.MaxDistance = FAR_INFO_DISTANCE
		stats.Visible = true
		name.Text = if isNext then `Pedestal {state.Slot}` else "Sealed pedestal"
		name.TextColor3 = if isNext then WHITE else GREY
		amount.Text = Format.number(state.Price or 0)
		amount.TextColor3 = if isNext then GOLD else GREY
		level.Visible = false
		tag.Text = if not isNext then ""
			elseif state.Gated then `Unlocks at Rebirth {state.NeedsRebirths}`
			else "Buy it in the Pedestals menu"
		return
	end
	amount.TextColor3 = GOLD
	-- Owned pedestals label themselves only up close, and an empty one shows nothing (Dec 5
	-- review: a dozen floating names, rates and "Empty pedestal" tags read as label soup).
	gui.Enabled = state.Id ~= nil
	gui.MaxDistance = NEAR_INFO_DISTANCE
	stats.Visible = state.Id ~= nil
	if state.Id then
		name.Text, name.TextColor3 = relicLook(state)
	else
		name.Text, name.TextColor3 = "Empty pedestal", GREY
	end
	amount.Text = Format.rate(state.IncomePerSec or 0)
	level.Visible = true
	local levelText = level:FindFirstChild("Text") :: TextLabel
	levelText.Text = `Lv {state.Level or 1}`
	-- Huge / Titanic now have their own badge above (updateBadges). Stacked copies say what the
	-- "x2" chip means on the tag line (Dec 15, Denis: the stacking info only showed in the menu).
	tag.Text = if state.Locked
		then "LOCKED"
		elseif copies > 1 then `{copies} stacked, +{math.floor((Config.Economy.PedestalStackShare or 0) * 100 + 0.5)}% each`
		else ""
end

-- The collect pad's floating amount: coin + gold number, brighter rune when CE is waiting.
local PAD_GLOW_IDLE = 0.78
local PAD_GLOW_READY = 0.25

local function buildStoredGui(pad: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "Stored"
	gui.Size = UDim2.new(1.6, 70, 0.6, 26)
	gui.StudsOffset = Vector3.new(0, 2.4, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 60
	gui.AlwaysOnTop = false

	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.03, 0)
	layout.Parent = row

	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.LayoutOrder = 1
	coin.Size = UDim2.fromScale(0.2, 0.8)
	coin.BackgroundColor3 = GOLD
	coin.BorderSizePixel = 0
	coin.Parent = row
	round(coin, UDim.new(1, 0))
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.DominantAxis = Enum.DominantAxis.Height
	aspect.Parent = coin
	local rim = Instance.new("UIStroke")
	rim.Color = Color3.fromRGB(110, 70, 20)
	rim.Thickness = 2
	rim.Parent = coin
	local hole = Instance.new("Frame")
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.fromScale(0.3, 0.3)
	hole.BackgroundColor3 = INK
	hole.BorderSizePixel = 0
	hole.Parent = coin

	local amount = textLabel("Amount", row, GOLD)
	amount.LayoutOrder = 2
	amount.Size = UDim2.fromScale(0.62, 1)
	amount.TextXAlignment = Enum.TextXAlignment.Left
	amount.TextStrokeColor3 = INK
	amount.TextStrokeTransparency = 0

	gui.Parent = pad
	return gui
end

local function showStored(pedestal: Instance, owned: boolean, stored: number)
	local pad = pedestal:FindFirstChild("CollectPad") :: BasePart?
	if not pad then
		return
	end
	local glow = pedestal:FindFirstChild("CollectGlow") :: BasePart?
	local ready = owned and stored >= 0.01
	pad.Transparency = if owned then 0 else 1
	pad.CanCollide = owned
	for _, name in { "CollectTrim", "CollectBase", "CollectLink" } do
		local part = pedestal:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Transparency = if owned then 0 else 1
			if name ~= "CollectLink" then
				part.CanCollide = owned
			end
		end
	end
	local glowT = if not owned then 1 elseif ready then PAD_GLOW_READY else PAD_GLOW_IDLE
	if glow then
		glow.Transparency = glowT
	end
	-- The seal's ring and marks glow with the core.
	for _, part in pedestal:GetChildren() do
		if part.Name == "CollectRune" and part:IsA("BasePart") then
			part.Transparency = glowT
		end
	end
	local gui = (pad:FindFirstChild("Stored") or buildStoredGui(pad)) :: BillboardGui
	-- Nothing waiting: no floating "0" (2026-11-09: four zeros greeted every new player).
	gui.Enabled = ready
	local amount = (gui:FindFirstChild("Row") :: Frame):FindFirstChild("Amount") :: TextLabel
	amount.Text = Format.number(stored)
	amount.TextColor3 = if ready then GOLD else GREY
end

-- Cheap per-tick update of one pedestal's waiting CE (no rebuild of the display).
function PedestalVisuals.SetStored(plot: Model?, slot: number, stored: number)
	local folder = plot and plot:FindFirstChild("Pedestals")
	local pedestal = folder and folder:FindFirstChild("Pedestal" .. slot)
	if pedestal then
		showStored(pedestal, true, stored)
	end
end

function PedestalVisuals.Apply(plot: Model?, slots: { SlotState })
	local folder = plot and plot:FindFirstChild("Pedestals")
	if not folder then
		return
	end
	for _, state in slots do
		local pedestal = folder:FindFirstChild("Pedestal" .. state.Slot)
		if not pedestal or not pedestal:IsA("Model") then
			continue
		end
		local base = pedestal:FindFirstChild("Base") :: BasePart
		local top = pedestal:FindFirstChild("Top") :: BasePart
		local glow = pedestal:FindFirstChild("Glow") :: BasePart
		-- Unbought: no stand (no ghost, no lid), just the dais and its ring.
		local standTransparency = if state.Owned then 0 else 1
		local lid = pedestal:FindFirstChild("SealLid")
		local lidSeal = pedestal:FindFirstChild("LidSeal")
		if lid and lid:IsA("BasePart") then
			lid.Transparency = 1
		end
		if lidSeal and lidSeal:IsA("BasePart") then
			lidSeal.Transparency = 1
		end
		-- An imported RelicPedestal model ("Look") replaces the primitive base and top, which stay
		-- as invisible colliders and display anchors.
		local look = pedestal:FindFirstChild("Look")
		if look then
			for _, part in look:GetDescendants() do
				if part:IsA("BasePart") and part.Name ~= "Collider" and part.Name ~= "LightAnchor" then
					part.Transparency = standTransparency
				end
			end
		end
		base.Transparency = if look then 1 else standTransparency
		top.Transparency = if look then 1 else standTransparency
		local uplight = pedestal:FindFirstChild("Uplight")
		local up = uplight and uplight:FindFirstChild("PedestalUplight")
		-- A soft pool of light only under a stand that holds a relic (Dec 10 map review).
		if up and up:IsA("Light") then
			up.Enabled = state.Owned and state.Id ~= nil
		end
		base.CanCollide = state.Owned
		top.CanCollide = state.Owned
		local level = state.Level or 1
		glow.Transparency = if state.Owned
			then 0.8 - 0.6 * (level - 1) / (Config.Economy.PedestalMaxLevel - 1)
			else 1
		-- The sigil under the relic takes its rarity colour (spirit purple when empty).
		local relic = state.Owned and state.Id and RelicConfig.ById[state.Id]
		local tier = relic and RarityConfig.Get(relic.Tier)
		glow.Color = if tier then Color3.fromHex(tier.Color) else SPIRIT

		local key = if state.Owned and state.Id
			then `{state.Id}|{state.Mutation or ""}|{state.Size or ""}`
			else ""
		if pedestal:GetAttribute("ShownKey") ~= key then
			pedestal:SetAttribute("ShownKey", key)
			local old = pedestal:FindFirstChild("RelicDisplay")
			if old then
				old:Destroy()
			end
			for _, light in top:GetChildren() do
				if light:GetAttribute("RelicLight") then
					light:Destroy()
				end
			end
			if state.Owned and state.Id then
				buildDisplay(pedestal, top, state.Id, state.Mutation, state.Size)
			end
		end
		showStack(pedestal, top, if state.Owned then state else nil, if state.Owned and state.Id then state.Stack or 1 else 0)

		updateInfo(top, state)
		showStored(pedestal, state.Owned, if state.Owned then state.Stored or 0 else 0)
		-- Read by the owner's hold-E prompt (PedestalPrompts).
		pedestal:SetAttribute("Owned", state.Owned)
		pedestal:SetAttribute("RelicName", if state.Owned and state.Id then (relicLook(state)) else "")
		pedestal:SetAttribute("IncomePerSec", if state.Owned then state.IncomePerSec or 0 else 0)
		local size = if state.Size == "Huge" or state.Size == "Titanic" then state.Size else ""
		pedestal:SetAttribute(
			"RelicGroup",
			if state.Owned and state.Id then `{state.Id}|{state.Mutation or ""}|{size}` else ""
		)
	end
end

-- Unclaimed look: free starting slots empty, first buyable slot as a ghost.
function PedestalVisuals.Reset(plot: Model?)
	local slots = {}
	for slot = 1, Config.Plots.MaxPedestals do
		local owned = slot <= Config.Plots.StartingPedestals
		table.insert(slots, {
			Slot = slot,
			Owned = owned,
			Level = 1,
			IsNext = slot == Config.Plots.StartingPedestals + 1,
			Price = Config.Economy.SlotPrices[slot],
		})
	end
	table.insert(slots, { Slot = Config.Plots.GoldenSlot, Owned = false, Golden = true })
	PedestalVisuals.Apply(plot, slots)
	local folder = plot and plot:FindFirstChild("Pedestals")
	if folder then
		for _, pedestal in folder:GetChildren() do
			local top = pedestal:FindFirstChild("Top")
			local info = top and top:FindFirstChild("Info")
			if info and info:IsA("BillboardGui") then
				info.Enabled = false
			end
			local pad = pedestal:FindFirstChild("CollectPad")
			local stored = pad and pad:FindFirstChild("Stored")
			if stored and stored:IsA("BillboardGui") then
				stored.Enabled = false
			end
		end
	end
end

return PedestalVisuals
