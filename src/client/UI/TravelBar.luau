-- Top-right quick travel (Slice 11): Home (your shrine), Hub (the plaza), Wild (the entrance of
-- the best zone your luck has opened, Dec 15) and Shrines (a list of the Cursed Shrines you cleansed). The server picks the spot, applies the cooldown and refuses during a bind;
-- this only sends Teleport and greys the buttons while the cooldown runs (TravelReadyAt). Pressing
-- a greyed button shakes it and says when travel is ready.
-- Phones (UIKit.isCompact): bigger square buttons, an icon and a short caption each, like the
-- other phone tiles (Dec 6 playtest: "mobile no tp buttons"; the desktop pills shrank to 22 px with
-- 10 px text and read as nothing). The squares sit in Roblox's top bar row, level with its menu
-- buttons (Dec 12, Denis: "can we not move the fast travel buttons higher"), and the 2x2 tile
-- grid sits under them (HudTile).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local WildLayout = require(ReplicatedStorage.Shared.WildLayout)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Toasts = require(script.Parent.Toasts)
local UIKit = require(script.Parent.UIKit)

local Teleport = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Teleport") :: RemoteEvent

local TravelBar = {}

local DESTINATIONS = {
	{ Id = "Home", Label = "Home" },
	{ Id = "Hub", Label = "Hub" },
	{ Id = "Wild", Label = "Wild" },
}
local BUTTON_HEIGHT = 34
-- Phone squares (before the bar's UIScale, which is 0.65 on most phones).
local SQUARE = 56
local SQUARE_GAP = 8

-- The bar's ZIndex while the Shrines drop-down is open: above the HUD pieces under it.
local MENU_Z = 20

function TravelBar.Start(screen: ScreenGui): { SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	local width = if Icons.has("Home") then 92 else 64

	local bar = UIKit.create("Frame", {
		Name = "TravelBar",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(width * (#DESTINATIONS + 1) + 6 * #DESTINATIONS, BUTTON_HEIGHT),
		BackgroundTransparency = 1,
		Parent = screen,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
	local barScale = UIKit.scaler(bar)
	local function place()
		local reach = UIKit.rightReach()
		local compact = UIKit.isCompact()
		-- Only when the squares fit in the free part of the top bar; under it otherwise.
		local squares = (SQUARE * #DESTINATIONS + SQUARE + SQUARE_GAP * #DESTINATIONS) * barScale.Scale
		local row = UIKit.topRow(squares)
		bar.Position = if compact and row
			then UDim2.new(1, -12 + reach, 0, row - math.floor(SQUARE * barScale.Scale / 2))
			else UDim2.new(1, -12 + reach, 0, 12)
	end
	UIKit.watchRightReach(place)
	UIKit.watchTopRow(place)
	UIKit.watchCompact(place)
	barScale:GetPropertyChangedSignal("Scale"):Connect(place)

	local function readyIn(): number
		local readyAt = player:GetAttribute("TravelReadyAt")
		return if type(readyAt) == "number" then readyAt - workspace:GetServerTimeNow() else 0
	end

	-- Each destination has a desktop pill and a phone square; only one shows.
	local buttons = {}
	local squares: { TextButton } = {}
	local slots: { Frame } = {}
	local function square(slot: Frame, id: string, iconKey: string, caption: string, onClick: () -> ()): TextButton
		local made = UIKit.button({
			Name = id .. "Square",
			Text = "",
			Visible = false,
			Parent = slot,
		}, onClick)
		UIKit.fill(made)
		UIKit.skinButton(made, "Dark")
		made.BackgroundColor3 = colors.Panel
		Icons.draw(made, iconKey)
		UIKit.iconCaption(made, caption, 15)
		table.insert(squares, made)
		table.insert(buttons, made)
		return made
	end
	local function tellCooldown(button: GuiObject)
		local left = readyIn()
		if button:GetAttribute("Disabled") and left > 0 then
			Toasts.Show(`Travel ready in {math.ceil(left)}s`)
		end
	end

	for index, destination in DESTINATIONS do
		local slot = UIKit.slot(bar, destination.Id .. "Slot", UDim2.fromOffset(width, BUTTON_HEIGHT), index)
		local button = UIKit.button({
			Name = destination.Id .. "Travel",
			Text = destination.Label,
			TextSize = 15,
			Parent = slot,
		}, function()
			Teleport:FireServer(destination.Id)
		end)
		UIKit.fill(button)
		UIKit.skinButton(button, "Dark")
		button.BackgroundColor3 = colors.Panel
		Icons.inline(button, destination.Id, 22)
		button.Activated:Connect(function()
			tellCooldown(button)
		end)
		table.insert(buttons, button)
		local phone = square(slot, destination.Id, destination.Id, destination.Label, function()
			Teleport:FireServer(destination.Id)
		end)
		phone.Activated:Connect(function()
			tellCooldown(phone)
		end)
		table.insert(slots, slot)
	end

	-- Shrines: a drop-down of the Cursed Shrines this player has cleansed.
	local areaNames: { [string]: string } = {}
	for _, area in Config.Areas do
		areaNames[area.Id] = area.Name
	end
	local shrineSlot = UIKit.slot(bar, "ShrinesSlot", UDim2.fromOffset(width, BUTTON_HEIGHT), #DESTINATIONS + 1)
	local menu = UIKit.create("Frame", {
		Name = "ShrineMenu",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 1, 6),
		Size = UDim2.fromOffset(210, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = colors.Panel,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = shrineSlot,
	}, {
		UIKit.corner(8),
		UIKit.padding(6),
		UIKit.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
	})
	-- Open, the drop-down draws over the event card and the right-side tiles under the bar
	-- (Dec 14, Denis: the Star Fall card covered the shrine names). The screen sorts siblings by
	-- ZIndex, and the menu lives inside the bar.
	menu:GetPropertyChangedSignal("Visible"):Connect(function()
		bar.ZIndex = if menu.Visible then MENU_Z else 1
	end)
	-- A menu window opening closes the drop-down, so it never draws over the window.
	UIKit.watchMenus(screen, function(open: boolean)
		if open then
			menu.Visible = false
		end
	end)
	local function cleansedIds(): { string }
		local text = player:GetAttribute("Cleansed")
		return if type(text) == "string" and text ~= "" then string.split(text, ",") else {}
	end
	local function fillMenu()
		for _, child in menu:GetChildren() do
			if child:IsA("GuiButton") then
				child:Destroy()
			end
		end
		for order, id in cleansedIds() do
			local shrine = WildLayout.ShrineById[id]
			if not shrine then
				continue
			end
			local number = string.match(id, "%d+") or ""
			local item = UIKit.button({
				Name = id,
				LayoutOrder = order,
				Text = `{areaNames[shrine.Area] or shrine.Area} Shrine {number}`,
				TextSize = 14,
				Size = UDim2.new(1, 0, 0, 28),
				Parent = menu,
			}, function()
				menu.Visible = false
				Teleport:FireServer(`Shrine:{id}`)
			end)
			UIKit.skinButton(item, "Dark")
		end
	end
	local function toggleShrines()
		if #cleansedIds() == 0 then
			Toasts.Show("Cleanse a Cursed Shrine in the wild to travel to it.")
			return
		end
		fillMenu()
		menu.Visible = not menu.Visible
	end
	local shrineButton = UIKit.button({
		Name = "ShrinesTravel",
		Text = "Shrines",
		TextSize = 14,
		Parent = shrineSlot,
	}, toggleShrines)
	UIKit.fill(shrineButton)
	UIKit.skinButton(shrineButton, "Dark")
	shrineButton.BackgroundColor3 = colors.Panel
	Icons.inline(shrineButton, "Shrine", 22)
	table.insert(buttons, shrineButton)
	square(shrineSlot, "Shrines", "Shrine", "Shrines", toggleShrines)
	table.insert(slots, shrineSlot)
	local pills: { TextButton } = {}
	for _, button in buttons do
		if not table.find(squares, button) then
			table.insert(pills, button)
		end
	end

	local desktopSize = bar.Size
	UIKit.watchCompact(function(compact: boolean)
		for _, slot in slots do
			slot.Size = if compact then UDim2.fromOffset(SQUARE, SQUARE) else UDim2.fromOffset(width, BUTTON_HEIGHT)
		end
		for _, pill in pills do
			pill.Visible = not compact
		end
		for _, made in squares do
			made.Visible = compact
		end
		local layout = bar:FindFirstChildOfClass("UIListLayout")
		if layout then
			layout.Padding = UDim.new(0, if compact then SQUARE_GAP else 6)
		end
		bar.Size = if compact
			then UDim2.fromOffset(SQUARE * #slots + SQUARE_GAP * (#slots - 1), SQUARE)
			else desktopSize
		-- The square's caption hangs below it: the drop-down starts under the caption.
		menu.Position = UDim2.new(1, 0, 1, if compact then 16 else 6)
	end)
	player:GetAttributeChangedSignal("Cleansed"):Connect(function()
		if menu.Visible then
			fillMenu()
		end
	end)

	local wasCooling = false
	RunService.Heartbeat:Connect(function()
		local cooling = readyIn() > 0
		if cooling == wasCooling then
			return
		end
		wasCooling = cooling
		for _, button in buttons do
			button.TextTransparency = if cooling then 0.55 else 0
			Motion.setDisabled(button, cooling)
		end
		if not cooling then
			for _, button in buttons do
				Motion.shine(button, 0.5)
			end
		end
	end)

	return {
		SetVisible = function(visible: boolean)
			bar.Visible = visible
		end,
	}
end

return TravelBar
