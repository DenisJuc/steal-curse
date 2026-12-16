-- Shrine pickers: a prompt on your own shrine opens a strip of choices at the top of the screen,
-- the camera turns to the thing you are changing and a tap changes it for real at once (the server
-- saves it), so the shrine itself is the preview.
--   * Garden (Dec 11, Denis: "Add a garden picker"): at the garden corner, the garden themes
--     (PickGarden). Locked themes (Withered at Rebirth 1, Rune at Rebirth 3) show grey with a
--     padlock and the Rebirth they need, after the free ones; a tap on one only shakes it.
--   * Crest (Dec 11, batch 3): at the Showcase's crest tablet, the crest symbols (PickCrest). The
--     crest shows on the tablet, the hall above the Resonator and the gate sign.
--   * Altar (Dec 14, Denis: "choose your own relic to display and have a button that's like
--     display best"): at the Great Altar, "Display best" then the relics you hold, best first
--     (AltarAction). The list is asked for each time it opens and scrolls sideways.
-- Not a menu window: a window would blur and dim the shrine behind it. Each still sits in Main's
-- menu list, so opening another menu closes it.
-- Closes with the X, Escape / B, the Roblox menu, another menu, dying, a released shrine or walking
-- away.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BaseDecor = require(ReplicatedStorage.Shared.BaseDecor)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local Icons = require(script.Parent.Icons)
local Odds = require(script.Parent.Odds)
local RelicViewport = require(script.Parent.RelicViewport)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local ShrinePicker = {}

local TILE = 86
-- Each choice's slot is wider than its tile so the names under the tiles do not run together.
local CELL = 112
local GAP = 8
local PROMPT_RANGE = 12
-- Walking this far from the anchor closes the picker.
local LEAVE_RANGE = 30
local FIND_SECONDS = 1
-- Taps closer together than this are ignored.
local TAP_SECONDS = 0.35
local CAMERA_IN = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- One choice on the strip. Rebirths: the Rebirths that unlock it (none = free). Decorate draws
-- what sits in the middle of its tile.
type Option = { Id: string, Name: string, Color: Color3, Rebirths: number?, Decorate: (hex: GuiObject) -> () }
type Spec = {
	Name: string,
	Title: string,
	Object: string, -- the prompt's ObjectText
	Attribute: string, -- the plot attribute with the shown choice (the server sets it)
	Remote: RemoteEvent?,
	-- Instead of Remote: called with the tapped choice's Id.
	Pick: ((id: string) -> ())?,
	Options: { Option },
	-- Choices that change (the altar's relics): asked for each time it opens (may yield), and the
	-- strip scrolls sideways past MaxVisible tiles.
	Load: (() -> { Option }?)?,
	MaxVisible: number?,
	Anchor: (plot: Model) -> BasePart?,
	-- Camera eye and focus while open.
	View: (plot: Model, anchor: BasePart) -> (Vector3, Vector3),
	-- What stands between the camera and the thing (hidden for this player while open).
	Clear: ((plot: Model) -> { Instance })?,
}

-- Set on your own character (this client only) while a picker hides it.
local HIDDEN_ATTRIBUTE = "HiddenLocally"

-- Hides what `find()` returns on this client only (parts and decals see-through, effects cleared
-- and off, lights, labels and surface badges off) until the returned function is called, which
-- brings back exactly what it hid. Pieces added later (a Showcase rebuilt at a new level, an
-- accessory that finishes loading) are hidden as they arrive, and `find()` is asked again every
-- half second.
local function hideLocally(find: () -> { Instance }): () -> ()
	local undo: { () -> () } = {}
	local done: { [Instance]: boolean } = {}
	local watching: { [Instance]: RBXScriptConnection } = {}
	local active = true
	local function hide(item: Instance)
		if done[item] then
			return
		end
		done[item] = true
		if item:IsA("BasePart") or item:IsA("Decal") then
			local before = item.LocalTransparencyModifier
			item.LocalTransparencyModifier = 1
			table.insert(undo, function()
				item.LocalTransparencyModifier = before
			end)
		elseif item:IsA("ParticleEmitter") or item:IsA("Beam") or item:IsA("Trail") or item:IsA("Light") or item:IsA("BillboardGui") or item:IsA("SurfaceGui") then
			if (item :: any).Enabled then
				(item :: any).Enabled = false
				table.insert(undo, function()
					(item :: any).Enabled = true
				end)
			end
			-- Particles and trail segments already out would linger in front of the view.
			if item:IsA("ParticleEmitter") or item:IsA("Trail") then
				item:Clear()
			end
		end
	end
	local function cover(root: Instance)
		if watching[root] then
			return
		end
		-- Dec 15 (Denis: "you dont hide his rebirth cards or lanterns"): what follows your character
		-- from outside it (the rebirth seals or lanterns, the hip lantern and its glow) reads this
		-- client-only attribute and hides as well.
		if root == Players.LocalPlayer.Character then
			root:SetAttribute(HIDDEN_ATTRIBUTE, true)
			table.insert(undo, function()
				if root.Parent then
					root:SetAttribute(HIDDEN_ATTRIBUTE, nil)
				end
			end)
		end
		hide(root)
		for _, item in root:GetDescendants() do
			hide(item)
		end
		watching[root] = root.DescendantAdded:Connect(function(item)
			if active then
				hide(item)
			end
		end)
	end
	for _, root in find() do
		cover(root)
	end
	task.spawn(function()
		while active do
			task.wait(0.5)
			if active then
				for _, root in find() do
					cover(root)
				end
			end
		end
	end)
	return function()
		active = false
		for _, connection in watching do
			connection:Disconnect()
		end
		for _, each in undo do
			each()
		end
	end
end
-- Celebrate (Dec 12, the Rebirth 1 ceremony): opens with its own title from wherever the player
-- stands, tags `highlight`'s tile NEW, and calls onClosed once when it closes (also at once if it
-- could not open). onClosed gets `finished`: true when the player closed it themselves (X, Escape
-- or B), false when it was interrupted (another menu, walking off, dying, no shrine).
export type Picker = {
	Frame: Frame,
	Open: () -> (),
	SetVisible: (boolean) -> (),
	Celebrate: (title: string, highlight: string?, onClosed: ((finished: boolean) -> ())?) -> (),
}

local function plotsFolder(): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("Plots")
end

local function color(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function unlocked(option: Option, rebirths: number): boolean
	return rebirths >= (option.Rebirths or 0)
end

local function start(screen: ScreenGui, onOpen: () -> (), spec: Spec): Picker
	local player = Players.LocalPlayer
	-- Free choices first, then the locked ones by the Rebirth that unlocks them.
	local function sorted(list: { Option }): { Option }
		local out = table.clone(list)
		table.sort(out, function(a, b)
			if (a.Rebirths or 0) ~= (b.Rebirths or 0) then
				return (a.Rebirths or 0) < (b.Rebirths or 0)
			end
			return (table.find(list, a) or 0) < (table.find(list, b) or 0)
		end)
		return out
	end
	local options = sorted(spec.Options)
	local shownCount = if spec.Load then spec.MaxVisible or 7 else #options
	local width = shownCount * CELL + (shownCount - 1) * GAP + 40

	local strip = UIKit.create("Frame", {
		Name = spec.Name,
		-- At the top, under the codex chip: the roll bar and onboarding tips own the bottom.
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 112),
		Size = UDim2.fromOffset(width, TILE * UIKit.HEX_RATIO + 92),
		BackgroundColor3 = UIKit.Bright.Body,
		Visible = false,
		ZIndex = 10,
		Parent = screen,
	}, {
		UIKit.corner(20),
		UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(UIKit.Bright.Body, UIKit.Bright.BodyLow) }),
	})
	UIKit.ink(strip, 4, true)
	-- Capped to the screen's width: six crests at the Big interface size overran a small phone.
	UIKit.scaler(strip, nil, width)
	local titleLabel = UIKit.inkLabel({
		Name = "Title",
		Text = spec.Title,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(20, 10),
		Size = UDim2.new(1, -80, 0, 30),
		Parent = strip,
	})

	local plot: Model? = nil
	local prompt: ProximityPrompt? = nil
	local open = false
	local lastTap = 0
	local shownId: string? = nil
	local tiles: { [string]: { Glow: ImageLabel, Hex: GuiObject, Name: TextLabel, Lock: GuiObject } } = {}
	local leaveWatch: RBXScriptConnection? = nil
	local cameraTween: Tween? = nil
	local tookCamera: Camera? = nil
	local tapToken = 0
	-- A ceremony in progress: how far the player may stand, the NEW tag, what to call on close.
	local ceremonyRange: number? = nil
	local newTag: GuiObject? = nil
	local onClosedOnce: ((finished: boolean) -> ())? = nil

	local function rebirths(): number
		local n = player:GetAttribute("Rebirths")
		return if type(n) == "number" then n else 0
	end

	local function currentId(): string?
		local id = plot and plot:GetAttribute(spec.Attribute)
		return if type(id) == "string" then id else nil
	end

	local function paintSelection(id: string?)
		shownId = id
		for optionId, tile in tiles do
			local selected = optionId == id
			tile.Glow.Visible = selected
			UIKit.tween(tile.Hex, 0.15, { Size = UDim2.fromOffset(if selected then TILE else TILE - 12, (if selected then TILE else TILE - 12) * UIKit.HEX_RATIO) })
		end
	end

	local close: (finished: boolean?) -> ()
	local unhide: (() -> ())? = nil

	local function shake(tile: GuiObject)
		if tile:GetAttribute("Shaking") then
			return
		end
		tile:SetAttribute("Shaking", true)
		local tween = TweenService:Create(tile, TweenInfo.new(0.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true), { Rotation = 8 })
		tween.Completed:Once(function()
			tile.Rotation = 0
			tile:SetAttribute("Shaking", nil)
		end)
		tween:Play()
	end

	local row = UIKit.create(if spec.Load then "ScrollingFrame" else "Frame", {
		Name = "Tiles",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 46),
		Size = UDim2.new(1, -40, 1, -54),
		Parent = strip,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = if spec.Load then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	if row:IsA("ScrollingFrame") then
		row.BorderSizePixel = 0
		row.ScrollingDirection = Enum.ScrollingDirection.X
		row.AutomaticCanvasSize = Enum.AutomaticSize.X
		row.CanvasSize = UDim2.new()
		row.ScrollBarThickness = 6
		row.ScrollBarImageColor3 = UIKit.Bright.Gold
		row.VerticalScrollBarInset = Enum.ScrollBarInset.None
		row.HorizontalScrollBarInset = Enum.ScrollBarInset.ScrollBar
		row.ClipsDescendants = true
	end
	local refreshLocks: () -> ()
	local function buildTiles()
		for _, child in row:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		table.clear(tiles)
		for order, option in options do
			local cell = UIKit.create("Frame", {
				Name = option.Id,
				BackgroundTransparency = 1,
				LayoutOrder = order,
				Size = UDim2.new(0, CELL, 1, 0),
				Parent = row,
			})
			local glow = UIKit.create("ImageLabel", {
				Name = "Glow",
				Image = UIKit.Images.HexGlow,
				ImageColor3 = UIKit.Bright.Gold,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0, TILE * UIKit.HEX_RATIO / 2),
				Size = UDim2.fromOffset(TILE + 26, (TILE + 26) * UIKit.HEX_RATIO),
				ScaleType = Enum.ScaleType.Fit,
				Visible = false,
				Parent = cell,
			})
			local hex = UIKit.hexTile({
				Name = "Hex",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0, TILE * UIKit.HEX_RATIO / 2),
				Size = UDim2.fromOffset(TILE - 12, (TILE - 12) * UIKit.HEX_RATIO),
				Parent = cell,
			}, option.Color, function()
				local tile = tiles[option.Id]
				if not unlocked(option, rebirths()) then
					-- Locked: a quick shake, no pick (the server refuses it too).
					shake(tile.Hex)
					return
				end
				-- (The shown choice can be tapped too: until a player picks, it is only the default,
				-- and tapping it saves it. The server ignores a pick it already has.)
				if os.clock() - lastTap < TAP_SECONDS then
					return
				end
				lastTap = os.clock()
				tapToken += 1
				local token = tapToken
				paintSelection(option.Id)
				if spec.Pick then
					task.spawn(spec.Pick, option.Id)
				elseif spec.Remote then
					spec.Remote:FireServer(option.Id)
				end
				-- If the server refused, show what the plot really has again (only for the last tap).
				task.delay(2, function()
					if open and token == tapToken and currentId() ~= shownId then
						paintSelection(currentId())
					end
				end)
			end)
			local decor = UIKit.create("Frame", {
				Name = "Decor",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Parent = hex,
			})
			option.Decorate(decor)
			local lock = Icons.padlock(hex, 30, UIKit.Bright.TextSoft)
			lock.Name = "Lock"
			lock.AnchorPoint = Vector2.new(0.5, 0.5)
			lock.Position = UDim2.fromScale(0.5, 0.5)
			lock.ZIndex = hex.ZIndex + 2
			local name = UIKit.inkLabel({
				Name = "Name",
				Text = option.Name,
				TextSize = 15,
				TextScaled = true,
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 1),
				Size = UDim2.new(1, -4, 0, 20),
				Parent = cell,
			})
			tiles[option.Id] = { Glow = glow, Hex = hex, Name = name, Lock = lock }
		end
		refreshLocks()
	end
	-- Grey tile, padlock and "Rebirth N" for each choice the player has not unlocked.
	refreshLocks = function()
		for _, option in options do
			local tile = tiles[option.Id]
			local locked = not unlocked(option, rebirths())
			local image = tile.Hex :: ImageLabel
			image.ImageColor3 = if locked then UIKit.Bright.Unknown else option.Color
			local decor = tile.Hex:FindFirstChild("Decor") :: GuiObject?
			if decor then
				decor.Visible = not locked
			end
			tile.Lock.Visible = locked
			tile.Name.Text = if locked then `Rebirth {option.Rebirths}` else option.Name
			tile.Name.TextColor3 = if locked then UIKit.Bright.TextSoft else UIKit.Bright.Text
		end
	end
	buildTiles()
	player:GetAttributeChangedSignal("Rebirths"):Connect(refreshLocks)

	UIKit.chunkyButton({
		Name = "Close",
		Text = "X",
		TextSize = 22,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(38, 38),
		Parent = strip,
	}, "Red", function()
		close(true)
	end)

	local function anchorPart(): BasePart?
		return if plot then spec.Anchor(plot) else nil
	end

	-- Bumped on every close, so a list still loading when the player moved on never opens it.
	local loadToken = 0
	close = function(finished: boolean?)
		loadToken += 1
		if not open then
			return
		end
		open = false
		strip.Visible = false
		if unhide then
			unhide()
			unhide = nil
		end
		if leaveWatch then
			leaveWatch:Disconnect()
			leaveWatch = nil
		end
		if cameraTween then
			cameraTween:Cancel()
			cameraTween = nil
		end
		-- Hand back only the camera the picker took, and only if nothing else has taken it since.
		if tookCamera and tookCamera == workspace.CurrentCamera and tookCamera.CameraType == Enum.CameraType.Scriptable then
			tookCamera.CameraType = Enum.CameraType.Custom
		end
		tookCamera = nil
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(strip) then
			GuiService.SelectedObject = nil
		end
		if prompt then
			prompt.Enabled = currentId() ~= nil
		end
		titleLabel.Text = spec.Title
		ceremonyRange = nil
		if newTag then
			newTag:Destroy()
			newTag = nil
		end
		local after = onClosedOnce
		onClosedOnce = nil
		if after then
			task.defer(after, finished == true)
		end
	end

	local loading = false
	local function openPicker()
		local anchor = anchorPart()
		if open or loading or not anchor or not plot then
			return
		end
		if spec.Load then
			loading = true
			local token = loadToken
			local list = spec.Load()
			loading = false
			anchor = anchorPart()
			if token ~= loadToken or open or not list or not anchor or not plot then
				return
			end
			options = sorted(list)
			buildTiles()
			row.CanvasPosition = Vector2.zero
		end
		open = true
		paintSelection(currentId())
		strip.Visible = true
		if prompt then
			prompt.Enabled = false
		end
		local eye, focus = spec.View(plot, anchor)
		if spec.Clear then
			local clear, shown = spec.Clear, plot
			unhide = hideLocally(function()
				return clear(shown)
			end)
		end
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		tookCamera = camera
		cameraTween = TweenService:Create(camera, CAMERA_IN, { CFrame = CFrame.lookAt(eye, focus) })
		cameraTween:Play()
		-- Controllers: start on the shown choice so the D-pad moves along the strip.
		if UserInputService.GamepadEnabled then
			local tile = tiles[shownId or ""] or (options[1] and tiles[options[1].Id])
			if tile then
				GuiService.SelectedObject = tile.Hex
			end
		end
		leaveWatch = RunService.Heartbeat:Connect(function()
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not root or not humanoid or humanoid.Health <= 0 or (root.Position - anchor.Position).Magnitude > (ceremonyRange or LEAVE_RANGE) then
				close()
			end
		end)
	end

	local function attachPrompt()
		if prompt then
			prompt:Destroy()
			prompt = nil
		end
		local anchor = anchorPart()
		if not anchor then
			close()
			return
		end
		local made = Instance.new("ProximityPrompt")
		made.Name = spec.Name .. "Prompt"
		made.ActionText = "Change"
		made.ObjectText = spec.Object
		made.KeyboardKeyCode = Enum.KeyCode.E
		made.HoldDuration = 0
		made.MaxActivationDistance = PROMPT_RANGE
		made.RequiresLineOfSight = false
		made.UIOffset = Vector2.new(0, -40)
		made.Enabled = not open and currentId() ~= nil
		made.Triggered:Connect(onOpen)
		made.Parent = anchor
		prompt = made
	end

	local attributeWatch: RBXScriptConnection? = nil
	local function findPlot()
		local index = player:GetAttribute("PlotIndex")
		local folder = plotsFolder()
		local found = nil
		for _, candidate in if folder and index then folder:GetChildren() else {} do
			if candidate:IsA("Model") and candidate:GetAttribute("PlotIndex") == index then
				found = candidate
			end
		end
		if found == plot then
			-- The same plot: re-attach if the anchor was replaced (or the prompt lost).
			if found and not (prompt and prompt.Parent and prompt.Parent == anchorPart()) then
				attachPrompt()
			end
			return
		end
		close()
		if attributeWatch then
			attributeWatch:Disconnect()
			attributeWatch = nil
		end
		plot = found
		attachPrompt()
		if found then
			-- The server changed the shown choice (a pick, a claim, a rebirth).
			attributeWatch = found:GetAttributeChangedSignal(spec.Attribute):Connect(function()
				if prompt then
					prompt.Enabled = not open and currentId() ~= nil
				end
				if open and currentId() == nil then
					-- The shrine was released.
					close()
				elseif open then
					paintSelection(currentId())
				end
			end)
		end
	end

	-- Escape / B close it even when the GUI used the key (B also leaves controller selection).
	UserInputService.InputBegan:Connect(function(input)
		if open and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
			close(true)
		end
	end)
	GuiService.MenuOpened:Connect(function()
		close()
	end)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(findPlot)
	task.spawn(function()
		while true do
			findPlot()
			task.wait(FIND_SECONDS)
		end
	end)

	local function celebrate(title: string, highlight: string?, onClosed: ((finished: boolean) -> ())?)
		if open then
			close()
		end
		local anchor = anchorPart()
		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if anchor and rootPart then
			-- From wherever the player stands now; walking further off still closes it.
			ceremonyRange = math.max(LEAVE_RANGE, (rootPart.Position - anchor.Position).Magnitude + 12)
		end
		titleLabel.Text = title
		local tile = highlight and tiles[highlight]
		if tile then
			local tag = UIKit.inkLabel({
				Name = "New",
				Text = "NEW!",
				TextSize = 16,
				TextColor3 = UIKit.Bright.Gold,
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.05),
				Size = UDim2.fromOffset(60, 20),
				ZIndex = tile.Hex.ZIndex + 4,
				Parent = tile.Hex,
			}, 2.5)
			TweenService:Create(tag, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 8 }):Play()
			newTag = tag
		end
		onClosedOnce = onClosed
		openPicker()
		if not open then
			-- Could not open (no shrine yet): run close's clean-up (title, tag, onClosed) anyway.
			open = true
			close()
		end
	end

	return {
		Frame = strip,
		Open = openPicker,
		Celebrate = celebrate,
		SetVisible = function(visible: boolean)
			if visible then
				openPicker()
			else
				close()
			end
		end,
	}
end

-- The garden picker, at the garden corner's GardenAnchor.
function ShrinePicker.Garden(screen: ScreenGui, onOpen: () -> ()): Picker
	local options = {}
	for _, garden in BaseDecor.Gardens do
		table.insert(options, {
			Id = garden.Id,
			Name = garden.Name,
			Color = color(garden.Accent),
			Rebirths = garden.Rebirths,
			-- The theme's ground as a swatch in the middle of its tile.
			Decorate = function(decor: GuiObject)
				UIKit.create("Frame", {
					Name = "Ground",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.4, 0.4),
					BackgroundColor3 = color(garden.Ground.Color),
					Parent = decor,
				}, { UIKit.corner(999), UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 2 }) })
			end,
		})
	end
	return start(screen, onOpen, {
		Name = "GardenPicker",
		Title = "Choose your garden",
		Object = "Garden",
		Attribute = "GardenId",
		Remote = Remotes:WaitForChild("PickGarden") :: RemoteEvent,
		Options = options,
		Anchor = function(plot)
			local anchor = plot:FindFirstChild("GardenAnchor", true)
			return if anchor and anchor:IsA("BasePart") then anchor else nil
		end,
		-- Look down at the garden from high over the courtyard side (over the player's head), aimed
		-- a little above it so the garden sits below the strip at the top of the screen.
		View = function(plot, anchor)
			local center = plot:GetPivot().Position
			local toward = Vector3.new(center.X - anchor.Position.X, 0, center.Z - anchor.Position.Z).Unit
			return anchor.Position + toward * 24 + Vector3.new(0, 22, 0), anchor.Position + Vector3.new(0, 8, 0)
		end,
	})
end

-- From the courtyard side and above, so the relic sits below the strip.
local function altarView(plot: Model, anchor: BasePart): (Vector3, Vector3)
	local center = plot:GetPivot().Position
	local toward = Vector3.new(center.X - anchor.Position.X, 0, center.Z - anchor.Position.Z).Unit
	return anchor.Position + toward * 16 + Vector3.new(0, 11, 0), anchor.Position + Vector3.new(0, 4, 0)
end

-- The altar picker, at the Great Altar: "Display best" first, then the relics the player holds.
function ShrinePicker.Altar(screen: ScreenGui, onOpen: () -> ()): Picker
	local action = Remotes:WaitForChild("AltarAction") :: RemoteFunction
	local function render(decor: GuiObject, relicId: string, size: string?)
		local view = RelicViewport.new(relicId, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromScale(0.8, 0.8),
			ZIndex = decor.ZIndex + 1,
		}, size)
		view.Parent = decor
	end
	local function load(): { Option }?
		local ok, result = pcall(function()
			return action:InvokeServer("List")
		end)
		if not ok or type(result) ~= "table" or type(result.Options) ~= "table" then
			return nil
		end
		local best: any = nil
		for _, entry in result.Options do
			if entry.Key == result.Best then
				best = entry
			end
		end
		local list: { Option } = {
			{
				Id = "",
				Name = "Display best",
				Color = UIKit.Bright.Gold,
				-- The relic "best" shows now, under a gold BEST tag.
				Decorate = function(decor: GuiObject)
					if best then
						render(decor, best.Id, best.Size)
					end
					UIKit.inkLabel({
						Name = "Best",
						Text = "BEST",
						TextSize = 16,
						TextColor3 = UIKit.Bright.Gold,
						TextXAlignment = Enum.TextXAlignment.Center,
						AnchorPoint = Vector2.new(0.5, 1),
						Position = UDim2.fromScale(0.5, 0.95),
						Size = UDim2.fromOffset(60, 18),
						ZIndex = decor.ZIndex + 3,
						Parent = decor,
					}, 2.5)
				end,
			},
		}
		for _, entry in result.Options do
			local relic = RelicConfig.ById[entry.Id]
			if relic then
				local mutation = entry.Mutation and MutationConfig.ById[entry.Mutation]
				table.insert(list, {
					Id = entry.Key,
					Name = Odds.displayName(entry.Id, entry.Mutation, entry.Size),
					Color = UIKit.tierColor(relic.Tier),
					Decorate = function(decor: GuiObject)
						render(decor, entry.Id, entry.Size)
						if mutation then
							UIKit.create("Frame", {
								Name = "Mutation",
								AnchorPoint = Vector2.new(0.5, 1),
								Position = UDim2.fromScale(0.5, 0.92),
								Size = UDim2.fromOffset(14, 14),
								BackgroundColor3 = Color3.fromHex(mutation.Color),
								ZIndex = decor.ZIndex + 3,
								Parent = decor,
							}, { UIKit.corner(999), UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 2 }) })
						end
					end,
				})
			end
		end
		return list
	end
	return start(screen, onOpen, {
		Name = "AltarPicker",
		Title = "Choose your altar relic",
		Object = "Great Altar",
		Attribute = "AltarChoice",
		Pick = function(id: string)
			pcall(function()
				action:InvokeServer("Pick", id)
			end)
		end,
		Options = {},
		Load = load,
		MaxVisible = 7,
		Anchor = function(plot)
			local altar = plot:FindFirstChild("GreatAltar", true)
			local anchor = altar and altar:FindFirstChild("AltarAnchor")
			return if anchor and anchor:IsA("BasePart") then anchor else nil
		end,
		-- Your own character and whatever of the shrine stands between the camera and the altar
		-- (pillars, the hall's eaves) are hidden for you while you choose.
		Clear = function(plot)
			local hidden: { Instance } = {}
			local character = Players.LocalPlayer.Character
			if character then
				table.insert(hidden, character)
			end
			local altar = plot:FindFirstChild("GreatAltar", true)
			local anchor = altar and altar:FindFirstChild("AltarAnchor")
			if not (anchor and anchor:IsA("BasePart")) then
				return hidden
			end
			local eye, focus = altarView(plot, anchor)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local skip: { Instance } = { altar }
			if character then
				table.insert(skip, character)
			end
			-- Other players walking through the view are never hidden (GPT rev22: their parts stayed
			-- see-through here until the picker closed).
			for _, other in Players:GetPlayers() do
				if other.Character and other.Character ~= character then
					table.insert(skip, other.Character)
				end
			end
			for _ = 1, 8 do
				params.FilterDescendantsInstances = skip
				local hit = workspace:Raycast(eye, focus - eye, params)
				if not hit or hit.Instance:IsA("Terrain") then
					break
				end
				table.insert(skip, hit.Instance)
				table.insert(hidden, hit.Instance)
			end
			return hidden
		end,
		View = altarView,
	})
end

-- The crest picker, at the Showcase's crest tablet.
function ShrinePicker.Crest(screen: ScreenGui, onOpen: () -> ()): Picker
	local options = {}
	for _, crest in BaseDecor.Crests do
		table.insert(options, {
			Id = crest.Id,
			Name = crest.Name,
			Color = color(crest.Accent),
			-- The crest's symbol on a dark disc in the middle of its tile.
			Decorate = function(decor: GuiObject)
				local disc = UIKit.create("Frame", {
					Name = "Disc",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.56, 0.56),
					SizeConstraint = Enum.SizeConstraint.RelativeYY,
					BackgroundColor3 = Color3.fromRGB(40, 30, 34),
					Parent = decor,
				}, { UIKit.corner(999), UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 2 }) })
				-- A bright arc running round the disc like a comet (the crests are alive in the
				-- world too: CrestFX), so the tiles aren't flat badges. Paper white: the hex behind
				-- is already the crest's colour.
				local halo = UIKit.create("Frame", {
					Name = "Halo",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(1.14, 1.14),
					BackgroundTransparency = 1,
					Parent = disc,
				}, { UIKit.corner(999) })
				local stroke = UIKit.create("UIStroke", { Color = Color3.fromRGB(255, 244, 220), Thickness = 3.5, Parent = halo })
				local spin = UIKit.create("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(0.3, 0.1),
						NumberSequenceKeypoint.new(0.5, 1),
						NumberSequenceKeypoint.new(1, 1),
					}),
					Parent = stroke,
				})
				TweenService:Create(spin, TweenInfo.new(2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 }):Play()
				UIKit.create("TextLabel", {
					Name = "Glyph",
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.8, 0.8),
					FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy),
					TextScaled = true,
					Text = crest.Glyph,
					TextColor3 = Color3.fromRGB(255, 240, 210),
					Parent = disc,
				})
			end,
		})
	end
	return start(screen, onOpen, {
		Name = "CrestPicker",
		Title = "Choose your crest",
		Object = "Crest",
		Attribute = "CrestId",
		Remote = Remotes:WaitForChild("PickCrest") :: RemoteEvent,
		Options = options,
		Anchor = function(plot)
			local podium = plot:FindFirstChild("ShowcasePodium", true)
			local tablet = podium and podium:FindFirstChild("Crest")
			return if tablet and tablet:IsA("BasePart") then tablet else nil
		end,
		-- Face the tablet from the podium side, a little above, so it sits below the strip.
		-- Dec 14 (Denis: "some crests are kinda hidden according to the showcase and it's
		-- upgrade"): the Showcase on the podium stands between, and grows with its level, so it
		-- and your own character are hidden (for you only) while you choose.
		Clear = function(plot)
			local hidden: { Instance } = {}
			local podium = plot:FindFirstChild("ShowcasePodium", true)
			local display = podium and podium:FindFirstChild("Display")
			if display then
				table.insert(hidden, display)
			end
			local character = Players.LocalPlayer.Character
			if character then
				table.insert(hidden, character)
			end
			return hidden
		end,
		View = function(plot, anchor)
			local center = plot:GetPivot().Position
			local toward = Vector3.new(center.X - anchor.Position.X, 0, center.Z - anchor.Position.Z).Unit
			return anchor.Position + toward * 15 + Vector3.new(0, 7, 0), anchor.Position + Vector3.new(0, 3.5, 0)
		end,
	})
end

return ShrinePicker
