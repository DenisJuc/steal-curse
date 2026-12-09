-- Gifts menu (Dec 9, Denis: "separate them", "make it a countdown"): two tabs.
--   Daily Login (LoginCalendar, ClaimLoginDay): days 1-6 as tiles plus a double-width gold day 7,
--   one CLAIM button under them, and when today's gift is taken a ticking countdown to the next
--   UTC midnight (the server's day: os.time() // 86400).
--   Playtime (PlaytimeService): today's play time and when it resets, then one tile per step with
--   its reward and a timer that turns into CLAIM!.
-- A tab with a gift ready carries a red dot; opening the menu jumps to a tab with a gift ready
-- (Daily first). The GIFTS button under SHOP counts down to the next playtime gift and shows a red
-- dot when any gift is ready; the BOUNTIES button next to it opens the bounties menu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local IconAssets = require(script.Parent.IconAssets)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local HudTile = require(script.Parent.HudTile)
local UIKit = require(script.Parent.UIKit)

local ClaimPlaytimeGift = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimPlaytimeGift") :: RemoteFunction
local ClaimLoginDay = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimLoginDay") :: RemoteFunction

local player = Players.LocalPlayer

local GiftPanel = {}

local SECONDS_PER_DAY = 86400
local COLUMNS = 4
local GAP = 10
local TILE_HEIGHT = 150
local HEADER_HEIGHT = 40
local FOOTER_HEIGHT = 50
local PANEL_SIZE = Vector2.new(620, 560)

-- Tile colours (top of the gradient) by state; the bottom is always the dark panel colour.
local STATE_TOP = {
	Ready = Color3.fromRGB(150, 104, 30),
	Claimed = Color3.fromRGB(30, 26, 38),
	Waiting = Color3.fromRGB(64, 40, 96),
}
local TILE_BOTTOM = Color3.fromRGB(16, 12, 24)
local SOFT_TEXT = Color3.fromRGB(230, 222, 240)

-- The tile's picture: the first potion, else Cursed Energy.
local function iconOf(gift: any): string
	for id in gift.Potions or {} do
		local item = ItemConfig.ById[id]
		if item then
			return `Potion{item.Effect}`
		end
	end
	return "CursedEnergy"
end

-- A few words for a tile: "Luck Potion", "5 min of CE", "2 potions + CE".
local function shortReward(gift: any): string
	local potions = 0
	local name = nil
	for id, count in gift.Potions or {} do
		potions += count
		local item = ItemConfig.ById[id]
		name = item and item.Name or id
	end
	if potions == 0 then
		return `{gift.CEMinutes} min of CE`
	elseif potions == 1 and not gift.CEMinutes then
		return name :: string
	elseif gift.CEMinutes then
		return `{potions} potion{if potions == 1 then "" else "s"} + CE`
	end
	return `{potions} potions`
end

-- Every part of a gift as an icon and a count, for the big day-7 tile.
local function rewardParts(gift: any): { { Icon: string, Text: string } }
	local parts = {}
	for _, item in ItemConfig.Items do
		local count = gift.Potions and gift.Potions[item.Id]
		if count then
			table.insert(parts, { Icon = `Potion{item.Effect}`, Text = `x{count}` })
		end
	end
	if gift.CEMinutes then
		table.insert(parts, { Icon = "CursedEnergy", Text = `{gift.CEMinutes}m CE` })
	end
	return parts
end

-- "05:12:33"
local function clock(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	return string.format("%02d:%02d:%02d", total // 3600, (total % 3600) // 60, total % 60)
end

-- A tile timer: "07:42" under an hour, "1:28:12" above.
local function timer(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	if total >= 3600 then
		return string.format("%d:%02d:%02d", total // 3600, (total % 3600) // 60, total % 60)
	end
	return string.format("%02d:%02d", total // 60, total % 60)
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function claimed(index: number): boolean
	local list = player:GetAttribute("PlaytimeClaimed")
	if type(list) ~= "string" then
		return false
	end
	for part in string.gmatch(list, "%d+") do
		if tonumber(part) == index then
			return true
		end
	end
	return false
end

-- Seconds until playtime gift `index` unlocks (<= 0 = ready); nil before the session starts.
local function secondsLeft(index: number): number?
	local start = player:GetAttribute("PlaytimeStart")
	if type(start) ~= "number" then
		return nil
	end
	return start + Config.PlaytimeGifts[index].Minutes * 60 - now()
end

-- Login gift: ready now, or seconds until it is. The server mirrors LoginReady every 15 s, so
-- the client counts down to the UTC midnight after the day it saw the gift taken and offers the
-- claim the moment that passes (the server checks the day itself). One second of margin keeps a
-- tap from landing just before the server's midnight.
local takenDay: number? = nil
local function loginState(): (boolean, number)
	if player:GetAttribute("LoginReady") == true then
		takenDay = nil
		return true, 0
	end
	if takenDay == nil then
		takenDay = now() // SECONDS_PER_DAY
	end
	local left = ((takenDay :: number) + 1) * SECONDS_PER_DAY - now()
	return left <= -1, left
end

-- A tile: rounded card with a vertical gradient and an outline, coloured by state later.
local function tile(parent: Instance, name: string, order: number?): (Frame, UIStroke)
	local card = UIKit.create("Frame", {
		Name = name,
		LayoutOrder = order or 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		Parent = parent,
	}, {
		UIKit.corner(14),
		-- Starts in the "Waiting" colours so a tile is never white before its first refresh.
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(STATE_TOP.Waiting, TILE_BOTTOM),
		}),
	})
	local stroke = UIKit.stroke(UIKit.Colors.Trim, 2.5, 0.2)
	stroke.Parent = card
	return card, stroke
end

-- Restyles a tile for its state (only when the state changes). `gold` keeps a gold outline.
local function paint(card: Frame, stroke: UIStroke, icons: { ImageLabel }, state: string, gold: boolean?)
	if card:GetAttribute("State") == state then
		return
	end
	card:SetAttribute("State", state)
	card:SetAttribute("Ready", state == "Ready")
	local gradient = card:FindFirstChildOfClass("UIGradient") :: UIGradient
	gradient.Color = ColorSequence.new(STATE_TOP[state], TILE_BOTTOM)
	stroke.Color = if state == "Ready" or gold then UIKit.Colors.Gold else UIKit.Colors.Trim
	stroke.Transparency = if state == "Claimed" then 0.7 else 0.1
	for _, icon in icons do
		icon.ImageTransparency = if state == "Claimed" then 0.65 else 0
	end
	if state == "Ready" then
		Motion.pop(card, 0, 0.8)
	end
end

local function title(parent: Instance, text: string, size: number, y: number): TextLabel
	return UIKit.label({
		Text = text,
		FontFace = UIKit.TitleFont,
		TextSize = size,
		TextColor3 = UIKit.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, size + 2),
		Parent = parent,
	})
end

-- The tick shown over a claimed day: a gold disc with a dark check, over the gift's picture.
local function checkMark(parent: Instance, y: number): Frame
	local disc = UIKit.create("Frame", {
		Name = "Claimed",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = UIKit.Colors.Gold,
		Visible = false,
		ZIndex = 3,
		Parent = parent,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.stroke(Color3.fromRGB(120, 78, 26), 2.5, 0).Parent = disc
	UIKit.label({
		Text = "\u{2713}",
		FontFace = UIKit.TitleFont,
		TextSize = 30,
		TextColor3 = UIKit.Colors.Panel,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = disc,
	})
	return disc
end

-- Red notification dot (the HudTile style), top right of `parent`.
local function dot(parent: GuiObject): Frame
	local badge = UIKit.create("Frame", {
		Name = "Ready",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = UIKit.Colors.Red,
		Visible = false,
		ZIndex = 5,
		Parent = parent,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.stroke(UIKit.Colors.Text, 2, 0).Parent = badge
	Motion.badge(badge)
	return badge
end

-- Header row: a small icon and a line of text, centred.
local function infoRow(parent: Instance, order: number, iconKey: string): TextLabel
	local row = UIKit.create("Frame", {
		Name = "Info",
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -10, 0, HEADER_HEIGHT),
		Parent = parent,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
		}),
	})
	local icon = Icons.image(row, iconKey, 28)
	if icon then
		icon.LayoutOrder = 1
	end
	return UIKit.label({
		LayoutOrder = 2,
		FontFace = UIKit.TitleFont,
		TextSize = 20,
		TextColor3 = UIKit.Colors.Gold,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 26),
		Parent = row,
	})
end

-- One cell of a 4-column grid (columns 1-4, `span` columns wide), GAP pixels apart.
local function cell(column: number, row: number, span: number?): (UDim2, UDim2)
	local width = span or 1
	local share = GAP * (COLUMNS - 1) / COLUMNS
	return UDim2.new((column - 1) / COLUMNS, (column - 1) * (GAP - share), 0, (row - 1) * (TILE_HEIGHT + GAP)),
		UDim2.new(width / COLUMNS, -share * width + GAP * (width - 1), 0, TILE_HEIGHT)
end

function GiftPanel.Start(
	screen: ScreenGui,
	onOpen: () -> (),
	onBounties: () -> ()
): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	local panel, content = UIKit.modal(screen, "GiftsMenu", "FREE GIFTS", colors.Gold, PANEL_SIZE, "Gift")

	-- skinButton "Gold" darkens the text and "Dark" doesn't undo it; only restyle on a change.
	local function skin(button: TextButton, kind: string)
		if button:GetAttribute("Skin") == kind then
			return
		end
		button:SetAttribute("Skin", kind)
		UIKit.skinButton(button, kind)
		if kind == "Dark" then
			button.TextColor3 = colors.Text
		end
	end

	local pages: { [string]: ScrollingFrame } = {}
	local currentTab = "Daily"
	local refreshAll: () -> ()
	local _, tabButtons, selectTab = UIKit.tabBar(content, {
		{ Id = "Daily", Text = "Daily Login" },
		{ Id = "Playtime", Text = "Playtime" },
	}, currentTab, function(id)
		currentTab = id
		for name, page in pages do
			page.Visible = name == id
		end
		refreshAll()
	end)
	local tabDots = { Daily = dot(tabButtons.Daily), Playtime = dot(tabButtons.Playtime) }
	for _, id in { "Daily", "Playtime" } do
		local page = UIKit.scrollList(content, 10)
		page.Name = `{id}Page`
		page.Position = UDim2.fromOffset(0, UIKit.TAB_HEIGHT + 10)
		page.Size = UDim2.new(1, 0, 1, -(UIKit.TAB_HEIGHT + 10))
		page.Visible = id == currentTab
		-- The tiles' outlines draw outside them; without this the left column's is clipped.
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 3), Parent = page })
		pages[id] = page
	end

	-- Daily Login ------------------------------------------------------------------------------
	local daily = pages.Daily
	local dayTitle = infoRow(daily, 1, "Gift")
	local dayGrid = UIKit.create("Frame", {
		Name = "Days",
		LayoutOrder = 2,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -10, 0, 2 * TILE_HEIGHT + GAP),
		Parent = daily,
	})
	local lastDay = #Config.LoginCalendar
	local dayTiles: { { Card: Frame, Stroke: UIStroke, Check: Frame, Icons: { ImageLabel }, Today: Frame } } = {}
	for day, gift in Config.LoginCalendar do
		local big = day == lastDay
		local card, stroke = tile(dayGrid, `Day{day}`)
		local column = if day <= COLUMNS then day else day - COLUMNS
		local position, size = cell(column, if day <= COLUMNS then 1 else 2, if big then 2 else 1)
		card.Position, card.Size = position, size
		Motion.shineLoop(card, 2.2, function()
			return card:GetAttribute("Ready") == true
		end)
		title(card, if big then `DAY {day}  \u{00B7}  BIG GIFT` else `DAY {day}`, 16, 6)
		local icons = {}
		if big then
			-- The big gift's contents side by side, each with its count.
			local row = UIKit.create("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 32),
				Size = UDim2.new(1, 0, 0, 78),
				Parent = card,
			}, {
				UIKit.create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 10),
				}),
			})
			for order, part in rewardParts(gift) do
				local slot = UIKit.create("Frame", {
					LayoutOrder = order,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(58, 78),
					Parent = row,
				})
				local icon = Icons.image(slot, part.Icon, 54)
				if icon then
					icon.AnchorPoint = Vector2.new(0.5, 0)
					icon.Position = UDim2.fromScale(0.5, 0)
					table.insert(icons, icon)
				end
				UIKit.label({
					Text = part.Text,
					FontFace = UIKit.TitleFont,
					TextSize = 16,
					TextColor3 = SOFT_TEXT,
					TextXAlignment = Enum.TextXAlignment.Center,
					TextStrokeTransparency = 0.4,
					Position = UDim2.fromOffset(-6, 56),
					Size = UDim2.new(1, 12, 0, 20),
					Parent = slot,
				})
			end
		else
			local icon = Icons.image(card, iconOf(gift), 56)
			if icon then
				icon.AnchorPoint = Vector2.new(0.5, 0)
				icon.Position = UDim2.new(0.5, 0, 0, 28)
				table.insert(icons, icon)
			end
			local reward = UIKit.label({
				Text = shortReward(gift),
				TextColor3 = SOFT_TEXT,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = true,
				TextScaled = true,
				Position = UDim2.fromOffset(6, 88),
				Size = UDim2.new(1, -12, 0, 30),
				Parent = card,
			})
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 11, Parent = reward })
		end
		-- "TODAY" pill along the bottom of the gift that can be claimed now.
		local today = UIKit.create("Frame", {
			Name = "Today",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.fromOffset(84, 22),
			BackgroundColor3 = colors.Gold,
			Visible = false,
			ZIndex = 2,
			Parent = card,
		}, { UIKit.corner(11) })
		UIKit.label({
			Text = "TODAY",
			FontFace = UIKit.TitleFont,
			TextSize = 14,
			TextColor3 = colors.Panel,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Parent = today,
		})
		local check = checkMark(card, if big then 64 else 56)
		table.insert(dayTiles, { Card = card, Stroke = stroke, Check = check, Icons = icons, Today = today })
	end
	-- The claim button, or the countdown to the next gift with a clock beside it.
	local footer = UIKit.create("Frame", {
		Name = "Footer",
		LayoutOrder = 3,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -10, 0, FOOTER_HEIGHT),
		Parent = daily,
	})
	local claimDay = UIKit.button({
		Name = "ClaimDay",
		Text = "",
		FontFace = UIKit.TitleFont,
		TextSize = 20,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(330, 46),
		Parent = footer,
	}, function()
		local ok, message = pcall(ClaimLoginDay.InvokeServer, ClaimLoginDay)
		local gotGift = ok and type(message) == "string" and string.find(message, "Gift", 1, true) == 1
		if gotGift then
			Sounds.Play("Collect")
		else
			Toasts.Show(if ok and type(message) == "string" then message else "Try again in a moment.")
		end
	end)
	UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 30), Parent = claimDay })
	local claimIcon = Icons.image(claimDay, "Clock", 30)
	if claimIcon then
		claimIcon.AnchorPoint = Vector2.new(0, 0.5)
		claimIcon.Position = UDim2.new(0, -18, 0.5, 0)
	end

	local function refreshDaily()
		local nextDay = player:GetAttribute("LoginNext")
		local upcoming = if type(nextDay) == "number" then nextDay else 1
		local ready, left = loginState()
		-- Days already taken this cycle: everything before the next one (all 7 right after day 7
		-- is claimed today).
		local taken = if not ready and upcoming == 1 then #dayTiles else upcoming - 1
		for day, entry in dayTiles do
			local state = if day <= taken then "Claimed" elseif day == upcoming and ready then "Ready" else "Waiting"
			paint(entry.Card, entry.Stroke, entry.Icons, state, day == lastDay)
			entry.Check.Visible = state == "Claimed"
			entry.Today.Visible = state == "Ready"
		end
		dayTitle.Text = `DAY {math.min(if ready then upcoming else taken, #dayTiles)} OF {#dayTiles}`
		if ready then
			claimDay.Text = `CLAIM DAY {upcoming}!`
			skin(claimDay, "Gold")
			if claimIcon then
				claimIcon.Image = IconAssets.Color.Gift or claimIcon.Image
			end
		else
			claimDay.Text = `Next gift in {clock(left)}`
			skin(claimDay, "Dark")
			if claimIcon then
				claimIcon.Image = IconAssets.Color.Clock or claimIcon.Image
			end
		end
		Motion.setDisabled(claimDay, not ready)
	end

	-- Playtime ---------------------------------------------------------------------------------
	local playtime = pages.Playtime
	local playInfo = infoRow(playtime, 1, "Clock")
	local grid = UIKit.create("Frame", {
		Name = "Gifts",
		LayoutOrder = 2,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -10, 0, math.ceil(#Config.PlaytimeGifts / COLUMNS) * (TILE_HEIGHT + GAP)),
		Parent = playtime,
	})
	local rows: { { Button: TextButton, Index: number, Card: Frame, Stroke: UIStroke, Icons: { ImageLabel } } } = {}
	for index, gift in Config.PlaytimeGifts do
		local card, stroke = tile(grid, `Gift{index}`, index)
		card.Position, card.Size = cell((index - 1) % COLUMNS + 1, (index - 1) // COLUMNS + 1)
		Motion.shineLoop(card, 2.2, function()
			return card:GetAttribute("Ready") == true
		end)
		title(card, if gift.Minutes <= 0 then "FREE" else `{gift.Minutes} MIN`, 16, 6)
		local icons = {}
		local icon = Icons.image(card, iconOf(gift), 52)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.new(0.5, 0, 0, 26)
			table.insert(icons, icon)
		end
		local label = UIKit.label({
			Text = shortReward(gift),
			TextColor3 = SOFT_TEXT,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			TextScaled = true,
			Position = UDim2.fromOffset(4, 80),
			Size = UDim2.new(1, -8, 0, 26),
			Parent = card,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 11, Parent = label })
		local button = UIKit.button({
			Text = "",
			FontFace = UIKit.TitleFont,
			TextSize = 17,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -14, 0, 32),
			ZIndex = 3,
			Parent = card,
		}, function()
			local ok, message = pcall(ClaimPlaytimeGift.InvokeServer, ClaimPlaytimeGift, index)
			local gotGift = ok and type(message) == "string" and string.find(message, "Gift", 1, true) == 1
			-- A claim plays its sound and flash; only problems get a toast.
			if gotGift then
				Sounds.Play("Collect")
				Motion.flash(card, colors.Gold, 0.2)
			else
				Toasts.Show(if ok and type(message) == "string" then message else "Try again in a moment.")
			end
		end)
		table.insert(rows, { Button = button, Index = index, Card = card, Stroke = stroke, Icons = icons })
	end

	local function refreshPlaytime()
		local start = player:GetAttribute("PlaytimeStart")
		local resets = (now() // SECONDS_PER_DAY + 1) * SECONDS_PER_DAY - now()
		local played = if type(start) == "number" then Format.duration(now() - start) else "..."
		playInfo.Text = `Played today: {played}  \u{00B7}  Resets in {Format.duration(resets)}`
		for _, row in rows do
			local left = secondsLeft(row.Index)
			local state = if claimed(row.Index) then "Claimed" elseif left and left <= 0 then "Ready" else "Waiting"
			if state == "Claimed" then
				row.Button.Text = "\u{2713} Claimed"
				skin(row.Button, "Dark")
			elseif state == "Ready" then
				row.Button.Text = "CLAIM!"
				skin(row.Button, "Gold")
			else
				row.Button.Text = if left then timer(left) else "..."
				skin(row.Button, "Dark")
			end
			paint(row.Card, row.Stroke, row.Icons, state)
		end
	end

	refreshAll = function()
		refreshDaily()
		refreshPlaytime()
	end

	-- HUD tiles under SHOP: Gifts (timer chip until one is ready) and Bounties (its own menu).
	local giftTile = HudTile.make(screen, "GiftButton", 2, "Gifts", "Gift", onOpen)
	local bountyTile = HudTile.make(screen, "BountyButton", 3, "Bounties", "Journal", onBounties)

	-- Playtime gifts ready now and seconds to the next one (math.huge when none is left today).
	local function playtimeStatus(): (number, number)
		local ready, nextLeft = 0, math.huge
		for index in Config.PlaytimeGifts do
			local left = secondsLeft(index)
			if left and not claimed(index) then
				if left <= 0 then
					ready += 1
				else
					nextLeft = math.min(nextLeft, left)
				end
			end
		end
		return ready, nextLeft
	end

	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		local playReady, nextLeft = playtimeStatus()
		local loginReady = loginState()
		tabDots.Daily.Visible = loginReady
		tabDots.Playtime.Visible = playReady > 0
		HudTile.setReady(giftTile, loginReady or playReady > 0)
		HudTile.setReady(bountyTile, (player:GetAttribute("BountiesReady") or 0) > 0)
		giftTile.Chip.Visible = playReady == 0 and not loginReady and nextLeft < math.huge
		giftTile.Chip.Text = if nextLeft < math.huge then Format.duration(math.ceil(nextLeft)) else ""
		if panel.Visible then
			refreshAll()
		end
	end)
	-- A new claim (or the server's day change) restarts the countdown from the day it was seen.
	player:GetAttributeChangedSignal("LoginReady"):Connect(function()
		takenDay = nil
		refreshDaily()
	end)
	player:GetAttributeChangedSignal("LoginNext"):Connect(refreshDaily)
	-- Opening the menu lands on a tab with a gift ready (Daily first) and fills it at once.
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if not panel.Visible then
			return
		end
		local loginReady = loginState()
		local playReady = playtimeStatus()
		local want = if loginReady then "Daily" elseif playReady > 0 then "Playtime" else currentTab
		if want ~= currentTab then
			currentTab = want
			selectTab(want)
			for name, page in pages do
				page.Visible = name == want
			end
		end
		refreshAll()
	end)
	refreshAll()

	return {
		Toggle = function()
			UIKit.toggle(panel)
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return GiftPanel
