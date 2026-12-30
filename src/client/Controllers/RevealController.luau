-- Reveal presentation (GDD 3.2). Every reward is already granted and saved by the server; this
-- only shows it. Small finds: spectral projection + soft tick (the feed line is DiscoveryFeed).
-- Medium/Large finds: an overlay card with the relic model, rarity flash and sound; Large adds a
-- dim backdrop, light rays and a camera zoom. Any click or tap skips the reveal on screen. A mutation shows from
-- the first frame (Dec 6 playtest: the base relic first, then "+ MUTATION", read as a normal find
-- that changed its mind); it gets the longer hold. Overlays queue in arrival order (Presentation queue); extra
-- ones are coalesced into "+N more rare finds". Nothing here touches scanning or movement.
-- Legendary and rarer finds always get the overlay (unless Reveals is Off), with a full-width band
-- behind the card (rarity name, "1 in N") that grows with the tier, and the world dimmed. These have
-- no Skip button: they stay on screen until the player clicks or taps anywhere.
-- Reveal animation Off shows Legendary+ at once, fully built (still waiting for a click), and sends
-- the rest to the feed. Camera zoom is relative to CameraFov.Rest, so overlapping reveals never stack.
-- Scan finds arrive through RollReel once the roll reel has landed on them. A hunt's finds arrive
-- after the hunt papers (HuntRolls): only the new ones get a reveal then.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicModels = require(ReplicatedStorage.Shared.RelicModels)
local RewardPresentation = require(ReplicatedStorage.Shared.RewardPresentation)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local CameraFov = require(script.Parent.Parent.Effects.CameraFov)
local MutationVFX = require(script.Parent.Parent.Effects.MutationVFX)
local RelicProjection = require(script.Parent.Parent.Effects.RelicProjection)
local Odds = require(script.Parent.Parent.UI.Odds)
local RollReel = require(script.Parent.Parent.UI.RollReel)
local UIKit = require(script.Parent.Parent.UI.UIKit)
local UnlockShow = require(script.Parent.Parent.UI.UnlockShow)
local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)

local RevealController = {}

local MEDIUM_INDEX = RarityConfig.IndexById[Config.Reveal.MediumTier]
local LARGE_INDEX = RarityConfig.IndexById[Config.Reveal.LargeTier]
-- Bigger than it was (400 x 300) so the relic itself carries the moment.
local CARD_SIZE = Vector2.new(460, 360)
local CAMERA_ZOOM_FOV = 12
-- Sparks drifting up behind a reveal's relic.
local MOTES = 14
-- Glow rings behind the relic: { size as a share of the glow, transparency }.
local GLOW_RINGS = { { 1, 0.93 }, { 0.75, 0.9 }, { 0.5, 0.86 }, { 0.3, 0.82 } }
-- The pulsing tier glow behind a Legendary+ card, and the most a full-screen flash may cover
-- (Dec 10: the old 0.35 flash and 0.5 glow washed the whole screen in the rarity colour).
local GLOW_TRANSPARENCY = 0.72
local FLASH_FLOOR = 0.78
-- From this tier up every find gets the overlay and the full-width band.
local BAND_INDEX = RarityConfig.IndexById.Legendary or 5
-- Dec 21 (tester: "blasted with common notifications" in the first rolls): only Rare+ gets the centre card.
local CARD_INDEX = RarityConfig.IndexById.Rare or 3
-- Room above and below the card for the rarity name and the odds.
local BAND_MARGIN = 92
local BAND_STEP_HEIGHT = 34
-- A banded reveal ignores clicks this long after it appears, so a click meant for the roll button
-- doesn't close a Legendary before the player sees it.
local BAND_CLOSE_GUARD = 0.6
-- With nobody there (the AFK camera), a card that waits for a tap makes room again after this long.
local AWAY_CARD_SECONDS = 15

-- Where a bought Starter Pack's relic says it is from (ShopService).
local STARTER_SOURCE = "Starter Pack"
local STARTER_LIGHT = Color3.fromRGB(255, 196, 70)

local SOURCE_TEXT: { [string]: string } = {
	Scan = "Found by your Spirit Resonator",
	Capture = "Sealed with Hold to Bind",
	Bonus = "Bonus discovery from a hunt",
	["Login Gift"] = "7-day login gift",
	Debug = "Debug grant",
}

type Ui = {
	Dim: Frame,
	Glow: Frame,
	Backdrop: Frame,
	BackGlow: Frame,
	Motes: { Frame },
	Band: Frame,
	BandTitle: TextLabel,
	Flash: Frame,
	Card: Frame,
	Stroke: UIStroke,
	Halo: UIStroke,
	Picture: Frame,
	PictureTint: UIGradient,
	PictureEdge: UIStroke,
	NameShine: UIGradient,
	Rays: Frame,
	Viewport: ViewportFrame,
	TierLabel: TextLabel,
	NameLabel: TextLabel,
	OddsLabel: TextLabel,
	MutationLabel: TextLabel,
	NoteLabel: TextLabel,
	SkipButton: TextButton,
}

-- Dec 9 card look (Denis: "see how clean these images are"): the relic in its own framed picture,
-- a big name and a spaced-out rarity line in the rarity colour. Cohesion pass the same evening
-- (Denis: "the rolling is a different text"): the game's one font and the bright look, a light
-- card tinted by the rarity with an ink border, the relic on a rarity-coloured picture.
local THIN_SPACE = utf8.char(0x2009)
local PICTURE_SIZE = Vector2.new(300, 218)

local function spaced(text: string): string
	local chars = {}
	for _, code in utf8.codes(text) do
		table.insert(chars, utf8.char(code))
	end
	return table.concat(chars, THIN_SPACE)
end

local ui: Ui
local queue = Presentation.newQueue(Config.Reveal.MaxQueued)
local running = false
local skipRequested = false
local showing = false
local showingLarge = false
-- The Starter Pack's card has been up (what else is in the pack waits for it).
local packShown = false
local closeAllowedAt = 0
local holdUntil = 0
-- The AFK camera is running; `missed` holds the cards that left untapped meanwhile.
local away = false
local missed = Presentation.newQueue(Config.Reveal.MaxQueued)
local model: BasePart? = nil
local modelBase = CFrame.new()

local function tierIndex(relicId: string): number
	local relic = RelicConfig.ById[relicId]
	return if relic then RarityConfig.IndexById[relic.Tier] or 1 else 1
end

-- How big a find is shown: by its rarity, but the relic of a bought Starter Pack always gets the big
-- card (it is all the thanks a buyer sees), whatever its rarity.
local function shownIndex(result: any): number
	if result.Source == STARTER_SOURCE then
		return RarityConfig.IndexById.Mythic or 1
	end
	return tierIndex(result.Id)
end

local function build(screen: ScreenGui): Ui
	local colors = UIKit.Colors
	-- The dim and flash reach the window's edges, past the phone's safe area (UIKit.coverWindow).
	local dim = UIKit.create("Frame", {
		Name = "RevealDim",
		-- Deep ink, not black (Dec 9): the world goes dark around the find, the card stays bright.
		BackgroundColor3 = Color3.fromRGB(16, 12, 28),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 30,
		Parent = screen,
	})
	local flash = UIKit.create("Frame", {
		Name = "RevealFlash",
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 31,
		Parent = screen,
	})
	UIKit.coverWindow(dim)
	UIKit.coverWindow(flash)
	-- Full-width band behind the card for Legendary and up: rarity name above, odds below.
	local band = UIKit.create("Frame", {
		Name = "RevealBand",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.new(1, 0, 0, CARD_SIZE.Y + 2 * BAND_MARGIN),
		-- White, so the Fade gradient's colours (set per reveal) show exactly.
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 31,
		Parent = screen,
	}, {
		UIKit.create("UIGradient", {
			Name = "Fade",
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.15, 0.1),
				NumberSequenceKeypoint.new(0.85, 0.1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	local function bandEdge(y: number)
		UIKit.create("Frame", {
			Name = "Edge",
			AnchorPoint = Vector2.new(0, y),
			Position = UDim2.fromScale(0, y),
			Size = UDim2.new(1, 0, 0, 3),
			BackgroundColor3 = colors.Gold,
			BorderSizePixel = 0,
			ZIndex = 31,
			Parent = band,
		})
	end
	bandEdge(0)
	bandEdge(1)
	local bandTitle = UIKit.label({
		Name = "Title",
		FontFace = UIKit.TitleFont,
		TextSize = 60,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 66),
		ZIndex = 31,
		Parent = band,
	})
	UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 4, LineJoinMode = Enum.LineJoinMode.Round, Parent = bandTitle })
	-- The odds live on the card's tier line only (Dec 9: "1 in 341" showed twice). The close hint
	-- sits just under the card, in the band's bottom margin.
	local skipHint = UIKit.label({
		Name = "SkipHint",
		Text = "Tap anywhere to close",
		TextSize = 20,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 1, -BAND_MARGIN / 2),
		Size = UDim2.new(1, 0, 0, 24),
		ZIndex = 31,
		Parent = band,
	})
	UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 2.5, LineJoinMode = Enum.LineJoinMode.Round, Parent = skipHint })

	-- Legendary and up: a pulsing glow of the tier color behind the card.
	local glow = UIKit.create("Frame", {
		Name = "RevealGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(CARD_SIZE.X + 90, CARD_SIZE.Y + 90),
		BackgroundColor3 = colors.Accent,
		BackgroundTransparency = GLOW_TRANSPARENCY,
		Visible = false,
		ZIndex = 32,
		Parent = screen,
	}, {
		UIKit.corner(60),
		UIKit.create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.2),
				NumberSequenceKeypoint.new(0.7, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	-- The card keeps the old 0.65 phone floor (the HUD's is 0.8) so it still fits inside its band.
	UIKit.scaler(glow, 0.65)
	local card = UIKit.create("Frame", {
		Name = "RevealCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y),
		BackgroundColor3 = colors.Panel,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 33,
		Parent = screen,
	}, { UIKit.corner(16), UIKit.padding(12) })
	UIKit.scaler(card, 0.65)
	local stroke = UIKit.stroke(colors.Accent, 3, 0)
	stroke.Parent = card
	UIKit.skinPanel(card)
	stroke.Thickness = 3.5
	stroke.Transparency = 0
	-- Soft glow just outside the edge.
	local haloFrame = UIKit.create("Frame", {
		Name = "Halo",
		Position = UDim2.fromOffset(-17, -17),
		Size = UDim2.new(1, 34, 1, 34),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = card,
	}, { UIKit.corner(20) })
	local halo = UIKit.stroke(colors.Accent, 6, 0.82)
	halo.Parent = haloFrame

	-- Backdrop: the card is lit by the find (tier-tinted gradient, a glow behind the relic, sparks
	-- drifting up) instead of one flat color. Colors are set per reveal.
	local backdrop = UIKit.create("Frame", {
		Name = "Backdrop",
		Position = UDim2.fromOffset(-12, -12),
		Size = UDim2.new(1, 24, 1, 24),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		ZIndex = 1,
		Parent = card,
	}, {
		UIKit.corner(16),
		UIKit.create("UIGradient", { Name = "Tint", Rotation = 90 }),
	})
	-- Soft radial glow behind the relic: stacked faint rings, brightest in the middle.
	-- The relic's framed picture: tinted by the rarity, its own thin glowing edge, the glow rings and
	-- rays clipped inside it.
	local picture = UIKit.create("Frame", {
		Name = "Picture",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 32),
		Size = UDim2.fromOffset(PICTURE_SIZE.X, PICTURE_SIZE.Y),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = card,
	}, { UIKit.corner(14) })
	local pictureTint = UIKit.create("UIGradient", { Name = "Tint", Rotation = 90, Parent = picture })
	local pictureEdge = UIKit.stroke(UIKit.Ink, 3, 0)
	pictureEdge.Parent = picture
	local backGlow = UIKit.create("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 300),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = picture,
	})
	for _, ring in GLOW_RINGS do
		UIKit.create("Frame", {
			Name = "Ring",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(ring[1], ring[1]),
			BackgroundTransparency = ring[2],
			ZIndex = 2,
			Parent = backGlow,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	local motes: { Frame } = {}
	for index = 1, MOTES do
		table.insert(motes, UIKit.create("Frame", {
			Name = "Mote",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(index / (MOTES + 1), 1),
			Size = UDim2.fromOffset(4, 4),
			Rotation = 45,
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = backdrop,
		}))
	end
	local rays = UIKit.create("Frame", {
		Name = "Rays",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 300),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = picture,
	})
	for index = 0, 3 do
		UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, 10),
			Rotation = index * 45,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.88,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = rays,
		}, {
			UIKit.create("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end

	local tierLabel = UIKit.label({
		Name = "Tier",
		TextSize = 28,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 30),
		ZIndex = 34,
		Parent = card,
	})
	local viewport = UIKit.create("ViewportFrame", {
		Name = "Model",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(205, 200, 215),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -1, -1),
		ZIndex = 4,
		Parent = picture,
	})
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 1.2, 8), Vector3.new(0, 0.3, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local nameLabel = UIKit.label({
		Name = "RelicName",
		FontFace = UIKit.TitleFont,
		TextSize = 28,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 258),
		Size = UDim2.new(1, 0, 0, 32),
		ZIndex = 34,
		Parent = card,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 28, Parent = nameLabel })
	local nameShine = UIKit.create("UIGradient", { Rotation = 90, Parent = nameLabel })
	local oddsLabel = UIKit.label({
		Name = "Odds",
		FontFace = UIKit.TitleFont,
		TextSize = 14,
		TextColor3 = colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 292),
		Size = UDim2.new(1, 0, 0, 18),
		ZIndex = 34,
		Parent = card,
	})
	local mutationLabel = UIKit.label({
		Name = "Mutation",
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 312),
		Size = UDim2.new(1, 0, 0, 24),
		Visible = false,
		ZIndex = 34,
		Parent = card,
	})
	local noteLabel = UIKit.label({
		Name = "Note",
		TextSize = 13,
		-- Shrinks to fit beside the Skip button instead of being cut off.
		TextScaled = true,
		TextColor3 = colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, -90, 0, 18),
		ZIndex = 34,
		Parent = card,
	})
	UIKit.create("UITextSizeConstraint", { Name = "Fit", MaxTextSize = 100, Parent = noteLabel })
	local skipButton = UIKit.button({
		Name = "Skip",
		Text = "Skip",
		TextSize = 15,
		BackgroundColor3 = colors.Card,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(80, 30),
		Visible = false,
		ZIndex = 35,
		Parent = card,
	}, function()
		RevealController.Skip()
	end)

	return {
		Dim = dim,
		Glow = glow,
		Backdrop = backdrop,
		BackGlow = backGlow,
		Motes = motes,
		Band = band,
		BandTitle = bandTitle,
		Flash = flash,
		Card = card,
		Stroke = stroke,
		Halo = halo,
		Picture = picture,
		PictureTint = pictureTint,
		PictureEdge = pictureEdge,
		NameShine = nameShine,
		Rays = rays,
		Viewport = viewport,
		TierLabel = tierLabel,
		NameLabel = nameLabel,
		OddsLabel = oddsLabel,
		MutationLabel = mutationLabel,
		NoteLabel = noteLabel,
		SkipButton = skipButton,
	}
end

-- The card's bottom strip holds the note (and Skip), so the mutation/size line would sit on top of
-- it: while that line shows, the model, name and odds move up to make room.
local LINE_SHIFT = 22

-- Where the lines under the picture sit. Phones (Dec 10 phone pass): the card stays at 0.65 to fit
-- its band, so the odds and the note read as 5-9 px; there the picture gives up 42 px and the odds
-- and the note (two lines) get bigger type.
type Lines = {
	Picture: number,
	Name: number,
	Odds: number,
	OddsSize: number,
	OddsHeight: number,
	Mutation: number,
	NoteHeight: number,
	NoteMax: number,
	Skip: Vector2,
}
local NORMAL_LINES: Lines = {
	Picture = PICTURE_SIZE.Y,
	Name = 258,
	Odds = 292,
	OddsSize = 14,
	OddsHeight = 18,
	Mutation = 312,
	NoteHeight = 18,
	NoteMax = 100,
	Skip = Vector2.new(80, 30),
}
local COMPACT_LINES: Lines = {
	Picture = PICTURE_SIZE.Y - 42,
	Name = 216,
	Odds = 250,
	OddsSize = 18,
	OddsHeight = 22,
	Mutation = 274,
	NoteHeight = 36,
	NoteMax = 17,
	Skip = Vector2.new(90, 36),
}
local lines = NORMAL_LINES
local extraLine = false

local function layoutLines(withExtraLine: boolean)
	extraLine = withExtraLine
	local shift = if withExtraLine then LINE_SHIFT else 0
	ui.Picture.Size = UDim2.fromOffset(PICTURE_SIZE.X, lines.Picture - shift)
	ui.NameLabel.Position = UDim2.fromOffset(0, lines.Name - shift)
	ui.OddsLabel.Position = UDim2.fromOffset(0, lines.Odds - shift)
	ui.MutationLabel.Position = UDim2.fromOffset(0, lines.Mutation - shift)
end

local function applyLines(compact: boolean)
	lines = if compact then COMPACT_LINES else NORMAL_LINES
	ui.OddsLabel.TextSize = lines.OddsSize
	ui.OddsLabel.Size = UDim2.new(1, 0, 0, lines.OddsHeight)
	ui.NoteLabel.Size = UDim2.new(1, -(lines.Skip.X + 10), 0, lines.NoteHeight)
	ui.NoteLabel.TextWrapped = compact
	local fit = ui.NoteLabel:FindFirstChild("Fit") :: UITextSizeConstraint?
	if fit then
		fit.MaxTextSize = lines.NoteMax
	end
	ui.SkipButton.Size = UDim2.fromOffset(lines.Skip.X, lines.Skip.Y)
	layoutLines(extraLine)
end

local function setModel(relicId: string, sizeId: string?)
	if model then
		model:Destroy()
		model = nil
	end
	local part = RelicModels.build(relicId, CFrame.new(), 1.15 * SizeConfig.scaleOf(sizeId))
	if not part then
		return
	end
	part.Parent = ui.Viewport
	model = part
	modelBase = part.CFrame
	-- Frame the relic so it fills the view whatever its size (thin swords used to look tiny):
	-- back the camera off just enough for its largest side, plus a little room to turn.
	local camera = ui.Viewport.CurrentCamera
	if camera then
		local extent = part.Size.Magnitude
		local distance = extent / (2 * math.tan(math.rad(camera.FieldOfView / 2))) * 1.05
		camera.CFrame = CFrame.lookAt(Vector3.new(0, extent * 0.12, distance), Vector3.zero)
	end
end

local function flash(color: Color3, from: number, seconds: number)
	if Settings.LowEffects() then
		return
	end
	ui.Flash.BackgroundColor3 = color
	ui.Flash.BackgroundTransparency = math.max(from, FLASH_FLOOR)
	ui.Flash.Visible = true
	UIKit.tween(ui.Flash, seconds, { BackgroundTransparency = 1 })
end

-- Waits up to `seconds`; returns false if the player skipped.
local function waitUnlessSkipped(seconds: number): boolean
	local deadline = os.clock() + seconds
	while os.clock() < deadline do
		if skipRequested then
			return false
		end
		task.wait(0.03)
	end
	return not skipRequested
end

local function play(entry: Presentation.Entry, dropped: number)
	local result = entry.Result
	local relic = RelicConfig.ById[result.Id]
	if not relic then
		return
	end
	local category: Presentation.Category = entry.Category
	local large = category == "Large"
	local mutation: string? = result.Mutation
	local sizeId = SizeConfig.normalize(result.Size)
	local baseSeconds, mutationSeconds = Presentation.durations(category, mutation ~= nil, Config.Reveal)
	if sizeId == "Titanic" then
		baseSeconds += 0.6
	elseif sizeId == "Huge" then
		baseSeconds += 0.25
	end
	local instant = Settings.Get("RevealAnimation") == "Off"
	if instant then
		baseSeconds, mutationSeconds = 0, 0
	end
	-- Dec 9 (Denis: "why is a Mythic in white"): the card is always in its rarity's colour. The
	-- size is in the name and tier line, the mutation only colours its own line.
	-- An exclusive relic, and the Starter Pack's whichever it is, says EXCLUSIVE and where it came from
	-- instead, in its variant's colour.
	local variant = mutation and MutationConfig.ById[mutation]
	local exclusive = relic.Exclusive or (if variant and variant.MatchBest then variant.Exclusive else nil)
	local accent = exclusive and MutationVFX.Color(mutation :: any) or UIKit.tierColor(relic.Tier)
	local tier = RarityConfig.Get(relic.Tier)
	local tierName = if exclusive then "Exclusive" elseif tier then tier.Name else relic.Tier
	local low = Settings.LowEffects() or instant
	local prefix = if result.First
		then "NEW! "
		elseif result.NewSize
		then "NEW SIZE! "
		elseif result.NewVariant
		then "NEW VARIANT! "
		else ""

	-- The Starter Pack: its chest bursts open first, then the relic's card.
	if result.Source == STARTER_SOURCE then
		if not instant then
			UnlockShow.OpenChest(STARTER_LIGHT)
		end
		packShown = true
	end
	skipRequested = false
	showing = true
	showingLarge = large
	RollReel.HideResult()
	RollReel.SetCovered(true)
	setModel(relic.Id, sizeId)
	ui.TierLabel.Text = string.upper(if sizeId then `{SizeConfig.Label[sizeId]} · {tierName}` else tierName)
	if result.Source == "Fortune Slip" then
		ui.TierLabel.Text = `FORTUNE SLIP · {ui.TierLabel.Text}`
	end
	-- The tier line and odds lifted toward white: on the rarity-tinted dark card the pure rarity
	-- colour (an Epic purple on purple) was hard to read.
	ui.TierLabel.TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.35)
	ui.NameLabel.Text = string.upper(prefix .. Odds.displayName(relic.Id, mutation, sizeId))
	ui.NameLabel.TextColor3 = Color3.new(1, 1, 1)
	ui.NameShine.Color = ColorSequence.new(Color3.fromRGB(255, 250, 240), accent:Lerp(Color3.new(1, 1, 1), 0.45))
	ui.OddsLabel.Text = spaced(string.upper(exclusive or (string.gsub(Odds.describe(relic.Id, nil), "|", "·"))))
	ui.OddsLabel.TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.4)
	ui.MutationLabel.Visible = false
	layoutLines(false)
	-- Dec 10 (Denis: the reveal was "too bright"): a theme-dark card lit by its rarity: the rim, a
	-- tint sinking into the card and a deep rarity-coloured frame round the relic, instead of a white
	-- card with a pastel wash.
	ui.Stroke.Color = accent
	ui.Halo.Color = accent
	ui.PictureEdge.Color = UIKit.Ink
	ui.PictureTint.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, accent:Lerp(UIKit.Bright.BodyLow, 0.5)),
		ColorSequenceKeypoint.new(1, accent:Lerp(UIKit.Ink, 0.62)),
	})
	-- The mutation is part of the find from the start: its line, colour and look on the model.
	local mutationColor: Color3? = nil
	if mutation then
		local mutationInfo = MutationConfig.ById[mutation]
		mutationColor = MutationVFX.Color(mutation) or accent
		ui.MutationLabel.Text = if mutationInfo and mutationInfo.MatchBest
			then "Always earns as much as your best relic!"
			else `+ {string.upper(mutation)} MUTATION{if mutationInfo then `  (x{mutationInfo.IncomeMultiplier} income)` else ""}`
		ui.MutationLabel.TextColor3 = mutationColor
		ui.MutationLabel.Visible = true
		layoutLines(true)
		if model then
			MutationVFX.Apply(model, mutation, { Highlight = false, Particles = false })
		end
	end
	local worth = if exclusive then "" else RewardPresentation.worthKeeping(result, relic.Tier)
	local note = worth
	if note == "" then
		note = SOURCE_TEXT[result.Source] or ""
	elseif SOURCE_TEXT[result.Source] then
		note = `{worth}  ·  {SOURCE_TEXT[result.Source]}`
	end
	if dropped > 0 then
		note = `+{dropped} more rare find{if dropped == 1 then "" else "s"}`
	end
	ui.NoteLabel.Text = note
	ui.Rays.Visible = not low
	local tint = ui.Backdrop:FindFirstChild("Tint") :: UIGradient
	tint.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, UIKit.Bright.Body:Lerp(accent, 0.42)),
		ColorSequenceKeypoint.new(0.5, UIKit.Bright.Body:Lerp(accent, 0.14)),
		ColorSequenceKeypoint.new(1, UIKit.Bright.BodyLow),
	})
	for _, ring in ui.BackGlow:GetChildren() do
		if ring:IsA("Frame") then
			ring.BackgroundColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.2)
		end
	end
	for _, mote in ui.Motes do
		mote.BackgroundColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.5)
		mote.Visible = not low
	end
	for _, ray in ui.Rays:GetChildren() do
		if ray:IsA("Frame") then
			ray.BackgroundColor3 = accent
		end
	end

	-- Legendary and up: the full-width band, bigger and bolder per tier, and the dim.
	local index = shownIndex(result)
	local banded = index >= BAND_INDEX
	-- A Fortune Slip's find also stays until it is tapped away (Dec 11: it used to be rolled over).
	local slip = result.Source == "Fortune Slip"
	local waitForClick = banded or slip
	local step = index - BAND_INDEX
	ui.SkipButton.Visible = not banded
	closeAllowedAt = if waitForClick then os.clock() + BAND_CLOSE_GUARD else 0
	ui.Band.Visible = banded
	-- The band says the rarity in big letters; the card keeps the model, name and note.
	ui.TierLabel.Visible = not banded
	local function place(position: UDim2)
		ui.Card.Position = position
		ui.Glow.Position = position
		ui.Band.Position = position
	end
	place(UDim2.fromScale(0.5, 0.45))
	if banded then
		local cardScale = ui.Card:FindFirstChildOfClass("UIScale")
		local scale = if cardScale then cardScale.Scale else 1
		local cardHeight = CARD_SIZE.Y * scale
		-- Short screens (landscape phones, about 320 px under the top bar): the band's margins and
		-- the rarity name shrink so the band fits the screen, and the reveal moves down just enough
		-- for its top to stay on screen. The band used to come out 420-550 px tall there, with the
		-- rarity name above the top edge (Dec 11 review).
		local screenHeight = (ui.Band.Parent :: GuiBase2d).AbsoluteSize.Y
		local margin = BAND_MARGIN + step * BAND_STEP_HEIGHT / 2
		local shrink = math.min(1, math.max(30, (screenHeight - cardHeight) / 2) / margin)
		margin *= shrink
		local height = cardHeight + 2 * margin
		place(UDim2.new(0.5, 0, 0, math.max(screenHeight * 0.45, height / 2)))
		local hint = ui.Band:FindFirstChild("SkipHint") :: TextLabel?
		if hint then
			hint.Position = UDim2.new(0, 0, 1, -margin / 2)
		end
		ui.BandTitle.Text = string.upper(if sizeId then `{SizeConfig.Label[sizeId]} {tierName}` else tierName)
		-- The rarity name a little softened toward the theme's light text: bold, not blinding.
		ui.BandTitle.TextColor3 = accent:Lerp(UIKit.Bright.Text, 0.3)
		ui.BandTitle.TextSize = math.max(24, math.floor((60 + step * 8) * shrink))
		ui.BandTitle.Size = UDim2.new(1, 0, 0, ui.BandTitle.TextSize + 6)
		-- A deep night band, nearly solid (Dec 9: at 0.55 and see-through, the lit world showed
		-- through and it read as a pale wash; Dec 10: a band in the rarity colour itself flooded a
		-- phone screen in orange). The rarity only glows in its middle, behind the card, and in
		-- the thin edges.
		local bright = UIKit.Bright
		local fade = ui.Band:FindFirstChild("Fade") :: UIGradient
		fade.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, bright.BodyLow),
			ColorSequenceKeypoint.new(0.25, bright.Body),
			ColorSequenceKeypoint.new(0.5, bright.Body:Lerp(accent, 0.35)),
			ColorSequenceKeypoint.new(0.75, bright.Body),
			ColorSequenceKeypoint.new(1, bright.BodyLow),
		})
		for _, edge in ui.Band:GetChildren() do
			if edge.Name == "Edge" and edge:IsA("Frame") then
				edge.BackgroundColor3 = accent
				edge.BackgroundTransparency = 0.2
			end
		end
		local rainbow = ui.BandTitle:FindFirstChild("Rainbow")
		if rainbow then
			rainbow:Destroy()
		end
		if relic.Tier == "Cosmic" and not Settings.LowEffects() then
			UIKit.create("UIGradient", {
				Name = "Rainbow",
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 120, 120)),
					ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 230, 120)),
					ColorSequenceKeypoint.new(0.66, Color3.fromRGB(130, 220, 255)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 140, 255)),
				}),
				Parent = ui.BandTitle,
			})
			ui.BandTitle.TextColor3 = Color3.new(1, 1, 1)
		end
		ui.Glow.BackgroundColor3 = accent
		ui.Glow.Visible = not Settings.LowEffects()
		if instant then
			ui.Band.Size = UDim2.new(1, 0, 0, height)
		else
			ui.Band.Size = UDim2.new(1, 0, 0, height * 0.4)
			UIKit.tween(ui.Band, 0.28, { Size = UDim2.new(1, 0, 0, height) }, Enum.EasingStyle.Back)
		end
	end
	local dimmed = large or banded
	local dimTo = if large then 0.4 else 0.5
	ui.Dim.Visible = dimmed
	-- While a banded reveal waits for its click, the dim sinks clicks so they reach no button below.
	ui.Dim.Active = banded
	ui.Dim.BackgroundTransparency = if instant then dimTo else 1
	if dimmed and not instant then
		UIKit.tween(ui.Dim, 0.3, { BackgroundTransparency = dimTo })
	end
	ui.Card.BackgroundTransparency = 0.05
	ui.Card.Visible = true
	if instant then
		ui.Card.Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y)
	else
		ui.Card.Size = UDim2.fromOffset(CARD_SIZE.X * 0.8, CARD_SIZE.Y * 0.8)
		UIKit.tween(ui.Card, 0.22, { Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y) }, Enum.EasingStyle.Back)
		flash(accent, if large then 0.8 else 0.88, if large then 0.9 else 0.45)
		RelicProjection.Spawn(relic.Id, mutation, category, baseSeconds + mutationSeconds, low, sizeId)
	end
	Sounds.PlayReveal(if large then "RevealLarge" else "RevealMedium")
	if mutationColor then
		Sounds.PlayReveal("Mutation")
		if not instant then
			task.delay(0.15, flash, mutationColor, if large then 0.84 else 0.9, 0.5)
		end
	end

	local camera = workspace.CurrentCamera
	local baseFov = CameraFov.Rest()
	local zoom = large and not instant and Settings.Get("Camera") == "On" and camera ~= nil
	if zoom and camera and baseFov then
		UIKit.tween(camera, 0.35, { FieldOfView = baseFov - CAMERA_ZOOM_FOV })
	end

	local finished = waitUnlessSkipped(baseSeconds + mutationSeconds)
	if finished and sizeId and not mutation then
		ui.MutationLabel.Text = `+ {string.upper(sizeId)} SIZE  (×{SizeConfig.incomeMult(sizeId, relic.Tier)} income)`
		ui.MutationLabel.TextColor3 = accent
		ui.MutationLabel.Visible = true
		layoutLines(true)
		waitUnlessSkipped(if instant then 0 else 0.45)
	end

	if zoom and camera and baseFov then
		UIKit.tween(camera, 0.5, { FieldOfView = baseFov })
	end
	-- Legendary and up (and a Fortune Slip's find) stay on screen until the player clicks or taps.
	local leaveAt = math.huge
	while waitForClick and not skipRequested do
		leaveAt = if away then math.min(leaveAt, os.clock() + AWAY_CARD_SECONDS) else math.huge
		if os.clock() >= leaveAt then
			Presentation.push(missed, entry)
			break
		end
		task.wait(0.03)
	end
	showingLarge = false
	showing = false
	ui.Dim.Active = false
	ui.SkipButton.Visible = false
	-- A skipped reveal vanishes at once; a finished or clicked-away banded one fades out.
	if not skipRequested or waitForClick then
		UIKit.tween(ui.Card, 0.18, { BackgroundTransparency = 1, Size = UDim2.fromOffset(CARD_SIZE.X * 0.9, CARD_SIZE.Y * 0.9) })
		if ui.Dim.Visible then
			UIKit.tween(ui.Dim, 0.25, { BackgroundTransparency = 1 })
		end
		if ui.Band.Visible then
			UIKit.tween(ui.Band, 0.18, { Size = UDim2.fromScale(1, 0) })
		end
		task.wait(0.2)
	end
	ui.Card.Visible = false
	ui.Glow.Visible = false
	ui.Band.Visible = false
	ui.Dim.Visible = false
	ui.Flash.Visible = false
	RollReel.SetCovered(false)
	if slip then
		RollReel.ReleaseSlip()
	end
end

-- The next card to play. While a Fortune Slip has the screen only its own card may come up: the rest
-- stay in line until it is closed.
local function nextEntry(): (any, number)
	if not RollReel.SlipPlaying() then
		return Presentation.pop(queue)
	end
	for index, item in queue.Items do
		if item.Result and item.Result.Source == "Fortune Slip" then
			return table.remove(queue.Items, index), 0
		end
	end
	return nil, 0
end

local function runQueue()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while true do
			while os.clock() < holdUntil or UnlockShow.IsPlaying() or UnlockShow.PopUp() do
				task.wait(0.1)
			end
			local entry, dropped = nextEntry()
			if not entry then
				if #queue.Items == 0 then
					break
				end
				task.wait(0.1)
				continue
			end
			local ok, err = pcall(play, entry, dropped)
			if not ok then
				warn(`[RevealController] {err}`)
				showing = false
				ui.Card.Visible = false
				ui.Glow.Visible = false
				ui.Band.Visible = false
				ui.Dim.Visible = false
				ui.Dim.Active = false
				RollReel.SetCovered(false)
				if entry.Result and entry.Result.Source == "Fortune Slip" then
					RollReel.ReleaseSlip()
				end
			end
		end
		running = false
	end)
end

local function onResults(results: { any }, hunt: boolean)
	if type(results) ~= "table" then
		return
	end
	local mode = tostring(Settings.Get("Reveals"))
	local instant = Settings.Get("RevealAnimation") == "Off"
	local low = Settings.LowEffects()
	local smallShown = 0
	for _, result in results do
		if type(result) ~= "table" or type(result.Id) ~= "string" then
			continue
		end
		local index = shownIndex(result)
		local sizeId = SizeConfig.normalize(result.Size)
		-- Dec 9 (Denis: "mutations shouldn't cover the whole screen unless it's actually better than
		-- what you have"): the centre card is only for a relic never found before or a find that now
		-- heads a pedestal (result.Upgrade, from the server). New mutations, new sizes and repeats
		-- get their line in the top feed (DiscoveryFeed) and nothing in the middle of the screen.
		-- A Fortune Slip always gets its card: it is a gift the player chose to open.
		local slip = result.Source == "Fortune Slip"
		-- Dec 21: new Commons/Uncommons get the feed line and the small projection only, so the first
		-- card a new player sees is their first Rare (beginner's luck).
		local bought = result.Source == STARTER_SOURCE
		local big = (index >= CARD_INDEX and (result.First == true or result.Upgrade == true)) or slip or bought
		local category: Presentation.Category = "Small"
		if big then
			category = Presentation.category(index, MEDIUM_INDEX, LARGE_INDEX, true)
			if category == "Small" then
				category = "Medium"
			end
			if sizeId == "Titanic" then
				category = "Large"
			end
		end
		if hunt and not big then
			-- The hunt papers already showed every find.
			continue
		end
		if not slip and not bought then
			category = Presentation.applyMode(category, mode)
		end
		-- Reveal animation Off: only Legendary+ keep a card; the rest are in the feed already.
		if instant and index < BAND_INDEX and category ~= "Small" and not slip then
			continue
		end
		if hunt and category == "Small" then
			continue
		end
		if category == "Small" then
			local relic = RelicConfig.ById[result.Id]
			local tier = if relic then relic.Tier else nil
			-- Ordinary Common/Uncommon Normal dupes: feed summary only — no spectral spam.
			if RewardPresentation.isOrdinaryDupe(result, tier) then
				continue
			end
			-- Common..Rare (Normal size) get ScanSeal's light seal (burst + name pop) instead.
			if index < MEDIUM_INDEX and not sizeId then
				continue
			end
			-- One soft projection per batch for notable Small finds (Epic repeats).
			if smallShown == 0 and os.clock() >= holdUntil then
				RelicProjection.Spawn(result.Id, result.Mutation, "Small", Config.Reveal.SmallSeconds, low, sizeId)
				Sounds.PlayReveal("RevealSmall")
			end
			smallShown += 1
		else
			Presentation.push(queue, {
				Category = category,
				Score = Presentation.score(index, result.Mutation ~= nil) + SizeConfig.rank(sizeId) * 3,
				Seq = 0,
				Keep = slip or bought,
				Result = result,
			})
		end
	end
	runQueue()
end

-- Holds overlay reveals (they stay queued) for up to `seconds`, e.g. while a capture animation
-- and its summary card are on screen. Release lets the queue continue right away.
function RevealController.Hold(seconds: number)
	holdUntil = math.max(holdUntil, os.clock() + seconds)
end

function RevealController.Release()
	holdUntil = 0
end

-- While the AFK camera runs, cards that wait for a tap leave by themselves; the best of them come back
-- when the player does.
function RevealController.SetAway(on: boolean)
	away = on
	if on then
		return
	end
	local kept = missed
	missed = Presentation.newQueue(Config.Reveal.MaxQueued)
	for _, entry in kept.Items do
		Presentation.push(queue, entry)
	end
	queue.Dropped += kept.Dropped
	runQueue()
end

-- Ends the reveal on screen right away (Skip button, any click or tap, Enter, gamepad B). A banded
-- (Legendary+) reveal ignores this for its first BAND_CLOSE_GUARD seconds.
function RevealController.Skip()
	if showing and os.clock() >= closeAllowedAt and not UnlockShow.IsUp() then
		skipRequested = true
	end
end

function RevealController.IsShowingLarge(): boolean
	return showingLarge
end

-- Any card is up.
function RevealController.IsShowing(): boolean
	return showing
end

function RevealController.PackShown(): boolean
	return packShown
end

function RevealController.Start(screen: ScreenGui)
	CameraFov.Rest()
	ui = build(screen)
	UIKit.watchCompact(applyLines)
	RollReel.OnResults(onResults)

	RunService.RenderStepped:Connect(function(dt)
		if not ui.Card.Visible then
			return
		end
		if model then
			modelBase = CFrame.Angles(0, dt * 1.6, 0) * modelBase
			model.CFrame = modelBase
		end
		if ui.Rays.Visible then
			ui.Rays.Rotation = (ui.Rays.Rotation + dt * 25) % 360
		end
		local now = os.clock()
		for index, mote in ui.Motes do
			if mote.Visible then
				-- Each spark rises on its own loop, swaying a little, fading near the top.
				local t = (now * (0.18 + (index % 5) * 0.04) + index * 0.37) % 1
				mote.Position = UDim2.fromScale(index / (#ui.Motes + 1) + math.sin(now * 1.3 + index) * 0.02, 1 - t)
				mote.BackgroundTransparency = 0.1 + t * 0.9
			end
		end
		local breathe = 1 + math.sin(now * 2.2) * 0.04
		ui.BackGlow.Size = UDim2.fromOffset(300 * breathe, 300 * breathe)
		if ui.Glow.Visible then
			ui.Glow.BackgroundTransparency = GLOW_TRANSPARENCY + math.sin(os.clock() * 3) * 0.08
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		local enter = input.KeyCode == Enum.KeyCode.Return and not gameProcessed
		local click = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if enter or click or input.KeyCode == Enum.KeyCode.ButtonB then
			RevealController.Skip()
		end
	end)
end

return RevealController
