-- Short messages above the bottom bar: sent by the server through the Notify remote, or shown by
-- the client with Toasts.Show. One slim pill at a time: a small icon for its kind and the text; it
-- rises in, holds, fades. Others wait their turn (each one shorter while more are waiting), the
-- same text twice in a row is shown once, and empty messages are dropped. While a menu is open it
-- sits at the bottom edge, below the menu. Dec 5 (Denis: the stacked cards with the "1 >" skip
-- button looked bulky, and an empty one showed): no more stack or skip button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Banner = require(script.Parent.Banner)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local Notify = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Toasts = {}

local KIND_COLORS = {
	Debug = UIKit.Colors.Gold,
	Error = UIKit.Colors.Red,
	Offline = UIKit.Colors.Gold,
	Item = Color3.fromRGB(120, 235, 140),
	Jade = UIKit.Colors.Jade,
	Milestone = UIKit.Colors.Accent,
}
local KIND_ICONS = {
	Error = "Warning",
	Offline = "Clock",
	Item = "Chest",
	Jade = "AuraPurple",
	Milestone = "Crown",
}
local MAX_WAITING = 6
local MAX_WIDTH = 640
local TEXT_SIZE = 18
local TOAST_HEIGHT = 36
local SECONDS = { Offline = 8, Item = 4, Milestone = 4.5, Error = 3.5 }
local DEFAULT_SECONDS = 3
-- With more waiting, each message only stays this long.
local BUSY_SECONDS = 1.8
-- Above the bottom bar, the tutorial bubble and the wild's area label.
local NORMAL_POSITION = UDim2.new(0.5, 0, 1, -400)
local MENU_POSITION = UDim2.new(0.5, 0, 1, -10)

type Entry = { Text: string, Kind: string? }

local queue: { Entry } = {}
local pill: Frame? = nil
local textLabel: TextLabel? = nil
local iconSlot: Frame? = nil
local showing = false
local token = 0
local lastText: string? = nil
local lastAt = 0

local showNext: () -> ()

local function hideCurrent(myToken: number)
	local frame, label = pill, textLabel
	if not frame or not label or myToken ~= token then
		return
	end
	local fade = TweenInfo.new(0.22, Enum.EasingStyle.Quad)
	TweenService:Create(frame, fade, { BackgroundTransparency = 1, Position = UDim2.new(0.5, 0, 1, 8) }):Play()
	TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	end
	local slot = iconSlot
	if slot then
		for _, child in slot:GetChildren() do
			if child:IsA("ImageLabel") then
				TweenService:Create(child, fade, { ImageTransparency = 1 }):Play()
			end
		end
	end
	task.wait(0.24)
	if myToken ~= token then
		return
	end
	showing = false
	frame.Visible = false
	showNext()
end

function showNext()
	local frame, label, slot = pill, textLabel, iconSlot
	if not frame or not label or not slot or showing then
		return
	end
	local entry = table.remove(queue, 1)
	if not entry then
		return
	end
	showing = true
	token += 1
	local myToken = token
	local color = KIND_COLORS[entry.Kind or ""] or UIKit.Colors.Trim
	label.Text = entry.Text
	-- Sized from the measured text (AutomaticSize with truncation cut short lines off early).
	local bounds = TextService:GetTextSize(entry.Text, TEXT_SIZE, UIKit.Font, Vector2.new(10000, TOAST_HEIGHT))
	label.Size = UDim2.fromOffset(math.min(math.ceil(bounds.X) + 6, MAX_WIDTH - 60), TOAST_HEIGHT)
	label.TextColor3 = if entry.Kind == "Error" then color:Lerp(Color3.new(1, 1, 1), 0.35) else UIKit.Colors.Text
	label.TextTransparency = 0
	slot:ClearAllChildren()
	local image = Icons.image(slot, KIND_ICONS[entry.Kind or ""] or "Info", 22)
	if image then
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
	end
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color
		stroke.Transparency = 0.25
	end
	frame.BackgroundTransparency = 0.08
	frame.Position = UDim2.new(0.5, 0, 1, 10)
	frame.Visible = true
	TweenService:Create(frame, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Position = UDim2.fromScale(0.5, 1) }):Play()
	if entry.Kind == "Error" then
		task.delay(0.2, function()
			Motion.shake(frame, 90)
		end)
	end
	local seconds = SECONDS[entry.Kind or ""] or DEFAULT_SECONDS
	local started = os.clock()
	task.spawn(function()
		while myToken == token do
			task.wait(0.1)
			local limit = if #queue > 0 then math.min(seconds, BUSY_SECONDS) else seconds
			if os.clock() - started >= limit then
				hideCurrent(myToken)
				return
			end
		end
	end)
end

function Toasts.Show(text: string, kind: string?)
	if type(text) ~= "string" or not string.find(text, "%S") then
		return
	end
	if text == lastText and os.clock() - lastAt < 3 then
		return
	end
	lastText, lastAt = text, os.clock()
	table.insert(queue, { Text = text, Kind = kind })
	while #queue > MAX_WAITING do
		table.remove(queue, 1)
	end
	showNext()
end

function Toasts.Start(screen: ScreenGui)
	local colors = UIKit.Colors
	local frame = UIKit.create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = NORMAL_POSITION,
		Size = UDim2.fromOffset(MAX_WIDTH, TOAST_HEIGHT + 12),
		BackgroundTransparency = 1,
		ZIndex = 30,
		Parent = screen,
	})
	UIKit.scaler(frame)
	UIKit.watchMenus(screen, function(open)
		frame.Position = if open then MENU_POSITION else NORMAL_POSITION
	end)

	-- The pill sizes itself to its text (icon + label in a row).
	local body = UIKit.create("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(0, TOAST_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(22, 16, 32),
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = 31,
		Parent = frame,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIStroke", { Color = colors.Trim, Thickness = 1.5, Transparency = 0.25 }),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 16) }),
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
		UIKit.create("UISizeConstraint", { MaxSize = Vector2.new(MAX_WIDTH, TOAST_HEIGHT) }),
	})
	iconSlot = UIKit.create("Frame", {
		Name = "Icon",
		Size = UDim2.fromOffset(24, 24),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		ZIndex = 32,
		Parent = body,
	})
	textLabel = UIKit.label({
		Name = "Text",
		TextSize = TEXT_SIZE,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromOffset(0, TOAST_HEIGHT),
		TextStrokeTransparency = 0.5,
		LayoutOrder = 2,
		ZIndex = 32,
		Parent = body,
	})
	pill = body

	Notify.OnClientEvent:Connect(function(text: string, kind: string?)
		if type(text) ~= "string" then
			return
		end
		if kind == "EquipBest" or kind == "EquipBestNone" then
			-- Shown in the world and on the button instead (EquipFlourish).
			return
		end
		if kind == "Milestone" then
			-- Meaningful beats get a banner instead (one message, not two).
			local title, icon, detail = "PROGRESS", "Crown", text
			local rebirth, rest = string.match(text, "^Rebirth (%d+): (.+)$")
			if rebirth then
				title, icon, detail = `REBIRTH {rebirth}`, "Rebirth", rest
			elseif string.find(text, "Rebirth", 1, true) then
				title, icon = "REBIRTH", "Rebirth"
			elseif string.find(text, "unlocked", 1, true) or string.find(text, "complete", 1, true) then
				title = "GOAL"
			end
			Banner.Show(title, detail, KIND_COLORS.Milestone, if icon == "Rebirth" then 2 else 1, icon)
			return
		end
		Toasts.Show(text, kind)
	end)

end

return Toasts
