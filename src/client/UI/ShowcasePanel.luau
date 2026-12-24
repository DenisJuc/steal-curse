-- Showcases menu (GDD 6.7, 10), opened from the Shrine. Reworked 2026-11-09 (the old one was a
-- long list of crowded cards): a short list of Showcases on the left; on the right a turning 3D
-- preview of the picked one (ReplicatedStorage.ShowcasePreviews, built by ShowcaseVisuals) with its
-- level stamps set around the bottom of the view (tap one to preview that level), its bonus, the
-- Unlock / Upgrade / Set active buttons and the accessory chips. Every Showcase gives the same
-- bonus at the same level; only the active one counts. Switching is free. The server validates
-- everything and answers with the fresh state.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Codex = require(ReplicatedStorage.Shared.Codex)
local CodexBook = require(ReplicatedStorage.Shared.CodexBook)
local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local ShowcaseConfig = require(ReplicatedStorage.Shared.ShowcaseConfig)
local Showcases = require(ReplicatedStorage.Shared.Showcases)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ShowcaseAction = Remotes:WaitForChild("ShowcaseAction") :: RemoteFunction

local ShowcasePanel = {}

local PANEL_SIZE = Vector2.new(780, 600)
local TOP = 44
local LIST_WIDTH = 220
local TILE_HEIGHT = 58
local PREVIEW_HEIGHT = 270
-- Phones: the preview takes this much of the detail's width and everything else sits beside it.
-- Under it (Dec 24, Denis's iPhone) the name, bonus and Upgrade button fell off the screen.
local PHONE_PREVIEW = 0.4
local PIP = 34
local SPIN_SPEED = 0.35
-- The strength rail left of the list (dim at the top, gold at the bottom).
local RAIL = 18
local STRENGTH_GOLD = Color3.fromRGB(255, 205, 90)
local STRENGTH_DIM = Color3.fromRGB(90, 80, 120)

-- Each distinct Power is a strength rank (1 = weakest), shown as rising bars on the tiles.
local POWER_RANKS: { number } = {}
do
	local seen = {}
	for _, showcase in ShowcaseConfig.Showcases do
		local power = showcase.Power or 1
		if not seen[power] then
			seen[power] = true
			table.insert(POWER_RANKS, power)
		end
	end
	table.sort(POWER_RANKS)
end
local function powerRank(power: number?): number
	return table.find(POWER_RANKS, power or 1) or 1
end

local STYLE_COLORS = {
	Stance = Color3.fromRGB(150, 210, 255),
	Throne = Color3.fromRGB(235, 80, 90),
	Guardian = Color3.fromRGB(255, 200, 80),
	Grove = Color3.fromRGB(120, 235, 160),
	Bell = Color3.fromRGB(255, 170, 80),
	Star = Color3.fromRGB(175, 160, 255),
}

type State = {
	Active: string,
	Owned: { [string]: number },
	AccessoriesOff: { [string]: boolean },
	AccessoriesUnlocked: { [string]: boolean },
	UnlockProgress: { [string]: { Have: number, Need: number } }?,
}

local function percent(value: number): string
	return `{Format.number(value * 100)}%`
end

-- A Showcase's bonus at a level (its Power included: harder ones give more).
local function bonusText(id: string, level: number): string
	local income, luck = Showcases.stats(ShowcaseConfig.ById[id] :: any, ShowcaseConfig.Levels, level)
	return `+{percent(income)} income, +{percent(luck)} luck`
end

local function relicName(relicId: string?): string
	local relic = relicId and RelicConfig.ById[relicId]
	return if relic then relic.Name else (relicId or "?")
end

local function unlockText(showcase: ShowcaseConfig.Showcase): string
	local unlock = showcase.Unlock
	if unlock.Kind == "CE" then
		return `Buy it for {Format.number(unlock.Price or 0)} CE`
	elseif unlock.Kind == "Relic" then
		return `Discover {relicName(unlock.RelicId)}`
	elseif unlock.Kind == "Mastery" then
		local name = unlock.Area or "?"
		for _, area in Config.Areas do
			if area.Id == unlock.Area then
				name = area.Name
			end
		end
		return `Reach {name} mastery {unlock.Level or "?"}`
	end
	local milestone = unlock.Milestone and CodexBook.ById[unlock.Milestone]
	return if milestone then `Codex: {Codex.goalText(CodexBook, milestone)}` else "A Codex milestone"
end

function ShowcasePanel.Start(
	screen: ScreenGui,
	onBack: () -> ()
): { Open: () -> (), SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	local state: State? = nil
	local selectedId: string = ShowcaseConfig.Showcases[1].Id
	local previewLevel: number? = nil
	local costButtons: { { Button: TextButton, Cost: number } } = {}

	local panel, content = UIKit.modal(screen, "ShowcaseMenu", "SHOWCASES", colors.Gold, PANEL_SIZE, "Pedestals")
	local render: () -> ()

	-- Header: what is active, and the way back.
	local activeLabel = UIKit.label({
		TextSize = 16,
		TextColor3 = colors.Gold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -140, 0, 32),
		Parent = content,
	})
	local back = UIKit.button({
		Text = "< Pedestals",
		TextSize = 16,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(128, 32),
		Parent = content,
	}, onBack)
	UIKit.skinButton(back, "Dark")

	-- Left: the Showcases, weakest at the top (ShowcaseConfig order). Dec 14 (Denis: "make sure
	-- it's clear in the UI that as it goes lower it's stronger"): a rail beside the list fades from
	-- dim to gold with WEAK at the top and STRONG at the bottom, and every tile has strength bars.
	local list = UIKit.scrollList(content, 6)
	list.Position = UDim2.fromOffset(RAIL + 6, TOP)
	list.Size = UDim2.new(0, LIST_WIDTH - RAIL - 6, 1, -TOP)
	local rail = UIKit.create("Frame", {
		Name = "StrengthRail",
		Position = UDim2.fromOffset(5, TOP + 20),
		Size = UDim2.fromOffset(8, 100),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = content,
	}, {
		UIKit.corner(999),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(STRENGTH_DIM, STRENGTH_GOLD),
		}),
	})
	-- An arrow head under the rail, pointing down.
	for i = 1, 3 do
		UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, (i - 1) * 3),
			Size = UDim2.fromOffset(16 - (i - 1) * 6, 3),
			BackgroundColor3 = STRENGTH_GOLD,
			BorderSizePixel = 0,
			Parent = rail,
		})
	end
	for _, spec in { { Text = "WEAK", Top = true }, { Text = "STRONG", Top = false } } do
		UIKit.label({
			Name = spec.Text,
			Text = spec.Text,
			TextSize = 12,
			FontFace = UIKit.TitleFont,
			TextColor3 = if spec.Top then STRENGTH_DIM:Lerp(Color3.new(1, 1, 1), 0.45) else STRENGTH_GOLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			-- Clear of the tiles: WEAK in the header's gap above the list, STRONG under the last tile.
			Position = if spec.Top then UDim2.fromOffset(-5, -32) else UDim2.new(0, -5, 1, 30),
			Size = UDim2.fromOffset(60, 14),
			ZIndex = 3,
			Parent = rail,
		})
	end
	-- The rail runs as long as the tiles do (the list scrolls when they don't fit).
	local function fitRail()
		-- Absolute sizes are on screen (the menu has a UIScale); the list's width gives the scale.
		local scale = list.AbsoluteSize.X / (LIST_WIDTH - RAIL - 6)
		if scale <= 0 then
			return
		end
		local tiles = #ShowcaseConfig.Showcases * (TILE_HEIGHT + 6) - 1
		-- When the list scrolls, STRONG (30 px under the rail) has to stay above its bottom edge.
		local tall = math.min(tiles - 46, list.AbsoluteSize.Y / scale - 64)
		rail.Size = UDim2.fromOffset(8, math.max(40, math.floor(tall)))
	end
	list:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitRail)
	fitRail()

	-- Right: preview + detail.
	local side = UIKit.create("Frame", {
		Name = "Detail",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(LIST_WIDTH + 12, TOP),
		Size = UDim2.new(1, -(LIST_WIDTH + 12), 1, -TOP),
		Parent = content,
	})
	local stage = UIKit.create("Frame", {
		Name = "Stage",
		Size = UDim2.new(1, 0, 0, PREVIEW_HEIGHT),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		Parent = side,
	}, { UIKit.corner(14) })
	local stageStroke = UIKit.stroke(colors.Trim, 3, 0)
	stageStroke.Parent = stage
	local glow = UIKit.create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(UIKit.Bright.Inset, UIKit.Bright.BodyLow),
		Parent = stage,
	})
	local viewport = UIKit.create("ViewportFrame", {
		Name = "Preview",
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(150, 140, 170),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-0.6, -1, -0.4),
		Size = UDim2.fromScale(1, 1),
		Parent = stage,
	})
	local camera = Instance.new("Camera")
	camera.FieldOfView = 34
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local lockedVeil = UIKit.label({
		Name = "Locked",
		Text = "LOCKED",
		FontFace = UIKit.TitleFont,
		TextSize = 22,
		TextColor3 = colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.new(1, 0, 0, 26),
		ZIndex = 3,
		Parent = stage,
	})
	-- Level stamps on an arc along the bottom of the stage.
	local pips: { TextButton } = {}
	local maxLevel = ShowcaseConfig.MaxLevel
	for level = 1, maxLevel do
		-- A shallow smile under the set piece: ends a little higher than the middle.
		local t = if maxLevel == 1 then 0.5 else (level - 1) / (maxLevel - 1)
		local u = (t - 0.5) * 2
		local x = 0.5 + u * 0.36
		local y = 0.9 - 0.07 * u * u
		local pip = UIKit.button({
			Name = `Level{level}`,
			Text = tostring(level),
			TextSize = 16,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromOffset(PIP, PIP),
			ZIndex = 4,
			Parent = stage,
		}, function()
			previewLevel = level
			render()
		end)
		pip:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
		pips[level] = pip
	end

	-- Name, bonus and buttons: under the preview, or beside it on phones. Scrolls if it ever runs out
	-- of room; its padding leaves space for the buttons' ink borders.
	local info = UIKit.create("ScrollingFrame", {
		Name = "Info",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		Parent = side,
	}, {
		UIKit.create("UIPadding", {
			PaddingLeft = UDim.new(0, 5),
			PaddingTop = UDim.new(0, 5),
			PaddingBottom = UDim.new(0, 3),
		}),
	})
	local nameLabel = UIKit.label({
		Name = "Name",
		FontFace = UIKit.TitleFont,
		Parent = info,
	})
	local descLabel = UIKit.label({
		Name = "Description",
		TextColor3 = colors.SubText,
		TextWrapped = true,
		Parent = info,
	})
	local bonusLabel = UIKit.label({
		Name = "Bonus",
		RichText = true,
		TextWrapped = true,
		Parent = info,
	})
	local actions = UIKit.create("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		Parent = info,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	local extras = UIKit.create("Frame", {
		Name = "Extras",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		Parent = info,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Wraps = true,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
	local phone = false
	UIKit.watchCompact(function(compact: boolean)
		phone = compact
		stage.Size = if compact then UDim2.fromScale(PHONE_PREVIEW, 1) else UDim2.new(1, 0, 0, PREVIEW_HEIGHT)
		lockedVeil.TextSize = if compact then 16 else 22
		info.Position = if compact then UDim2.new(PHONE_PREVIEW, 7, 0, -5) else UDim2.fromOffset(-5, PREVIEW_HEIGHT + 3)
		info.Size = if compact
			then UDim2.new(1 - PHONE_PREVIEW, -10, 1, 5)
			else UDim2.new(1, 10, 1, -(PREVIEW_HEIGHT + 3))
		nameLabel.TextSize = if compact then 21 else 24
		descLabel.TextSize = if compact then 14 else 15
		bonusLabel.TextSize = if compact then 15 else 17
		-- { top, height } of each row.
		local rows = if compact
			then { { 0, 24 }, { 26, 36 }, { 64, 38 }, { 108, 44 }, { 160, 0 } }
			else { { 0, 28 }, { 30, 36 }, { 68, 24 }, { 98, 44 }, { 150, 0 } }
		for index, row in { nameLabel, descLabel, bonusLabel, actions, extras } :: { GuiObject } do
			row.Position = UDim2.fromOffset(0, rows[index][1])
			-- A scrolling frame's padding moves its rows but does not narrow them: 5 px each side for
			-- the ink borders plus the scroll bar.
			row.Size = UDim2.new(1, -14, 0, rows[index][2])
		end
		if render then
			render()
		end
	end)

	-- The turning preview model.
	local shownKey = ""
	local shown: Model? = nil
	local spin = 0
	-- Puts the camera where the whole model fits: a preview taller than wide (phones) needs it
	-- further back, as the field of view is the vertical one.
	local function frameShown()
		local model = shown
		if not model then
			return
		end
		local box, size = model:GetBoundingBox()
		local view = viewport.AbsoluteSize
		local narrow = if view.X > 0 and view.Y > 0 then math.min(1, view.X / view.Y) else 1
		local radius = math.max(size.X, size.Z) * 0.5
		local distance = radius / (math.tan(math.rad(camera.FieldOfView / 2)) * narrow) * 1.12
		local center = Vector3.new(0, box.Position.Y - size.Y * 0.08, 0)
		camera.CFrame = CFrame.lookAt(center + Vector3.new(0, radius * 0.45, -distance), center)
	end
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(frameShown)
	local function showPreview(id: string, level: number)
		local key = `{id}_{level}`
		if key == shownKey and shown then
			return
		end
		shownKey = key
		if shown then
			shown:Destroy()
			shown = nil
		end
		local folder = ReplicatedStorage:FindFirstChild("ShowcasePreviews")
		local source = folder and folder:FindFirstChild(key)
		if not source or not source:IsA("Model") then
			shownKey = ""
			return
		end
		local model = source:Clone()
		model.Parent = viewport
		model:SetAttribute("Home", model:GetPivot())
		shown = model
		frameShown()
	end
	RunService.RenderStepped:Connect(function(dt)
		local model = shown
		if not panel.Visible or not model or not model.PrimaryPart then
			return
		end
		spin += dt * SPIN_SPEED
		local home = model:GetAttribute("Home")
		if typeof(home) == "CFrame" then
			model:PivotTo(CFrame.Angles(0, spin, 0) * home)
		end
	end)

	local function send(action: string, argument: any?)
		task.spawn(function()
			local ok, result = pcall(function()
				return ShowcaseAction:InvokeServer(action, argument)
			end)
			if ok and type(result) == "table" and type(result.State) == "table" then
				local first = state == nil
				local before = if state then (state :: State).Owned[selectedId] else nil
				state = result.State
				-- Opening the menu starts on the active Showcase.
				if first and (state :: State).Owned[(state :: State).Active] then
					selectedId = (state :: State).Active
				end
				previewLevel = nil
				render()
				local after = (state :: State).Owned[selectedId]
				if after and after ~= before then
					Motion.purchased(stage)
				end
			end
		end)
	end

	local function refreshAffordability()
		local ce = player:GetAttribute("CE") or 0
		for _, entry in costButtons do
			UIKit.setAffordable(entry.Button, ce + 1e-9 >= entry.Cost, entry.Cost)
		end
	end

	-- A still render of a Showcase's level-1 preview for its list tile (UI pass 2026-11-09: the list
	-- was text only). Nil while the preview model is missing.
	local THUMB = TILE_HEIGHT - 10
	local function thumbnail(parent: GuiObject, id: string): ViewportFrame?
		local folder = ReplicatedStorage:FindFirstChild("ShowcasePreviews")
		local source = folder and folder:FindFirstChild(`{id}_1`)
		if not source or not source:IsA("Model") then
			return nil
		end
		local frame = UIKit.create("ViewportFrame", {
			Name = "Thumb",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 6, 0.5, 0),
			Size = UDim2.fromOffset(THUMB, THUMB),
			Ambient = Color3.fromRGB(190, 180, 210),
			LightColor = Color3.new(1, 1, 1),
			LightDirection = Vector3.new(-1, -1, 1),
			Parent = parent,
		})
		local view = Instance.new("Camera")
		view.FieldOfView = 40
		view.Parent = frame
		frame.CurrentCamera = view
		local model = source:Clone()
		model.Parent = frame
		local box, size = model:GetBoundingBox()
		local radius = math.max(size.X, size.Y, size.Z) * 0.5
		local distance = radius / math.tan(math.rad(view.FieldOfView / 2)) * 1.05
		view.CFrame = CFrame.lookAt(box.Position + Vector3.new(distance * 0.35, radius * 0.5, -distance), box.Position)
		return frame
	end

	local tilesById: { [string]: TextButton } = {}
	local function buildTiles()
		for index, showcase in ShowcaseConfig.Showcases do
			local holder = UIKit.slot(list, showcase.Id, UDim2.new(1, -8, 0, TILE_HEIGHT), index)
			local tile = UIKit.button({
				Name = "Tile",
				Text = "",
				ClipsDescendants = true,
				Parent = holder,
			}, function()
				selectedId = showcase.Id
				previewLevel = nil
				render()
			end)
			UIKit.fill(tile)
			-- Room for the thumbnail is always kept; the server builds the preview models after the
			-- client starts, so render() adds it once the model exists.
			local left = THUMB + 12
			local name = UIKit.label({
				Name = "Title",
				Text = showcase.Name,
				TextSize = 17,
				TextScaled = true,
				TextColor3 = colors.Text,
				TextStrokeTransparency = 0.55,
				Position = UDim2.fromOffset(left, 6),
				Size = UDim2.new(1, -left - 6, 0, 22),
				Parent = tile,
			})
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 11, Parent = name })
			UIKit.label({
				Name = "Status",
				Text = "",
				TextSize = 14,
				TextColor3 = colors.SubText,
				Position = UDim2.fromOffset(left, 30),
				Size = UDim2.new(1, -left - 40, 0, 18),
				Parent = tile,
			})
			-- Strength: rising bars, lit up to this Showcase's rank (like a signal meter).
			local rank = powerRank(showcase.Power)
			local bars = UIKit.create("Frame", {
				Name = "Strength",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -8, 1, -8),
				Size = UDim2.fromOffset(#POWER_RANKS * 6, 16),
				ZIndex = 4,
				Parent = tile,
			})
			for i = 1, #POWER_RANKS do
				local height = math.floor(16 * i / #POWER_RANKS + 0.5)
				UIKit.create("Frame", {
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, (i - 1) * 6, 1, 0),
					Size = UDim2.fromOffset(4, height),
					BackgroundColor3 = if i <= rank then STRENGTH_GOLD else Color3.fromRGB(40, 34, 56),
					BackgroundTransparency = if i <= rank then 0 else 0.3,
					BorderSizePixel = 0,
					ZIndex = 4,
					Parent = bars,
				}, { UIKit.corner(2) })
			end
			tilesById[showcase.Id] = tile
		end
	end
	buildTiles()

	function render()
		costButtons = {}
		local current = state
		if not current then
			return
		end
		local activeLevel = current.Owned[current.Active]
		local active = ShowcaseConfig.ById[current.Active]
		activeLabel.Text = if active and activeLevel
			then `Active: {active.Name} Lv {activeLevel}  ({bonusText(current.Active, activeLevel)})`
			else "No active Showcase yet"

		-- Tiles.
		for id, tile in tilesById do
			local showcase = ShowcaseConfig.ById[id]
			local level = current.Owned[id]
			local isActive = current.Active == id and level ~= nil
			local status = tile:FindFirstChild("Status") :: TextLabel
			status.Text = if isActive then `Active  ·  Lv {level}/{maxLevel}`
				elseif level then `Lv {level}/{maxLevel}`
				else "Locked"
			status.TextColor3 = if isActive then colors.Gold elseif level then colors.Text else colors.SubText
			-- Tinted in the Showcase's own colour (UI pass 2026-11-09): strongest when picked or
			-- active, faint while locked.
			local selected = id == selectedId
			local tint = STYLE_COLORS[showcase.Style] or colors.Trim
			UIKit.skinTintCard(tile, tint, if selected or isActive then 0.55 elseif level then 0.32 else 0.12)
			local stroke = UIKit.borderStroke(tile)
			stroke.Color = colors.Trim
			stroke.Thickness = if selected then 4 else 2.5
			stroke.Transparency = if selected or isActive or level then 0 else 0.45
			local thumb = tile:FindFirstChild("Thumb") or thumbnail(tile, id)
			if thumb and thumb:IsA("ViewportFrame") then
				thumb.ImageTransparency = if level then 0 else 0.5
			end
		end

		-- Detail.
		local showcase = ShowcaseConfig.ById[selectedId]
		local accent = STYLE_COLORS[showcase.Style] or colors.Text
		local level = current.Owned[selectedId]
		local isActive = current.Active == selectedId and level ~= nil
		local shownLevel = previewLevel or level or 1
		showPreview(selectedId, shownLevel)
		glow.Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.8), accent:Lerp(Color3.new(1, 1, 1), 0.4))
		lockedVeil.Visible = level == nil
		lockedVeil.Text = if level then "" else "LOCKED  ·  preview"
		for pipLevel, pip in pips do
			local owned = level ~= nil and pipLevel <= level
			UIKit.skinButton(pip, if owned then "Gold" else "Dark")
			pip.TextColor3 = if owned then colors.Panel else colors.SubText
			local border = pip:FindFirstChild("InkBorder") :: UIStroke?
			if border then
				border.Color = if pipLevel == shownLevel then colors.Accent else colors.Trim
				border.Thickness = if pipLevel == shownLevel then 4 else 2.5
			end
		end
		nameLabel.Text = showcase.Name
		nameLabel.TextColor3 = accent
		descLabel.Text = showcase.Description
		local stats = `Lv {shownLevel}: <font color="#AAE6FF">{bonusText(selectedId, shownLevel)}</font>`
		if level and shownLevel == level and level < maxLevel then
			stats ..= `   <font color="#B6AA9E">Next: {bonusText(selectedId, level + 1)}</font>`
		end
		bonusLabel.Text = stats

		for _, child in actions:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for _, child in extras:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local showcaseId = showcase.Id
		if level then
			local cost = Showcases.upgradeCost(ShowcaseConfig.Levels, level)
			if cost then
				local upgrade = UIKit.priceButton({
					LayoutOrder = 1,
					Size = if phone then UDim2.new(0.6, -4, 0, 44) else UDim2.fromOffset(200, 44),
					TextSize = if phone then 15 else 17,
					Parent = actions,
				}, "Upgrade", cost, function()
					send("Upgrade", showcaseId)
				end)
				table.insert(costButtons, { Button = upgrade, Cost = cost })
			end
			local activeButton = UIKit.button({
				LayoutOrder = 2,
				Text = if isActive then "Active" else "Set active",
				TextSize = if phone then 16 else 18,
				Size = if phone then UDim2.new(if cost then 0.4 else 1, -4, 0, 44) else UDim2.fromOffset(150, 44),
				Parent = actions,
			}, function()
				if not isActive then
					send("Activate", showcaseId)
				end
			end)
			UIKit.skinButton(activeButton, if isActive then "Gold" else "Equip")
		else
			local unlock = showcase.Unlock
			if unlock.Kind == "CE" and unlock.Price then
				local buy = UIKit.priceButton({
					LayoutOrder = 1,
					Size = if phone then UDim2.new(0.6, -4, 0, 44) else UDim2.fromOffset(200, 44),
					TextSize = if phone then 15 else 17,
					Parent = actions,
				}, "Unlock", unlock.Price, function()
					send("Unlock", showcaseId)
				end)
				table.insert(costButtons, { Button = buy, Cost = unlock.Price })
			else
				local progress = (current.UnlockProgress or {})[showcaseId]
				UIKit.label({
					LayoutOrder = 1,
					Text = if progress
						then `{unlockText(showcase)}  ({Format.number(math.min(progress.Have, progress.Need))}/{Format.number(progress.Need)})`
						else unlockText(showcase),
					TextSize = 16,
					TextColor3 = colors.Gold,
					TextWrapped = true,
					Size = UDim2.fromScale(1, 1),
					Parent = actions,
				})
			end
		end

		-- Accessories: small chips (cosmetic). Locked ones name the relic that unlocks them.
		for index, accessory in showcase.Accessories do
			local unlocked = current.AccessoriesUnlocked[accessory.Id] == true
			local on = unlocked and not current.AccessoriesOff[accessory.Id]
			local chip = UIKit.button({
				LayoutOrder = index,
				Text = if unlocked then accessory.Name else `{accessory.Name} · find {relicName(accessory.RelicId)}`,
				TextSize = 13,
				-- One per row on phones, cut with "..." rather than off the edge.
				AutomaticSize = if phone then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
				Size = if phone then UDim2.new(1, 0, 0, 30) else UDim2.fromOffset(0, 30),
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = extras,
			}, function()
				send("ToggleAccessory", accessory.Id)
			end)
			UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = chip })
			UIKit.skinButton(chip, if on then "Buy" else "Dark")
			chip.TextColor3 = if unlocked then colors.Text else colors.SubText
			Motion.setDisabled(chip, not unlocked)
		end
		refreshAffordability()
	end

	player:GetAttributeChangedSignal("CE"):Connect(refreshAffordability)

	return {
		Open = function()
			UIKit.show(panel)
			state = nil
			send("Get")
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return ShowcasePanel
