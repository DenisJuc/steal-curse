-- Gifts menu (Dec 9, Denis: "separate them", "make it a countdown"): two tabs.
--   Daily Login (LoginCalendar, ClaimLoginDay): days 1-6 as tiles plus a double-width gold day 7,
--   one CLAIM button under them, and when today's gift is taken a ticking countdown to the next
--   UTC midnight (the server's day: os.time() // 86400).
--   Playtime (PlaytimeService): today's play time and when it resets, then one tile per step with
--   its reward and a timer that turns into CLAIM!.
-- Rewards (GiftRewards): potions and CE show their icon; a Fortune Slip its own (ItemConfig.Slips,
-- already lifted by your Rebirths); a Mystery gift is the gift box with a "?" and its odds
-- underneath (icon + %); a lantern is drawn in its colour. Extra rewards sit as small icons beside
-- the picture. Day 7 shows the Sunlit relic (Config.LoginRelic) until it has been given.
-- A claim pops the gift chest with what came out (RewardPop); a Fortune Slip then gets its own show
-- (SlipUse.Offer: use it now or keep it in the Backpack).
-- A tab with a gift ready carries a red dot; opening the menu jumps to a tab with a gift ready
-- (Daily first). The GIFTS button under SHOP counts down to the next playtime gift and shows a red
-- dot when any gift is ready; the BOUNTIES button next to it opens the bounties menu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local GiftRewards = require(ReplicatedStorage.Shared.GiftRewards)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local IconAssets = require(script.Parent.IconAssets)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local RelicViewport = require(script.Parent.RelicViewport)
local RewardPop = require(script.Parent.RewardPop)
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

-- Tile colours by state, top and bottom of the gradient (Dec 9 cohesion pass: bright cards, gold
-- when ready to claim, greyed once claimed).
-- (Dec 10 theme: waiting and claimed days are theme cards, a ready one is rich amber.)
local STATE_TOP = {
	Ready = Color3.fromRGB(236, 186, 84),
	Claimed = UIKit.Bright.BodyLow,
	Waiting = UIKit.Bright.Inset,
}
local STATE_BOTTOM = {
	Ready = Color3.fromRGB(194, 122, 28),
	Claimed = UIKit.Bright.BodyLow,
	Waiting = UIKit.Bright.InsetLow,
}
local SOFT_TEXT = Color3.fromRGB(230, 222, 240)


-- What a picture shows: an icon image (Slip: it is the Fortune Slip of that tier), the mystery box or
-- a lantern.
type Art = { Icon: string?, Slip: string?, Mystery: boolean?, Lantern: string? }
type Part = { Art: Art, Text: string, Count: number? }

local function tierColor(tierId: string): Color3
	local tier = RarityConfig.Get(tierId)
	return if tier then Color3.fromHex(tier.Color) else UIKit.Colors.Gold
end

local function tierName(tierId: string): string
	local tier = RarityConfig.Get(tierId)
	return if tier then tier.Name else tierId
end

local lanterns: { [string]: { Name: string, Color: { number } } } = {}
for _, lantern in Config.Lanterns.List do
	lanterns[lantern.Id] = lantern
end

-- The tier a Fortune Slip really rolls at for you: Rebirths lift its floor (Config.SlipFloors).
local TIER_IDS = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end
local function slipTier(tier: string): string
	return GiftRewards.slipTier(tier, player:GetAttribute("Rebirths") or 0, Config.SlipFloors, TIER_IDS)
end

local function slipName(tier: string): string
	local slip = ItemConfig.SlipByTier[tier]
	return if slip then slip.Name else `{tierName(tier)} Slip`
end

local function slipArt(tier: string): Art
	local slip = ItemConfig.SlipByTier[tier]
	return { Icon = if slip then slip.Icon else "SlipRare", Slip = tier }
end

local function sameArt(a: Art, b: Art): boolean
	return a.Icon == b.Icon and a.Slip == b.Slip and a.Mystery == b.Mystery and a.Lantern == b.Lantern
end

-- The tile's main picture: a cosmetic, the mystery box, a Fortune Slip, a potion, else CE.
local function artOf(gift: any): Art
	if gift.Lantern then
		return { Lantern = gift.Lantern }
	elseif gift.Mystery then
		return { Mystery = true }
	elseif gift.Slip then
		return slipArt(slipTier(gift.Slip))
	end
	for _, item in ItemConfig.Items do
		if gift.Potions and gift.Potions[item.Id] then
			return { Icon = `Potion{item.Effect}` }
		end
	end
	return { Icon = "CursedEnergy" }
end

-- Every part of a gift as a picture and a short count, potions first, the Fortune Slip last.
local function partsOf(gift: any): { Part }
	local parts: { Part } = {}
	for _, item in ItemConfig.Items do
		local count = gift.Potions and gift.Potions[item.Id]
		if count then
			table.insert(parts, { Art = { Icon = `Potion{item.Effect}` }, Text = `x{count}`, Count = count })
		end
	end
	if gift.CEMinutes then
		table.insert(parts, { Art = { Icon = "CursedEnergy" }, Text = `{gift.CEMinutes}m CE` })
	end
	if gift.Mystery then
		table.insert(parts, { Art = { Mystery = true }, Text = "Mystery" })
	end
	if gift.Lantern then
		table.insert(parts, { Art = { Lantern = gift.Lantern }, Text = "Lantern" })
	end
	if gift.Title then
		table.insert(parts, { Art = { Icon = "Crown" }, Text = "Title" })
	end
	if gift.Slip then
		local tier = slipTier(gift.Slip)
		table.insert(parts, { Art = slipArt(tier), Text = slipName(tier) })
	end
	return parts
end

-- A few words for a tile (rich text): "Luck Potion", "Rare Slip", "Night Owl title + lantern".
local function shortReward(gift: any): string
	if gift.Title then
		return `{gift.Title} title{if gift.Lantern then " + lantern" else ""}`
	elseif gift.Lantern then
		local lantern = lanterns[gift.Lantern]
		return `{if lantern then lantern.Name else gift.Lantern} lantern`
	elseif gift.Mystery then
		return "Mystery gift"
	elseif gift.Slip then
		local tier = slipTier(gift.Slip)
		return `<font color="#{tierColor(tier):ToHex()}">{slipName(tier)}</font>`
	end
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

local function piece(parent: Instance, props: { [string]: any }, corner: number?): Frame
	props.BorderSizePixel = 0
	props.Parent = parent
	return UIKit.create("Frame", props, {
		UIKit.create("UICorner", { CornerRadius = if corner then UDim.new(corner, 0) else UDim.new(0, 3) }),
	})
end

-- The mystery gift: the gift box with a violet "?" badge.
local function drawMystery(parent: GuiObject)
	local gift = IconAssets.Color.Gift
	if gift and gift ~= "" then
		UIKit.create("ImageLabel", {
			Image = gift,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromScale(0.86, 0.86),
			Parent = parent,
		})
	end
	local badge = piece(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.72, 0.68),
		Size = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(84, 50, 130),
	}, 1)
	UIKit.create("UIStroke", { Color = UIKit.Colors.Gold, Thickness = 2, Parent = badge })
	UIKit.label({
		Text = "?",
		FontFace = UIKit.TitleFont,
		TextScaled = true,
		TextColor3 = UIKit.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromScale(0.1, 0.08),
		Size = UDim2.fromScale(0.8, 0.84),
		Parent = badge,
	})
end

-- A paper lantern in its colour (there is no lantern image yet), with a soft glow behind it.
local function drawLantern(parent: GuiObject, lanternId: string)
	local entry = lanterns[lanternId]
	local color = if entry then Color3.fromRGB(table.unpack(entry.Color)) else UIKit.Colors.Gold
	local glow = piece(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromScale(0.9, 0.9),
		BackgroundColor3 = color,
		BackgroundTransparency = 0.8,
	}, 1)
	glow.ZIndex = 1
	piece(parent, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.02),
		Size = UDim2.fromScale(0.04, 0.16),
		BackgroundColor3 = Color3.fromRGB(60, 36, 30),
	}, 0)
	local body = piece(parent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromScale(0.52, 0.62),
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, 0.45)
	UIKit.create("UIGradient", {
		Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color:Lerp(Color3.fromRGB(200, 120, 40), 0.6)),
		Rotation = 90,
		Parent = body,
	})
	for _, y in { 0.24, 0.88 } do
		piece(parent, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.fromScale(0.36, 0.08),
			BackgroundColor3 = Color3.fromRGB(60, 36, 30),
		})
	end
end

-- A picture in a `size` px box: a CanvasGroup, so a claimed tile fades it whole.
local function picture(parent: Instance, art: Art, size: number): CanvasGroup
	local group = UIKit.create("CanvasGroup", {
		Name = "Picture",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Parent = parent,
	})
	if art.Mystery then
		drawMystery(group)
	elseif art.Lantern then
		drawLantern(group, art.Lantern)
	else
		local id = art.Icon and IconAssets.Color[art.Icon]
		if id and id ~= "" then
			UIKit.create("ImageLabel", {
				Image = id,
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.fromScale(1, 1),
				Parent = group,
			})
		end
	end
	return group
end

-- A mystery pool's odds under its picture: two rows of icon + chance ("60%"), slips in their
-- rarity colour. Returns the pictures (for fading).
local function oddsRows(parent: Instance, poolId: string, y: number): { GuiObject }
	local pool = (Config.MysteryGifts :: any)[poolId] or {}
	local holder = UIKit.create("Frame", {
		Name = "Odds",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, y),
		Size = UDim2.new(1, -8, 0, 36),
		Parent = parent,
	}, {
		UIKit.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(40, 17),
			CellPadding = UDim2.fromOffset(2, 2),
			FillDirectionMaxCells = 3,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local pictures = {}
	-- Rebirths can make two slips of the pool the same one: they share a chip.
	local groups: { GiftRewards.OddsGroup } = {}
	local slips: { [string]: GiftRewards.OddsGroup } = {}
	for _, group in GiftRewards.odds(pool) do
		local shown = table.clone(group)
		if shown.Kind == "Slip" and shown.Tier then
			shown.Tier = slipTier(shown.Tier)
			local same = slips[shown.Tier]
			if same then
				same.Chance += shown.Chance
				continue
			end
			slips[shown.Tier] = shown
		end
		table.insert(groups, shown)
	end
	for order, group in groups do
		local item = group.Item and ItemConfig.ById[group.Item]
		local tier = group.Tier
		local art: Art = if group.Kind == "Slip" and tier
			then slipArt(tier)
			elseif group.Kind == "CE" then { Icon = "CursedEnergy" }
			elseif item then { Icon = `Potion{item.Effect}` }
			else { Icon = "Gift" }
		local chip = UIKit.create("Frame", { LayoutOrder = order, BackgroundTransparency = 1, Parent = holder })
		local icon = picture(chip, art, 16)
		table.insert(pictures, icon)
		UIKit.label({
			Text = GiftRewards.percent(group.Chance),
			FontFace = UIKit.TitleFont,
			-- Shrinks to fit: "20%" at 13 spilled past its 23px slot (Dec 9 audit). The 14px box
			-- caps short ones ("1%") near the old size.
			TextScaled = true,
			TextColor3 = if tier then tierColor(tier) else SOFT_TEXT,
			TextStrokeTransparency = 0.5,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 17, 0.5, 0),
			Size = UDim2.new(1, -17, 0, 14),
			Parent = chip,
		})
	end
	return pictures
end

-- The gift as a claim pays it now: a lantern or title the player already has is left out (the
-- 120-minute gift claimed on a later day pays only its potions).
local function shownGift(gift: any): any
	if not gift.Lantern and not gift.Title then
		return gift
	end
	local shown = table.clone(gift)
	local ownedLanterns = string.split(tostring(player:GetAttribute("LanternsOwned") or ""), ",")
	local titles = string.split(tostring(player:GetAttribute("TitlesEarned") or ""), "\n")
	if gift.Lantern and table.find(ownedLanterns, gift.Lantern) then
		shown.Lantern = nil
	end
	if gift.Title and table.find(titles, gift.Title) then
		shown.Title = nil
	end
	return shown
end

-- A tile's picture at (centre, y) plus its extra rewards as small icons on both sides (left,
-- right, left, right). A mystery gift gets a smaller picture and its odds below. Returns the
-- pictures (for fading) and the y just below what it drew.
local function tileArt(card: Frame, gift: any, y: number, size: number): ({ GuiObject }, number)
	local main = artOf(gift)
	local pictures: { GuiObject } = {}
	local mainSize = if main.Mystery then size - 8 else size
	local icon = picture(card, main, mainSize)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, y)
	table.insert(pictures, icon)
	local slot = 0
	for _, part in partsOf(gift) do
		if not sameArt(part.Art, main) and slot < 4 then
			local left = slot % 2 == 0
			local extra = picture(card, part.Art, 24)
			extra.AnchorPoint = Vector2.new(if left then 0 else 1, 0)
			extra.Position = UDim2.new(if left then 0 else 1, if left then 8 else -8, 0, y + 2 + (slot // 2) * 26)
			table.insert(pictures, extra)
			slot += 1
		end
	end
	local below = y + mainSize + 2
	if main.Mystery then
		for _, odds in oddsRows(card, gift.Mystery, below) do
			table.insert(pictures, odds)
		end
		below += 36
	end
	return pictures, below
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
			Color = ColorSequence.new(STATE_TOP.Waiting, STATE_BOTTOM.Waiting),
		}),
	})
	local stroke = UIKit.stroke(UIKit.Colors.Trim, 2.5, 0)
	stroke.Parent = card
	return card, stroke
end

-- Restyles a tile for its state (only when the state changes). `gold` keeps a gold outline.
local function paint(card: Frame, stroke: UIStroke, icons: { GuiObject }, state: string, gold: boolean?)
	if card:GetAttribute("State") == state then
		return
	end
	card:SetAttribute("State", state)
	card:SetAttribute("Ready", state == "Ready")
	local gradient = card:FindFirstChildOfClass("UIGradient") :: UIGradient
	gradient.Color = ColorSequence.new(STATE_TOP[state], STATE_BOTTOM[state])
	-- The big gift keeps a gold border until it is claimed.
	stroke.Color = if gold and state == "Waiting" then Color3.fromRGB(255, 170, 30) else UIKit.Colors.Trim
	stroke.Thickness = if gold and state == "Waiting" then 3.5 else 2.5
	stroke.Transparency = if state == "Claimed" then 0.5 else 0
	local faded = if state == "Claimed" then 0.65 else 0
	for _, icon in icons do
		if icon:IsA("CanvasGroup") then
			icon.GroupTransparency = faded
		elseif icon:IsA("ImageLabel") or icon:IsA("ViewportFrame") then
			(icon :: any).ImageTransparency = faded
		end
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

	-- A claim answers { Text, Reward } (PlaytimeService), or a reason string. Plays the sound and the
	-- gift chest with what came out.
	-- One claim at a time: on a slow connection a second tap used to send another request while the
	-- first was on its way, and its "Already claimed" popped up beside the reward (Dec 11 review).
	local claiming = false
	local refreshAll: () -> ()
	-- After a claim that went through, taps wait a moment more: the claimed state may still be on
	-- its way, and until it lands the tile would still read Ready.
	local function unlockClaims(granted: boolean)
		if not granted then
			claiming = false
			return
		end
		task.delay(1, function()
			claiming = false
			refreshAll()
		end)
	end

	local function afterClaim(ok: boolean, answer: any, card: Frame?): boolean
		if not ok or type(answer) ~= "table" then
			Toasts.Show(if ok and type(answer) == "string" then answer else "Try again in a moment.")
			return false
		end
		Sounds.Play("Collect")
		if card then
			Motion.flash(card, colors.Gold, 0.2)
		end
		if type(answer.Reward) == "table" then
			RewardPop.Show(RewardPop.entries(answer.Reward), colors.Gold, true)
		end
		return true
	end

	local pages: { [string]: ScrollingFrame } = {}
	local currentTab = "Daily"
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
	local dayTiles: { { Card: Frame, Stroke: UIStroke, Check: Frame, Icons: { GuiObject }, Today: Frame } } = {}
	-- Day 7's relic (shown until it has been given) and its other rewards (centred once it has).
	local bigGift: { Relic: Frame, Parts: Frame }? = nil
	-- Built again after a Rebirth lifts the slips the days give (Config.SlipFloors).
	local daysFloor = slipTier(TIER_IDS[1])
	local function drawDays()
		dayGrid:ClearAllChildren()
		table.clear(dayTiles)
		bigGift = nil
		daysFloor = slipTier(TIER_IDS[1])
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
			local icons: { GuiObject } = {}
			if big then
				-- The big gift: the Sunlit relic on the left until it has been given, then the potions
				-- and CE side by side with their counts, and the Fortune Slip on a line below.
				local relic = Config.LoginRelic
				local relicFrame = UIKit.create("Frame", {
					Name = "Relic",
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(8, 26),
					Size = UDim2.fromOffset(92, 98),
					Parent = card,
				})
				local mutation = relic and MutationConfig.ById[relic.Mutation]
				local accent = if mutation then Color3.fromHex(mutation.Color) else colors.Gold
				-- A bright medallion in the variant's colour with an ink rim and a pale inner ring (Dec 9
				-- with GPT 6.2: the dark brown disc was the one dark spot on the bright Day 7 card).
				local medallion = piece(relicFrame, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(46, 40),
					Size = UDim2.fromOffset(78, 78),
					BackgroundColor3 = Color3.new(1, 1, 1),
				}, 1)
				UIKit.create("UIGradient", {
					Rotation = 90,
					Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.62), accent:Lerp(Color3.fromRGB(230, 130, 20), 0.15)),
					Parent = medallion,
				})
				UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 3, Parent = medallion })
				piece(medallion, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.new(1, -10, 1, -10),
					BackgroundTransparency = 1,
				}, 1)
				local innerRing = medallion:FindFirstChildOfClass("Frame") :: Frame
				UIKit.create("UIStroke", { Color = Color3.fromRGB(255, 244, 207), Thickness = 2, Transparency = 0.15, Parent = innerRing })
				if relic then
					local view = RelicViewport.new(relic.Id, {
						Position = UDim2.fromOffset(4, 0),
						Size = UDim2.fromOffset(84, 80),
						ZIndex = 2,
					})
					view.Parent = relicFrame
					table.insert(icons, view)
				end
				UIKit.label({
					Text = if mutation then string.upper(mutation.Name) else "",
					FontFace = UIKit.TitleFont,
					TextSize = 15,
					TextColor3 = accent,
					TextXAlignment = Enum.TextXAlignment.Center,
					Position = UDim2.fromOffset(0, 80),
					Size = UDim2.new(1, 0, 0, 18),
					Parent = relicFrame,
				})
				local partsFrame = UIKit.create("Frame", {
					Name = "Parts",
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(102, 28),
					Size = UDim2.new(1, -108, 0, 86),
					Parent = card,
				})
				local row = UIKit.create("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 56),
					Parent = partsFrame,
				}, {
					UIKit.create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, 6),
					}),
				})
				local slipLine = nil
				-- Four or more icons share the row's width (Dec 15, Denis: with the day-7 title the
				-- fourth chip ran off the card).
				local inRow = 0
				for _, part in partsOf(gift) do
					if not part.Art.Slip then
						inRow += 1
					end
				end
				local crowded = inRow >= 4
				for order, part in partsOf(gift) do
					if part.Art.Slip then
						slipLine = UIKit.create("Frame", {
							BackgroundTransparency = 1,
							Position = UDim2.fromOffset(0, 60),
							Size = UDim2.new(1, 0, 0, 26),
							Parent = partsFrame,
						}, {
							UIKit.create("UIListLayout", {
								FillDirection = Enum.FillDirection.Horizontal,
								HorizontalAlignment = Enum.HorizontalAlignment.Center,
								VerticalAlignment = Enum.VerticalAlignment.Center,
								SortOrder = Enum.SortOrder.LayoutOrder,
								Padding = UDim.new(0, 4),
							}),
						})
						local slipIcon = picture(slipLine, part.Art, 26)
						slipIcon.LayoutOrder = 1
						table.insert(icons, slipIcon)
						local slipText = UIKit.label({
							LayoutOrder = 2,
							Text = `<font color="#{tierColor(part.Art.Slip):ToHex()}">{slipName(part.Art.Slip)}</font>`,
							RichText = true,
							FontFace = UIKit.TitleFont,
							TextSize = 15,
							TextColor3 = SOFT_TEXT,
							TextStrokeTransparency = 0.4,
							AutomaticSize = Enum.AutomaticSize.X,
							Size = UDim2.fromOffset(0, 22),
							Parent = slipLine,
						})
						slipText.Name = "SlipText"
					else
						local slot = UIKit.create("Frame", {
							LayoutOrder = order,
							BackgroundTransparency = 1,
							Size = if crowded
								then UDim2.new(1 / inRow, -math.ceil(6 * (inRow - 1) / inRow), 0, 56)
								else UDim2.fromOffset(50, 56),
							Parent = row,
						})
						local iconSize = if crowded then 32 else 38
						local icon = picture(slot, part.Art, iconSize)
						icon.AnchorPoint = Vector2.new(0.5, 0)
						icon.Position = UDim2.fromScale(0.5, if crowded then 0.05 else 0)
						table.insert(icons, icon)
						local text = UIKit.label({
							Text = part.Text,
							FontFace = UIKit.TitleFont,
							TextScaled = true,
							TextColor3 = SOFT_TEXT,
							TextXAlignment = Enum.TextXAlignment.Center,
							TextStrokeTransparency = 0.4,
							Position = if crowded then UDim2.fromOffset(0, 38) else UDim2.fromOffset(-8, 38),
							Size = if crowded then UDim2.new(1, 0, 0, 18) else UDim2.new(1, 16, 0, 18),
							Parent = slot,
						})
						UIKit.create("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 10, Parent = text })
					end
				end
				bigGift = { Relic = relicFrame, Parts = partsFrame }
			else
				local pictures, below = tileArt(card, gift, 26, 54)
				icons = pictures
				if not gift.Mystery then
					local reward = UIKit.label({
						Text = shortReward(gift),
						RichText = true,
						TextColor3 = SOFT_TEXT,
						TextXAlignment = Enum.TextXAlignment.Center,
						TextWrapped = true,
						TextScaled = true,
						Position = UDim2.fromOffset(6, below + 4),
						Size = UDim2.new(1, -12, 0, 28),
						Parent = card,
					})
					UIKit.create("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 11, Parent = reward })
				end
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
	end
	drawDays()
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
		if claiming then
			return
		end
		claiming = true
		local ok, answer = pcall(ClaimLoginDay.InvokeServer, ClaimLoginDay)
		unlockClaims(afterClaim(ok, answer))
		refreshAll()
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
		if bigGift then
			local relicDue = Config.LoginRelic ~= nil and player:GetAttribute("LoginRelicDone") ~= true
			bigGift.Relic.Visible = relicDue
			bigGift.Parts.Position = UDim2.fromOffset(if relicDue then 102 else 8, 28)
			bigGift.Parts.Size = UDim2.new(1, if relicDue then -108 else -16, 0, 86)
		end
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
	local rows: { { Button: TextButton, Index: number, Card: Frame, Stroke: UIStroke, Icons: { GuiObject }, Shown: string } } = {}
	for index, gift in Config.PlaytimeGifts do
		local card, stroke = tile(grid, `Gift{index}`, index)
		card.Position, card.Size = cell((index - 1) % COLUMNS + 1, (index - 1) // COLUMNS + 1)
		Motion.shineLoop(card, 2.2, function()
			return card:GetAttribute("Ready") == true
		end)
		title(card, if gift.Minutes <= 0 then "FREE" else `{gift.Minutes} MIN`, 16, 6)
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
			if claiming then
				return
			end
			-- A gift still counting down or already claimed sends nothing (its button is disabled, so
			-- a press shakes "no").
			if card:GetAttribute("Ready") ~= true then
				return
			end
			claiming = true
			local ok, answer = pcall(ClaimPlaytimeGift.InvokeServer, ClaimPlaytimeGift, index)
			unlockClaims(afterClaim(ok, answer, card))
			refreshAll()
		end)
		table.insert(rows, { Button = button, Index = index, Card = card, Stroke = stroke, Icons = {}, Shown = "" })
	end

	-- Draws a playtime tile's picture and words for the gift as it pays now (shownGift); redrawn
	-- when that changes, e.g. the next day once the 120-minute cosmetics are owned.
	local function drawPlaytimeArt(row: any)
		local shown = shownGift(Config.PlaytimeGifts[row.Index])
		local key = `{shown.Lantern or ""}|{shown.Title or ""}|{slipTier(TIER_IDS[1])}`
		if key == row.Shown then
			return
		end
		row.Shown = key
		local old = row.Card:FindFirstChild("Art")
		if old then
			old:Destroy()
		end
		local art = UIKit.create("Frame", {
			Name = "Art",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = row.Card,
		})
		local icons, below = tileArt(art, shown, 26, 50)
		if not shown.Mystery then
			local label = UIKit.label({
				Text = shortReward(shown),
				RichText = true,
				TextColor3 = SOFT_TEXT,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = true,
				TextScaled = true,
				Position = UDim2.fromOffset(4, below + 2),
				Size = UDim2.new(1, -8, 0, 26),
				Parent = art,
			})
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 11, Parent = label })
		end
		row.Icons = icons
		-- Repaint on the next refresh so the new pictures get the tile's fade.
		row.Card:SetAttribute("State", nil)
	end
	for _, row in rows do
		drawPlaytimeArt(row)
	end

	local function refreshPlaytime()
		local start = player:GetAttribute("PlaytimeStart")
		local resets = (now() // SECONDS_PER_DAY + 1) * SECONDS_PER_DAY - now()
		local played = if type(start) == "number" then Format.duration(now() - start) else "..."
		playInfo.Text = `Played today: {played}  \u{00B7}  Resets in {Format.duration(resets)}`
		for _, row in rows do
			local left = secondsLeft(row.Index)
			local state = if claimed(row.Index) then "Claimed" elseif left and left <= 0 then "Ready" else "Waiting"
			if state ~= "Claimed" then
				drawPlaytimeArt(row)
			end
			Motion.setDisabled(row.Button, state ~= "Ready")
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
	player:GetAttributeChangedSignal("Rebirths"):Connect(function()
		if slipTier(TIER_IDS[1]) ~= daysFloor then
			drawDays()
			refreshAll()
		end
	end)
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
