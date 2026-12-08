-- Gifts menu. Top: the 7-day login calendar (Dec 8; LoginCalendar, ClaimLoginDay): seven day tiles,
-- today's glows gold with one CLAIM button under the row. Below: playtime gifts.
-- Playtime gifts (PlaytimeService): a GIFTS button under SHOP counts down to the next gift and
-- shows a red dot when one is ready (or a bounty can be claimed); the menu lists every step with its
-- reward and a Claim button, plus a Bounties button so bounties can be claimed from anywhere.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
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

local COLUMNS = 4
local TILE_HEIGHT = 160
-- Login calendar block: title, the row of 7 day tiles, the claim button.
local DAY_TILE_HEIGHT = 104
local CALENDAR_HEIGHT = 24 + DAY_TILE_HEIGHT + 8 + 40 + 10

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

-- A few words for a tile: "Luck Potion", "5 min CE", "2 potions + CE".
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

-- Seconds until gift `index` unlocks (<= 0 = ready); nil before the session starts.
local function secondsLeft(index: number): number?
	local start = player:GetAttribute("PlaytimeStart")
	if type(start) ~= "number" then
		return nil
	end
	return start + Config.PlaytimeGifts[index].Minutes * 60 - workspace:GetServerTimeNow()
end

function GiftPanel.Start(
	screen: ScreenGui,
	onOpen: () -> (),
	onBounties: () -> ()
): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	-- Sized to the grid (Dec 5: a fixed 520 px left ~150 px empty under the two rows), with the gift
	-- icon in the header like the other menus.
	local gridRows = math.ceil(#Config.PlaytimeGifts / COLUMNS)
	local panel, content = UIKit.modal(
		screen,
		"GiftsMenu",
		"FREE GIFTS",
		colors.Gold,
		Vector2.new(560, 70 + CALENDAR_HEIGHT + gridRows * (TILE_HEIGHT + 10)),
		"Gift"
	)
	local list = UIKit.scrollList(content, 8)

	local rows: { { Button: TextButton, Index: number, Card: Frame, Stroke: UIStroke, Icon: ImageLabel? } } = {}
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

	-- Login calendar: DAY 1..7 tiles (claimed = dim with a check, next = gold when ready).
	local calendar = UIKit.create("Frame", {
		Name = "LoginCalendar",
		LayoutOrder = 0,
		Size = UDim2.new(1, -10, 0, CALENDAR_HEIGHT - 10),
		BackgroundTransparency = 1,
		Parent = list,
	})
	local calendarTitle = UIKit.label({
		Text = "DAILY LOGIN",
		FontFace = UIKit.TitleFont,
		TextSize = 18,
		TextColor3 = colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 22),
		Parent = calendar,
	})
	local dayRow = UIKit.create("Frame", {
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, DAY_TILE_HEIGHT),
		BackgroundTransparency = 1,
		Parent = calendar,
	}, {
		UIKit.create("UIGridLayout", {
			CellSize = UDim2.new(1 / 7, -6, 0, DAY_TILE_HEIGHT),
			CellPadding = UDim2.fromOffset(6, 0),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local dayTiles: { { Card: Frame, Stroke: UIStroke, Check: TextLabel, Icon: ImageLabel? } } = {}
	for day, gift in Config.LoginCalendar do
		local big = day == #Config.LoginCalendar
		local card = UIKit.create("Frame", {
			Name = `Day{day}`,
			LayoutOrder = day,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = dayRow,
		}, {
			UIKit.corner(10),
			UIKit.create("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(Color3.fromRGB(64, 40, 96), Color3.fromRGB(16, 12, 24)),
			}),
		})
		local stroke = UIKit.stroke(if big then colors.Gold else colors.Trim, if big then 2.5 else 1.5, 0.2)
		stroke.Parent = card
		UIKit.label({
			Text = `DAY {day}`,
			FontFace = UIKit.TitleFont,
			TextSize = 13,
			TextColor3 = colors.Gold,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 4),
			Size = UDim2.new(1, 0, 0, 16),
			Parent = card,
		})
		local icon = Icons.image(card, if big then "Gift" else iconOf(gift), if big then 44 else 36)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.new(0.5, 0, 0, if big then 20 else 24)
		end
		local reward = UIKit.label({
			Text = if big then "Big gift" else shortReward(gift),
			TextSize = 11,
			TextWrapped = true,
			TextScaled = true,
			TextColor3 = Color3.fromRGB(230, 222, 240),
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(3, 66),
			Size = UDim2.new(1, -6, 0, 30),
			Parent = card,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 9, Parent = reward })
		local check = UIKit.label({
			Text = "\u{2713}",
			FontFace = UIKit.TitleFont,
			TextSize = 34,
			TextColor3 = colors.Gold,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
			Visible = false,
			Parent = card,
		})
		table.insert(dayTiles, { Card = card, Stroke = stroke, Check = check, Icon = icon })
	end
	local claimDay = UIKit.button({
		Text = "",
		FontFace = UIKit.TitleFont,
		TextSize = 18,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24 + DAY_TILE_HEIGHT + 8),
		Size = UDim2.fromOffset(240, 40),
		Parent = calendar,
	}, function()
		local ok, message = pcall(ClaimLoginDay.InvokeServer, ClaimLoginDay)
		local gotGift = ok and type(message) == "string" and string.find(message, "Gift", 1, true) == 1
		if gotGift then
			Sounds.Play("Collect")
		else
			Toasts.Show(if ok and type(message) == "string" then message else "Try again in a moment.")
		end
	end)
	local function refreshCalendar()
		local nextDay = player:GetAttribute("LoginNext")
		local ready = player:GetAttribute("LoginReady") == true
		local upcoming = if type(nextDay) == "number" then nextDay else 1
		-- Days already taken this cycle: everything before the next one (all 7 right after day 7
		-- is claimed today).
		local taken = if not ready and upcoming == 1 then #dayTiles else upcoming - 1
		for day, tile in dayTiles do
			local state = if day <= taken then "Claimed" elseif day == upcoming and ready then "Ready" else "Waiting"
			if tile.Card:GetAttribute("State") == state then
				continue
			end
			tile.Card:SetAttribute("State", state)
			local top = if state == "Ready"
				then Color3.fromRGB(150, 104, 30)
				elseif state == "Claimed" then Color3.fromRGB(30, 26, 38)
				else Color3.fromRGB(64, 40, 96)
			local gradient = tile.Card:FindFirstChildOfClass("UIGradient") :: UIGradient
			gradient.Color = ColorSequence.new(top, Color3.fromRGB(16, 12, 24))
			tile.Stroke.Color = if state == "Ready" or day == #dayTiles then colors.Gold else colors.Trim
			tile.Stroke.Transparency = if state == "Claimed" then 0.7 else 0.1
			tile.Check.Visible = state == "Claimed"
			if tile.Icon then
				tile.Icon.ImageTransparency = if state == "Claimed" then 0.7 else 0
			end
			if state == "Ready" then
				Motion.pop(tile.Card, 0, 0.8)
			end
		end
		calendarTitle.Text = `DAILY LOGIN  \u{00B7}  DAY {math.min(if ready then upcoming else taken, #dayTiles)} OF {#dayTiles}`
		if ready then
			claimDay.Text = `CLAIM DAY {upcoming}!`
			skin(claimDay, "Gold")
		else
			claimDay.Text = "Next gift tomorrow"
			skin(claimDay, "Dark")
		end
		Motion.setDisabled(claimDay, not ready)
	end
	player:GetAttributeChangedSignal("LoginNext"):Connect(refreshCalendar)
	player:GetAttributeChangedSignal("LoginReady"):Connect(refreshCalendar)
	-- Gifts as a grid of glowing tiles: big icon, short reward, a timer that turns into CLAIM!.
	local grid = UIKit.create("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, -10, 0, math.ceil(#Config.PlaytimeGifts / COLUMNS) * (TILE_HEIGHT + 10)),
		BackgroundTransparency = 1,
		Parent = list,
	}, {
		UIKit.create("UIGridLayout", {
			CellSize = UDim2.new(1 / COLUMNS, -8, 0, TILE_HEIGHT),
			CellPadding = UDim2.fromOffset(10, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, gift in Config.PlaytimeGifts do
		local card = UIKit.create("Frame", {
			Name = `Gift{index}`,
			LayoutOrder = index,
			BackgroundColor3 = Color3.new(1, 1, 1),
			ClipsDescendants = true,
			Parent = grid,
		}, {
			UIKit.corner(14),
			-- Starts in the "Waiting" colours so a tile is never white before its first refresh.
			UIKit.create("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(Color3.fromRGB(64, 40, 96), Color3.fromRGB(16, 12, 24)),
			}),
		})
		local stroke = UIKit.stroke(colors.Trim, 2.5, 0.2)
		stroke.Parent = card
		Motion.shineLoop(card, 2.2, function()
			return card:GetAttribute("Ready") == true
		end)
		UIKit.label({
			Text = if gift.Minutes <= 0 then "FREE" else `{gift.Minutes} MIN`,
			FontFace = UIKit.TitleFont,
			TextSize = 16,
			TextColor3 = colors.Gold,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 6),
			Size = UDim2.new(1, 0, 0, 18),
			Parent = card,
		})
		local icon = Icons.image(card, iconOf(gift), 56)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.new(0.5, 0, 0, 26)
		end
		local label = UIKit.label({
			Text = shortReward(gift),
			TextSize = 13,
			TextColor3 = Color3.fromRGB(230, 222, 240),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			Position = UDim2.fromOffset(4, 84),
			Size = UDim2.new(1, -8, 0, 30),
			Parent = card,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 11, Parent = label })
		label.TextScaled = true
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
			if not gotGift then
				Toasts.Show(if ok and type(message) == "string" then message else "Try again in a moment.")
			end
			if gotGift then
				Sounds.Play("Collect")
				Motion.flash(card, colors.Gold, 0.2)
			end
		end)
		table.insert(rows, { Button = button, Index = index, Card = card, Stroke = stroke, Icon = icon })
	end

	-- HUD tiles under SHOP: Gifts (timer chip until one is ready) and Bounties (its own menu).
	local giftTile = HudTile.make(screen, "GiftButton", 2, "Gifts", "Gift", onOpen)
	local bountyTile = HudTile.make(screen, "BountyButton", 3, "Bounties", "Journal", onBounties)

	local function refreshRows()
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
				row.Button.Text = if left then Format.duration(math.ceil(left)) else "..."
				skin(row.Button, "Dark")
			end
			if row.Card:GetAttribute("State") ~= state then
				row.Card:SetAttribute("State", state)
				row.Card:SetAttribute("Ready", state == "Ready")
				local top = if state == "Ready"
					then Color3.fromRGB(150, 104, 30)
					elseif state == "Claimed" then Color3.fromRGB(30, 26, 38)
					else Color3.fromRGB(64, 40, 96)
				local gradient = row.Card:FindFirstChildOfClass("UIGradient") :: UIGradient
				gradient.Color = ColorSequence.new(top, Color3.fromRGB(16, 12, 24))
				row.Stroke.Color = if state == "Ready" then colors.Gold else colors.Trim
				row.Stroke.Transparency = if state == "Claimed" then 0.7 else 0.1
				if row.Icon then
					row.Icon.ImageTransparency = if state == "Claimed" then 0.6 else 0
				end
				if state == "Ready" then
					Motion.pop(row.Card, 0, 0.8)
				end
			end
		end
	end

	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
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
		local bountyReady = (player:GetAttribute("BountiesReady") or 0) > 0
		if player:GetAttribute("LoginReady") == true then
			ready += 1
		end
		HudTile.setReady(giftTile, ready > 0)
		HudTile.setReady(bountyTile, bountyReady)
		giftTile.Chip.Visible = ready == 0 and nextLeft < math.huge
		giftTile.Chip.Text = if nextLeft < math.huge then Format.duration(math.ceil(nextLeft)) else ""
		if panel.Visible then
			refreshRows()
		end
	end)
	-- Fill the tiles the moment the panel opens, not up to half a second later.
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.Visible then
			refreshRows()
		end
	end)
	refreshRows()
	refreshCalendar()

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
