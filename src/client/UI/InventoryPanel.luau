-- Backpack (GDD 9.2, 12.1; Slice 10): the one place for relics and items. Relics on pedestals are
-- shown too, first, with a gold check on the card (Dec 9, Denis): they use no slots, the count on the
-- card is every copy you hold, and no sell button touches them (take one back with E on its
-- pedestal; pick mode hides groups that are all on pedestals). The Relics tab is a card grid (3D render, name,
-- count, income, mutation gem, lock / favorite / floating markers) with a detail panel on the right
-- for the selected card: base and current 1-in-X odds (RollMath via Odds), income, sell value and
-- the actions: equip (best pedestal), float (one copy hovers beside you; display only), sell,
-- lock and favorite. Equip Best, the Auto-equip switch (only with the Auto-equip pass; Dec 9 it
-- moved here from the Pedestals menu), Auto-Sell (the rules) and the slot count sit in the footer. The
-- header has "Sell all" (everything but locked, favorite and floating relics; tap twice to confirm)
-- and a link to the auto-sell rules. The Items tab lists potions.
-- The Shrine's "Choose" opens this menu in pick mode: tapping a card places it on that pedestal.
-- Every button sends an intent; the server answers with the fresh state.
-- Renders: only cards scrolled into view get a 3D render, from a shared cache (RelicViewport).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Format = require(ReplicatedStorage.Shared.Format)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RollMath = require(ReplicatedStorage.Shared.RollMath)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local EquipFlourish = require(script.Parent.Parent.Effects.EquipFlourish)
local Icons = require(script.Parent.Icons)
local ItemsTab = require(script.Parent.ItemsTab)
local Motion = require(script.Parent.Motion)
local Odds = require(script.Parent.Odds)
local RelicViewport = require(script.Parent.RelicViewport)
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
	-- What "Sell all" sells right now.
	SellAll: { Count: number, Value: number, Sized: number? }?,
	-- The Auto-equip pass setting (footer switch).
	AutoEquip: boolean?,
}

export type Hooks = {
	OnOpenAutoSell: (State?) -> (),
	-- Pick mode finished (relic placed, pedestal emptied or Back): return to the Shrine.
	OnPickDone: () -> (),
}

local TAB_HEIGHT = 44
local SELL_ALL_WIDTH = 250
local CONFIRM_SECONDS = 4
local FOOTER_HEIGHT = 48
local SIDE_WIDTH = 270
local CELL = Vector2.new(100, 136)
local MAX_LIVE_RENDERS = 36
local RENDER_SHARE = 0.4
local NAME_HEIGHT = 30
local BIG_BUTTON_HEIGHT = 56
local TOGGLE_HEIGHT = 42
local ACTIONS_HEIGHT = BIG_BUTTON_HEIGHT + 8 + TOGGLE_HEIGHT
local REFRESH_SECONDS = 1
local LAYOUT_SETTLE_SECONDS = 0.05
local SELECT_HINT = "Tap a card to see it here."
-- Card look (Dec 5 review 2: "flashy, like lego blocks"): dark lacquer with only a breath of the
-- rarity colour at the top, a hairline edge, a faint gold inlay line inside it, a small rarity
-- jewel tab on top and a soft pool of light under the relic instead of a flat disc behind it.
local LACQUER_TOP = Color3.fromRGB(30, 23, 40)
local LACQUER_BOTTOM = Color3.fromRGB(15, 11, 20)
local CARD_TINT = 0.13

-- Cards and the detail name always take the relic's RARITY colour (Dec 9, Denis: a Common in a
-- gold variant "looking like legendary ones"). The variant shows only on its tag and the detail line.
local function relicColor(relicId: string): Color3
	local relic = RelicConfig.ById[relicId]
	return if relic then UIKit.tierColor(relic.Tier) else UIKit.Colors.Text
end

-- Plain text for a RichText label.
local function escape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local function groupKey(group: any): string
	local size = if group.Size == "Huge" or group.Size == "Titanic" then group.Size else ""
	return `{group.Id}|{group.Mutation or ""}|{size}`
end

local function marker(parent: Instance, text: string, color: Color3, anchor: Vector2, position: UDim2)
	local badge = UIKit.label({
		Text = text,
		TextSize = 12,
		TextColor3 = UIKit.Colors.Panel,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = color,
		AnchorPoint = anchor,
		Position = position,
		Size = UDim2.fromOffset(20, 20),
		ZIndex = 3,
		Parent = parent,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	return badge
end

-- A gold disc with a drawn check mark (two rounded bars), for relics on pedestals.
local function checkBadge(parent: Instance, size: number): Frame
	local badge = UIKit.create("Frame", {
		Name = "PlacedCheck",
		BackgroundColor3 = UIKit.Colors.Gold,
		Size = UDim2.fromOffset(size, size),
		ZIndex = 3,
		Parent = parent,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(UIKit.Colors.Panel, 1.5, 0.2),
	})
	local thick = math.max(2, math.floor(size * 0.14 + 0.5))
	-- (from x, from y, to x, to y) as fractions of the badge.
	for _, leg in { { 0.27, 0.52, 0.44, 0.69 }, { 0.44, 0.69, 0.75, 0.33 } } do
		local dx, dy = (leg[3] - leg[1]) * size, (leg[4] - leg[2]) * size
		UIKit.create("Frame", {
			Name = "CheckLeg",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((leg[1] + leg[3]) / 2, (leg[2] + leg[4]) / 2),
			Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + thick * 0.6, thick),
			Rotation = math.deg(math.atan2(dy, dx)),
			BackgroundColor3 = UIKit.Colors.Panel,
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = badge,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	return badge
end

-- Every copy of a group: in the backpack and on pedestals.
local function held(group: any): number
	return group.Count + (group.Placed or 0)
end

function InventoryPanel.Start(
	screen: ScreenGui,
	hooks: Hooks
): { Toggle: () -> (), Pick: (number) -> (), SetVisible: (boolean) -> (), GetState: () -> State? }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	local state: State? = nil
	local selectedKey: string? = nil
	-- The card just tapped gets a bounce when the grid is rebuilt.
	local justSelected: string? = nil
	local pickSlot: number? = nil
	-- The last pedestal snapshot (ShrineState): picking a relic for a pedestal previews the change.
	local shrine: any = nil
	local renders = RelicViewport.cache(MAX_LIVE_RENDERS)

	local panel, content =
		UIKit.modal(screen, "RelicsMenu", "BACKPACK", colors.Gold, Vector2.new(860, 620), "Backpack")

	-- Tabs.
	local tabs = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, TAB_HEIGHT),
		Parent = content,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
	local relicsPage = UIKit.create("Frame", {
		Name = "RelicsPage",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TAB_HEIGHT + 6),
		Size = UDim2.new(1, 0, 1, -(TAB_HEIGHT + 6)),
		Parent = content,
	})
	local itemsPage = UIKit.create("Frame", {
		Name = "ItemsPage",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TAB_HEIGHT + 6),
		Size = UDim2.new(1, 0, 1, -(TAB_HEIGHT + 6)),
		Visible = false,
		Parent = content,
	})
	local items = ItemsTab.Build(itemsPage)

	local tabButtons: { [string]: TextButton } = {}
	local currentTab = "Relics"
	-- Built below; "Sell all" only makes sense on the Relics tab.
	local sellAll: TextButton
	local sortButton: TextButton
	local function showTab(name: string)
		currentTab = name
		relicsPage.Visible = name == "Relics"
		itemsPage.Visible = name == "Items"
		if sellAll then
			sellAll.Visible = name == "Relics" and pickSlot == nil
			sortButton.Visible = sellAll.Visible
		end
		for tabName, button in tabButtons do
			UIKit.skinTab(button, tabName == name)
		end
		if name == "Items" then
			items.Refresh()
		end
	end
	for order, name in { "Relics", "Items" } do
		tabButtons[name] = UIKit.button({
			Name = `{name}Tab`,
			Text = name,
			TextSize = 16,
			LayoutOrder = order,
			Size = UDim2.fromOffset(110, TAB_HEIGHT),
			Parent = tabs,
		}, function()
			if pickSlot == nil then
				showTab(name)
			end
		end)
	end
	for tabName, button in tabButtons do
		UIKit.skinTab(button, tabName == currentTab)
	end

	local send: (string, ...any) -> ()
	local render: (State) -> ()

	-- Header right: "Sell weak" (tap, then tap again within CONFIRM_SECONDS): sells every copy Equip
	-- Best would not place (Dec 8; it was "Sell all").
	local confirmUntil = 0
	local refreshSellAll: () -> ()
	sellAll = UIKit.button({
		Name = "SellAll",
		Text = "Sell weak",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(SELL_ALL_WIDTH, TAB_HEIGHT),
		Parent = content,
	}, function()
		if not (state and state.SellAll and state.SellAll.Count > 0) then
			return
		end
		if os.clock() < confirmUntil then
			confirmUntil = 0
			Motion.markCoinSource(sellAll)
			send("SellAll")
		else
			confirmUntil = os.clock() + CONFIRM_SECONDS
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
	-- Dec 8 (Denis: "add a sorting mechanism for inventory (rarity, more money)"): one button left of
	-- Sell weak cycles Best (CE/s) -> Rarity -> Special (mutated and Huge/Titanic first). Floating and
	-- favourite relics stay on top in every order.
	local SORTS = { "Best", "Rarity", "Special" }
	local SORT_TEXT = { Best = "Sort: Best CE", Rarity = "Sort: Rarity", Special = "Sort: Special" }
	local sortIndex = 1
	sortButton = UIKit.button({
		Name = "Sort",
		Text = SORT_TEXT.Best,
		TextSize = 16,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(SELL_ALL_WIDTH + 8), 0, 0),
		Size = UDim2.fromOffset(140, TAB_HEIGHT),
		Parent = content,
	}, function()
		sortIndex = sortIndex % #SORTS + 1
		sortButton.Text = SORT_TEXT[SORTS[sortIndex]]
		if state then
			render(state)
		end
	end)
	UIKit.skinButton(sortButton, "Dark")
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
		local mode = SORTS[sortIndex]
		table.sort(list, function(a, b)
			if ((a.Placed or 0) > 0) ~= ((b.Placed or 0) > 0) then
				return (a.Placed or 0) > 0
			end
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

	-- Footer's Auto-sell button (built below) shows the rule; refreshSellAll keeps it current.
	local refreshAutoSellButton: () -> () = function() end

	function refreshSellAll()
		local preview = state and state.SellAll
		local count = if preview then preview.Count else 0
		local confirming = count > 0 and os.clock() < confirmUntil
		local sized = if preview then preview.Sized or 0 else 0
		if confirming and sized > 0 then
			-- Huge and Titanic sell too now: say so before the second tap.
			sellAll.Text = `Tap again ({sized} Huge/Titanic)`
		elseif confirming then
			sellAll.Text = `Tap again: sell {count} (+{Format.ce(preview.Value)})`
		elseif count > 0 then
			sellAll.Text = `Sell weak {count} (+{Format.ce(preview.Value)})`
		else
			-- Nothing weak: every copy would go on your pedestals (or one is still empty).
			sellAll.Text = "Nothing weak"
		end
		UIKit.skinButton(sellAll, if confirming then "Danger" elseif count > 0 then "Sell" else "Dark")
		sellAll.TextColor3 = if count > 0 then colors.Text else colors.SubText
		Motion.setDisabled(sellAll, count == 0)
		refreshAutoSellButton()
	end

	-- Relics page: grid (left), detail (right), footer (under the grid).
	local gridArea = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(SIDE_WIDTH + 8), 1, -(FOOTER_HEIGHT + 6)),
		Parent = relicsPage,
	})
	local grid = UIKit.create("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		Parent = gridArea,
	}, {
		UIKit.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(CELL.X, CELL.Y),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		UIKit.create("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2) }),
	})
	local emptyLabel = UIKit.label({
		Text = "No relics yet. Your ROLL button finds one every few seconds.",
		TextColor3 = colors.SubText,
		TextSize = 14,
		TextWrapped = true,
		Size = UDim2.new(1, -10, 0, 40),
		Visible = false,
		Parent = gridArea,
	})

	local footer = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, -(SIDE_WIDTH + 8), 0, FOOTER_HEIGHT),
		Parent = relicsPage,
	})
	local countLabel = UIKit.label({
		Text = "",
		TextSize = 18,
		TextColor3 = colors.Gold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(0.4, -4, 1, 0),
		Parent = footer,
	})
	local countPadding = UIKit.create("UIPadding", { Parent = countLabel })
	local fullIcon = Icons.image(countLabel, "Warning", 20)
	if fullIcon then
		fullIcon.AnchorPoint = Vector2.new(0, 0.5)
		fullIcon.Position = UDim2.new(0, -24, 0.5, 0)
		fullIcon.Visible = false
	end
	local equipBest = UIKit.button({
		Name = "EquipBest",
		Text = "Equip Best",
		TextSize = 20,
		Position = UDim2.fromScale(0.4, 0),
		Size = UDim2.new(0.3, -4, 1, 0),
		Parent = footer,
	}, function()
		ShrineAction:FireServer("EquipBest")
	end)
	UIKit.skinButton(equipBest, "Equip")
	-- Equip Best feedback (pillars on the changed pedestals, a shine and the gain on this button)
	-- is EquipFlourish's; Dec 5 it replaced the "Equipped 5 relics" pop and its toast.
	EquipFlourish.Register(equipBest)
	-- Auto-equip (Dec 9, Denis: Equip Best and the switch were "duplicated for no reason" in the
	-- Pedestals menu): a card with a label and a switch, only for owners of the Auto-equip pass. On,
	-- Equip Best runs after every find, purchase and upgrade.
	local autoEquip = UIKit.create("Frame", {
		Name = "AutoEquip",
		BackgroundColor3 = colors.Card,
		Visible = false,
		Parent = footer,
	}, { UIKit.corner(10) })
	UIKit.skinCard(autoEquip)
	local autoEquipLabel = UIKit.label({
		Text = "Auto-equip",
		TextSize = 16,
		TextScaled = true,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -86, 1, 0),
		Parent = autoEquip,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 11, Parent = autoEquipLabel })
	local _, setAutoEquip = UIKit.switch(autoEquip, false, function(on)
		ShrineAction:FireServer("SetAutoEquip", on)
	end, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
	})
	-- Auto-sell: name on top, the current rule under it in its rarity colour ("Off" grey).
	local autoSell = UIKit.button({
		Name = "AutoSell",
		Text = "",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.3, -4, 1, 0),
		Parent = footer,
	}, function()
		hooks.OnOpenAutoSell(state)
	end)
	UIKit.skinButton(autoSell, "Dark")
	UIKit.label({
		Name = "Title",
		Text = "Auto-sell",
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromScale(0, 0.08),
		Size = UDim2.fromScale(1, 0.46),
		Parent = autoSell,
	})
	local autoSellState = UIKit.label({
		Name = "State",
		Text = "Off",
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = colors.SubText,
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(1, 0.42),
		Parent = autoSell,
	})
	-- Footer columns: count | Equip Best | Auto-sell, and with the pass count | Equip Best |
	-- Auto-equip | Auto-sell (the count gets narrower; the warning icon still marks a full backpack).
	local function hasAutoEquip(): boolean
		return player:GetAttribute("PassAutoEquip") == true
	end
	local function layoutFooter()
		local owned = hasAutoEquip()
		local columns = if owned then { 0.2, 0.25, 0.3, 0.25 } else { 0.4, 0.3, 0, 0.3 }
		countLabel.Size = UDim2.new(columns[1], -4, 1, 0)
		equipBest.Position = UDim2.fromScale(columns[1], 0)
		equipBest.Size = UDim2.new(columns[2], -4, 1, 0)
		autoEquip.Position = UDim2.fromScale(columns[1] + columns[2], 0)
		autoEquip.Size = UDim2.new(columns[3], -4, 1, 0)
		autoSell.Size = UDim2.new(columns[4], -4, 1, 0)
		autoEquip.Visible = owned and pickSlot == nil
		setAutoEquip(owned and state ~= nil and state.AutoEquip == true)
	end
	-- The pass can arrive after the first snapshot: redraw so the count text matches the new layout.
	player:GetAttributeChangedSignal("PassAutoEquip"):Connect(function()
		if state then
			render(state)
		else
			layoutFooter()
		end
	end)
	layoutFooter()

	-- "Weak" in coral while the weak-find rule is on, "Off" in grey otherwise (Dec 8).
	function refreshAutoSellButton()
		local on = state and state.AutoSell and state.AutoSell.SellWeak == true
		autoSellState.Text = if on then "Weak finds" else "Off"
		autoSellState.TextColor3 = if on then colors.Coral else colors.SubText
		local stroke = autoSell:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if on then colors.Coral else colors.Trim
			stroke.Transparency = if on then 0.1 else 0.55
		end
	end
	refreshAutoSellButton()

	-- Pick mode reuses the footer: which pedestal, empty it, or go back.
	local function endPick()
		pickSlot = nil
		hooks.OnPickDone()
	end
	local emptyPedestal = UIKit.button({
		Text = "Empty pedestal",
		TextSize = 15,
		Position = UDim2.fromScale(0.4, 0),
		Size = UDim2.new(0.3, -4, 1, 0),
		Visible = false,
		Parent = footer,
	}, function()
		if pickSlot then
			ShrineAction:FireServer("Clear", pickSlot)
		end
		endPick()
	end)
	local backButton = UIKit.button({
		Text = "Back",
		TextSize = 15,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.3, -4, 1, 0),
		Visible = false,
		Parent = footer,
	}, endPick)
	UIKit.skinButton(emptyPedestal, "Dark")
	UIKit.skinButton(backButton, "Dark")

	-- Detail panel: big render, name in its rarity color, big income, one short stats line, then
	-- one big Sell button over a row of small toggles (Lock, Favorite, Float, Sell all).
	local side = UIKit.create("Frame", {
		Name = "Detail",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, SIDE_WIDTH, 1, 0),
		BackgroundColor3 = colors.Card,
		Parent = relicsPage,
	}, { UIKit.corner(10), UIKit.padding(8) })
	local sideStroke = UIKit.stroke(colors.Gold, 2, 0.4)
	sideStroke.Parent = side
	UIKit.skinCard(side)
	local detailView = RelicViewport.new("SenzoBean", {
		Name = "DetailRender",
		Size = UDim2.fromScale(1, RENDER_SHARE),
		Visible = false,
	})
	detailView.Parent = side
	local detailCheck = checkBadge(side, 34)
	detailCheck.Position = UDim2.fromOffset(2, 2)
	detailCheck.ZIndex = 5
	detailCheck.Visible = false
	local detailName = UIKit.label({
		Name = "DetailName",
		TextSize = 18,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.new(0, 0, RENDER_SHARE, 4),
		Size = UDim2.new(1, 0, 0, NAME_HEIGHT),
		Text = SELECT_HINT,
		TextColor3 = colors.SubText,
		Parent = side,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 14, Parent = detailName })
	local detailIncome, detailIncomeLabel = UIKit.coinValue(side, 30, 30, colors.Gold)
	detailIncome.Name = "DetailIncome"
	detailIncome.AnchorPoint = Vector2.new(0.5, 0)
	detailIncome.Position = UDim2.new(0.5, 0, RENDER_SHARE, NAME_HEIGHT + 8)
	detailIncome.Visible = false
	local detailInfo = UIKit.label({
		Name = "DetailInfo",
		TextSize = 17,
		TextWrapped = true,
		TextColor3 = colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		RichText = true,
		Position = UDim2.new(0, 0, RENDER_SHARE, NAME_HEIGHT + 48),
		Size = UDim2.new(1, 0, 1 - RENDER_SHARE, -(NAME_HEIGHT + 48 + ACTIONS_HEIGHT + 4)),
		Text = "",
		Parent = side,
	})
	local actions = UIKit.create("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, ACTIONS_HEIGHT),
		Visible = false,
		Parent = side,
	})
	local toggles = UIKit.create("Frame", {
		Name = "Toggles",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, TOGGLE_HEIGHT),
		Parent = actions,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})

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
	function send(action: string, ...: any)
		local args = table.pack(...)
		task.spawn(function()
			local ok, result = pcall(function()
				return InventoryAction:InvokeServer(action, table.unpack(args, 1, args.n))
			end)
			if ok and type(result) == "table" and result.State then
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
	sellOneButton = UIKit.button({
		Name = "Sell",
		Text = "Sell",
		TextSize = 22,
		Size = UDim2.new(1, 0, 0, BIG_BUTTON_HEIGHT),
		Parent = actions,
	}, onSelected(function(group)
		Motion.markCoinSource(sellOneButton)
		send("Sell", group.Id, group.Mutation, 1, group.Size)
	end))
	-- Small square toggles: an icon when there is one, otherwise a short word.
	local function toggleButton(order: number, iconKey: string?, text: string, onClick: (group: any) -> ()): TextButton
		local instance = UIKit.button({
			Name = text,
			LayoutOrder = order,
			Text = "",
			TextSize = 16,
			Size = UDim2.fromOffset(if iconKey then TOGGLE_HEIGHT else 64, TOGGLE_HEIGHT),
			Parent = toggles,
		}, onSelected(onClick))
		local icon = if iconKey then Icons.image(instance, iconKey, 28) else nil
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
		else
			instance.Text = text
		end
		return instance
	end
	local lockButton = toggleButton(1, "Lock", "Lock", function(group)
		send("Lock", group.Id, group.Mutation, group.Locked < held(group), group.Size)
	end)
	local favButton = toggleButton(2, "Favorite", "Fav", function(group)
		send("Favorite", group.Id, group.Mutation, not group.Favorite, group.Size)
	end)
	local floatButton = toggleButton(3, nil, "Float", function(group)
		send("Float", group.Id, group.Mutation, not group.Floating, group.Size)
	end)
	local sellAllButton: TextButton
	sellAllButton = toggleButton(4, nil, "Sell all", function(group)
		Motion.markCoinSource(sellAllButton)
		send("Sell", group.Id, group.Mutation, "All", group.Size)
	end)
	sellAllButton.Size = UDim2.fromOffset(80, TOGGLE_HEIGHT)

	-- Toggles that are on light up gold; unusable ones go dim.
	local function styleToggle(instance: TextButton, on: boolean, usable: boolean?)
		local enabled = usable ~= false
		UIKit.skinButton(instance, if on then "Gold" else "Dark")
		instance.TextColor3 = if on then colors.Panel elseif enabled then colors.Text else colors.SubText
		Motion.setDisabled(instance, not enabled)
	end

	local function refreshDetail()
		local inPick = pickSlot ~= nil
		local group = selectedGroup()
		if inPick or not group then
			actions.Visible = false
			detailView.Visible = false
			detailCheck.Visible = false
			detailIncome.Visible = false
			detailName.Text = if inPick then `Pick a relic for pedestal {pickSlot}` else SELECT_HINT
			detailName.TextColor3 = if inPick then colors.Gold else colors.SubText
			detailInfo.Text = if inPick
				then "Tap a card to place it."
				elseif statusText ~= "" then escape(statusText)
				else ""
			sideStroke.Color = colors.Gold
			return
		end
		actions.Visible = true
		detailIncome.Visible = true
		local color = relicColor(group.Id)
		local sizeId = SizeConfig.normalize(group.Size)
		if detailView:GetAttribute("RelicId") ~= group.Id or detailView:GetAttribute("Size") ~= (sizeId or "") then
			RelicViewport.show(detailView, group.Id, sizeId)
		end
		detailView.Visible = true
		local placed = group.Placed or 0
		detailCheck.Visible = placed > 0
		sideStroke.Color = if sizeId == "Titanic" then colors.Gold elseif sizeId then Color3.fromRGB(160, 210, 255) else color
		detailName.Text = Odds.displayName(group.Id, group.Mutation, sizeId)
		detailName.TextColor3 = sideStroke.Color
		detailIncomeLabel.Text = `+{Format.rate(group.IncomePerSec)}`
		local relic = RelicConfig.ById[group.Id]
		local tier = relic and RarityConfig.Get(relic.Tier)
		local yours = RollMath.comboProbability(Odds.current(), group.Id, group.Mutation)
		-- One short line: rarity (size), how many, your odds.
		local parts = { if tier then tier.Name else "?" }
		if sizeId then
			table.insert(parts, `{SizeConfig.Label[sizeId]} x{SizeConfig.incomeMult(sizeId, relic and relic.Tier)}`)
		end
		table.insert(parts, `x{held(group)}`)
		table.insert(parts, Format.odds(yours))
		local lines = {}
		-- What the variant does (Dec 9, Denis: "what does x2 mean"), in its colour.
		local effect = MutationConfig.effectText(group.Mutation)
		local variant = group.Mutation and MutationConfig.ById[group.Mutation]
		if effect and variant then
			table.insert(lines, `<font color="{variant.Color}">{escape(effect)}</font>`)
		end
		table.insert(lines, table.concat(parts, "  ·  "))
		if placed > 0 then
			local where = if group.Count == 0
				then (if placed == 1 then "On your pedestal" else "All on your pedestals")
				else `{placed} on your pedestal{if placed == 1 then "" else "s"}`
			table.insert(lines, `<font color="#F0C268">{where}</font>`)
		end
		if statusText ~= "" then
			table.insert(lines, `<font color="#F0C268">{escape(statusText)}</font>`)
		end
		detailInfo.Text = table.concat(lines, "\n")

		local canSell = group.Sellable > 0
		sellOneButton.Text = if canSell
			then `Sell +{Format.number(group.SellValue)}`
			elseif group.Count == 0 and placed > 0 then "On pedestal"
			else "Kept"
		UIKit.skinButton(sellOneButton, if canSell then "Sell" else "Dark")
		sellOneButton.TextColor3 = if canSell then colors.Text else colors.SubText
		Motion.setDisabled(sellOneButton, not canSell)
		styleToggle(lockButton, group.Locked >= held(group))
		styleToggle(favButton, group.Favorite)
		-- Only a backpack copy can float.
		styleToggle(floatButton, group.Floating, group.Floating or group.Count > 0)
		sellAllButton.Visible = group.Sellable > 1
		styleToggle(sellAllButton, false, canSell)
		if canSell then
			UIKit.skinButton(sellAllButton, "Sell")
		end
	end

	local function onCardClicked(group: any)
		local slot = pickSlot
		if slot then
			ShrineAction:FireServer("DisplayGroup", slot, group.Id, group.Mutation, group.Size)
			endPick()
			return
		end
		selectedKey = groupKey(group)
		justSelected = selectedKey
		statusText = ""
		if state then
			render(state)
		end
	end

	-- Cards waiting for a render: [card] = group. Filled in as they scroll into view.
	local cards: { [Frame]: any } = {}
	local renderedAt = 0
	local function attachVisibleRenders()
		local top = grid.AbsolutePosition.Y
		local bottom = top + grid.AbsoluteSize.Y
		for card, group in cards do
			local y = card.AbsolutePosition.Y
			local slot = card:FindFirstChild("RenderSlot")
			if slot and y + card.AbsoluteSize.Y >= top - CELL.Y and y <= bottom + CELL.Y then
				local sizeId = SizeConfig.normalize(group.Size)
				local viewport = renders.Get(groupKey(group), group.Id, sizeId)
				viewport.Parent = slot
				cards[card] = nil
			end
		end
	end
	local function makeCard(index: number, group: any)
		local selected = pickSlot == nil and groupKey(group) == selectedKey
		local color = relicColor(group.Id)
		local sizeId = SizeConfig.normalize(group.Size)
		local strokeColor = if sizeId == "Titanic"
			then colors.Gold
			elseif sizeId
			then Color3.fromRGB(160, 210, 255)
			else color
		local cell = UIKit.slot(grid, "Cell", UDim2.new(), index)
		local card = UIKit.create("TextButton", {
			Name = "Card",
			Text = "",
			-- White so the gradient's colours show as they are (Card on Card multiplied to near-black).
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = cell,
		}, {
			UIKit.corner(10),
			UIKit.stroke(
				if selected then colors.Gold else strokeColor:Lerp(colors.Trim, 0.35),
				if selected then 2 else 1,
				if selected then 0 elseif sizeId then 0.25 else 0.55
			),
			UIKit.create("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, LACQUER_TOP:Lerp(strokeColor, CARD_TINT)),
					ColorSequenceKeypoint.new(0.55, LACQUER_TOP),
					ColorSequenceKeypoint.new(1, LACQUER_BOTTOM),
				}),
			}),
		})
		-- Gold inlay: a faint second line just inside the edge.
		UIKit.create("Frame", {
			Name = "Inlay",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.new(1, -6, 1, -6),
			Active = false,
			Parent = card,
		}, {
			UIKit.corner(8),
			UIKit.stroke(colors.Trim, 1, if selected then 0.55 else 0.82),
		})
		-- Rarity jewel tab on the top edge.
		UIKit.create("Frame", {
			Name = "Jewel",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(26, 3),
			BackgroundColor3 = strokeColor,
			BackgroundTransparency = 0.15,
			BorderSizePixel = 0,
			Active = false,
			Parent = card,
		}, { UIKit.corner(2) })
		UIKit.fill(card)
		Motion.button(card)
		card:SetAttribute("PopIn", true)
		if selected and groupKey(group) == justSelected then
			justSelected = nil
			Motion.punch(card, 2)
		end
		card.Activated:Connect(function()
			onCardClicked(group)
		end)
		UIKit.create("Frame", {
			Name = "RenderSlot",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 0, 70),
			Parent = card,
		})
		-- (Dec 5: a soft "pool of light" bar under the relic was removed; with the model floating above
		-- it, it read as an empty loading bar.)
		local nameLabel = UIKit.label({
			Name = "RelicName",
			Text = Odds.displayName(group.Id, group.Mutation, sizeId),
			TextSize = 15,
			-- Up to two lines at 12-15 px (Dec 5 review: one shrinking line made long names ~8 px,
			-- so every card had a different text size). Only very long names go below 15.
			TextScaled = true,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = strokeColor,
			Position = UDim2.fromOffset(3, 76),
			Size = UDim2.new(1, -6, 0, 32),
			Parent = card,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 12, Parent = nameLabel })
		UIKit.create("Frame", {
			Name = "Divider",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, -23),
			Size = UDim2.new(1, -18, 0, 1),
			BackgroundColor3 = colors.Trim,
			BackgroundTransparency = 0.8,
			BorderSizePixel = 0,
			Active = false,
			Parent = card,
		})
		-- Picking for a pedestal: the change in CE/sec if this relic goes there (Dec 9, first-10-minutes
		-- pass: "preview the income change before a swap"). A relic already on show stacks where it is.
		local incomeText, incomeColor = `+{Format.rate(group.IncomePerSec)}`, colors.Gold
		local target = nil
		if pickSlot and shrine and type(shrine.Slots) == "table" then
			for _, entry in shrine.Slots do
				if entry.Slot == pickSlot and entry.Owned then
					target = entry
				end
			end
		end
		if target and (group.Placed or 0) > 0 then
			-- Already on show: it stacks on its own pedestal instead (GPT 6.2 review: the base rate
			-- read as a gain here).
			incomeText, incomeColor = "Stacks", colors.SubText
		elseif target then
			local global = tonumber(shrine.IncomeMultiplier) or 1
			local delta = (group.IncomePerSec * (target.Multiplier or 1) - (target.IncomePerSec or 0)) * global
			incomeText = if delta >= 0 then `+{Format.rate(delta)}` else `-{Format.rate(-delta)}`
			incomeColor = if delta > 0 then colors.Jade else colors.SubText
		end
		UIKit.label({
			Name = "Income",
			Text = incomeText,
			TextSize = 16,
			TextColor3 = incomeColor,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.new(0, 5, 1, -19),
			Size = UDim2.new(0.6, 0, 0, 16),
			Parent = card,
		})
		UIKit.label({
			Name = "Count",
			Text = `x{held(group)}`,
			TextSize = 16,
			TextColor3 = colors.SubText,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -5, 1, -19),
			Size = UDim2.new(0.4, 0, 0, 16),
			Parent = card,
		})
		-- Dec 8 (Denis: mutations were "just dots"): a HUGE / TITANIC tag in the corner and a ribbon
		-- across the bottom of the render with the mutation and its income multiplier.
		local placedOnCard = (group.Placed or 0) > 0
		if placedOnCard then
			local check = checkBadge(card, 22)
			check.Position = UDim2.fromOffset(4, 4)
		end
		if sizeId then
			local tag = UIKit.label({
				Name = "SizeTag",
				Text = string.upper(sizeId),
				TextSize = 11,
				TextColor3 = colors.Panel,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0,
				BackgroundColor3 = if sizeId == "Titanic" then colors.Gold else Color3.fromRGB(160, 210, 255),
				AutomaticSize = Enum.AutomaticSize.X,
				Position = UDim2.fromOffset(if placedOnCard then 30 else 4, if placedOnCard then 7 else 4),
				Size = UDim2.fromOffset(0, 16),
				ZIndex = 3,
				Parent = card,
			})
			UIKit.create("UICorner", { CornerRadius = UDim.new(0, 6), Parent = tag })
			UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = tag })
		end
		local mutation = group.Mutation and MutationConfig.ById[group.Mutation]
		if mutation then
			local ribbon = UIKit.label({
				Name = "MutationRibbon",
				Text = `{string.upper(mutation.Name)} x{string.format("%g", mutation.IncomeMultiplier)}`,
				TextSize = 12,
				TextColor3 = colors.Panel,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0.08,
				BackgroundColor3 = UIKit.mutationColor(mutation.Id),
				Position = UDim2.fromOffset(6, 58),
				Size = UDim2.new(1, -12, 0, 16),
				ZIndex = 3,
				Parent = card,
			})
			UIKit.create("UICorner", { CornerRadius = UDim.new(0, 5), Parent = ribbon })
		end
		local right = 4
		local function corner(text: string, badgeColor: Color3, iconKey: string?)
			local image = if iconKey then Icons.image(card, iconKey, 22) else nil
			if image then
				image.AnchorPoint = Vector2.new(1, 0)
				image.Position = UDim2.new(1, -right + 1, 0, 3)
				image.ZIndex = 3
			else
				marker(card, text, badgeColor, Vector2.new(1, 0), UDim2.new(1, -right, 0, 4))
			end
			right += 22
		end
		if group.Floating then
			corner("F", colors.Accent)
		end
		if group.Locked > 0 then
			corner("L", colors.SubText, "Lock")
		end
		if group.Favorite then
			corner("*", colors.Red, "Favorite")
		end
		cards[card] = group
	end

	function render(newState: State)
		state = newState
		renderedAt = os.clock()
		renders.DetachAll()
		table.clear(cards)
		for _, child in grid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		newState.Groups = sorted(newState.Groups)
		-- Pick mode places a backpack copy, so groups that are all on pedestals are left out.
		local shown = newState.Groups
		if pickSlot ~= nil then
			shown = {}
			for _, group in newState.Groups do
				if group.Count > 0 then
					table.insert(shown, group)
				end
			end
		end
		local over = newState.Count - newState.Capacity
		local full = over >= 0
		-- The narrow count (Auto-equip pass) leaves out "FULL": the red colour and icon say it.
		countLabel.Text = `{if full and not hasAutoEquip() then "FULL " else ""}{newState.Count} / {newState.Capacity}{if over > 0
			then ` (+{over})`
			else ""}`
		countLabel.TextColor3 = if full then colors.Red else colors.Gold
		if fullIcon then
			fullIcon.Visible = full
			countPadding.PaddingLeft = UDim.new(0, if full then 24 else 0)
		end
		refreshSellAll()
		layoutFooter()
		if not selectedGroup() then
			selectedKey = nil
			-- Nothing picked: show the best relic (first card) instead of an empty pane (Dec 5
			-- review). A status message (e.g. what a sale earned) keeps the pane until the next tap.
			local first = newState.Groups[1]
			if first and statusText == "" and pickSlot == nil then
				selectedKey = groupKey(first)
			end
		end
		refreshDetail()
		emptyLabel.Visible = #shown == 0
		for index, group in shown do
			makeCard(index, group)
		end
	end

	local function load()
		task.spawn(function()
			local ok, result = pcall(function()
				return GetInventory:InvokeServer()
			end)
			if ok and type(result) == "table" and panel.Visible then
				render(result)
			end
		end)
	end

	local function setMode(slot: number?)
		pickSlot = slot
		countLabel.Visible = slot == nil
		equipBest.Visible = slot == nil
		autoSell.Visible = slot == nil
		autoEquip.Visible = slot == nil and hasAutoEquip()
		sellAll.Visible = slot == nil and currentTab == "Relics"
		sortButton.Visible = sellAll.Visible
		emptyPedestal.Visible = slot ~= nil
		backButton.Visible = slot ~= nil
		if slot then
			showTab("Relics")
		end
		refreshDetail()
	end

	-- Layout positions settle a frame after a rebuild, so pending renders are checked each frame.
	RunService.RenderStepped:Connect(function(dt)
		if not panel.Visible then
			return
		end
		if detailView.Visible then
			RelicViewport.spin(detailView, dt * 0.8)
		end
		if next(cards) ~= nil and relicsPage.Visible and os.clock() - renderedAt > LAYOUT_SETTLE_SECONDS then
			attachVisibleRenders()
		end
	end)

	-- New finds and pedestal changes alter the grid while it's open; refresh at most once per REFRESH_SECONDS.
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
		if panel.Visible then
			load()
		end
	end)

	return {
		Toggle = function()
			if UIKit.toggle(panel) then
				setMode(nil)
				load()
			end
		end,
		Pick = function(slot: number)
			setMode(slot)
			UIKit.show(panel)
			load()
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
				pickSlot = nil
			end
		end,
		GetState = function()
			return state
		end,
	}
end

return InventoryPanel
