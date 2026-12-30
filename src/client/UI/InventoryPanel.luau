-- Backpack (GDD 9.2, 12.1; Slice 10): the one place for relics and items. Dec 9 bright restyle
-- after Denis's Heroes RNG reference ("shows what is equipped... on a row all equipped and under
-- the remaining... for sorting they use icons"): a white window with icon tabs (Relics, Items; Slips since Dec 30, SlipsTab).
-- Relics: a toolbar (the slot count, three icon sort buttons), then the shelf of hex tiles in two
-- groups: "On your pedestals" (the copies on show, a gold check, never sold from here; take one
-- back with E on its pedestal) and "In your backpack" (the copies that use slots). A relic with
-- copies in both places shows in both, each with its own count. Each tile: the 3D render in a hex
-- of its RARITY colour (Dec 9, Denis: a Common in a gold variant must not look legendary), the
-- count, lock / favourite / floating marks, a HUGE / TITANIC tag, the variant's name in its
-- colour, and the income under it. Tapping a tile shows it on the right: render, name, rarity,
-- income, one short line (how many, your odds, where they are) and the actions: Sell (one), and
-- small icon toggles for Lock, Favourite, Float (one copy hovers beside you; display only) and
-- Sell all. The bottom bar: Equip Best, Sell weak (tap twice: every copy Equip Best would not
-- place), Auto-sell (the rules) and, with the Auto-equip pass, its switch.
-- The Shrine's "Choose" opens this menu in pick mode: only backpack copies show, each with the
-- CE/sec change it would make on that pedestal, and tapping one places it there.
-- Every button sends an intent; the server answers with the fresh state.
-- Renders: only tiles scrolled into view get a 3D render, from a shared cache (RelicViewport).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Format)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RollMath = require(ReplicatedStorage.Shared.RollMath)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local EquipFlourish = require(script.Parent.Parent.Effects.EquipFlourish)
local Icons = require(script.Parent.Icons)
local ItemsTab = require(script.Parent.ItemsTab)
local Motion = require(script.Parent.Motion)
local Odds = require(script.Parent.Odds)
local RelicViewport = require(script.Parent.RelicViewport)
local SlipsTab = require(script.Parent.SlipsTab)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetInventory = Remotes:WaitForChild("GetInventory") :: RemoteFunction
local InventoryAction = Remotes:WaitForChild("InventoryAction") :: RemoteFunction
local ShrineAction = Remotes:WaitForChild("ShrineAction") :: RemoteEvent
local ShrineState = Remotes:WaitForChild("ShrineState") :: RemoteEvent

local InventoryPanel = {}

export type State = {
	Groups: { any },
	Count: number,
	Capacity: number,
	AutoSell: any,
	-- What "Sell weak" sells right now.
	SellAll: { Count: number, Value: number, Sized: number? }?,
	-- The Auto-equip pass setting (bottom bar switch).
	AutoEquip: boolean?,
}

export type Hooks = {
	OnOpenAutoSell: (State?) -> (),
	-- Pick mode finished (relic placed, pedestal emptied or Back): return to the Shrine.
	OnPickDone: () -> (),
}

local WHITE = Color3.new(1, 1, 1)
local SIDE_WIDTH = 290
local TOOLBAR_HEIGHT = 52
local FOOTER_HEIGHT = 60
local GAP = 10
-- Hex tiles: width, height and the cell (room for the income line under the hex).
local TILE = 100
local TILE_H = math.round(TILE * UIKit.HEX_RATIO)
local CELL_H = TILE_H + 20
local DETAIL_HEX = 150
-- On phones the picture sits beside the name, rarity and income instead of above them (Dec 10
-- phone pass: stacked, the column was ~90 px taller than the card and the info ran over the
-- buttons).
local DETAIL_HEX_COMPACT = 84
local SELL_HEIGHT = 52
local TOGGLE = 50
local TOGGLE_ROW = TOGGLE + 16
local CONFIRM_SECONDS = 4
local MAX_LIVE_RENDERS = 48
local REFRESH_SECONDS = 1
local LAYOUT_SETTLE_SECONDS = 0.05
-- How long after a rebuild renders keep being handed out every frame (covers the sort slide).
local RENDER_WATCH_SECONDS = 0.8
local SELECT_HINT = "Tap a relic to see it here."
-- How much of the hex the relic fills by size (Huge / Titanic read bigger), as in the Codex.
local RENDER_FILL = { Normal = 0.95, Huge = 1.06, Titanic = 1.14 }
local SIZE_COLORS = {
	Huge = Color3.fromRGB(64, 156, 255),
	Titanic = Color3.fromRGB(255, 172, 36),
}
local INCOME_COLOR = Color3.fromRGB(255, 214, 70)
local GAIN_COLOR = Color3.fromRGB(110, 230, 90)

-- Sorting (Dec 8, Denis: "add a sorting mechanism for inventory (rarity, more money)"): Best
-- (CE/s), Rarity, Special (mutated and Huge/Titanic first). Floating and favourite relics stay on
-- top in every order.
local SORTS = {
	{ Id = "Best", Text = "Best", Icon = "CursedEnergy" },
	{ Id = "Rarity", Text = "Rarity", Icon = "Diamond" },
	{ Id = "Special", Text = "Special", Icon = "Crown" },
}

-- Plain text for a RichText label.
local function escape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local function hex(color: Color3): string
	return color:ToHex()
end

local function groupKey(group: any): string
	local size = if group.Size == "Huge" or group.Size == "Titanic" then group.Size else ""
	return `{group.Id}|{group.Mutation or ""}|{size}`
end

-- Seconds a pedestal pick waits for the server before the picker takes taps again.
local PLACE_WAIT = 3

-- Copies of a group on the pedestals in a ShrineState snapshot (mains and their stacks).
local function copiesShown(snapshot: any, key: string): number
	local count = 0
	if type(snapshot) == "table" and type(snapshot.Slots) == "table" then
		for _, slot in snapshot.Slots do
			if slot.Owned and slot.Id and groupKey(slot) == key then
				count += tonumber(slot.Stack) or 1
			end
		end
	end
	return count
end

-- Tiles and the detail name always take the relic's RARITY colour.
local function relicColor(relicId: string): Color3
	local relic = RelicConfig.ById[relicId]
	return if relic then UIKit.tierColor(relic.Tier) else UIKit.Bright.Gray
end

-- Every copy of a group: in the backpack and on pedestals.
local function held(group: any): number
	return group.Count + (group.Placed or 0)
end

-- A gold disc with a drawn check mark (two rounded bars) and an ink rim, for relics on pedestals.
local function checkBadge(parent: Instance, size: number): Frame
	local badge = UIKit.create("Frame", {
		Name = "PlacedCheck",
		BackgroundColor3 = UIKit.Bright.Gold,
		Size = UDim2.fromOffset(size, size),
		ZIndex = 4,
		Parent = parent,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.ink(badge, 2, true)
	local thick = math.max(2, math.floor(size * 0.15 + 0.5))
	-- (from x, from y, to x, to y) as fractions of the badge.
	for _, leg in { { 0.27, 0.52, 0.44, 0.69 }, { 0.44, 0.69, 0.75, 0.33 } } do
		local dx, dy = (leg[3] - leg[1]) * size, (leg[4] - leg[2]) * size
		UIKit.create("Frame", {
			Name = "CheckLeg",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((leg[1] + leg[3]) / 2, (leg[2] + leg[4]) / 2),
			Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + thick * 0.6, thick),
			Rotation = math.deg(math.atan2(dy, dx)),
			BackgroundColor3 = UIKit.Ink,
			BorderSizePixel = 0,
			ZIndex = 5,
			Parent = badge,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	return badge
end

-- A chunky button holding an icon (left) and a short word. Returns the button and its label.
local function iconButton(props: { [string]: any }, kind: string | Color3, iconKey: string?, onClick: () -> ()): (TextButton, TextLabel)
	local button, label = UIKit.chunkyButton(props, kind, onClick)
	local icon = if iconKey then Icons.image(button, iconKey, props.IconSize or 30) else nil
	if icon then
		icon.Name = "Icon"
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 8, 0.5, 0)
		icon.ZIndex = 3
		label.Position = UDim2.fromOffset((props.IconSize or 30) + 8, 0)
		label.Size = UDim2.new(1, -((props.IconSize or 30) + 14), 1, 0)
	end
	return button, label
end

function InventoryPanel.Start(
	screen: ScreenGui,
	hooks: Hooks
): { Toggle: () -> (), Pick: (number) -> (), SetVisible: (boolean) -> (), GetState: () -> State? }
	local player = Players.LocalPlayer
	local bright = UIKit.Bright
	local state: State? = nil
	local selectedKey: string? = nil
	-- Which copy of a split group was tapped ("Pedestals" or "Backpack"): only that tile lights up.
	local selectedSection: string? = nil
	-- The tile just tapped gets a bounce when the shelf is rebuilt.
	local justSelected: string? = nil
	local pickSlot: number? = nil
	-- A pick sent to the server and not yet confirmed: the group, how many copies of it the
	-- pedestals held before, and when it was sent. The picker closes once a pedestal snapshot shows
	-- the extra copy; refused (the server says why), it stays open (Dec 11 review: it used to close
	-- at once, leaving the player back on the Shrine with an empty pedestal).
	local placing: { Key: string, Before: number, At: number, Slot: number }? = nil
	-- The last pedestal snapshot (ShrineState): picking a relic for a pedestal previews the change.
	local shrine: any = nil
	local renders = RelicViewport.cache(MAX_LIVE_RENDERS)
	local currentTab = "Relics"
	local showTab: (string) -> ()
	-- Declared first: the tab callback below needs it (GPT 6.2 review).
	local selectTab: ((string) -> ())? = nil

	local panel, content, tabSelect, tabButtons = UIKit.window(screen, "RelicsMenu", "Backpack", Vector2.new(1120, 680), {
		{ Id = "Relics", Text = "Relics", Icon = "Backpack" },
		{ Id = "Items", Text = "Items", Icon = "PotionLuck" },
		{ Id = "Slips", Text = "Slips", Icon = "SlipEpic" },
	}, function(id: string)
		if pickSlot ~= nil and id ~= "Relics" then
			-- Picking for a pedestal stays on the relics.
			if selectTab then
				selectTab("Relics")
			end
			return
		end
		showTab(id)
	end)
	selectTab = tabSelect
	local relicsPage = UIKit.create("Frame", {
		Name = "RelicsPage",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = content,
	})
	local itemsPage = UIKit.create("Frame", {
		Name = "ItemsPage",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = content,
	})
	local items = ItemsTab.Build(itemsPage)
	local slipsPage = UIKit.create("Frame", {
		Name = "SlipsPage",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = content,
	})
	local slips = SlipsTab.Build(slipsPage)
	-- On the icon: the tab's own corner touches the close button on phones.
	local slipBadge = UIKit.countBadge(tabButtons.Slips:FindFirstChild("Icon") or tabButtons.Slips, 24)
	SlipsTab.Watch(player, function(total: number)
		UIKit.setBadge(slipBadge, total)
	end)

	function showTab(name: string)
		currentTab = name
		relicsPage.Visible = name == "Relics"
		itemsPage.Visible = name == "Items"
		slipsPage.Visible = name == "Slips"
		if selectTab then
			selectTab(name)
		end
		if name == "Items" then
			items.Refresh()
		elseif name == "Slips" then
			slips.Refresh()
		end
	end

	local send: (string, ...any) -> ()
	local render: (State) -> ()
	local load: () -> ()

	-- ------------------------------------------------------------------ left: toolbar, shelf, bar
	local shelfArea = UIKit.create("Frame", {
		Name = "ShelfArea",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(SIDE_WIDTH + GAP + 2), 1, 0),
		Parent = relicsPage,
	})
	local toolbar = UIKit.create("Frame", {
		Name = "Toolbar",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, TOOLBAR_HEIGHT),
		Parent = shelfArea,
	})
	-- Slot count: the backpack icon and "23 / 100" (red when full).
	local countChip = UIKit.create("Frame", {
		Name = "Count",
		BackgroundColor3 = bright.Inset,
		AutomaticSize = Enum.AutomaticSize.X,
		Position = UDim2.fromOffset(2, 4),
		Size = UDim2.fromOffset(0, TOOLBAR_HEIGHT - 8),
		Parent = toolbar,
	}, {
		UIKit.corner(14),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 12) }),
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
	UIKit.ink(countChip, 3, true)
	local countIcon = Icons.image(countChip, "Backpack", 34)
	if countIcon then
		countIcon.LayoutOrder = 1
	end
	local countLabel = UIKit.inkLabel({
		Name = "Text",
		Text = "",
		TextSize = 24,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
		Parent = countChip,
	}, 3)

	-- Sort: three icon buttons on the right; the chosen one is gold.
	local sortIndex = 1
	local sortBar = UIKit.create("Frame", {
		Name = "Sort",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -2, 0, 4),
		Size = UDim2.fromOffset(#SORTS * 128, TOOLBAR_HEIGHT - 8),
		Parent = toolbar,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	local sortButtons: { TextButton } = {}
	local function styleSorts()
		for index, button in sortButtons do
			UIKit.skinChunky(button, if index == sortIndex then "Gold" else bright.Body)
			local label = button:FindFirstChild("Label") :: TextLabel?
			if label then
				label.TextColor3 = if index == sortIndex then WHITE else bright.Text
				local stroke = label:FindFirstChild("Ink") :: UIStroke?
				if stroke then
					stroke.Enabled = index == sortIndex
				end
			end
		end
	end
	for index, sort in SORTS do
		local button = iconButton({
			Name = sort.Id,
			Text = sort.Text,
			TextSize = 18,
			LayoutOrder = index,
			Size = UDim2.new(0, 120, 1, 0),
			IconSize = 28,
			Parent = sortBar,
		}, "Gold", sort.Icon, function()
			sortIndex = index
			styleSorts()
			if state then
				render(state)
			end
		end)
		sortButtons[index] = button
	end
	styleSorts()
	-- Narrow shelves (phones): the sort buttons drop their words and keep the icons.
	local function fitToolbar()
		local narrow = shelfArea.AbsoluteSize.X > 0 and shelfArea.AbsoluteSize.X < 620
		sortBar.Size = UDim2.fromOffset(#SORTS * (if narrow then 62 else 128), TOOLBAR_HEIGHT - 8)
		for _, button in sortButtons do
			button.Size = UDim2.new(0, if narrow then 54 else 120, 1, 0)
			local label = button:FindFirstChild("Label") :: TextLabel?
			if label then
				label.Visible = not narrow
			end
			local icon = button:FindFirstChild("Icon") :: GuiObject?
			if icon then
				icon.AnchorPoint = if narrow then Vector2.new(0.5, 0.5) else Vector2.new(0, 0.5)
				icon.Position = if narrow then UDim2.fromScale(0.5, 0.5) else UDim2.new(0, 8, 0.5, 0)
			end
		end
	end
	shelfArea:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitToolbar)
	task.defer(fitToolbar)

	local function tierIndex(group: any): number
		local relic = RelicConfig.ById[group.Id]
		return if relic then RarityConfig.IndexById[relic.Tier] or 0 else 0
	end
	local function special(group: any): number
		local score = 0
		if group.Mutation then
			score += 1
		end
		if group.Size == "Huge" then
			score += 2
		elseif group.Size == "Titanic" then
			score += 4
		end
		return score
	end
	local function sorted(groups: { any }): { any }
		local list = table.clone(groups)
		local mode = SORTS[sortIndex].Id
		table.sort(list, function(a, b)
			if (a.Floating == true) ~= (b.Floating == true) then
				return a.Floating == true
			end
			if (a.Favorite == true) ~= (b.Favorite == true) then
				return a.Favorite == true
			end
			if mode == "Rarity" and tierIndex(a) ~= tierIndex(b) then
				return tierIndex(a) > tierIndex(b)
			elseif mode == "Special" and special(a) ~= special(b) then
				return special(a) > special(b)
			end
			if a.IncomePerSec ~= b.IncomePerSec then
				return a.IncomePerSec > b.IncomePerSec
			end
			return groupKey(a) < groupKey(b)
		end)
		return list
	end

	-- The shelf: an inset scroller of sections (heading + hex grid).
	local shelf = UIKit.create("ScrollingFrame", {
		Name = "Grid",
		BackgroundColor3 = bright.Inset,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, TOOLBAR_HEIGHT + 4),
		Size = UDim2.new(1, 0, 1, -(TOOLBAR_HEIGHT + 4 + FOOTER_HEIGHT + GAP)),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = bright.TextSoft,
		Parent = shelfArea,
	}, {
		UIKit.corner(16),
		UIKit.create("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 12),
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 14),
		}),
		UIKit.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
	})
	UIKit.ink(shelf, 3, true)
	local emptyLabel = UIKit.bodyLabel({
		Name = "Empty",
		Text = "No relics yet. Your ROLL button finds one every few seconds.",
		TextSize = 18,
		TextColor3 = bright.TextSoft,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, TOOLBAR_HEIGHT / 2 - FOOTER_HEIGHT / 2),
		Size = UDim2.new(1, -40, 0, 60),
		Visible = false,
		ZIndex = 3,
		Parent = shelfArea,
	})

	-- Bottom bar: Equip Best | Sell weak | (Auto-equip) | Auto-sell; in pick mode Empty | Back.
	local footer = UIKit.create("Frame", {
		Name = "Footer",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, FOOTER_HEIGHT),
		Parent = shelfArea,
	})
	local equipBest = iconButton({
		Name = "EquipBest",
		Text = "Equip Best",
		TextSize = 22,
		TextScaled = true,
		IconSize = 36,
		Parent = footer,
	}, "Green", "Pedestals", function()
		ShrineAction:FireServer("EquipBest")
	end)
	-- Equip Best feedback (pillars on the changed pedestals, a shine and the gain on this button)
	-- is EquipFlourish's; Dec 5 it replaced the "Equipped 5 relics" pop and its toast.
	EquipFlourish.Register(equipBest)

	-- "Sell weak" (tap, then tap again within CONFIRM_SECONDS): sells every copy Equip Best would
	-- not place (Dec 8; it was "Sell all").
	local confirmUntil = 0
	-- What the first tap previewed: a new snapshot that sells something else cancels the confirm.
	local confirmPreview = ""
	local function previewKey(): string
		local preview = state and state.SellAll
		return if preview then `{preview.Count}|{preview.Value}|{preview.Sized or 0}` else ""
	end
	local refreshSellAll: () -> ()
	local sellAll: TextButton
	local sellAllLabel: TextLabel
	sellAll, sellAllLabel = iconButton({
		Name = "SellAll",
		Text = "Sell weak",
		TextSize = 20,
		TextScaled = true,
		IconSize = 34,
		Parent = footer,
	}, "Red", "CoinGold", function()
		if not (state and state.SellAll and state.SellAll.Count > 0) then
			return
		end
		if os.clock() < confirmUntil then
			confirmUntil = 0
			Motion.markCoinSource(sellAll)
			send("SellAll")
		else
			confirmUntil = os.clock() + CONFIRM_SECONDS
			confirmPreview = previewKey()
			Motion.punch(sellAll, 2)
			task.delay(CONFIRM_SECONDS, function()
				if confirmUntil ~= 0 and os.clock() >= confirmUntil then
					confirmUntil = 0
					refreshSellAll()
				end
			end)
		end
		refreshSellAll()
	end)

	-- Auto-equip (Dec 9, Denis): a white card with its name and a switch, only for owners of the
	-- Auto-equip pass. On, Equip Best runs after every find, purchase and upgrade.
	local autoEquip = UIKit.create("Frame", {
		Name = "AutoEquip",
		BackgroundColor3 = bright.Body,
		Visible = false,
		Parent = footer,
	}, { UIKit.corner(12) })
	UIKit.ink(autoEquip, 3, true)
	local autoEquipLabel = UIKit.bodyLabel({
		Text = "Auto-equip",
		FontFace = UIKit.TitleFont,
		TextSize = 18,
		TextScaled = true,
		TextColor3 = bright.Text,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -86, 1, 0),
		Parent = autoEquip,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 11, Parent = autoEquipLabel })
	local autoEquipSwitch, setAutoEquip = UIKit.switch(autoEquip, false, function(on)
		ShrineAction:FireServer("SetAutoEquip", on)
	end, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
	})
	-- On phones the card is too narrow for the name beside the switch: name on top, switch under it.
	UIKit.watchCompact(function(compact: boolean)
		if compact then
			autoEquipLabel.Position = UDim2.fromOffset(6, 2)
			autoEquipLabel.Size = UDim2.new(1, -12, 0, 20)
			autoEquipLabel.TextXAlignment = Enum.TextXAlignment.Center
			autoEquipSwitch.AnchorPoint = Vector2.new(0.5, 1)
			autoEquipSwitch.Position = UDim2.new(0.5, 0, 1, -4)
		else
			autoEquipLabel.Position = UDim2.fromOffset(10, 0)
			autoEquipLabel.Size = UDim2.new(1, -86, 1, 0)
			autoEquipLabel.TextXAlignment = Enum.TextXAlignment.Left
			autoEquipSwitch.AnchorPoint = Vector2.new(1, 0.5)
			autoEquipSwitch.Position = UDim2.new(1, -8, 0.5, 0)
		end
	end)

	-- Auto-sell: opens the rules; says what is on ("Off" / "Weak finds").
	local autoSell, autoSellLabel = iconButton({
		Name = "AutoSell",
		Text = "Auto-sell: Off",
		TextSize = 18,
		TextScaled = true,
		IconSize = 30,
		Parent = footer,
	}, bright.Body, "Settings", function()
		hooks.OnOpenAutoSell(state)
	end)
	autoSellLabel.TextColor3 = bright.Text
	;(autoSellLabel:FindFirstChild("Ink") :: UIStroke).Enabled = false

	-- Pick mode: empty that pedestal, or go back to the Shrine.
	local function endPick()
		pickSlot = nil
		hooks.OnPickDone()
	end
	local emptyPedestal = UIKit.chunkyButton({
		Name = "EmptyPedestal",
		Text = "Empty pedestal",
		TextSize = 20,
		TextScaled = true,
		Visible = false,
		Parent = footer,
	}, "Gray", function()
		if pickSlot then
			ShrineAction:FireServer("Clear", pickSlot)
		end
		endPick()
	end)
	local backButton = UIKit.chunkyButton({
		Name = "Back",
		Text = "Back",
		TextSize = 22,
		Parent = footer,
	}, "Blue", endPick)
	emptyPedestal.Visible = false
	backButton.Visible = false

	local function hasAutoEquip(): boolean
		return player:GetAttribute("PassAutoEquip") == true
	end
	-- Columns (fractions of the bar): without the pass Equip Best | Sell weak | Auto-sell; with it
	-- the Auto-equip card goes in before Auto-sell. Pick mode: Empty pedestal | Back.
	local function place(gui: GuiObject, from: number, width: number)
		gui.Position = UDim2.new(from, if from > 0 then GAP / 2 else 0, 0, 0)
		gui.Size = UDim2.new(width, -GAP / 2 - (if from > 0 and from + width < 0.999 then GAP / 2 else 0), 1, 0)
	end
	local function layoutFooter()
		local picking = pickSlot ~= nil
		local owned = hasAutoEquip()
		equipBest.Visible = not picking
		sellAll.Visible = not picking
		autoSell.Visible = not picking
		autoEquip.Visible = owned and not picking
		emptyPedestal.Visible = picking
		backButton.Visible = picking
		if picking then
			place(emptyPedestal, 0, 0.5)
			place(backButton, 0.5, 0.5)
		elseif owned and UIKit.isCompact() then
			-- Phones: the Auto-equip card gets a little more room for its name.
			place(equipBest, 0, 0.26)
			place(sellAll, 0.26, 0.26)
			place(autoEquip, 0.52, 0.23)
			place(autoSell, 0.75, 0.25)
		elseif owned then
			place(equipBest, 0, 0.28)
			place(sellAll, 0.28, 0.27)
			place(autoEquip, 0.55, 0.2)
			place(autoSell, 0.75, 0.25)
		else
			place(equipBest, 0, 0.36)
			place(sellAll, 0.36, 0.34)
			place(autoSell, 0.7, 0.3)
		end
		setAutoEquip(owned and state ~= nil and state.AutoEquip == true)
	end
	-- The pass can arrive after the first snapshot.
	player:GetAttributeChangedSignal("PassAutoEquip"):Connect(function()
		if state then
			render(state)
		else
			layoutFooter()
		end
	end)
	layoutFooter()

	local function refreshAutoSellButton()
		local on = state and state.AutoSell and state.AutoSell.SellWeak == true
		autoSellLabel.Text = if on then "Auto-sell: Weak" else "Auto-sell: Off"
		-- On: a green button (the old pale peach under white text could not be read, Dec 10).
		UIKit.skinChunky(autoSell, if on then bright.Green else bright.Body)
	end

	function refreshSellAll()
		local preview = state and state.SellAll
		local count = if preview then preview.Count else 0
		local confirming = count > 0 and os.clock() < confirmUntil
		local sized = if preview then preview.Sized or 0 else 0
		if confirming and sized > 0 then
			-- Huge and Titanic sell too now: say so before the second tap.
			sellAllLabel.Text = `Again? ({sized} Huge/Titanic)`
		elseif confirming then
			sellAllLabel.Text = `Tap again: +{Format.ce(preview.Value)}`
		elseif count > 0 then
			sellAllLabel.Text = `Sell weak ({count})`
		else
			-- Nothing weak: every copy would go on your pedestals (or one is still empty).
			sellAllLabel.Text = "Nothing weak"
		end
		UIKit.skinChunky(sellAll, if confirming then "Red" elseif count > 0 then Color3.fromRGB(255, 120, 60) else "Gray")
		Motion.setDisabled(sellAll, count == 0)
		refreshAutoSellButton()
	end

	-- ------------------------------------------------------------------ right: the detail card
	local side = UIKit.create("Frame", {
		Name = "Detail",
		BackgroundColor3 = bright.Inset,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -2, 0, 2),
		Size = UDim2.new(0, SIDE_WIDTH, 1, -4),
		Parent = relicsPage,
	}, { UIKit.corner(16), UIKit.padding(10) })
	UIKit.ink(side, 3, true)
	local detailHex = UIKit.hexTile({
		Name = "DetailHex",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(DETAIL_HEX, math.round(DETAIL_HEX * UIKit.HEX_RATIO)),
		ZIndex = 2,
		Parent = side,
	}, WHITE)
	local detailView = RelicViewport.new("SenzoBean", {
		Name = "DetailRender",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.94),
		ZIndex = 3,
		Visible = false,
	})
	detailView.Parent = detailHex
	local detailCheck = checkBadge(side, 34)
	detailCheck.Position = UDim2.fromOffset(0, 0)
	detailCheck.ZIndex = 6
	detailCheck.Visible = false
	local detailName = UIKit.inkLabel({
		Name = "DetailName",
		Text = SELECT_HINT,
		TextSize = 24,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 48),
		ZIndex = 3,
		Parent = side,
	}, 3)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 26, MinTextSize = 14, Parent = detailName })
	local detailTier = UIKit.inkLabel({
		Name = "Tier",
		Text = "",
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 22),
		ZIndex = 3,
		Parent = side,
	}, 2.5)
	-- Income: the CE flame and "+1.2K/s" in gold.
	local detailIncome = UIKit.create("Frame", {
		Name = "DetailIncome",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 34),
		Visible = false,
		Parent = side,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
	})
	local incomeIcon = Icons.image(detailIncome, "CursedEnergy", 32)
	if incomeIcon then
		incomeIcon.LayoutOrder = 1
	end
	local detailIncomeLabel = UIKit.inkLabel({
		Name = "Amount",
		Text = "",
		TextSize = 28,
		TextColor3 = INCOME_COLOR,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
		Parent = detailIncome,
	}, 3)
	local detailInfo = UIKit.bodyLabel({
		Name = "DetailInfo",
		Text = "",
		RichText = true,
		TextSize = 16,
		LineHeight = 1.1,
		TextColor3 = bright.Text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 3,
		Parent = side,
	})

	-- Actions at the bottom: one big Sell, then a row of small icon toggles with captions.
	local actions = UIKit.create("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, SELL_HEIGHT + 8 + TOGGLE_ROW),
		Visible = false,
		Parent = side,
	})
	local toggles = UIKit.create("Frame", {
		Name = "Toggles",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, TOGGLE_ROW),
		Parent = actions,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})

	-- Detail layout: hex, then name, rarity, income and the info line, then the actions.
	local hexSize = DETAIL_HEX
	UIKit.watchCompact(function(compact: boolean)
		hexSize = if compact then DETAIL_HEX_COMPACT else DETAIL_HEX
		local hexHeight = math.round(hexSize * UIKit.HEX_RATIO)
		detailHex.Size = UDim2.fromOffset(hexSize, hexHeight)
		local top
		if compact then
			-- Picture on the left, name / rarity / income stacked beside it.
			local left = hexSize + 8
			detailHex.AnchorPoint = Vector2.new(0, 0)
			detailHex.Position = UDim2.fromOffset(0, 2)
			detailName.Position = UDim2.fromOffset(left, 0)
			detailName.Size = UDim2.new(1, -left, 0, 30)
			detailTier.Position = UDim2.fromOffset(left, 30)
			detailTier.Size = UDim2.new(1, -left, 0, 22)
			detailIncome.Position = UDim2.fromOffset(left, 52)
			detailIncome.Size = UDim2.new(1, -left, 0, 28)
			top = math.max(hexHeight + 2, 80) + 4
		else
			detailHex.AnchorPoint = Vector2.new(0.5, 0)
			detailHex.Position = UDim2.new(0.5, 0, 0, 2)
			top = hexHeight + 6
			detailName.Position = UDim2.fromOffset(0, top)
			detailName.Size = UDim2.new(1, 0, 0, 48)
			top += 48
			detailTier.Position = UDim2.fromOffset(0, top)
			detailTier.Size = UDim2.new(1, 0, 0, 22)
			top += 24
			detailIncome.Position = UDim2.fromOffset(0, top)
			detailIncome.Size = UDim2.new(1, 0, 0, 34)
			top += 38
		end
		detailInfo.Position = UDim2.fromOffset(0, top)
		detailInfo.Size = UDim2.new(1, 0, 1, -(top + SELL_HEIGHT + 8 + TOGGLE_ROW + 4))
		detailInfo.TextSize = if compact then 13 else 16
		-- Three short lines fit above the buttons on a phone at single spacing.
		detailInfo.LineHeight = if compact then 1 else 1.1
	end)

	local function selectedGroup(): any?
		if not state or not selectedKey then
			return nil
		end
		for _, group in state.Groups do
			if groupKey(group) == selectedKey then
				return group
			end
		end
		return nil
	end

	local statusText = ""
	-- Every request takes a number; only the newest one's answer is drawn, so a slow read can't
	-- put back an older state over a sale (GPT 6.2 review).
	local requestSerial = 0
	function send(action: string, ...: any)
		local args = table.pack(...)
		requestSerial += 1
		local serial = requestSerial
		task.spawn(function()
			local ok, result = pcall(function()
				return InventoryAction:InvokeServer(action, table.unpack(args, 1, args.n))
			end)
			if serial == requestSerial and ok and type(result) == "table" and result.State then
				statusText = result.Message or ""
				render(result.State)
			end
		end)
	end

	local function onSelected(onClick: (group: any) -> ()): () -> ()
		return function()
			local group = selectedGroup()
			if group then
				onClick(group)
			end
		end
	end
	-- Placing lives in the Pedestals menu (tap a pedestal's relic); the backpack only sells.
	local sellOneButton: TextButton
	local sellOneLabel: TextLabel
	sellOneButton, sellOneLabel = iconButton({
		Name = "Sell",
		Text = "Sell",
		TextSize = 22,
		TextScaled = true,
		IconSize = 32,
		Size = UDim2.new(1, 0, 0, SELL_HEIGHT),
		Parent = actions,
	}, "Green", "CoinGold", onSelected(function(group)
		Motion.markCoinSource(sellOneButton)
		send("Sell", group.Id, group.Mutation, 1, group.Size)
	end))
	-- A small square toggle: icon in a chunky button, its name under it.
	local function toggleButton(order: number, iconKey: string, caption: string, onClick: (group: any) -> ()): TextButton
		local holder = UIKit.create("Frame", {
			Name = caption,
			LayoutOrder = order,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(TOGGLE + 6, TOGGLE_ROW),
			Parent = toggles,
		})
		local button = UIKit.chunkyButton({
			Name = "Button",
			Text = "",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(TOGGLE, TOGGLE),
			Parent = holder,
		}, bright.Body, onSelected(onClick))
		local icon = Icons.image(button, iconKey, 32)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
			icon.ZIndex = 3
		end
		UIKit.inkLabel({
			Name = "Caption",
			Text = caption,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, 2),
			Size = UDim2.new(1, 10, 0, 16),
			ZIndex = 3,
			Parent = holder,
		}, 2)
		return button
	end
	local lockButton = toggleButton(1, "Lock", "Lock", function(group)
		send("Lock", group.Id, group.Mutation, group.Locked < held(group), group.Size)
	end)
	local favButton = toggleButton(2, "Favorite", "Favorite", function(group)
		send("Favorite", group.Id, group.Mutation, not group.Favorite, group.Size)
	end)
	local floatButton = toggleButton(3, "AuraPurple", "Float", function(group)
		send("Float", group.Id, group.Mutation, not group.Floating, group.Size)
	end)
	local sellAllButton: TextButton
	sellAllButton = toggleButton(4, "CoinGold", "Sell all", function(group)
		Motion.markCoinSource(sellAllButton)
		send("Sell", group.Id, group.Mutation, "All", group.Size)
	end)

	-- On toggles are gold, off ones white; unusable ones go grey.
	local function styleToggle(button: TextButton, on: boolean, usable: boolean?)
		local enabled = usable ~= false
		UIKit.skinChunky(button, if not enabled then "Gray" elseif on then "Gold" else bright.Body)
		local icon = button:FindFirstChildWhichIsA("ImageLabel")
		if icon then
			icon.ImageTransparency = if enabled then 0 else 0.45
		end
		Motion.setDisabled(button, not enabled)
	end

	local function refreshDetail()
		local inPick = pickSlot ~= nil
		local group = selectedGroup()
		if inPick or not group then
			actions.Visible = false
			detailView.Visible = false
			detailCheck.Visible = false
			detailIncome.Visible = false
			detailHex.ImageColor3 = bright.InsetEdge
			detailName.Text = if inPick then `Pick a relic for pedestal {pickSlot}` else SELECT_HINT
			detailName.TextColor3 = if inPick then bright.Gold else WHITE
			detailTier.Text = ""
			detailInfo.Text = if inPick
				then "Tap a relic to place it. The number under each one is what it would change."
				elseif statusText ~= "" then escape(statusText)
				else ""
			return
		end
		actions.Visible = true
		detailIncome.Visible = true
		local color = relicColor(group.Id)
		local sizeId = SizeConfig.normalize(group.Size)
		detailHex.ImageColor3 = color
		if detailView:GetAttribute("RelicId") ~= group.Id or detailView:GetAttribute("Size") ~= (sizeId or "") then
			RelicViewport.show(detailView, group.Id, sizeId)
			RelicViewport.refit(detailView, RENDER_FILL[sizeId or "Normal"])
		end
		detailView.Visible = true
		local placed = group.Placed or 0
		detailCheck.Visible = placed > 0
		detailName.Text = Odds.displayName(group.Id, group.Mutation, sizeId)
		detailName.TextColor3 = color
		local relic = RelicConfig.ById[group.Id]
		local tier = relic and RarityConfig.Get(relic.Tier)
		-- A relic that never rolls has no rarity: "Exclusive", and below where it is from instead of odds.
		local from = relic and relic.Exclusive
		local tierParts = { if from then "Exclusive" elseif tier then tier.Name else "?" }
		if sizeId then
			table.insert(tierParts, `{string.upper(SizeConfig.Label[sizeId])} x{SizeConfig.incomeMult(sizeId, relic and relic.Tier)}`)
		end
		detailTier.Text = table.concat(tierParts, "  ·  ")
		detailTier.TextColor3 = if sizeId then SIZE_COLORS[sizeId] else color
		detailIncomeLabel.Text = `+{Format.rate(group.IncomePerSec)}`

		local yours = RollMath.comboProbability(Odds.current(), group.Id, group.Mutation)
		local lines = {}
		-- What the variant does (Dec 9, Denis: "what does x2 mean"), in its colour.
		local effect = MutationConfig.effectText(group.Mutation)
		local variant = group.Mutation and MutationConfig.ById[group.Mutation]
		if effect and variant then
			-- Light variant colours get an ink outline so they read on the white card.
			table.insert(
				lines,
				`<stroke color="#{hex(UIKit.Ink)}" thickness="1.2" joins="round"><font color="{variant.Color}">{escape(effect)}</font></stroke>`
			)
		end
		-- Exclusive variants (the Starter Pack's Moonlit relic) never roll: say so instead of "never".
		local oddsText = from or (if yours > 0 then Format.odds(yours) else "Exclusive")
		table.insert(lines, `You have <b>{held(group)}</b>  ·  {oddsText}`)
		if placed > 0 then
			local where = if group.Count == 0
				then (if placed == 1 then "On your pedestal" else "All on your pedestals")
				else `{placed} on your pedestal{if placed == 1 then "" else "s"}`
			table.insert(lines, `<font color="#{hex(Color3.fromRGB(196, 128, 0))}"><b>{where}</b></font>`)
		end
		if statusText ~= "" then
			table.insert(lines, `<font color="#{hex(Color3.fromRGB(196, 128, 0))}">{escape(statusText)}</font>`)
		end
		detailInfo.Text = table.concat(lines, "\n")

		local canSell = group.Sellable > 0
		sellOneLabel.Text = if canSell
			then `Sell +{Format.number(group.SellValue)}`
			elseif group.Count == 0 and placed > 0 then "On pedestal"
			else "Kept"
		UIKit.skinChunky(sellOneButton, if canSell then "Green" else "Gray")
		Motion.setDisabled(sellOneButton, not canSell)
		styleToggle(lockButton, group.Locked >= held(group))
		styleToggle(favButton, group.Favorite)
		-- Pedestal copies can float too (they keep earning there, Dec 14).
		styleToggle(floatButton, group.Floating, group.Floating or group.Count > 0 or group.Placed > 0)
		styleToggle(sellAllButton, false, group.Sellable > 1)
	end

	-- Each tile's body by "<group key>|<section>" (the tiles on the shelf now).
	local bodies: { [string]: Frame } = {}

	-- The gold glow behind a selected tile.
	local function addSelectGlow(body: GuiObject)
		local glow = UIKit.create("ImageLabel", {
			Name = "SelectGlow",
			Image = UIKit.Images.HexGlow,
			ImageColor3 = bright.Gold,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(TILE / 2, TILE_H / 2),
			Size = UDim2.fromOffset(TILE * 1.42, TILE_H * 1.5),
			Parent = body,
		})
		return glow
	end

	-- A tap moves the glow to the tapped tile and redraws the detail pane, without rebuilding the
	-- shelf (Dec 11 review: every tap rebuilt every tile of a big collection).
	local function moveSelection()
		for slideKey, body in bodies do
			if not body.Parent then
				continue
			end
			local key, section = string.match(slideKey, "^(.*)|([^|]+)$")
			local selected = pickSlot == nil and key == selectedKey and (selectedSection == nil or selectedSection == section)
			local glow = body:FindFirstChild("SelectGlow")
			if selected and not glow then
				addSelectGlow(body)
				local tile = body:FindFirstChild("Hex")
				if tile and tile:IsA("GuiObject") and key == justSelected then
					Motion.punch(tile, 2)
				end
			elseif glow and not selected then
				glow:Destroy()
			end
		end
		justSelected = nil
		refreshDetail()
	end

	local function onTileClicked(group: any, sectionName: string)
		local slot = pickSlot
		if slot then
			-- Only a backpack copy can go on a pedestal (a tile from before pick mode is ignored).
			if sectionName ~= "Backpack" or group.Count <= 0 then
				return
			end
			-- One pick at a time while the server answers.
			if placing and os.clock() - placing.At < PLACE_WAIT then
				return
			end
			local key = groupKey(group)
			local pick = { Key = key, Before = copiesShown(shrine, key), At = os.clock(), Slot = slot }
			placing = pick
			ShrineAction:FireServer("DisplayGroup", slot, group.Id, group.Mutation, group.Size)
			task.delay(PLACE_WAIT, function()
				-- No confirmation: refused (the server says why). Stop waiting for it, and show the
				-- picker's backpack as it is now.
				if placing == pick then
					placing = nil
					if pickSlot == slot and panel.Visible then
						load()
					end
				end
			end)
			return
		end
		selectedKey = groupKey(group)
		selectedSection = sectionName
		justSelected = selectedKey
		statusText = ""
		if state then
			moveSelection()
		end
	end

	-- ------------------------------------------------------------------ tiles
	-- Hexes waiting for a render: [hex] = { Group, Key }. Filled in as they scroll into view. The
	-- key includes the section, so a group shown twice gets two renders.
	local waiting: { [GuiObject]: { Group: any, Key: string } } = {}
	-- Hexes holding a render now. One that scrolls far out of view gives its render back (so the
	-- cache can drop it and stay near MAX_LIVE_RENDERS) and waits again.
	local attached: { [GuiObject]: { Entry: { Group: any, Key: string }, View: ViewportFrame } } = {}
	local renderedAt = 0
	-- Set when the shelf moves or is rebuilt; renders are only checked then, not every frame.
	local rendersDirty = true
	local function attachRender(tile: GuiObject, entry: { Group: any, Key: string })
		local group = entry.Group
		local sizeId = SizeConfig.normalize(group.Size)
		local viewport = renders.Get(entry.Key, group.Id, sizeId)
		RelicViewport.refit(viewport, RENDER_FILL[sizeId or "Normal"])
		viewport.AnchorPoint = Vector2.new(0.5, 0.5)
		viewport.Position = UDim2.fromScale(0.5, 0.5)
		viewport.Size = UDim2.fromScale(0.8, 0.94)
		viewport.ImageColor3 = WHITE
		viewport.ZIndex = 2
		viewport.Parent = tile
		waiting[tile] = nil
		attached[tile] = { Entry = entry, View = viewport }
	end

	local function attachVisibleRenders()
		rendersDirty = false
		local top = shelf.AbsolutePosition.Y
		local bottom = top + shelf.AbsoluteSize.Y
		for tile, holding in attached do
			local y = tile.AbsolutePosition.Y
			if y + tile.AbsoluteSize.Y < top - 3 * CELL_H or y > bottom + 3 * CELL_H then
				holding.View.Parent = nil
				attached[tile] = nil
				waiting[tile] = holding.Entry
			end
		end
		for tile, entry in waiting do
			local y = tile.AbsolutePosition.Y
			if y + tile.AbsoluteSize.Y >= top - CELL_H and y <= bottom + CELL_H then
				attachRender(tile, entry)
			end
		end
	end
	shelf:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		rendersDirty = true
	end)
	shelf:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		rendersDirty = true
	end)
	relicsPage:GetPropertyChangedSignal("Visible"):Connect(function()
		rendersDirty = true
	end)

	-- The income line under a tile: the relic's own rate, or in pick mode the change it would make
	-- on that pedestal (Dec 9, first-10-minutes pass).
	local function incomeLine(group: any): (string, Color3)
		local target = nil
		if pickSlot and shrine and type(shrine.Slots) == "table" then
			for _, entry in shrine.Slots do
				if entry.Slot == pickSlot and entry.Owned then
					target = entry
				end
			end
		end
		if target and (group.Placed or 0) > 0 then
			-- Already on show: it stacks on its own pedestal instead.
			return "Stacks", WHITE
		elseif target then
			local global = tonumber(shrine.IncomeMultiplier) or 1
			local delta = (group.IncomePerSec * (target.Multiplier or 1) - (target.IncomePerSec or 0)) * global
			local text = if delta >= 0 then `+{Format.rate(delta)}` else `-{Format.rate(-delta)}`
			return text, if delta > 0 then GAIN_COLOR else bright.Gray
		end
		return `+{Format.rate(group.IncomePerSec)}`, INCOME_COLOR
	end

	-- One hex tile. `count` is the copies this section holds; `onPedestal` marks the top section.
	-- Sorting (or new finds) moves tiles: each new tile starts where its relic was drawn before and
	-- glides to its new place (Dec 9, Denis: "move the objects around physically"). The grid places
	-- cells itself a frame later, so the new spot is worked out from the grid's own maths.
	type Slide = { Previous: { [string]: Vector2 }, Frames: { [string]: { Position: Vector2, Width: number } }, Unit: number, Top: number, Bottom: number }
	local slide: Slide? = nil
	local SLIDE = TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local function slideIn(body: Frame, slideKey: string, sectionName: string, index: number)
		local from = slide and slide.Previous[slideKey]
		local frame = slide and slide.Frames[sectionName]
		if not slide or not from or not frame or slide.Unit <= 0 then
			return
		end
		local unit = slide.Unit
		local columns = math.max(1, math.floor((frame.Width / unit - 4 + 8) / (TILE + 8)))
		local column, row = (index - 1) % columns, (index - 1) // columns
		local target = frame.Position + Vector2.new(4 + column * (TILE + 8), 6 + row * (CELL_H + 8)) * unit
		local inView = function(y: number): boolean
			return y > slide.Top and y < slide.Bottom
		end
		local delta = (from - target) / unit
		if delta.Magnitude < 2 or not (inView(from.Y) or inView(target.Y)) then
			return
		end
		body.Position = UDim2.fromOffset(delta.X, delta.Y)
		local tween = TweenService:Create(body, SLIDE, { Position = UDim2.new() })
		tween:Play()
		-- The guess uses the section's old spot; if the section itself moved (a pedestal row came
		-- or went), restart from the right place once the grid has placed the cell.
		local cell = body.Parent :: GuiObject
		local placed: RBXScriptConnection
		placed = cell:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
			placed:Disconnect()
			local fix = (from - cell.AbsolutePosition) / unit
			if (fix - delta).Magnitude >= 2 and body.Parent then
				tween:Cancel()
				body.Position = UDim2.fromOffset(fix.X, fix.Y)
				tween = TweenService:Create(body, SLIDE, { Position = UDim2.new() })
				tween:Play()
			end
		end)
		task.delay(SLIDE.Time, function()
			placed:Disconnect()
		end)
	end

	local function makeTile(parent: Frame, index: number, group: any, count: number, onPedestal: boolean)
		local key = groupKey(group)
		local sectionName = if onPedestal then "Pedestals" else "Backpack"
		local selected = pickSlot == nil and key == selectedKey and (selectedSection == nil or selectedSection == sectionName)
		local color = relicColor(group.Id)
		local sizeId = SizeConfig.normalize(group.Size)
		local cell = UIKit.create("Frame", {
			Name = group.Id,
			LayoutOrder = index,
			BackgroundTransparency = 1,
			Parent = parent,
		})
		-- Everything on the tile sits on `body`, which slides while the cell itself is placed by the grid.
		local body = UIKit.create("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = cell })
		local slideKey = `{key}|{sectionName}`
		bodies[slideKey] = body
		slideIn(body, slideKey, sectionName, index)
		if selected then
			addSelectGlow(body)
		end
		local tile = UIKit.hexTile({
			Name = "Hex",
			Size = UDim2.fromOffset(TILE, TILE_H),
			ZIndex = 2,
			Parent = body,
		}, color, function()
			onTileClicked(group, sectionName)
		end)
		tile:SetAttribute("PopIn", true)
		if selected and key == justSelected then
			justSelected = nil
			Motion.punch(tile, 2)
		end
		-- Count, top right.
		UIKit.inkLabel({
			Name = "Count",
			Text = `x{count}`,
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -2, 0, -2),
			Size = UDim2.fromOffset(50, 20),
			ZIndex = 4,
			Parent = tile,
		}, 2.5)
		-- Marks, top left: on pedestals (gold check), floating, locked, favourite.
		local marks = UIKit.create("Frame", {
			Name = "Marks",
			BackgroundTransparency = 1,
			-- A column down the left edge, clear of the count (top right) and the size tag (top middle).
			Position = UDim2.fromOffset(-4, -4),
			Size = UDim2.fromOffset(22, TILE_H + 4),
			ZIndex = 4,
			Parent = tile,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Vertical,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 0),
			}),
		})
		if onPedestal then
			checkBadge(marks, 22).LayoutOrder = 1
		end
		for order, mark in { { group.Floating, "AuraPurple" }, { group.Locked > 0, "Lock" }, { group.Favorite, "Favorite" } } do
			if mark[1] then
				local image = Icons.image(marks, mark[2], 22)
				if image then
					image.LayoutOrder = order + 1
					image.ZIndex = 4
				end
			end
		end
		-- HUGE / TITANIC at the top, the variant at the bottom, in their colours.
		if sizeId then
			UIKit.inkLabel({
				Name = "SizeTag",
				Text = string.upper(sizeId),
				TextSize = 13,
				TextColor3 = SIZE_COLORS[sizeId],
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 5),
				Size = UDim2.fromOffset(60, 14),
				ZIndex = 3,
				Parent = tile,
			}, 2)
		end
		local mutation = group.Mutation and MutationConfig.ById[group.Mutation]
		if mutation then
			UIKit.inkLabel({
				Name = "MutationTag",
				Text = `{string.upper(mutation.Name)} {MutationConfig.incomeTag(mutation.Id)}`,
				TextSize = 12,
				TextScaled = true,
				TextColor3 = UIKit.mutationColor(mutation.Id),
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -5),
				Size = UDim2.new(0.62, 0, 0, 14),
				ZIndex = 3,
				Parent = tile,
			}, 2)
		end
		local incomeText, incomeColor = incomeLine(group)
		UIKit.inkLabel({
			Name = "Income",
			Text = incomeText,
			TextSize = 16,
			TextColor3 = incomeColor,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, 6, 0, 18),
			Parent = body,
		}, 2.5)
		-- A render made for this tile before (it was on screen) goes straight back on, so a re-sort
		-- doesn't flash empty hexes; the rest wait until they scroll into view.
		local entry = { Group = group, Key = `{key}|{sectionName}` }
		if renders.Peek(entry.Key) then
			attachRender(tile, entry)
		else
			waiting[tile] = entry
		end
	end

	local sectionOrder = 0
	-- A section heading (icon, ink title, a count on the right) and its tile grid.
	local function section(name: string, title: string, iconKey: string, countText: string): Frame
		sectionOrder += 1
		local row = UIKit.create("Frame", {
			Name = `{name}Heading`,
			LayoutOrder = sectionOrder,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 34),
			Parent = shelf,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
		})
		local icon = Icons.image(row, iconKey, 30)
		if icon then
			icon.LayoutOrder = 1
		end
		UIKit.inkLabel({
			Name = "Title",
			Text = title,
			TextSize = 22,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			Parent = row,
		}, 3)
		UIKit.label({
			Name = "Count",
			Text = countText,
			FontFace = UIKit.TitleFont,
			TextSize = 20,
			TextColor3 = bright.TextSoft,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 3,
			Parent = row,
		})
		sectionOrder += 1
		return UIKit.create("Frame", {
			Name = `{name}Tiles`,
			LayoutOrder = sectionOrder,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = shelf,
		}, {
			UIKit.create("UIGridLayout", {
				CellSize = UDim2.fromOffset(TILE, CELL_H),
				CellPadding = UDim2.fromOffset(8, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			UIKit.create("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 4) }),
		})
	end

	function render(newState: State)
		-- Where every tile is now, so the rebuilt ones can slide from there (only while open).
		slide = nil
		if panel.Visible then
			local snapshot: Slide = { Previous = {}, Frames = {}, Unit = 0, Top = 0, Bottom = 0 }
			for slideKey, body in bodies do
				if body.Parent then
					snapshot.Previous[slideKey] = body.AbsolutePosition
					if snapshot.Unit == 0 and body.AbsoluteSize.X > 0 then
						snapshot.Unit = body.AbsoluteSize.X / TILE
					end
				end
			end
			for _, name in { "Pedestals", "Backpack" } do
				local frame = shelf:FindFirstChild(`{name}Tiles`) :: Frame?
				if frame then
					snapshot.Frames[name] = { Position = frame.AbsolutePosition, Width = frame.AbsoluteSize.X }
				end
			end
			snapshot.Top = shelf.AbsolutePosition.Y - CELL_H * snapshot.Unit
			snapshot.Bottom = shelf.AbsolutePosition.Y + shelf.AbsoluteSize.Y + CELL_H * snapshot.Unit
			slide = snapshot
		end
		table.clear(bodies)
		state = newState
		renderedAt = os.clock()
		rendersDirty = true
		renders.DetachAll()
		table.clear(waiting)
		table.clear(attached)
		for _, child in shelf:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		sectionOrder = 0
		newState.Groups = sorted(newState.Groups)
		if confirmUntil ~= 0 and previewKey() ~= confirmPreview then
			confirmUntil = 0
		end

		local over = newState.Count - newState.Capacity
		local full = over >= 0
		countLabel.Text = `{newState.Count} / {newState.Capacity}{if over > 0 then ` (+{over})` else ""}`
		countLabel.TextColor3 = if full then bright.Red else WHITE
		countChip.BackgroundColor3 = if full then Color3.fromRGB(255, 220, 224) else bright.Inset
		refreshSellAll()
		layoutFooter()
		if not selectedGroup() then
			selectedKey = nil
			-- Nothing picked: show the best relic instead of an empty pane (Dec 5 review). A status
			-- message (e.g. what a sale earned) keeps the pane until the next tap.
			local first = newState.Groups[1]
			if first and statusText == "" and pickSlot == nil then
				selectedKey = groupKey(first)
				selectedSection = nil
			end
		end
		refreshDetail()

		local onShow, inBag = {}, {}
		local placedTotal = 0
		for _, group in newState.Groups do
			if (group.Placed or 0) > 0 and pickSlot == nil then
				table.insert(onShow, group)
				placedTotal += group.Placed
			end
			if group.Count > 0 then
				table.insert(inBag, group)
			end
		end
		emptyLabel.Visible = #onShow == 0 and #inBag == 0
		if #onShow > 0 then
			-- Pedestals in use out of those owned (a stack of copies counts once).
			local slots, used = 0, 0
			if shrine and type(shrine.Slots) == "table" then
				for _, entry in shrine.Slots do
					if entry.Owned then
						slots += 1
						if entry.Id then
							used += 1
						end
					end
				end
			end
			local tiles = section("Pedestals", "On your pedestals", "Pedestals", if slots > 0 then `{used}/{slots}` else "")
			for index, group in onShow do
				makeTile(tiles, index, group, group.Placed, true)
			end
		end
		if #inBag > 0 then
			local tiles = section("Backpack", "In your backpack", "Backpack", `{newState.Count}/{newState.Capacity}`)
			for index, group in inBag do
				makeTile(tiles, index, group, group.Count, false)
			end
		end
	end

	function load()
		requestSerial += 1
		local serial = requestSerial
		task.spawn(function()
			local ok, result = pcall(function()
				return GetInventory:InvokeServer()
			end)
			if serial == requestSerial and ok and type(result) == "table" and panel.Visible then
				render(result)
			end
		end)
	end

	local function setMode(slot: number?)
		pickSlot = slot
		placing = nil
		confirmUntil = 0
		sortBar.Visible = slot == nil
		if slot then
			showTab("Relics")
		end
		if state then
			-- Redraw the last snapshot for this mode now, so no tile from the other mode is tapped
			-- before the fresh one arrives.
			render(state)
		else
			layoutFooter()
			refreshDetail()
		end
	end

	-- Spins the detail relic and hands out renders once the shelf has moved.
	RunService.RenderStepped:Connect(function(dt)
		if not panel.Visible then
			return
		end
		if detailView.Visible and relicsPage.Visible then
			RelicViewport.spin(detailView, dt * 0.8)
		end
		-- Layout settles a frame or two after a rebuild and tiles may still be sliding, so renders are
		-- checked every frame for a moment after each rebuild, then only when the shelf moves.
		local sinceRender = os.clock() - renderedAt
		local settling = sinceRender < RENDER_WATCH_SECONDS
		-- (A scroll also takes renders back off tiles that left the view, so it always runs.)
		if (rendersDirty or (settling and next(waiting) ~= nil)) and relicsPage.Visible and sinceRender > LAYOUT_SETTLE_SECONDS then
			attachVisibleRenders()
		end
	end)

	-- New finds and pedestal changes alter the shelf while it's open; refresh at most once per
	-- REFRESH_SECONDS.
	local refreshQueued = false
	local function queueRefresh()
		if not panel.Visible or refreshQueued or currentTab ~= "Relics" then
			return
		end
		refreshQueued = true
		task.delay(REFRESH_SECONDS, function()
			refreshQueued = false
			if panel.Visible then
				load()
			end
		end)
	end
	player:GetAttributeChangedSignal("InventoryCount"):Connect(queueRefresh)
	ShrineState.OnClientEvent:Connect(function(snapshot)
		shrine = snapshot
		local pick = placing
		if pick and pickSlot == pick.Slot and copiesShown(snapshot, pick.Key) > pick.Before then
			placing = nil
			endPick()
			return
		end
		if panel.Visible then
			load()
		end
	end)

	return {
		Toggle = function()
			if UIKit.toggle(panel) then
				-- Opening draws the shelf fresh (the menu's pop-in), not sliding from last time.
				table.clear(bodies)
				setMode(nil)
				load()
			end
		end,
		Pick = function(slot: number)
			table.clear(bodies)
			setMode(slot)
			UIKit.show(panel)
			load()
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
				pickSlot = nil
				placing = nil
				confirmUntil = 0
			end
		end,
		GetState = function()
			return state
		end,
	}
end

return InventoryPanel
