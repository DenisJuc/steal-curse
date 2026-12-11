-- Garden picker (Dec 11, Denis: "Add a garden picker"). On your own shrine a prompt at the garden
-- corner opens a strip of the garden themes. The camera turns to the garden and a tap changes the
-- real garden at once (PickGarden; the server saves it), so the garden itself is the preview.
-- Not a menu window: a window would blur and dim the garden behind it. It still sits in Main's
-- menu list, so opening another menu closes it.
-- Closes with the X, Escape / B, another menu, dying or walking away from the garden.
-- Locked themes (Dec 11, Denis: Withered at Rebirth 1, Rune at Rebirth 3) show grey with a padlock
-- and the Rebirth they need, after the free ones; a tap on one only shakes it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BaseDecor = require(ReplicatedStorage.Shared.BaseDecor)
local Icons = require(script.Parent.Icons)
local UIKit = require(script.Parent.UIKit)

local PickGarden = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PickGarden") :: RemoteEvent

local GardenPicker = {}

local TILE = 86
-- Each theme's slot is wider than its tile so the names under the tiles do not run together.
local CELL = 112
local GAP = 8
local PROMPT_RANGE = 12
-- Walking this far from the garden closes the picker.
local LEAVE_RANGE = 30
local FIND_SECONDS = 1
-- Taps closer together than this are ignored (each one rebuilds the garden on the server).
local TAP_SECONDS = 0.35
local CAMERA_IN = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function plotsFolder(): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("Plots")
end

local function color(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

function GardenPicker.Start(screen: ScreenGui, onOpen: () -> ())
	local player = Players.LocalPlayer
	-- Free themes first, then the locked ones by the Rebirth that unlocks them.
	local gardens = table.clone(BaseDecor.Gardens)
	table.sort(gardens, function(a, b)
		if (a.Rebirths or 0) ~= (b.Rebirths or 0) then
			return (a.Rebirths or 0) < (b.Rebirths or 0)
		end
		return (table.find(BaseDecor.Gardens, a) or 0) < (table.find(BaseDecor.Gardens, b) or 0)
	end)
	local width = #gardens * CELL + (#gardens - 1) * GAP + 40

	local strip = UIKit.create("Frame", {
		Name = "GardenPicker",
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
	UIKit.scaler(strip)
	UIKit.inkLabel({
		Name = "Title",
		Text = "Choose your garden",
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
	local tiles: { [string]: { Glow: ImageLabel, Hex: GuiObject } } = {}
	local refreshLocks: () -> ()
	local leaveWatch: RBXScriptConnection? = nil
	local cameraTween: Tween? = nil
	local tookCamera: Camera? = nil
	local tapToken = 0

	local function rebirths(): number
		local n = player:GetAttribute("Rebirths")
		return if type(n) == "number" then n else 0
	end

	local function currentId(): string?
		local id = plot and plot:GetAttribute("GardenId")
		return if type(id) == "string" then id else nil
	end

	local function paintSelection(id: string?)
		shownId = id
		for gardenId, tile in tiles do
			local selected = gardenId == id
			tile.Glow.Visible = selected
			UIKit.tween(tile.Hex, 0.15, { Size = UDim2.fromOffset(if selected then TILE else TILE - 12, (if selected then TILE else TILE - 12) * UIKit.HEX_RATIO) })
		end
	end

	local close: () -> ()

	local row = UIKit.create("Frame", {
		Name = "Tiles",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 46),
		Size = UDim2.new(1, -40, 1, -54),
		Parent = strip,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for order, garden in gardens do
		local cell = UIKit.create("Frame", {
			Name = garden.Id,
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
		}, color(garden.Accent), function()
			if not BaseDecor.gardenUnlocked(garden, rebirths()) then
				-- Locked: a quick shake, no pick (the server refuses it too).
				local tile = tiles[garden.Id].Hex
				if tile:GetAttribute("Shaking") then
					return
				end
				tile:SetAttribute("Shaking", true)
				local shake = TweenService:Create(tile, TweenInfo.new(0.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true), { Rotation = 8 })
				shake.Completed:Once(function()
					tile.Rotation = 0
					tile:SetAttribute("Shaking", nil)
				end)
				shake:Play()
				return
			end
			-- (The shown theme can be tapped too: until a player picks, it is only the default,
			-- and tapping it saves it. The server ignores a pick it already has.)
			if os.clock() - lastTap < TAP_SECONDS then
				return
			end
			lastTap = os.clock()
			tapToken += 1
			local token = tapToken
			paintSelection(garden.Id)
			PickGarden:FireServer(garden.Id)
			-- If the server refused, show what the plot really has again (only for the last tap).
			task.delay(2, function()
				if open and token == tapToken and currentId() ~= shownId then
					paintSelection(currentId())
				end
			end)
		end)
		-- The theme's ground as a swatch in the middle of its tile.
		UIKit.create("Frame", {
			Name = "Ground",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.4, 0.4),
			BackgroundColor3 = color(garden.Ground.Color),
			Parent = hex,
		}, { UIKit.corner(999), UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 2 }) })
		local lock = Icons.padlock(hex, 30, UIKit.Bright.TextSoft)
		lock.Name = "Lock"
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.5)
		lock.ZIndex = hex.ZIndex + 2
		UIKit.inkLabel({
			Name = "Name",
			Text = garden.Name,
			TextSize = 15,
			TextScaled = true,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, -4, 0, 20),
			Parent = cell,
		})
		tiles[garden.Id] = { Glow = glow, Hex = hex }
	end
	-- Grey tile, padlock and "Rebirth N" for each theme the player has not unlocked.
	refreshLocks = function()
		for _, garden in gardens do
			local hex = tiles[garden.Id].Hex
			local locked = not BaseDecor.gardenUnlocked(garden, rebirths())
			local image = hex :: ImageLabel
			image.ImageColor3 = if locked then UIKit.Bright.Unknown else color(garden.Accent)
			local ground = hex:FindFirstChild("Ground") :: GuiObject?
			local lock = hex:FindFirstChild("Lock") :: GuiObject?
			local name = (hex.Parent :: Instance):FindFirstChild("Name") :: TextLabel?
			if ground then
				ground.Visible = not locked
			end
			if lock then
				lock.Visible = locked
			end
			if name then
				name.Text = if locked then `Rebirth {garden.Rebirths}` else garden.Name
				name.TextColor3 = if locked then UIKit.Bright.TextSoft else UIKit.Bright.Text
			end
		end
	end
	refreshLocks()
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
		close()
	end)

	local function gardenAnchor(): BasePart?
		local anchor = plot and plot:FindFirstChild("GardenAnchor", true)
		return if anchor and anchor:IsA("BasePart") then anchor else nil
	end

	close = function()
		if not open then
			return
		end
		open = false
		strip.Visible = false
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
	end

	local function openPicker()
		local anchor = gardenAnchor()
		if open or not anchor or not plot then
			return
		end
		open = true
		paintSelection(currentId())
		strip.Visible = true
		if prompt then
			prompt.Enabled = false
		end
		-- Look down at the garden from high over the courtyard side (over the player's head), aimed
		-- a little above it so the garden sits below the strip at the top of the screen.
		local center = plot:GetPivot().Position
		local toward = Vector3.new(center.X - anchor.Position.X, 0, center.Z - anchor.Position.Z).Unit
		local focus = anchor.Position + Vector3.new(0, 8, 0)
		local eye = anchor.Position + toward * 24 + Vector3.new(0, 22, 0)
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		tookCamera = camera
		cameraTween = TweenService:Create(camera, CAMERA_IN, { CFrame = CFrame.lookAt(eye, focus) })
		cameraTween:Play()
		-- Controllers: start on the shown theme so the D-pad moves along the strip.
		if UserInputService.GamepadEnabled then
			local tile = tiles[shownId or ""] or tiles[gardens[1].Id]
			GuiService.SelectedObject = tile.Hex
		end
		leaveWatch = RunService.Heartbeat:Connect(function()
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not root or not humanoid or humanoid.Health <= 0 or (root.Position - anchor.Position).Magnitude > LEAVE_RANGE then
				close()
			end
		end)
	end

	local function attachPrompt()
		if prompt then
			prompt:Destroy()
			prompt = nil
		end
		local anchor = gardenAnchor()
		if not anchor then
			return
		end
		local made = Instance.new("ProximityPrompt")
		made.Name = "GardenPrompt"
		made.ActionText = "Change"
		made.ObjectText = "Garden"
		made.KeyboardKeyCode = Enum.KeyCode.E
		made.HoldDuration = 0
		made.MaxActivationDistance = PROMPT_RANGE
		made.RequiresLineOfSight = false
		made.UIOffset = Vector2.new(0, -40)
		made.Enabled = currentId() ~= nil
		made.Triggered:Connect(onOpen)
		made.Parent = anchor
		prompt = made
	end

	local gardenWatch: RBXScriptConnection? = nil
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
			if found and not (prompt and prompt.Parent and prompt.Parent == gardenAnchor()) then
				attachPrompt()
			end
			return
		end
		close()
		if gardenWatch then
			gardenWatch:Disconnect()
			gardenWatch = nil
		end
		plot = found
		attachPrompt()
		if found then
			-- The server rebuilt the garden (a pick, a claim, a new seal rank).
			gardenWatch = found:GetAttributeChangedSignal("GardenId"):Connect(function()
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
			close()
		end
	end)
	GuiService.MenuOpened:Connect(close)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(findPlot)
	task.spawn(function()
		while true do
			findPlot()
			task.wait(FIND_SECONDS)
		end
	end)

	return {
		Frame = strip,
		Open = openPicker,
		SetVisible = function(visible: boolean)
			if visible then
				openPicker()
			else
				close()
			end
		end,
	}
end

return GardenPicker
