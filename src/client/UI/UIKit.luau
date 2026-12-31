-- Shared UI building kit: the "dark mystic shrine" style (ink panels, gold trim, spirit violet),
-- fonts, instance helpers, skinned panels/buttons and screen-size scaling.
-- Style rules:
--   * Panels: plum-to-ink gradient and ONE warm border (skinPanel). No inner lines or corner
--     studs: the frame stays quiet so the content (relics, icons, rewards) is what stands out.
--   * Cards inside menus are told apart by tone, not by more outlines (skinCard).
--   * Gold means value (CE, maxed, rewards); violet means action; vermilion means danger/close.
--   * Anything that spends CE is a jade "Buy" price button: verb, coin, amount (priceButton).
--     When it can't be afforded it turns dark and pressing it says how much CE is missing.
--   * Headings use TitleFont; numbers and body text use Font.
--   * Every button is juiced by Motion (hover, press, sounds); never animate with raw Size changes.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Format)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local IconAssets = require(script.Parent.IconAssets)
local Motion = require(script.Parent.Motion)

local UIKit = {}

UIKit.Font = Enum.Font.FredokaOne
-- One font family across the game (the old serif titles made the UI look like two games glued
-- together): titles use the same face as the HUD.
UIKit.TitleFont = Font.fromEnum(Enum.Font.FredokaOne)

-- The old dark palette, kept for drawings that were made for it (Icons).
UIKit.DarkColors = {
	Panel = Color3.fromRGB(17, 13, 24),
	Card = Color3.fromRGB(33, 26, 44),
	Text = Color3.fromRGB(246, 238, 224),
	SubText = Color3.fromRGB(182, 170, 158),
	Accent = Color3.fromRGB(152, 100, 236),
	Track = Color3.fromRGB(11, 9, 15),
	Gold = Color3.fromRGB(240, 194, 104),
	Red = Color3.fromRGB(222, 74, 62),
	Trim = Color3.fromRGB(205, 164, 96),
	Plum = Color3.fromRGB(46, 30, 62),
	Cyan = Color3.fromRGB(130, 220, 255),
	Jade = Color3.fromRGB(62, 170, 108),
	-- Action colours (2026-11-08): each kind of button says what it does by colour.
	Coral = Color3.fromRGB(232, 92, 72), -- sell (items leave for CE)
	Azure = Color3.fromRGB(64, 150, 236), -- equip / place
	Mint = Color3.fromRGB(96, 214, 140), -- switch on
}

-- The colour theme, in one place (Dec 10, Denis: the white "bright" windows "hurt the eyes"; the
-- layout stays, the colours change). "Night Shrine": deep violet windows with lighter violet
-- cards, ONE light text colour for everything on them (no dark-on-light text, so a label reads the
-- same on a window or a card), ink outlines, and button colours a notch under neon so they pop on
-- the dark panels without glaring. Rarity colours stay vivid: they are the content.
local THEME = {
	Body = Color3.fromRGB(58, 44, 102), -- window, top of its gradient
	BodyLow = Color3.fromRGB(42, 31, 78), -- window, bottom
	Inset = Color3.fromRGB(75, 60, 128), -- cards inside a window, top
	InsetLow = Color3.fromRGB(72, 54, 123), -- cards, bottom
	InsetEdge = Color3.fromRGB(106, 88, 168), -- card rim
	Text = Color3.fromRGB(244, 240, 255), -- body text on windows and cards
	TextSoft = Color3.fromRGB(189, 178, 224), -- secondary text
	Unknown = Color3.fromRGB(107, 98, 144), -- undiscovered / locked
	Track = Color3.fromRGB(31, 23, 64), -- progress bar track
	Secondary = Color3.fromRGB(90, 76, 140), -- secondary ("Dark") button
	WindowRim = Color3.fromRGB(142, 121, 219), -- thin light rim inside a window's ink border
	Green = Color3.fromRGB(79, 191, 90),
	Gold = Color3.fromRGB(242, 180, 58),
	Red = Color3.fromRGB(224, 72, 92),
	Blue = Color3.fromRGB(74, 143, 234),
	Purple = Color3.fromRGB(154, 92, 240),
	Gray = Color3.fromRGB(126, 118, 153),
	Cyan = Color3.fromRGB(94, 200, 238),
	Coral = Color3.fromRGB(238, 122, 64),
	-- The faint sparkle pattern on windows (image transparency).
	PatternTransparency = 0.94,
}

-- The old colour names (Dec 9 cohesion pass: every screen built from them follows the theme).
-- Text is white headline text (it gets an ink outline, see autoInk); SubText is soft body text;
-- Trim is the ink border colour.
UIKit.Colors = {
	Panel = THEME.Body,
	Card = THEME.Inset,
	Text = Color3.fromRGB(255, 255, 255),
	SubText = THEME.TextSoft,
	Accent = THEME.Purple,
	Track = THEME.Track,
	Gold = THEME.Gold,
	Red = THEME.Red,
	Trim = Color3.fromRGB(24, 18, 38),
	Plum = THEME.BodyLow,
	Cyan = THEME.Cyan,
	Jade = THEME.Green,
	Coral = THEME.Coral,
	Azure = THEME.Blue,
	Mint = THEME.Green,
}
local INK = Color3.fromRGB(24, 18, 38)

-- Light text gets a round ink outline (thicker for bigger text) so it reads on the white panels
-- and over the world; dark text (ink body copy) gets none, and a text's own outline is kept.
-- Runs once per text object; it follows later colour and text changes.
local function luminance(color: Color3): number
	return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
end
-- Light or strongly coloured (tier names, red / gold headings) text is outlined; soft ink body copy
-- (InkSoft, low saturation) is not.
local function wantsInk(color: Color3): boolean
	local high = math.max(color.R, color.G, color.B)
	local saturation = if high > 0 then (high - math.min(color.R, color.G, color.B)) / high else 0
	local light = luminance(color)
	return light > 0.6 or (light > 0.3 and saturation > 0.45)
end
-- Text objects already watched (weak keys, so a clone or a destroyed label is never mistaken
-- for one that is watched).
local inked: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function autoInk(gui: TextLabel | TextButton)
	if inked[gui] then
		return
	end
	inked[gui] = true
	local function apply()
		if not gui.Parent then
			return
		end
		-- The outline is found by name every time: a skin helper may have destroyed it, and a
		-- cloned label arrives with one already.
		local found = gui:FindFirstChild("AutoInk")
		local stroke: UIStroke? = if found and found:IsA("UIStroke") then found else nil
		for _, child in gui:GetChildren() do
			if child ~= stroke and child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
				-- The text has its own outline: that one wins.
				if stroke then
					stroke:Destroy()
				end
				return
			end
		end
		local light = gui.Text ~= "" and wantsInk(gui.TextColor3)
		if light and not stroke then
			local made = Instance.new("UIStroke")
			made.Name = "AutoInk"
			made.Color = INK
			made.LineJoinMode = Enum.LineJoinMode.Round
			made.Parent = gui
			stroke = made
		elseif stroke and not light then
			stroke:Destroy()
			stroke = nil
		end
		if stroke then
			local size = if gui.TextScaled then gui.AbsoluteSize.Y * 0.75 else gui.TextSize
			-- Scaled text capped by a size constraint is drawn at that cap, not the box height: an
			-- outline sized to a tall chip turned 13 px words into blobs (Auto-Sell chips, Dec 10).
			local cap = gui:FindFirstChildOfClass("UITextSizeConstraint")
			if gui.TextScaled and cap then
				size = math.min(size, cap.MaxTextSize)
			end
			stroke.Thickness = math.clamp(size / 9, 1.25, 3.5)
			-- A UIStroke ignores TextTransparency (Studio check, Dec 9), so it follows it by hand:
			-- fading text would otherwise leave its outline behind.
			stroke.Transparency = gui.TextTransparency
		end
	end
	task.defer(apply)
	gui:GetPropertyChangedSignal("TextColor3"):Connect(apply)
	gui:GetPropertyChangedSignal("Text"):Connect(apply)
	gui:GetPropertyChangedSignal("TextTransparency"):Connect(apply)
	-- A custom outline added or removed later, and labels made before they are parented.
	gui.ChildAdded:Connect(apply)
	gui.ChildRemoved:Connect(apply)
	gui.AncestryChanged:Connect(apply)
	if gui.TextScaled then
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(apply)
	end
end
UIKit.autoInk = autoInk

-- Every text object on the player's screens gets autoInk, including the many made straight with
-- UIKit.create; called once by the client entry point.
function UIKit.autoInkScreens(playerGui: Instance)
	local function consider(child: Instance)
		if child:IsA("TextLabel") or child:IsA("TextButton") then
			autoInk(child)
		end
	end
	for _, child in playerGui:GetDescendants() do
		consider(child)
	end
	playerGui.DescendantAdded:Connect(consider)
end

type Props = { [string]: any }

function UIKit.create(className: string, props: Props?, children: { Instance }?): any
	local instance = Instance.new(className)
	local parent = nil
	if props then
		for key, value in props do
			if key == "Parent" then
				parent = value
			else
				(instance :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function UIKit.corner(radius: number): UICorner
	return UIKit.create("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function UIKit.stroke(color: Color3, thickness: number, transparency: number?): UIStroke
	return UIKit.create("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UIKit.padding(pixels: number): UIPadding
	local amount = UDim.new(0, pixels)
	return UIKit.create("UIPadding", {
		PaddingTop = amount,
		PaddingBottom = amount,
		PaddingLeft = amount,
		PaddingRight = amount,
	})
end

-- Vertical light-to-shade gradient; it multiplies the background color, so recoloring still works.
local function sheen(): UIGradient
	return UIKit.create("UIGradient", {
		Name = "Sheen",
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 165, 180)),
	})
end

-- Rounded text button with hover/press juice and sounds; `onClick` runs on mouse, touch and
-- gamepad activation.
function UIKit.button(props: Props, onClick: (() -> ())?): TextButton
	local button = UIKit.create("TextButton", {
		Font = UIKit.Font,
		TextSize = 14,
		TextColor3 = UIKit.Colors.Text,
		BackgroundColor3 = UIKit.Colors.Accent,
		AutoButtonColor = false,
	}, { UIKit.corner(8), sheen() })
	for key, value in props do
		if key ~= "Parent" then
			(button :: any)[key] = value
		end
	end
	button.Parent = props.Parent
	autoInk(button)
	Motion.button(button)
	if onClick then
		button.Activated:Connect(function()
			if button:GetAttribute("Disabled") ~= true then
				onClick()
			end
		end)
	end
	return button
end

function UIKit.label(props: Props): TextLabel
	local defaults: Props = {
		BackgroundTransparency = 1,
		Font = UIKit.Font,
		TextColor3 = UIKit.Colors.Text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for key, value in props do
		defaults[key] = value
	end
	if props.FontFace then
		defaults.Font = nil
	end
	local label = UIKit.create("TextLabel", defaults)
	autoInk(label)
	return label
end

-- Name of a square icon button, straddling its bottom edge with a thick dark outline so it never
-- sits on the icon. Leave room under the button (grid padding) for the lower half.
function UIKit.iconCaption(button: GuiObject, text: string, textSize: number?): TextLabel
	local size = textSize or 15
	local label = UIKit.label({
		Name = "Caption",
		Text = text,
		TextSize = size,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -1),
		Size = UDim2.new(1, 20, 0, size + 2),
		ZIndex = 4,
		Parent = button,
	})
	UIKit.create("UIStroke", {
		Color = Color3.fromRGB(18, 10, 26),
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = label,
	})
	return label
end

-- A small value pill on an icon button's top-left corner ("x1.72", "35/92"); hide it when empty.
function UIKit.iconChip(button: GuiObject): TextLabel
	-- 14 px (was 12): under the phone HUD scale (0.8) a 12 px chip read as 7-10 px.
	local chip = UIKit.label({
		Name = "Chip",
		Text = "",
		TextSize = 14,
		TextColor3 = UIKit.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0.05,
		BackgroundColor3 = UIKit.Colors.Plum,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(-6, 2),
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 4,
		Parent = button,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = chip })
	UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = chip })
	UIKit.stroke(UIKit.Colors.Trim, 1, 0.2).Parent = chip
	return chip
end

-- Section heading inside a menu: title font in the panel text colour.
function UIKit.heading(props: Props): TextLabel
	local merged: Props = { FontFace = UIKit.TitleFont, TextColor3 = THEME.Text, TextSize = 14 }
	for key, value in props do
		merged[key] = value
	end
	return UIKit.label(merged)
end

-- Fixed-size transparent cell for layouts, so whatever bounces inside never shifts its neighbours.
function UIKit.slot(parent: Instance, name: string, size: UDim2, order: number?): Frame
	return UIKit.create("Frame", {
		Name = name,
		LayoutOrder = order or 0,
		Size = size,
		BackgroundTransparency = 1,
		Parent = parent,
	})
end

-- Fills a slot and scales around its center.
function UIKit.fill(gui: GuiObject): GuiObject
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
	gui.Position = UDim2.fromScale(0.5, 0.5)
	gui.Size = UDim2.fromScale(1, 1)
	return gui
end

-- The house panel look: plum-to-ink gradient and one warm border (2 px on menus, 1.5 px on small
-- pills and tiles). Dec 5 review: the old inner line and gold corner studs on every frame were
-- the biggest "template" tell, so they are gone.
-- Dec 9 cohesion pass: the bright pill look (white fading to lavender, thick ink border); a `trim`
-- colour tints the border instead of ink.
local function borderStroke(gui: GuiObject): UIStroke
	for _, child in gui:GetChildren() do
		if child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
			return child
		end
	end
	for _, child in gui:GetChildren() do
		if child:IsA("UIStroke") and child.Name ~= "AutoInk" and not gui:IsA("TextLabel") and not gui:IsA("TextButton") then
			child.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			return child
		end
	end
	return UIKit.create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = gui })
end
UIKit.borderStroke = borderStroke

-- Paints `gradient` (a child of `gui`) with the colour stops { position, colour }.
-- A UIGradient tints an object's own text as well as its background, so on a text button or
-- label a theme-dark gradient would sink its light text into the panel colour (Dec 10: "Notes"
-- and the unselected tabs read as dim ink). Those get the brightest stop as their background and
-- a gradient of ratios to it (all near white), so the background looks the same and the text
-- stays light. Other objects get a white background and the stops themselves.
local function isText(gui: GuiObject): boolean
	return gui:IsA("TextButton") or gui:IsA("TextLabel") or gui:IsA("TextBox")
end
local function paintGradient(gui: GuiObject, gradient: UIGradient, stops: { { number } | any })
	local keypoints = {}
	if isText(gui) then
		local r, g, b = 0, 0, 0
		for _, stop in stops do
			local color: Color3 = stop[2]
			r, g, b = math.max(r, color.R), math.max(g, color.G), math.max(b, color.B)
		end
		r, g, b = math.max(r, 1 / 255), math.max(g, 1 / 255), math.max(b, 1 / 255)
		gui.BackgroundColor3 = Color3.new(r, g, b)
		for _, stop in stops do
			local color: Color3 = stop[2]
			table.insert(keypoints, ColorSequenceKeypoint.new(stop[1], Color3.new(color.R / r, color.G / g, color.B / b)))
		end
	else
		gui.BackgroundColor3 = Color3.new(1, 1, 1)
		for _, stop in stops do
			table.insert(keypoints, ColorSequenceKeypoint.new(stop[1], stop[2]))
		end
	end
	gradient.Color = ColorSequence.new(keypoints)
end
local function themeGradient(frame: GuiObject, top: Color3, bottom: Color3, gradient: UIGradient)
	paintGradient(frame, gradient, { { 0, top }, { 1, bottom } })
end

function UIKit.skinPanel(frame: GuiObject, trim: Color3?)
	frame.BackgroundTransparency = math.min(frame.BackgroundTransparency, 0.04)
	local gradient = frame:FindFirstChildOfClass("UIGradient") or UIKit.create("UIGradient", { Parent = frame })
	gradient.Rotation = 90
	themeGradient(frame, THEME.Body, THEME.BodyLow, gradient)
	local stroke = borderStroke(frame)
	stroke.Color = trim or INK
	stroke.Thickness = 2.5
	stroke.Transparency = 0
	stroke.LineJoinMode = Enum.LineJoinMode.Round
end

-- Card look for rows and tiles inside menus: soft sheen and a faint trim edge (an existing stroke,
-- e.g. a tier color, is kept).
-- (Dec 9 cohesion pass: an inset card on the window, a lighter tone with a soft rim; an `edge`
-- colour, e.g. a tier, gives a thick coloured border. A caller's own gradient is kept; a button's
-- plain sheen is replaced.)
function UIKit.skinCard(frame: GuiObject, edge: Color3?)
	frame.BackgroundTransparency = math.min(frame.BackgroundTransparency, 0.02)
	local gradient = frame:FindFirstChildOfClass("UIGradient")
	if not gradient or gradient.Name == "Sheen" or gradient.Name == "CardTint" then
		local made = gradient or UIKit.create("UIGradient", { Parent = frame })
		made.Name = "CardTint"
		made.Rotation = 90
		themeGradient(frame, THEME.Inset, THEME.InsetLow, made)
	else
		frame.BackgroundColor3 = Color3.new(1, 1, 1)
	end
	local hasBorder = false
	for _, child in frame:GetChildren() do
		if child:IsA("UIStroke") and child.Name ~= "AutoInk" then
			hasBorder = true
		end
	end
	if not hasBorder then
		local stroke = UIKit.stroke(edge or UIKit.Bright.InsetEdge, if edge then 2.5 else 2, 0)
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = frame
	end
end

-- The tinted half of the Shop card look on any frame: `tint` at the top fading to ink and a tint
-- edge. `strength` (0..1, default 0.55) is how much of the tint the top keeps. Any existing
-- UIGradient/UIStroke is replaced.
function UIKit.skinTintCard(frame: GuiObject, tint: Color3, strength: number?)
	for _, child in frame:GetChildren() do
		if child:IsA("UIGradient") or child:IsA("UIStroke") then
			child:Destroy()
		end
	end
	-- Dec 10 theme: the tint over the window colour, strongest at the top and sinking into the
	-- window at the bottom, so a gold or green card is rich instead of a glaring slab; ink border.
	-- (themeGradient keeps a text object's own text light.)
	frame.BackgroundTransparency = 0
	local keep = 0.35 + 0.5 * math.clamp(strength or 0.55, 0, 1)
	local gradient = UIKit.create("UIGradient", { Rotation = 90, Parent = frame })
	themeGradient(frame, THEME.Body:Lerp(tint, keep), THEME.BodyLow:Lerp(tint, keep * 0.55), gradient)
	local stroke = UIKit.stroke(INK, 2.5, 0)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

-- Cost buttons: jade when you can pay, dark and refusing ("Need X more CE") when you can't.
function UIKit.setAffordable(button: TextButton, affordable: boolean, cost: number)
	UIKit.skinButton(button, if affordable then "Buy" else "Dark")
	local color = if affordable then UIKit.Colors.Text else UIKit.Colors.SubText
	button.TextColor3 = color
	local price = button:FindFirstChild("Price")
	if price then
		for _, child in price:GetDescendants() do
			if child:IsA("TextLabel") then
				child.TextColor3 = color
			end
		end
	end
	button:SetAttribute("Cost", cost)
	Motion.setDisabled(button, not affordable)
end

-- Button looks: "Primary" (violet action), "Buy" (green, spends CE), "Gold" (rewards / claim),
-- "Sell" (orange, items for CE), "Equip" (blue, place / equip), "Danger" (red, confirm a loss) and
-- "Dark" (secondary, a white button with ink text). Dec 9 cohesion pass: all of them are chunky
-- bright buttons (UIKit.skinChunky) with white ink-outlined text.
local CHUNKY_KINDS: { [string]: string | Color3 } = {
	Buy = "Green",
	Danger = "Red",
	Sell = Color3.fromRGB(255, 128, 48),
	Equip = "Blue",
	Gold = "Gold",
	Dark = THEME.Secondary,
}
function UIKit.skinButton(button: GuiButton, kind: string)
	UIKit.skinChunky(button, CHUNKY_KINDS[kind] or "Purple")
	local border = button:FindFirstChild("InkBorder") :: UIStroke?
	if border then
		border.Thickness = 2.5
	end
	if button:IsA("TextButton") then
		button.TextColor3 = if kind == "Dark" then UIKit.Bright.Text else Color3.new(1, 1, 1)
	end
end

-- The CE currency mark: the Cursed Energy gem image once its id is set, otherwise a gold "mon" coin
-- (round with a square hole).
function UIKit.coin(size: number): Frame
	local gem = IconAssets.Color.CursedEnergy
	if gem and gem ~= "" then
		return UIKit.create("Frame", {
			Name = "Coin",
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
		}, {
			UIKit.create("ImageLabel", {
				Name = "Image",
				Image = gem,
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.fromScale(1, 1),
			}),
		})
	end
	local coin = UIKit.create("Frame", {
		Name = "Coin",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = UIKit.Colors.Gold,
		BorderSizePixel = 0,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIGradient", {
			Rotation = 60,
			Color = ColorSequence.new(Color3.fromRGB(255, 244, 205), Color3.fromRGB(185, 130, 50)),
		}),
		UIKit.stroke(Color3.fromRGB(110, 70, 20), math.max(1, size / 14), 0),
	})
	UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.68, 0.68),
		BackgroundTransparency = 1,
		Parent = coin,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(Color3.fromRGB(150, 100, 35), 1, 0.3),
	})
	UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.3, 0.3),
		BackgroundColor3 = UIKit.Colors.Panel,
		BorderSizePixel = 0,
		Parent = coin,
	}, { UIKit.stroke(Color3.fromRGB(110, 70, 20), 1, 0) })
	return coin
end

local function textOutline(): UIStroke
	return UIKit.create("UIStroke", { Color = Color3.fromRGB(14, 10, 20), Thickness = 1.5, Transparency = 0.35 })
end

local function row(parent: Instance, name: string, height: number, padding: number): Frame
	return UIKit.create("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		Parent = parent,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, padding),
		}),
	})
end

-- A coin followed by a number on one line (balances, income, prices). Returns the holder (sized to
-- its content) and the number label.
function UIKit.coinValue(parent: Instance, coinSize: number, textSize: number, color: Color3?): (Frame, TextLabel)
	local holder = row(parent, "CoinValue", math.max(coinSize, textSize + 4), 5)
	local coin = UIKit.coin(coinSize)
	coin.LayoutOrder = 1
	coin.Parent = holder
	local label = UIKit.label({
		Name = "Value",
		TextSize = textSize,
		TextColor3 = color or UIKit.Colors.Gold,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
		Parent = holder,
	})
	textOutline().Parent = label
	return holder, label
end

-- A button that spends CE: "<verb> (coin) <amount>" centered on one line, jade. Keep it current
-- with setPrice and setAffordable. `props.TextSize` sizes the line (default 16).
function UIKit.priceButton(props: Props, verb: string?, cost: number, onClick: (() -> ())?): TextButton
	local button = UIKit.button(props, onClick)
	button.Text = ""
	local textSize = props.TextSize or 16
	local line = row(button, "Price", textSize + 4, 6)
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.fromScale(0.5, 0.5)
	local verbLabel = UIKit.label({
		Name = "Verb",
		TextSize = textSize,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 1,
		Parent = line,
	})
	textOutline().Parent = verbLabel
	local amount, amountLabel = UIKit.coinValue(line, math.floor(textSize * 1.15), textSize, UIKit.Colors.Text)
	amount.LayoutOrder = 2
	amountLabel.Name = "Amount"
	UIKit.skinButton(button, "Buy")
	UIKit.setPrice(button, verb, cost)
	return button
end

function UIKit.setPrice(button: GuiButton, verb: string?, cost: number)
	local line = button:FindFirstChild("Price")
	if not line then
		return
	end
	local verbLabel = line:FindFirstChild("Verb") :: TextLabel
	verbLabel.Text = verb or ""
	verbLabel.Visible = verb ~= nil and verb ~= ""
	local amount = line:FindFirstChild("Amount", true) :: TextLabel
	amount.Text = Format.number(cost)
	button:SetAttribute("Cost", cost)
end

function UIKit.tween(instance: Instance, seconds: number, goal: Props, style: Enum.EasingStyle?): Tween
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goal
	)
	tween:Play()
	return tween
end

-- A soft round glow in `color` behind a relic render (cards in the Backpack, Codex and roll
-- results): the relic reads as lit by its rarity instead of sitting on a flat dark tile (Dec 5
-- review). Centered in `parent`, `size` px across, ZIndex below the render.
function UIKit.rarityGlow(parent: Instance, color: Color3, size: number): Frame
	return UIKit.create("Frame", {
		Name = "RarityGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 1,
		Active = false,
		Parent = parent,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.25),
				NumberSequenceKeypoint.new(0.55, 0.6),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

function UIKit.tierColor(tierId: string): Color3
	local tier = RarityConfig.Get(tierId)
	return if tier then Color3.fromHex(tier.Color) else UIKit.Colors.Text
end

function UIKit.mutationColor(mutationId: string): Color3
	local mutation = MutationConfig.ById[mutationId]
	return if mutation then Color3.fromHex(mutation.Color) else UIKit.Colors.Text
end

-- Centered menu window. Dec 9 cohesion pass: every menu is a bright window now (UIKit.window: white
-- body, big ink-outlined title on the top-left edge, red X); `accent` and `iconKey` are kept for the
-- callers but no longer drawn. Text inside the menu made straight with UIKit.create gets the ink
-- outline too (autoInk), so old light text reads on the white body.
-- Returns the window and the content area below the header.
function UIKit.modal(
	screen: ScreenGui,
	name: string,
	title: string,
	_accent: Color3,
	maxSize: Vector2,
	_iconKey: string?
): (Frame, Frame)
	-- Old titles were written in capitals ("PEDESTALS"); the bright titles are title case.
	local shown = title
	if title == string.upper(title) then
		shown = string.gsub(string.lower(title), "(%a)([%w']*)", function(first: string, rest: string)
			return string.upper(first) .. rest
		end)
	end
	local window, content = UIKit.window(screen, name, shown, maxSize)
	window.DescendantAdded:Connect(function(child)
		if child:IsA("TextLabel") or child:IsA("TextButton") then
			autoInk(child)
		end
	end)
	return window, content
end

-- Tab look shared by every tabbed menu: the selected tab is filled gold with dark text, the others
-- are dark cards with readable light text.
UIKit.TAB_HEIGHT = 44
UIKit.TAB_TEXT_SIZE = 18

-- An on/off switch: a pill track with a sliding knob (mint when on). Returns the button and a
-- `set(on)` that restyles it without calling `onToggle`. `onToggle` gets the new value.
function UIKit.switch(parent: Instance, on: boolean, onToggle: (boolean) -> (), props: Props?): (TextButton, (boolean) -> ())
	local colors = UIKit.Colors
	local value = on
	local track = UIKit.create("TextButton", {
		Name = "Switch",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(64, 32),
		BackgroundColor3 = colors.Track,
		Parent = parent,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	for key, v in props or {} do
		(track :: any)[key] = v
	end
	local stroke = UIKit.stroke(INK, 2.5, 0)
	stroke.Parent = track
	local knob = UIKit.create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = colors.Text,
		ZIndex = (track.ZIndex or 1) + 1,
		Parent = track,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local function set(next: boolean, animate: boolean?)
		value = next
		local goal = {
			Position = if next then UDim2.new(1, -16, 0.5, 0) else UDim2.new(0, 16, 0.5, 0),
			BackgroundColor3 = if next then colors.Text else colors.SubText,
		}
		if animate then
			TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Back), goal):Play()
			TweenService:Create(track, TweenInfo.new(0.16), { BackgroundColor3 = if next then colors.Mint else colors.Track }):Play()
		else
			knob.Position = goal.Position
			knob.BackgroundColor3 = goal.BackgroundColor3
			track.BackgroundColor3 = if next then colors.Mint else colors.Track
		end
		track:SetAttribute("On", next)
	end
	set(on)
	Motion.button(track)
	track.Activated:Connect(function()
		if track:GetAttribute("Disabled") == true then
			return
		end
		set(not value, true)
		onToggle(value)
	end)
	return track, function(next: boolean)
		if next ~= value then
			set(next, true)
		end
	end
end

function UIKit.skinTab(button: TextButton, selected: boolean)
	UIKit.skinButton(button, if selected then "Gold" else "Dark")
	-- White in both states: the button's own gradient dims its text (see paintGradient), and soft
	-- text on the violet tab fell to about 2:1. The tab's colour tells selected from not.
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextTransparency = 0
	button.TextSize = UIKit.TAB_TEXT_SIZE
	button.Font = UIKit.Font
	button:SetAttribute("Selected", selected)
end

-- A row of equal-width tab pills. `tabs` is a list of { Id, Text }; `onSelect(id)` runs on a tap.
-- Returns the bar, the buttons by id and a `select(id)` that restyles them (it does not call
-- onSelect).
function UIKit.tabBar(
	parent: Instance,
	tabs: { { Id: string, Text: string } },
	selected: string,
	onSelect: (string) -> (),
	props: Props?
): (Frame, { [string]: TextButton }, (string) -> ())
	local bar = UIKit.create("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, UIKit.TAB_HEIGHT),
		Parent = parent,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	if props then
		for key, value in props do
			(bar :: any)[key] = value
		end
	end
	local buttons: { [string]: TextButton } = {}
	local count = #tabs
	local function selectTab(id: string)
		for tabId, button in buttons do
			UIKit.skinTab(button, tabId == id)
		end
	end
	for index, tab in tabs do
		buttons[tab.Id] = UIKit.button({
			Name = `{tab.Id}Tab`,
			Text = tab.Text,
			LayoutOrder = index,
			Size = UDim2.new(1 / count, -8 * (count - 1) / count, 1, 0),
			Parent = bar,
		}, function()
			selectTab(tab.Id)
			onSelect(tab.Id)
		end)
	end
	selectTab(selected)
	return bar, buttons, selectTab
end

-- Shows a menu window, cancelling its close animation if one is playing (see MenuMotion).
function UIKit.show(window: GuiObject)
	if window:GetAttribute("Closing") then
		window:SetAttribute("Closing", nil)
	end
	window.Visible = true
end

-- The AFK camera's shot (Effects/AfkOrbit): what steps aside under a menu steps aside for it too.
function UIKit.setCinema(screen: Instance, on: boolean)
	screen:SetAttribute("Cinema", if on then true else nil)
end

-- True while any menu window on `screen` is open (closing ones don't count).
function UIKit.windowOpen(screen: Instance): boolean
	for _, child in screen:GetChildren() do
		if child:IsA("GuiObject") and child:GetAttribute("Modal") and child.Visible and not child:GetAttribute("Closing") then
			return true
		end
	end
	return false
end

-- The same, or the AFK camera runs.
function UIKit.anyMenuOpen(screen: Instance): boolean
	return screen:GetAttribute("Cinema") ~= nil or UIKit.windowOpen(screen)
end

-- Calls `callback(open)` now and whenever a menu window on `screen` opens or closes, so overlays
-- (toasts, banners, hints) can step out of the way.
function UIKit.watchMenus(screen: Instance, callback: (boolean) -> ())
	local last: boolean? = nil
	local function update()
		local open = UIKit.anyMenuOpen(screen)
		if open ~= last then
			last = open
			callback(open)
		end
	end
	local function watch(child: Instance)
		if child:IsA("GuiObject") and child:GetAttribute("Modal") then
			child:GetPropertyChangedSignal("Visible"):Connect(update)
			child:GetAttributeChangedSignal("Closing"):Connect(update)
		end
	end
	for _, child in screen:GetChildren() do
		watch(child)
	end
	-- A window that arrives open or is removed while open counts too: the touch controls hang on this.
	screen.ChildAdded:Connect(function(child)
		task.defer(function()
			watch(child)
			update()
		end)
	end)
	screen.ChildRemoved:Connect(update)
	screen:GetAttributeChangedSignal("Cinema"):Connect(update)
	update()
end

-- Side HUD that steps aside while a menu is open (Dec 9 decision with GPT 6.2: the wide menus
-- covered the left column and ran into Spirit Sight and the timers). The CE and Luck pills stay
-- so prices can still be judged. Only for objects whose Visible no other code sets: an object that
-- other code also shows and hides hides a child instead, or folds the menu into its own rule.
function UIKit.hideUnderMenus(screen: Instance, object: GuiObject)
	UIKit.watchMenus(screen, function(open: boolean)
		object.Visible = not open
	end)
end

-- Opens or closes a menu window; returns true when it is now open.
function UIKit.toggle(window: GuiObject): boolean
	local open = not window.Visible or window:GetAttribute("Closing") == true
	if open then
		UIKit.show(window)
	else
		window.Visible = false
	end
	return open
end

-- Vertical scrolling list that grows its canvas with its children.
function UIKit.scrollList(parent: Instance, padding: number): ScrollingFrame
	local list = UIKit.create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Color3.fromRGB(98, 90, 120),
		ScrollBarImageTransparency = 0.2,
		Parent = parent,
	}, {
		UIKit.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, padding) }),
	})
	-- Room for the rows' ink borders, which draw outside the row: flush rows had their left edge
	-- shaved off by the list's clipping (Denis, Dec 9, Wardrobe and Pedestals). A list that sets
	-- its own UIPadding replaces this one.
	local edge = UIKit.create("UIPadding", {
		Name = "EdgeRoom",
		PaddingLeft = UDim.new(0, 5),
		PaddingRight = UDim.new(0, 5),
		PaddingTop = UDim.new(0, 5),
		PaddingBottom = UDim.new(0, 8),
		Parent = list,
	})
	local watch: RBXScriptConnection? = nil
	local function yieldTo(child: Instance)
		if child:IsA("UIPadding") and child ~= edge then
			edge:Destroy()
			if watch then
				watch:Disconnect()
			end
			return true
		end
		return false
	end
	-- One may already be there (added by a ChildAdded handler as the list was parented).
	for _, child in list:GetChildren() do
		if yieldTo(child) then
			return list
		end
	end
	watch = list.ChildAdded:Connect(yieldTo)
	return list
end

local function getCamera(): Camera
	local camera = workspace.CurrentCamera
	while not camera do
		task.wait()
		camera = workspace.CurrentCamera
	end
	return camera
end

-- Player's "Interface size" setting (1 = 100%), applied on top of the screen-size scale.
local userScale = 1
local scaleUpdaters: { () -> () } = {}

-- Smallest HUD scale (phones). Dec 10 phone pass: at 0.65 a phone (about 750 x 320 below the top
-- bar) got 8-10 px captions and 26-36 px buttons; at 0.8 captions read and the tiles reach ~44 px,
-- and the HUD still fits the smallest phone in the Device Simulator (iPhone 7, 666 x 316).
local SCALE_FLOOR = 0.8
-- Compact layout for small screens (phones in landscape are about 390 px tall).
local COMPACT_HEIGHT = 520
local PHONE_SHRINK = 0.75

-- Keeps a panel readable on phones and not oversized on big monitors. Scales around the panel's
-- AnchorPoint. `floor` overrides the phone minimum (the reveal card keeps 0.65 so it fits its band).
-- `fitWidth` (the panel's unscaled width) also keeps it inside the screen's width, floor or not:
-- a wide strip on a small phone at a big interface size used to run off both edges (Dec 11 review).
function UIKit.scaler(panel: GuiObject, floor: number?, fitWidth: number?): UIScale
	local scale = UIKit.create("UIScale", { Parent = panel })
	local camera = getCamera()
	local function update()
		local viewport = camera.ViewportSize
		-- Phones (Dec 12, Denis: "the ui takes too much, I can't see when rolling"): the floor
		-- drops by PHONE_SHRINK on a compact screen, so the HUD shrinks to 0.6 and the reveal card
		-- to about 0.49 (second pass the same day: 0.66 still covered too much). Buttons stay
		-- about 44 px to tap.
		local low = (floor or SCALE_FLOOR) * (if viewport.Y < COMPACT_HEIGHT then PHONE_SHRINK else 1)
		local value = math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), low, 1.3) * userScale
		if fitWidth and fitWidth > 0 then
			value = math.min(value, (viewport.X - 24) / fitWidth)
		end
		scale.Scale = value
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	table.insert(scaleUpdaters, update)
	update()
	return scale
end

function UIKit.isCompact(): boolean
	return getCamera().ViewportSize.Y < COMPACT_HEIGHT
end

-- Right-edge reach (Dec 12, Denis's phone: "the icons on the right aren't even on the corner").
-- Roblox's safe area on a phone takes the same margin off both sides, though the camera cutout
-- is on one side only; the HUD's right column then floats far from the corner while the jump
-- button sits in it. Pieces on the right edge move this many pixels further out: RIGHT_REACH of
-- that margin, which still leaves room for rounded corners and a punch-hole camera. The HUD
-- screen must not clip to the safe area (Main turns ClipToDeviceSafeArea off).
local RIGHT_REACH = 0.6
local rightReach = 0
local reachWatchers: { (number) -> () } = {}
-- Top-bar row (Dec 12, Denis: "can we not move the fast travel buttons higher"): the middle of
-- the free part of Roblox's top bar (GuiService.TopbarInset), in the tracked screen's offsets
-- (negative: the HUD screen starts under the bar). nil when there is no top bar to share.
-- Full-window layers (Dec 13, Denis: "the spirit sight doesn't cover the full screen on mobile,
-- the same issue as the intro, make sure these bugs don't happen again"). A ScreenGui covers only
-- Roblox's safe area unless its ScreenInsets is None, and the safe area on a phone leaves a strip
-- on both sides. So anything meant to cover the screen (dims, flashes, washes, veils, cuts) goes
-- through UIKit.overlayGui (a ScreenGui of its own) or UIKit.coverWindow (a layer on a HUD
-- screen). tests/specs/ui_coverage_spec.luau keeps raw ScreenGuis out of the client, and in Studio
-- a watchdog warns about any painted full-screen layer that stops short of the window's edges.
local windowProbe: ScreenGui? = nil
local covers: { [GuiObject]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local topRowY: number? = nil
local topRowWidth = 0
local topRowWatchers: { (number?) -> () } = {}

-- Measures the safe area of `screen` (DeviceSafeInsets) against a probe with no insets.
function UIKit.trackRightReach(screen: ScreenGui)
	local probe = Instance.new("ScreenGui")
	probe.Name = "SafeAreaProbe"
	probe.ResetOnSpawn = false
	-- Only the horizontal edges are measured. ScreenInsets goes last: IgnoreGuiInset is a legacy
	-- switch that rewrites ScreenInsets when set (Dec 12 review).
	probe.IgnoreGuiInset = true
	probe.ScreenInsets = Enum.ScreenInsets.None
	probe.Parent = screen.Parent
	windowProbe = probe
	local function fitAll()
		for frame in covers do
			UIKit.fitWindow(frame)
		end
	end
	probe:GetPropertyChangedSignal("AbsolutePosition"):Connect(fitAll)
	probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitAll)
	screen:GetPropertyChangedSignal("AbsolutePosition"):Connect(fitAll)
	local function measure()
		local fullRight = probe.AbsolutePosition.X + probe.AbsoluteSize.X
		local safeRight = screen.AbsolutePosition.X + screen.AbsoluteSize.X
		local reach = math.floor(math.max(0, fullRight - safeRight) * RIGHT_REACH)
		if reach ~= rightReach then
			rightReach = reach
			for _, callback in reachWatchers do
				task.spawn(callback, reach)
			end
		end
	end
	-- The probe has no insets, so its top is the window's top: TopbarInset is measured from there.
	local function measureTop()
		local inset = GuiService.TopbarInset
		local height = inset.Max.Y - inset.Min.Y
		local y: number? = nil
		local width = math.max(0, inset.Max.X - inset.Min.X)
		if height >= 24 and width > 0 then
			y = math.floor(probe.AbsolutePosition.Y + inset.Min.Y + height / 2 - screen.AbsolutePosition.Y)
		end
		if y ~= topRowY or width ~= topRowWidth then
			topRowY = y
			topRowWidth = width
			for _, callback in topRowWatchers do
				task.spawn(callback, y)
			end
		end
	end
	probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	screen:GetPropertyChangedSignal("AbsolutePosition"):Connect(measure)
	probe:GetPropertyChangedSignal("AbsolutePosition"):Connect(measureTop)
	screen:GetPropertyChangedSignal("AbsolutePosition"):Connect(measureTop)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(measureTop)
	measure()
	measureTop()
	fitAll()
	if RunService:IsStudio() then
		task.spawn(UIKit.watchCoverage, probe)
	end
end

-- A ScreenGui for a layer that must cover the whole window, edge to edge on every phone: no
-- insets and no safe-area clipping. Put only effects in it (dims, flashes, washes, veils); buttons
-- and text belong on the HUD screen, inside the safe area. The caller sets Parent.
function UIKit.overlayGui(name: string, displayOrder: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = displayOrder
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- ScreenInsets goes last: IgnoreGuiInset is a legacy switch that rewrites ScreenInsets.
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ClipToDeviceSafeArea = false
	return gui
end

-- Sizes `frame`, a layer on a HUD screen (which stops at the safe area), to the whole window, and
-- keeps it there. Its parent must be a ScreenGui or an unscaled, unmoving full-screen frame.
function UIKit.fitWindow(frame: GuiObject)
	local probe = windowProbe
	local parent = frame.Parent
	if not probe or not parent or not parent:IsA("GuiBase2d") then
		return
	end
	local origin = (parent :: GuiBase2d).AbsolutePosition
	frame.AnchorPoint = Vector2.zero
	frame.Position = UDim2.fromOffset(probe.AbsolutePosition.X - origin.X, probe.AbsolutePosition.Y - origin.Y)
	frame.Size = UDim2.fromOffset(probe.AbsoluteSize.X, probe.AbsoluteSize.Y)
end

function UIKit.coverWindow(frame: GuiObject): GuiObject
	frame.Size = UDim2.fromScale(1, 1)
	covers[frame] = true
	frame:GetPropertyChangedSignal("Parent"):Connect(function()
		UIKit.fitWindow(frame)
	end)
	UIKit.fitWindow(frame)
	return frame
end

-- Studio only: every couple of seconds, warns once about any painted layer that fills its
-- ScreenGui but not the window (the bug the intro and Spirit Sight had on phones). Run the game
-- in the Device Simulator on a phone to exercise it.
local function painted(object: GuiObject): boolean
	if object.BackgroundTransparency < 0.99 then
		return true
	end
	if object:IsA("ImageLabel") and object.ImageTransparency < 0.99 and object.Image ~= "" then
		return true
	end
	return false
end

local function holdsControls(object: Instance): boolean
	for _, child in object:GetDescendants() do
		if child:IsA("TextLabel") or child:IsA("TextButton") or child:IsA("ImageButton") or child:IsA("TextBox") then
			return true
		end
	end
	return false
end

-- True when `object` and every GuiObject above it up to its ScreenGui are visible.
local function shownOn(object: GuiObject, gui: ScreenGui): boolean
	local current: Instance? = object
	while current and current ~= gui do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end
	return true
end

function UIKit.watchCoverage(probe: ScreenGui)
	local warned: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local playerGui = probe.Parent
	while probe.Parent do
		task.wait(2)
		local window = probe.AbsoluteSize
		local origin = probe.AbsolutePosition
		if not playerGui then
			break
		end
		for _, gui in playerGui:GetChildren() do
			if not gui:IsA("ScreenGui") or gui == probe or not gui.Enabled then
				continue
			end
			local frame = gui.AbsoluteSize
			local corner = gui.AbsolutePosition
			-- Only screens smaller than the window can leave a strip.
			if frame.X >= window.X - 2 and frame.Y >= window.Y - 2 then
				continue
			end
			for _, object in gui:GetDescendants() do
				if warned[object] or not object:IsA("GuiObject") or not shownOn(object, gui) then
					continue
				end
				-- A layer that covers its whole screen must cover the whole window too. (Pieces
				-- that cover only part, like the intro's lids mid-blink, are left alone.)
				local size = object.AbsoluteSize
				local position = object.AbsolutePosition
				local function spans(from: number, length: number, start: number, extent: number): boolean
					return from <= start + 1 and from + length >= start + extent - 1
				end
				if not (spans(position.X, size.X, corner.X, frame.X) and spans(position.Y, size.Y, corner.Y, frame.Y)) then
					continue
				end
				local reaches = spans(position.X, size.X, origin.X, window.X) and spans(position.Y, size.Y, origin.Y, window.Y)
				if reaches or not painted(object) or holdsControls(object) then
					continue
				end
				warned[object] = true
				warn(
					`[UI coverage] {object:GetFullName()} fills its screen but not the window `
						.. `({size.X}x{size.Y} of {window.X}x{window.Y}): use UIKit.overlayGui or UIKit.coverWindow.`
				)
			end
		end
	end
end

-- Runs now and whenever the top-bar row moves (its middle in the HUD screen's offsets, or nil).
function UIKit.watchTopRow(callback: (number?) -> ())
	table.insert(topRowWatchers, callback)
	callback(topRowY)
end

-- `width`: the pixels a piece may take in the top-bar row; nil when it does not fit there.
function UIKit.topRow(width: number?): number?
	if width and width + 12 > topRowWidth then
		return nil
	end
	return topRowY
end

-- Runs now and whenever the right-edge reach changes (pixels to add past the safe area).
function UIKit.watchRightReach(callback: (number) -> ())
	table.insert(reachWatchers, callback)
	callback(rightReach)
end

function UIKit.rightReach(): number
	return rightReach
end

-- Roblox's touch jump button (Dec 14, Denis's tablet: the Run button and Spirit Sight sat on it).
-- Its rectangle in `screen`'s offsets, measured from Roblox's own TouchGui so it follows every
-- device size; nil when no jump button is on screen (no touch controls, or they are hidden).
-- Pieces in the bottom-right corner keep clear of it.
-- With `keepHidden`, a jump button hidden for a moment (jump power 0 in a hunt, an open menu) still counts,
-- so stacks placed around it do not jump to another spot and back.
function UIKit.jumpRect(screen: ScreenGui, keepHidden: boolean?): Rect?
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	if not (touchGui and touchGui:IsA("ScreenGui") and (touchGui.Enabled or keepHidden)) then
		return nil
	end
	local frame = touchGui:FindFirstChild("TouchControlFrame")
	local jump = frame and frame:FindFirstChild("JumpButton")
	if not (frame and frame:IsA("GuiObject") and frame.Visible and jump and jump:IsA("GuiObject")) then
		return nil
	end
	if not (jump.Visible or keepHidden) then
		return nil
	end
	local size = jump.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return nil
	end
	local origin = jump.AbsolutePosition - screen.AbsolutePosition
	return Rect.new(origin, origin + size)
end

-- Pixels from the top of `screen` that the top-centre chips take (the next-unlock chip, then the
-- wild's zone banner under it): the discovery feed and the phone timer row start below this.
function UIKit.topStack(screen: Instance): number
	local chip = screen:GetAttribute("TopChipHeight")
	local zone = screen:GetAttribute("ZoneLabelBottom")
	return math.max(if type(chip) == "number" then chip else 0, if type(zone) == "number" then zone else 0)
end

-- Runs `callback` whenever UIKit.topStack(screen) may have changed.
function UIKit.watchTopStack(screen: Instance, callback: () -> ())
	screen:GetAttributeChangedSignal("TopChipHeight"):Connect(callback)
	screen:GetAttributeChangedSignal("ZoneLabelBottom"):Connect(callback)
end

-- True while the player plays by touch (UserInputService.PreferredInput). On a tablet the right
-- column of tiles reaches down to the jump button, so the corner stacks move elsewhere.
function UIKit.touchLayout(): boolean
	local ok, preferred = pcall(function()
		return (UserInputService :: any).PreferredInput
	end)
	if ok and preferred ~= nil then
		return preferred == (Enum :: any).PreferredInput.Touch
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Pixels from `screen`'s bottom edge to just above the jump button (0 when there is none).
function UIKit.jumpClearance(screen: ScreenGui, gap: number?): number
	local rect = UIKit.jumpRect(screen, true)
	if not rect then
		return 0
	end
	return math.ceil(screen.AbsoluteSize.Y - rect.Min.Y + (gap or 10))
end

-- Menu windows on phones (Dec 10 phone pass): a little under full size, so a window that fills the
-- screen holds more rows while body text stays about 11-13 px.
local COMPACT_MENU_SCALE = 0.9

-- Resting scale for menu windows (MenuMotion springs to it): 1 on a 1280x720 screen, up to
-- 1.25x on big monitors so menu text is not tiny, COMPACT_MENU_SCALE on phones, times the
-- player's interface size.
function UIKit.menuScale(): number
	if UIKit.isCompact() then
		return COMPACT_MENU_SCALE * userScale
	end
	local viewport = getCamera().ViewportSize
	return math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 1, 1.25) * userScale
end

function UIKit.SetUserScale(scale: number)
	userScale = math.clamp(scale, 0.5, 1.5)
	for _, update in scaleUpdaters do
		update()
	end
end

-- Runs now and whenever the screen switches between compact and normal.
function UIKit.watchCompact(callback: (boolean) -> ())
	local camera = getCamera()
	local last = UIKit.isCompact()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		local now = UIKit.isCompact()
		if now ~= last then
			last = now
			callback(now)
		end
	end)
	callback(last)
end

-- ============================================================================================
-- Bright style (Dec 9 restyle, Denis's references: Heroes RNG, Pet Simulator 99, Steal a Brainrot)
-- Rules for menus built with UIKit.window:
--   * White body (faint sparkle pattern), thick ink outline, a big white title with an ink outline
--     sitting on the top-left edge, a red X on the top-right corner.
--   * Headline text is white with a thick ink outline (UIKit.inkLabel): it reads on any colour.
--     Body text on the white panel is ink (Bright.Ink / Bright.InkSoft).
--   * Colour says rarity / kind; tiles are hexagons (Images.HexTile, tinted with ImageColor3).
--   * Buttons are chunky: a vertical gradient, ink outline, white ink-outlined label (chunkyButton).
-- ============================================================================================

UIKit.Ink = Color3.fromRGB(24, 18, 38)
-- (The colours come from THEME at the top. Text / TextSoft are the body text on windows and cards;
-- outlines are UIKit.Ink.)
UIKit.Bright = {
	Body = THEME.Body,
	BodyLow = THEME.BodyLow,
	Inset = THEME.Inset,
	InsetLow = THEME.InsetLow,
	InsetEdge = THEME.InsetEdge,
	Text = THEME.Text,
	TextSoft = THEME.TextSoft,
	Unknown = THEME.Unknown,
	Track = THEME.Track,
	Secondary = THEME.Secondary,
	Green = THEME.Green,
	Gold = THEME.Gold,
	Red = THEME.Red,
	Blue = THEME.Blue,
	Purple = THEME.Purple,
	Gray = THEME.Gray,
}
UIKit.Images = {
	-- Flat-top hexagon, ink outline, white-to-grey fill (tools/ui/draw_ui_shapes.py).
	HexTile = "rbxassetid://73517406127848",
	HexGlow = "rbxassetid://91602623127147",
	Pattern = "rbxassetid://104282526512642",
	-- White sunburst fading from the centre (spin it slowly behind a shop icon).
	Rays = "rbxassetid://71317786706367",
	-- White star and right arrow with an ink outline (tint them; tools/ui/draw_ui_shapes.py).
	Star = "rbxassetid://97062738898989",
	Arrow = "rbxassetid://70513708257650",
}
-- Height / width of a flat-top hexagon tile.
UIKit.HEX_RATIO = math.sqrt(3) / 2

-- An ink outline on text (or, with border = true, round a frame).
function UIKit.ink(gui: GuiObject, thickness: number?, border: boolean?): UIStroke
	local stroke = UIKit.create("UIStroke", {
		Name = if border then "InkBorder" else "Ink",
		Color = UIKit.Ink,
		Thickness = thickness or 2.5,
		LineJoinMode = Enum.LineJoinMode.Round,
		ApplyStrokeMode = if border then Enum.ApplyStrokeMode.Border else Enum.ApplyStrokeMode.Contextual,
		Parent = gui,
	})
	return stroke
end

-- White headline text with a thick ink outline (thickness grows with TextSize unless given).
function UIKit.inkLabel(props: Props, thickness: number?): TextLabel
	local defaults: Props = {
		FontFace = UIKit.TitleFont,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 20,
	}
	for key, value in props do
		defaults[key] = value
	end
	local label = UIKit.label(defaults)
	UIKit.ink(label, thickness or math.clamp(label.TextSize / 8, 1.5, 5))
	return label
end

-- Ink body text for the white panel.
function UIKit.bodyLabel(props: Props): TextLabel
	local defaults: Props = { TextColor3 = UIKit.Bright.TextSoft, TextSize = 15 }
	for key, value in props do
		defaults[key] = value
	end
	return UIKit.label(defaults)
end

-- Paints a chunky button: `kind` is a UIKit.Bright colour name ("Green", "Gold", "Red", "Blue",
-- "Purple", "Gray") or a Color3. The label child (from chunkyButton) keeps its ink outline.
function UIKit.skinChunky(button: GuiObject, kind: string | Color3)
	local color = if typeof(kind) == "Color3" then kind else (UIKit.Bright :: any)[kind] or UIKit.Bright.Gray
	button.BackgroundTransparency = 0
	local gradient = button:FindFirstChild("Chunk") :: UIGradient?
	if not gradient then
		for _, child in button:GetChildren() do
			if child:IsA("UIGradient") then
				child:Destroy()
			end
		end
		gradient = UIKit.create("UIGradient", { Name = "Chunk", Rotation = 90, Parent = button })
	end
	local white, black = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
	paintGradient(button, gradient :: UIGradient, {
		{ 0, color:Lerp(white, 0.2) },
		{ 0.55, color },
		{ 1, color:Lerp(black, 0.18) },
	})
	if not button:FindFirstChild("InkBorder") then
		for _, child in button:GetChildren() do
			-- (a text outline, e.g. autoInk's, stays)
			if child:IsA("UIStroke") and (child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border or not (button:IsA("TextButton") or button:IsA("TextLabel"))) then
				child:Destroy()
			end
		end
		UIKit.ink(button, 3, true)
	end
end

-- Chunky button with a white ink-outlined label (a child, so the button's own UIStroke can draw
-- the border). Returns the button and its label.
function UIKit.chunkyButton(props: Props, kind: string | Color3, onClick: (() -> ())?): (TextButton, TextLabel)
	local text = props.Text or ""
	local textSize = props.TextSize or 22
	local button = UIKit.button({ Text = "", Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint, LayoutOrder = props.LayoutOrder, Name = props.Name }, onClick)
	button:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, props.Corner or 12)
	UIKit.skinChunky(button, kind)
	local label = UIKit.inkLabel({
		Name = "Label",
		Text = text,
		TextSize = textSize,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = props.TextScaled == true,
		Size = UDim2.fromScale(1, 1),
		Parent = button,
	})
	if props.TextScaled then
		UIKit.create("UITextSizeConstraint", { MaxTextSize = textSize, MinTextSize = 10, Parent = label })
	end
	button.Parent = props.Parent
	return button, label
end

-- Red round notification badge on the top-right corner of `parent`; hidden until setBadge.
function UIKit.countBadge(parent: GuiObject, size: number?): Frame
	local px = size or 26
	local badge = UIKit.create("Frame", {
		Name = "CountBadge",
		BackgroundColor3 = UIKit.Bright.Red,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(px, px),
		ZIndex = 20,
		Visible = false,
		Parent = parent,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.ink(badge, 2.5, true)
	UIKit.inkLabel({
		Name = "Label",
		Text = "",
		TextSize = math.floor(px * 0.62),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 21,
		Parent = badge,
	}, 2)
	return badge
end

-- Shows `count` on a countBadge (hidden at 0; pops when it appears).
function UIKit.setBadge(badge: Frame, count: number)
	local label = badge:FindFirstChild("Label") :: TextLabel?
	if label then
		label.Text = tostring(math.min(count, 99))
	end
	if count > 0 and not badge.Visible then
		Motion.pop(badge, 0, 0.2)
	end
	badge.Visible = count > 0
end

-- A flat-top hexagon tile `width` px wide, tinted `color` (ImageButton when `onClick` is given).
function UIKit.hexTile(props: Props, color: Color3, onClick: (() -> ())?): ImageLabel | ImageButton
	local className = if onClick then "ImageButton" else "ImageLabel"
	local tile = UIKit.create(className, {
		Name = "Hex",
		Image = UIKit.Images.HexTile,
		ImageColor3 = color,
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
	})
	if onClick then
		(tile :: any).AutoButtonColor = false
	end
	for key, value in props do
		if key ~= "Parent" then
			(tile :: any)[key] = value
		end
	end
	tile.Parent = props.Parent
	if onClick then
		local button = tile :: ImageButton
		button:SetAttribute("NoGlow", true)
		Motion.button(button)
		button.Activated:Connect(onClick)
	end
	return tile
end

-- HUD icon button look (Dec 9, after Heroes RNG / PS99): no box behind it, just the icon with its
-- name under it (white, ink outline). Call it before adding the icon; a hidden sunburst sits
-- behind the icon for setIconGlow.
function UIKit.floatIcon(button: GuiObject)
	button.BackgroundTransparency = 1
	button:SetAttribute("NoGlow", true)
	button:SetAttribute("Boxless", true)
	for _, child in button:GetChildren() do
		if child:IsA("UIStroke") or child:IsA("UIGradient") then
			child:Destroy()
		end
	end
	local glow = UIKit.create("ImageLabel", {
		Name = "IconGlow",
		Image = UIKit.Images.Rays,
		BackgroundTransparency = 1,
		ImageTransparency = 0.1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -3),
		Size = UDim2.fromScale(1.7, 1.7),
		Visible = false,
		Parent = button,
	})
	-- Turns only while lit (setIconGlow plays and pauses it).
	local spin = TweenService:Create(glow, TweenInfo.new(9, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 })
	glow:GetPropertyChangedSignal("Visible"):Connect(function()
		if glow.Visible then
			spin:Play()
		else
			spin:Pause()
		end
	end)
end

-- Lights a floatIcon button's sunburst in `color` (something is ready), or hides it (nil).
function UIKit.setIconGlow(button: GuiObject, color: Color3?)
	local glow = button:FindFirstChild("IconGlow") :: ImageLabel?
	if not glow then
		return
	end
	if color then
		glow.ImageColor3 = color
		if not glow.Visible then
			glow.Visible = true
			Motion.pop(glow, 0, 0.3)
		end
	else
		glow.Visible = false
	end
end

-- Progress bar on the white panel: ink-outlined track, green fill. Returns the track and fill.
function UIKit.brightBar(props: Props, fraction: number, color: Color3?): (Frame, Frame)
	local track = UIKit.create("Frame", {
		Name = "Bar",
		BackgroundColor3 = THEME.Track,
		BorderSizePixel = 0,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	for key, value in props do
		if key ~= "Parent" then
			(track :: any)[key] = value
		end
	end
	UIKit.ink(track, 2.5, true)
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
		BackgroundColor3 = color or UIKit.Bright.Green,
		BorderSizePixel = 0,
		Parent = track,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)),
		}),
	})
	track.Parent = props.Parent
	return track, fill
end

local BRIGHT_TITLE_SIZE = 50
local BRIGHT_TOP = 40
-- Phones: the window fills the screen (fractions of it, after the menu scale), the title, CE
-- chip, tabs and red X share one slim header inside the top edge.
local COMPACT_WINDOW = Vector2.new(0.98, 0.96)
-- A window with the FullScreen attribute takes this much of every screen.
local FULL_WINDOW = Vector2.new(0.96, 0.94)
local COMPACT_TITLE_SIZE = 30
local COMPACT_TOP = 54
local COMPACT_CLOSE = 48
local COMPACT_TAB = Vector2.new(120, 48)

-- Bright menu window (see the rules above). Like UIKit.modal it is a "Modal" window that
-- MenuMotion opens and closes; it also has a red X. `tabs` (optional) are icon tabs on the top
-- edge: { Id, Text, Icon } with `onTab(id)`. Returns the window, the content area and, with
-- tabs, select(id) (restyles only) plus the tab buttons by id.
-- Phones (UIKit.isCompact, Dec 10 phone pass): the window used to keep its desktop share of the
-- screen at full size, so a 750 x 320 phone left Backpack one squashed row and cut off Rebirth's
-- button. Now it fills the screen at UIKit.menuScale, the header items move inside it (nothing
-- sticks out past the top edge or under the top bar), and a CE chip beside the title stands in
-- for the HUD's CE pill, which the window covers there.
function UIKit.window(
	screen: ScreenGui,
	name: string,
	title: string,
	maxSize: Vector2,
	tabs: { { Id: string, Text: string, Icon: string? } }?,
	onTab: ((string) -> ())?
): (Frame, Frame, ((string) -> ())?, { [string]: GuiButton })
	local bright = UIKit.Bright
	local window = UIKit.create("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromScale(0.94, 0.84),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		ZIndex = 10,
		Parent = screen,
	}, {
		UIKit.create("UISizeConstraint", { MaxSize = maxSize }),
		UIKit.create("UIScale", { Name = "Juice" }),
		UIKit.corner(22),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(bright.Body, bright.BodyLow),
		}),
	})
	window:SetAttribute("Modal", true)
	window:SetAttribute("Bright", true)
	UIKit.ink(window, 4, true)
	-- A thin light rim just inside the ink border lifts the dark window off the night world.
	UIKit.create("Frame", {
		Name = "Rim",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -6),
		Parent = window,
	}, {
		UIKit.corner(19),
		UIKit.create("UIStroke", { Color = THEME.WindowRim, Thickness = 2, Transparency = 0.15 }),
	})
	UIKit.create("ImageLabel", {
		Name = "Pattern",
		Image = UIKit.Images.Pattern,
		ImageTransparency = THEME.PatternTransparency,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(160, 160),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = window,
	}, { UIKit.corner(22) })
	local content = UIKit.create("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, BRIGHT_TOP),
		Size = UDim2.new(1, -32, 1, -(BRIGHT_TOP + 14)),
		Parent = window,
	})
	-- Title (and, on phones, the CE chip) in a row on the top-left edge.
	local header = UIKit.create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(18, 2),
		Size = UDim2.fromOffset(0, BRIGHT_TITLE_SIZE + 10),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = window,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 12),
		}),
	})
	local titleLabel = UIKit.inkLabel({
		Name = "Title",
		Text = title,
		TextSize = BRIGHT_TITLE_SIZE,
		LayoutOrder = 1,
		Size = UDim2.fromOffset(0, BRIGHT_TITLE_SIZE + 10),
		AutomaticSize = Enum.AutomaticSize.X,
		Rotation = -2,
		Parent = header,
	}, 5)
	local titleInk = titleLabel:FindFirstChildOfClass("UIStroke")
	local ceChip = UIKit.create("Frame", {
		Name = "CEChip",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = bright.Inset,
		Visible = false,
		Parent = header,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 12) }),
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
	})
	UIKit.ink(ceChip, 2.5, true)
	local chipCoin = UIKit.coin(28)
	chipCoin.LayoutOrder = 1
	chipCoin.Parent = ceChip
	local chipAmount = UIKit.label({
		Name = "Amount",
		LayoutOrder = 2,
		TextSize = 19,
		TextColor3 = bright.Text,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = ceChip,
	})
	local player = game:GetService("Players").LocalPlayer
	local function refreshChip()
		if ceChip.Visible then
			chipAmount.Text = `{Format.ce(player:GetAttribute("CE") or 0)} CE`
		end
	end
	local ceConnection = player:GetAttributeChangedSignal("CE"):Connect(refreshChip)
	local close, closeLabel = UIKit.chunkyButton({
		Name = "Close",
		Text = "X",
		TextSize = 34,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(54, 54),
		Corner = 14,
		Parent = window,
	}, "Red", function()
		window.Visible = false
	end)
	close.Rotation = 4

	local bar: Frame? = nil
	local tabButtons: { GuiButton } = {}
	-- Selected tabs grow and the others shrink; on phones the others stay full size so every tab
	-- stays thumb-sized.
	local function tabGrow(on: boolean): number
		if UIKit.isCompact() then
			return if on then 1.04 else 1
		end
		return if on then 1.1 else 0.9
	end
	local function fit()
		local compact = UIKit.isCompact()
		-- An open menu rests at the new scale right away (MenuMotion only springs to it on open).
		local juice = window:FindFirstChild("Juice") :: UIScale?
		if juice and window.Visible then
			juice.Scale = UIKit.menuScale()
		end
		-- Desktop windows take a share of the screen, capped by their UISizeConstraint, and are then
		-- scaled by the Juice UIScale. When the share is what limits them (a mid-size screen, or the
		-- "Big" interface size), it is divided by the scale so the scaled window still fits: at Big a
		-- 0.94-wide Backpack used to end up 1.08 screens wide with its X off-screen (Dec 11 review).
		-- Below 1 (Small) the share is kept, as before.
		local deskScale = math.max(UIKit.menuScale(), 1)
		if window:GetAttribute("SidePanel") == true then
			-- A menu down the right side (the Spirit Wardrobe), leaving the left of the screen for the
			-- world. Its owner sets Position (right edge) before MenuMotion starts.
			local scale = UIKit.menuScale()
			if compact then
				window.Size = UDim2.fromScale(0.5 / scale, COMPACT_WINDOW.Y / scale)
				window.AnchorPoint = Vector2.new(1, (0.53 - (1 - COMPACT_WINDOW.Y) / 2) / COMPACT_WINDOW.Y)
			else
				window.Size = UDim2.fromScale(0.46 / deskScale, 0.84 / deskScale)
				window.AnchorPoint = Vector2.new(1, 0.5)
			end
		elseif compact or window:GetAttribute("FullScreen") == true then
			local scale = UIKit.menuScale()
			local share = if compact then COMPACT_WINDOW else FULL_WINDOW
			window.Size = UDim2.fromScale(share.X / scale, share.Y / scale)
			-- MenuMotion owns Position (0.5, 0.53) and scales around the anchor: this anchor puts the
			-- scaled window's top edge at 2% of the screen and its bottom at 98%.
			window.AnchorPoint = Vector2.new(0.5, (0.53 - (1 - share.Y) / 2) / share.Y)
		else
			window.Size = UDim2.fromScale(0.94 / deskScale, 0.84 / deskScale)
			window.AnchorPoint = Vector2.new(0.5, 0.5)
		end
		local top = if compact then COMPACT_TOP else BRIGHT_TOP
		content.Position = UDim2.fromOffset(if compact then 12 else 16, top)
		content.Size = UDim2.new(1, if compact then -24 else -32, 1, -(top + (if compact then 8 else 14)))
		local titleSize = if compact then COMPACT_TITLE_SIZE else BRIGHT_TITLE_SIZE
		header.AnchorPoint = if compact then Vector2.new(0, 0) else Vector2.new(0, 0.5)
		header.Position = UDim2.fromOffset(if compact then 14 else 18, if compact then 4 else 2)
		header.Size = UDim2.fromOffset(0, titleSize + 10)
		titleLabel.TextSize = titleSize
		titleLabel.Size = UDim2.fromOffset(0, titleSize + 10)
		if titleInk then
			titleInk.Thickness = if compact then 3.5 else 5
		end
		-- Menus that spend CE (Upgrades: ShowCE) and full-screen ones show it on every screen (Dec 14
		-- tester: "when i upgrade idk how much i have left").
		ceChip.Visible = compact or window:GetAttribute("FullScreen") == true or window:GetAttribute("ShowCE") == true
		refreshChip()
		local closeSize = if compact then COMPACT_CLOSE else 54
		close.AnchorPoint = if compact then Vector2.new(1, 0) else Vector2.new(0.5, 0.5)
		close.Position = if compact then UDim2.new(1, -10, 0, 4) else UDim2.new(1, -8, 0, 8)
		close.Size = UDim2.fromOffset(closeSize, closeSize)
		closeLabel.TextSize = if compact then 28 else 34
		if bar then
			local tabSize = if compact then COMPACT_TAB else Vector2.new(88, 74)
			bar.AnchorPoint = if compact then Vector2.new(1, 0) else Vector2.new(1, 1)
			bar.Position = if compact then UDim2.new(1, -(14 + COMPACT_CLOSE + 8), 0, 4) else UDim2.new(1, -78, 0, 22)
			bar.Size = UDim2.fromOffset(#tabButtons * (tabSize.X + 4), tabSize.Y)
			for _, button in tabButtons do
				button.Size = UDim2.fromOffset(tabSize.X, tabSize.Y)
				local grow = button:FindFirstChild("Grow") :: UIScale?
				if grow then
					grow.Scale = tabGrow(button:GetAttribute("Selected") == true)
				end
				-- Phones: icon on the left, name beside it, so the tab fits the slim header.
				local icon = button:FindFirstChild("Icon") :: GuiObject?
				if icon then
					local side = if compact then 36 else 50
					icon.AnchorPoint = if compact then Vector2.new(0, 0.5) else Vector2.new(0.5, 0)
					icon.Position = if compact then UDim2.new(0, 2, 0.5, 0) else UDim2.fromScale(0.5, 0)
					icon.Size = UDim2.fromOffset(side, side)
					local drawn = icon:FindFirstChildWhichIsA("GuiObject")
					local iconScale = drawn and drawn:FindFirstChildOfClass("UIScale")
					if iconScale then
						iconScale.Scale = side / 48
					end
				end
				local label = button:FindFirstChild("Label") :: TextLabel?
				if label then
					label.AnchorPoint = if compact then Vector2.new(0, 0.5) else Vector2.new(0.5, 1)
					label.Position = if compact then UDim2.new(0, 40, 0.5, 0) else UDim2.fromScale(0.5, 1)
					label.Size = if compact then UDim2.new(1, -40, 0, 22) else UDim2.new(1, 8, 0, 22)
					label.TextXAlignment = if compact then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
				end
			end
		end
	end
	table.insert(scaleUpdaters, fit)
	-- The desktop scale follows the screen size, so a resize refits the window too.
	local resizeConnection = getCamera():GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	window.Destroying:Connect(function()
		ceConnection:Disconnect()
		resizeConnection:Disconnect()
		local index = table.find(scaleUpdaters, fit)
		if index then
			table.remove(scaleUpdaters, index)
		end
	end)

	window:GetAttributeChangedSignal("FullScreen"):Connect(fit)
	window:GetAttributeChangedSignal("ShowCE"):Connect(fit)
	window:GetAttributeChangedSignal("SidePanel"):Connect(fit)
	if not tabs then
		UIKit.watchCompact(fit)
		return window, content, nil, {}
	end
	local tabBar = UIKit.create("Frame", {
		Name = "IconTabs",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -78, 0, 22),
		Size = UDim2.fromOffset(#tabs * 92, 74),
		Parent = window,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
	})
	local buttons: { [string]: GuiButton } = {}
	local function selectTab(id: string)
		for tabId, button in buttons do
			local on = tabId == id
			local icon = button:FindFirstChild("Icon") :: GuiObject?
			local scale = button:FindFirstChild("Grow") :: UIScale?
			local label = button:FindFirstChild("Label") :: TextLabel?
			if scale then
				scale.Scale = tabGrow(on)
			end
			if icon then
				for _, image in icon:GetDescendants() do
					if image:IsA("ImageLabel") and image.Name == "Image" then
						image.ImageTransparency = if on then 0 else 0.25
					end
				end
			end
			if label then
				label.TextColor3 = if on then Color3.new(1, 1, 1) else Color3.fromRGB(205, 198, 222)
			end
			button:SetAttribute("Selected", on)
		end
	end
	for index, tab in tabs do
		local button = UIKit.create("TextButton", {
			Name = `{tab.Id}Tab`,
			Text = "",
			LayoutOrder = index,
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Size = UDim2.fromOffset(88, 74),
			Parent = tabBar,
		}, { UIKit.create("UIScale", { Name = "Grow" }) })
		table.insert(tabButtons, button)
		button:SetAttribute("NoGlow", true)
		Motion.button(button)
		if tab.Icon then
			local Icons = require(script.Parent.Icons) :: any
			local holder = UIKit.create("Frame", {
				Name = "Icon",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromOffset(50, 50),
				Parent = button,
			})
			local icon = Icons.draw(holder, tab.Icon)
			if icon then
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = UDim2.fromScale(0.5, 0.5)
				local iconScale = icon:FindFirstChildOfClass("UIScale")
				if iconScale then
					iconScale.Scale = 50 / 48
				end
			end
		end
		UIKit.inkLabel({
			Name = "Label",
			Text = tab.Text,
			TextSize = 19,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, 8, 0, 22),
			Parent = button,
		}, 2.5)
		button.Activated:Connect(function()
			selectTab(tab.Id)
			if onTab then
				onTab(tab.Id)
			end
		end)
		buttons[tab.Id] = button
	end
	selectTab(tabs[1].Id)
	bar = tabBar
	UIKit.watchCompact(fit)
	return window, content, selectTab, buttons
end

-- Vertical scroller for the white panel (ink scrollbar).
function UIKit.brightScroll(parent: Instance, padding: number): ScrollingFrame
	local list = UIKit.scrollList(parent, padding)
	list.ScrollBarImageColor3 = UIKit.Bright.TextSoft
	list.ScrollBarThickness = 8
	list.ScrollBarImageTransparency = 0.2
	return list
end

return UIKit
