-- Shop menu (ShopService). Dec 9 bright restyle after Denis's PS99 references: a white window of
-- big colourful cards, and each whole card is the buy button. The Starter Pack (until owned) and
-- Server Luck are wide cards: a hex holding the picture (the pack's exclusive relic turning in 3D)
-- on a slowly turning sunburst, the title, one line, what's inside as icons and a green price pill.
-- Passes, potions and the event summons are tiles in rows of three: title, a big wobbling icon on
-- a sunburst, one line and the price pill. Ribbons ("BEST VALUE!") sit on the top-right corner and
-- pulse; a light sweep crosses each card now and then. Prices come from Roblox (shown with the
-- Robux mark); an item whose id is still 0 shows "Soon" and can't be bought (the Starter Pack is
-- hidden instead, outside Studio). Owned passes show "Owned" (Pass<Name> attributes from
-- GamePassService). Opened by the Shop tile on the right of the HUD, and by the Starter Pack's stand
-- beside the pedestals (Controllers/StarterStand). Each opening is counted (LiveAnalytics).

local ContentProvider = game:GetService("ContentProvider")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local LuckOdds = require(ReplicatedStorage.Shared.LuckOdds)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local HudTile = require(script.Parent.HudTile)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local OddsPopup = require(script.Parent.OddsPopup)
local RelicViewport = require(script.Parent.RelicViewport)
local UIKit = require(script.Parent.UIKit)

local player = Players.LocalPlayer
-- Paid random items (Config.PaidRandom) are bought through the server, which checks the region
-- policy first (PaidRandomPolicy); everything else prompts Roblox from here.
local RequestPurchase = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RequestPurchase") :: RemoteEvent
local ShopOpened = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShopOpened") :: RemoteEvent
local RESTRICTED = "PaidRandomRestricted"

local ShopPanel = {}

local TILE_HEIGHT = 222
local WIDE_HEIGHT = 200
-- A wide card with no contents strip (Server Luck) is shorter.
local WIDE_PLAIN_HEIGHT = 170
-- Rows stop short of the scroll bar on the right (and stay centred).
local ROW_INSET = 24
local GAP = 14
local TILE_ICON = 92
local WIDE_HEX = 156
local RIBBON_COLOR = Color3.fromRGB(255, 232, 64)
local WHITE = Color3.new(1, 1, 1)
-- What a card's colour fades toward at the bottom: the window colour.
local SINK = UIKit.Bright.BodyLow

type Entry = {
	Name: string,
	Title: string?,
	Text: string?,
	Icon: string?,
	Color: { number }?,
	Tag: string?,
	Event: string?,
	Contents: { { Icon: string, Text: string } }?,
	Relic: { Id: string, Mutation: string? }?,
	NeedsPass: string?,
}

local function rgb(values: { number }?): Color3
	return if values then Color3.fromRGB(values[1], values[2], values[3]) else UIKit.Bright.Gold
end

-- 1234 -> "1,234".
local function commas(value: number): string
	local text = tostring(math.floor(value))
	local grouped = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1,")))
	if string.sub(grouped, 1, 1) == "," then
		grouped = string.sub(grouped, 2)
	end
	return grouped
end

-- The same colour turned round the colour wheel by `hue` (0..1).
local function shifted(color: Color3, hue: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV((h + hue) % 1, s, v)
end

export type Shop = {
	Toggle: () -> (),
	-- `source`: ShopFunnel.Sources.
	Open: (source: string) -> (),
	SetVisible: (boolean) -> (),
}

function ShopPanel.Start(screen: ScreenGui, onOpen: () -> ()): Shop
	local panel, content = UIKit.window(screen, "ShopMenu", "Shop", Vector2.new(980, 680))
	local list = UIKit.brightScroll(content, GAP)
	local oddsPopup = OddsPopup.make(panel)
	local layout = list:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	UIKit.create("UIPadding", {
		-- Room above the first row for ribbons poking over a card's top edge.
		PaddingTop = UDim.new(0, 18),
		PaddingBottom = UDim.new(0, 14),
		Parent = list,
	})

	-- Everything that moves, driven by one Heartbeat while the shop is open.
	local spinners: { GuiObject } = {}
	local wobblers: { { Gui: GuiObject, Phase: number } } = {}
	local pulsers: { { Scale: UIScale, Phase: number } } = {}
	local renders: { ViewportFrame } = {}
	local clock = 0
	-- Only what can be seen moves: a card scrolled out of the list's view, or hidden (the Starter
	-- Pack once it is owned), is skipped (Dec 11 review: every card animated every frame).
	local viewTop, viewBottom = 0, 0
	local function seen(gui: GuiObject): boolean
		local at: Instance? = gui
		while at and at ~= list do
			if at:IsA("GuiObject") and not at.Visible then
				return false
			end
			at = at.Parent
		end
		local y = gui.AbsolutePosition.Y
		return y + gui.AbsoluteSize.Y >= viewTop and y <= viewBottom
	end
	RunService.Heartbeat:Connect(function(dt)
		if not panel.Visible then
			return
		end
		clock += dt
		viewTop = list.AbsolutePosition.Y
		viewBottom = viewTop + list.AbsoluteSize.Y
		for _, gui in spinners do
			if seen(gui) then
				gui.Rotation = (gui.Rotation + dt * 14) % 360
			end
		end
		for _, each in wobblers do
			if seen(each.Gui) then
				each.Gui.Rotation = math.sin(clock * 1.8 + each.Phase) * 6
			end
		end
		for _, each in pulsers do
			local holder = each.Scale.Parent
			if holder and holder:IsA("GuiObject") and seen(holder) then
				each.Scale.Scale = 1 + 0.07 * math.sin(clock * 4 + each.Phase)
			end
		end
		for _, render in renders do
			if seen(render) then
				RelicViewport.spin(render, dt * 0.8)
			end
		end
	end)

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Heading with the same icon on both sides ("Passes" between two crowns).
	local function heading(text: string, iconKey: string): Frame
		local row = UIKit.create("Frame", {
			Name = `{text}Heading`,
			LayoutOrder = nextOrder(),
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -ROW_INSET, 0, 44),
			Parent = list,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 10),
			}),
		})
		for _, side in { 1, 3 } do
			local icon = Icons.image(row, iconKey, 34)
			if icon then
				icon.LayoutOrder = side
			end
		end
		UIKit.label({
			Name = "Text",
			Text = text,
			FontFace = UIKit.TitleFont,
			TextSize = 30,
			TextColor3 = UIKit.Bright.Text,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			Parent = row,
		})
		return row
	end

	-- Rows of up to three tiles, each row centred (so a short last row sits in the middle).
	-- Returns the row frame for tile number `index` (1-based) of a group.
	local function tileRows(): (index: number) -> Frame
		local rows: { Frame } = {}
		return function(index: number): Frame
			local rowIndex = math.ceil(index / 3)
			local row = rows[rowIndex]
			if not row then
				row = UIKit.create("Frame", {
					Name = "Row",
					LayoutOrder = nextOrder(),
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -ROW_INSET, 0, TILE_HEIGHT),
					Parent = list,
				}, {
					UIKit.create("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, GAP),
					}),
				})
				rows[rowIndex] = row
			end
			return row
		end
	end

	local function rays(parent: Instance, size: number, position: UDim2)
		local image = UIKit.create("ImageLabel", {
			Name = "Rays",
			Image = UIKit.Images.Rays,
			ImageTransparency = 0.55,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = UDim2.fromOffset(size, size),
			Parent = parent,
		})
		table.insert(spinners, image)
	end

	-- One store card; the whole card buys. layout: "Wide" (full row) or "Tile" (a grid cell).
	local function card(parent: Instance, index: number, entry: Entry, isPass: boolean, cardLayout: string): TextButton
		local id = (if isPass then Config.GamePasses[entry.Name] else Config.DevProducts[entry.Name]) or 0
		local tint = rgb(entry.Color)
		local wide = cardLayout == "Wide"
		local frame = UIKit.create("TextButton", {
			Name = entry.Name,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = index,
			BackgroundColor3 = WHITE,
			Size = if wide
				then UDim2.new(1, -ROW_INSET, 0, if entry.Contents then WIDE_HEIGHT else WIDE_PLAIN_HEIGHT)
				else UDim2.new(1 / 3, -math.ceil(GAP * 2 / 3), 1, 0),
			Parent = parent,
		}, {
			UIKit.corner(18),
			-- Dec 10 theme: the card's colour at full strength on top, sinking toward the window
			-- colour below (the old pastel cards, lifted toward white, glared on the dark windows).
			UIKit.create("UIGradient", {
				Rotation = if wide then 0 else 90,
				Color = if wide
					then ColorSequence.new({
						ColorSequenceKeypoint.new(0, tint:Lerp(WHITE, 0.08)),
						ColorSequenceKeypoint.new(0.55, tint:Lerp(SINK, 0.3)),
						ColorSequenceKeypoint.new(1, shifted(tint, -0.08):Lerp(SINK, 0.5)),
					})
					else ColorSequence.new(tint:Lerp(WHITE, 0.08), tint:Lerp(SINK, 0.5)),
			}),
		})
		UIKit.ink(frame, 4, true)
		frame:SetAttribute("NoGlow", true)
		Motion.button(frame)
		Motion.shineLoop(frame, 3.2 + (index % 3) * 0.8, function()
			return panel.Visible
		end)

		local textLeft = 0
		if wide then
			-- Picture in a hex on a sunburst, on the left.
			local hexHeight = math.round(WIDE_HEX * UIKit.HEX_RATIO)
			local centre = UDim2.new(0, 34 + WIDE_HEX / 2, 0.5, 0)
			rays(frame, 230, centre)
			-- The pack's relic sits on a hex of its variant's colour (light, so a dark relic shows).
			local relicMutation = entry.Relic and entry.Relic.Mutation and MutationConfig.ById[entry.Relic.Mutation]
			local relicGlow = if relicMutation then Color3.fromHex(relicMutation.Color) else tint
			local hex = UIKit.hexTile({
				Name = "PictureHex",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = centre,
				Size = UDim2.fromOffset(WIDE_HEX, hexHeight),
				ZIndex = 2,
				Parent = frame,
			}, if entry.Relic then relicGlow:Lerp(WHITE, 0.3) else tint:Lerp(WHITE, 0.55))
			if entry.Relic then
				-- The pack's exclusive relic turning slowly, tinted its variant's colour.
				local render = RelicViewport.new(entry.Relic.Id, {
					ImageColor3 = WHITE:Lerp(relicGlow, 0.25),
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(hexHeight, hexHeight),
					ZIndex = 3,
					Parent = hex,
				})
				table.insert(renders, render)
			else
				local icon = Icons.image(hex, entry.Icon or "Luck", 96)
				if icon then
					icon.AnchorPoint = Vector2.new(0.5, 0.5)
					icon.Position = UDim2.fromScale(0.5, 0.5)
					icon.ZIndex = 3
					table.insert(wobblers, { Gui = icon, Phase = index })
				end
			end
			textLeft = 34 + WIDE_HEX + 26
			UIKit.inkLabel({
				Name = "Title",
				Text = entry.Title or entry.Name,
				TextSize = 40,
				TextScaled = true,
				Position = UDim2.fromOffset(textLeft, 12),
				Size = UDim2.new(1, -textLeft - 150, 0, 46),
				ZIndex = 3,
				Parent = frame,
			}, 4)
			if entry.Text then
				UIKit.inkLabel({
					Name = "Text",
					Text = entry.Text,
					TextSize = 19,
					TextWrapped = true,
					TextYAlignment = Enum.TextYAlignment.Top,
					Position = UDim2.fromOffset(textLeft, 60),
					Size = UDim2.new(1, -textLeft - 22, 0, 48),
					ZIndex = 3,
					Parent = frame,
				}, 2.5)
			end
		else
			UIKit.inkLabel({
				Name = "Title",
				Text = entry.Title or entry.Name,
				TextSize = 28,
				TextScaled = true,
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 14),
				Size = UDim2.new(1, -20, 0, 32),
				ZIndex = 3,
				Parent = frame,
			}, 3.5)
			local centre = UDim2.new(0.27, 0, 0, 52 + (TILE_HEIGHT - 52 - 62) / 2)
			rays(frame, 168, centre)
			local icon = Icons.image(frame, entry.Icon or "Luck", TILE_ICON)
			if icon then
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = centre
				icon.ZIndex = 2
				table.insert(wobblers, { Gui = icon, Phase = index * 1.7 })
			end
			if entry.Text then
				UIKit.inkLabel({
					Name = "Text",
					Text = entry.Text,
					TextSize = 17,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Center,
					Position = UDim2.new(0.5, -4, 0, 52),
					Size = UDim2.new(0.5, -6, 0, TILE_HEIGHT - 52 - 62),
					ZIndex = 3,
					Parent = frame,
				}, 2.5)
			end
		end

		-- What's inside, as icons with a small count (Starter Pack, bundle), left of the price pill.
		if wide and entry.Contents then
			local strip = UIKit.create("Frame", {
				Name = "Contents",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, textLeft, 1, -12),
				Size = UDim2.new(1, -textLeft - 250, 0, 60),
				ZIndex = 3,
				Parent = frame,
			}, {
				UIKit.create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 4),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			})
			for slot, item in entry.Contents do
				local cell = UIKit.create("Frame", {
					Name = item.Icon,
					LayoutOrder = slot,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(48, 56),
					Parent = strip,
				})
				local image = Icons.image(cell, item.Icon, 42)
				if image then
					image.AnchorPoint = Vector2.new(0.5, 0)
					image.Position = UDim2.fromScale(0.5, 0)
					image.ZIndex = 3
				end
				UIKit.inkLabel({
					Name = "Count",
					Text = item.Text,
					TextSize = 15,
					TextXAlignment = Enum.TextXAlignment.Center,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.fromScale(0.5, 1),
					Size = UDim2.new(1, 8, 0, 18),
					ZIndex = 4,
					Parent = cell,
				}, 2)
			end
		end

		-- Green price pill: the Robux mark and the price ("Owned" / "Soon" in grey).
		local pill = UIKit.create("Frame", {
			Name = "Price",
			AnchorPoint = if wide then Vector2.new(1, 1) else Vector2.new(0.5, 1),
			Position = if wide then UDim2.new(1, -18, 1, -16) else UDim2.new(0.5, 0, 1, -12),
			Size = if wide then UDim2.fromOffset(220, 58) else UDim2.new(1, -28, 0, 46),
			ZIndex = 3,
			Parent = frame,
		}, { UIKit.corner(14) })
		UIKit.skinChunky(pill, "Green")
		local priceRow = UIKit.create("Frame", {
			Name = "Row",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
			Parent = pill,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
		})
		local textSize = if wide then 32 else 26
		local robux = Icons.image(priceRow, "Shop", textSize + 6)
		if robux then
			robux.LayoutOrder = 1
			robux.ZIndex = 4
		end
		local amount = UIKit.inkLabel({
			Name = "Amount",
			Text = "...",
			TextSize = textSize,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
			ZIndex = 4,
			Parent = priceRow,
		}, 3)

		if entry.Tag then
			local ribbon = UIKit.inkLabel({
				Name = "Ribbon",
				Text = `{entry.Tag}!`,
				TextSize = if wide then 26 else 20,
				TextColor3 = RIBBON_COLOR,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -2, 0, 2),
				Size = UDim2.fromOffset(0, if wide then 32 else 26),
				AutomaticSize = Enum.AutomaticSize.X,
				Rotation = 9,
				ZIndex = 8,
				Parent = frame,
			}, 3.5)
			local scale = UIKit.create("UIScale", { Name = "Pulse", Parent = ribbon })
			table.insert(pulsers, { Scale = scale, Phase = index })
		end

		local price: number? = nil
		-- The lookup ran and gave no price: show "Buy" (Roblox's own prompt shows the price).
		local lookedUp = false
		local function owned(): boolean
			return isPass and player:GetAttribute(`Pass{entry.Name}`) == true
		end
		-- Greyed out where the region restricts paid random items (and until the server knows).
		local regulated = LuckOdds.isRegulated(entry.Name)
		-- Not yet known: the region answer, or the luck the odds are shown for (Details).
		local function pending(): boolean
			return regulated and (player:GetAttribute(RESTRICTED) == nil or not OddsPopup.ready())
		end
		local function restricted(): boolean
			return regulated and (player:GetAttribute(RESTRICTED) ~= false or not OddsPopup.ready())
		end
		local function canBuy(): boolean
			return id > 0 and not owned() and not restricted()
		end
		-- Hovering a card lifts its price pill: it grows, turns a brighter green, gets a shine and
		-- the Robux mark wiggles; pressing squishes it (Dec 9, Denis: no hover on the Robux price).
		local pillScale = UIKit.create("UIScale", { Name = "Hover", Parent = pill })
		local hoverIn = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local hovering = false
		local lift = if wide then 1.1 else 1.07
		local function setHover(on: boolean)
			local buyable = canBuy()
			hovering = on and buyable
			TweenService:Create(pillScale, hoverIn, { Scale = if hovering then lift else 1 }):Play()
			UIKit.skinChunky(pill, if not buyable then "Gray" elseif hovering then UIKit.Bright.Green:Lerp(WHITE, 0.22) else "Green")
			if hovering then
				Motion.shine(pill, 0.5)
				if robux then
					robux.Rotation = -18
					TweenService:Create(robux, TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
				end
			end
		end
		local function refresh()
			if owned() then
				amount.Text = "Owned"
			elseif id <= 0 then
				amount.Text = "Soon"
			elseif pending() then
				amount.Text = "..."
			elseif restricted() then
				amount.Text = Config.PaidRandom.RestrictedText
			else
				amount.Text = if price then commas(price) elseif lookedUp then "Buy" else "..."
			end
			amount.TextSize = if amount.Text == Config.PaidRandom.RestrictedText then math.round(textSize * 0.62) else textSize
			local buyable = canBuy()
			if robux then
				robux.Visible = buyable
			end
			-- Bought while hovered: the pill settles back to its plain owned look.
			if hovering and not buyable then
				hovering = false
				TweenService:Create(pillScale, hoverIn, { Scale = 1 }):Play()
			end
			UIKit.skinChunky(pill, if not buyable then "Gray" elseif hovering then UIKit.Bright.Green:Lerp(WHITE, 0.22) else "Green")
		end
		frame.MouseEnter:Connect(function()
			setHover(true)
		end)
		frame.MouseLeave:Connect(function()
			setHover(false)
		end)
		frame.MouseButton1Down:Connect(function()
			if hovering then
				TweenService:Create(pillScale, TweenInfo.new(0.08), { Scale = 0.96 }):Play()
			end
		end)
		frame.MouseButton1Up:Connect(function()
			if hovering then
				TweenService:Create(pillScale, hoverIn, { Scale = lift }):Play()
			end
		end)
		frame.Activated:Connect(function()
			if not canBuy() then
				return
			end
			if regulated then
				RequestPurchase:FireServer(entry.Name)
			elseif isPass then
				MarketplaceService:PromptGamePassPurchase(player, id)
			else
				MarketplaceService:PromptProductPurchase(player, id)
			end
		end)
		if isPass then
			player:GetAttributeChangedSignal(`Pass{entry.Name}`):Connect(refresh)
		end
		if regulated then
			for _, attribute in { RESTRICTED, "FullLuck", "RaritySampler", "LuckSources" } do
				player:GetAttributeChangedSignal(attribute):Connect(refresh)
			end
			-- Details: the odds as percentages, now and with it (OddsPopup), before buying.
			local details = UIKit.chunkyButton({
				Name = "Details",
				Text = "Details",
				TextSize = if wide then 20 else 17,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromOffset(-4, 4),
				Size = UDim2.fromOffset(if wide then 104 else 88, if wide then 34 else 30),
				Corner = 10,
				ZIndex = 9,
				Parent = frame,
			}, "Blue", function()
				oddsPopup.Show(entry.Name, entry.Title or entry.Name)
			end)
			details.Rotation = -6
		end
		if id > 0 then
			task.spawn(function()
				local infoType = if isPass then Enum.InfoType.GamePass else Enum.InfoType.Product
				local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, infoType)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					price = info.PriceInRobux
				end
				lookedUp = true
				refresh()
			end)
		end
		refresh()
		return frame
	end

	-- Starter Pack: first, until owned (and hidden while its pass has no id, except in Studio).
	local starter = Config.Shop.Starter
	local starterId = Config.GamePasses[starter.Name] or 0
	if starterId > 0 or RunService:IsStudio() then
		local starterCard = card(list, nextOrder(), starter, true, "Wide")
		local attribute = `Pass{starter.Name}`
		local function showStarter()
			starterCard.Visible = player:GetAttribute(attribute) ~= true
		end
		player:GetAttributeChangedSignal(attribute):Connect(showStarter)
		showStarter()
	end

	heading("Passes", "Crown")
	local passRow = tileRows()
	for index, entry in Config.Shop.Passes do
		card(passRow(index), index, entry, true, "Tile")
	end

	-- Potions: wide cards. The bundle shows once the Starter Pack is owned (NeedsPass), and the
	-- heading with it.
	local potionHeading = heading("Potions", "PotionLuck")
	local potionCards: { { Card: GuiObject, Pass: string? } } = {}
	local function showPotions()
		local any = false
		for _, each in potionCards do
			local passId = if each.Pass then Config.GamePasses[each.Pass] or 0 else 0
			each.Card.Visible = passId <= 0 or player:GetAttribute(`Pass{each.Pass}`) == true
			any = any or each.Card.Visible
		end
		potionHeading.Visible = any
	end
	for _, entry: Entry in Config.Shop.Products do
		table.insert(potionCards, { Card = card(list, nextOrder(), entry, false, "Wide"), Pass = entry.NeedsPass })
		if entry.NeedsPass then
			player:GetAttributeChangedSignal(`Pass{entry.NeedsPass}`):Connect(showPotions)
		end
	end
	showPotions()

	heading("For the whole server", "Luck")
	card(list, nextOrder(), Config.Shop.ServerLuck, false, "Wide")
	local eventRow = tileRows()
	for index, entry in Config.Shop.Events do
		local zone = nil
		for _, each in Config.ZoneEvents.Events do
			if each.Id == entry.Event then
				zone = each
			end
		end
		card(eventRow(index), index, {
			Name = entry.Name,
			Title = if zone then zone.Name else entry.Event,
			Text = if zone then `{zone.Effect} for everyone` else nil,
			Icon = entry.Icon,
			Color = if zone then zone.Color else nil,
		}, false, "Tile")
	end

	HudTile.make(screen, "ShopButton", 1, "Shop", "Shop", onOpen)
	-- Fetch the card art now so the icons are there on the first open instead of popping in.
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, { panel })
	end)

	return {
		Toggle = function()
			if UIKit.toggle(panel) then
				ShopOpened:FireServer("Button")
			end
		end,
		-- Always at the top, where the Starter Pack is; a shop that is already open stays open.
		Open = function(source: string)
			list.CanvasPosition = Vector2.zero
			if not panel.Visible or panel:GetAttribute("Closing") == true then
				UIKit.toggle(panel)
				ShopOpened:FireServer(source)
			end
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return ShopPanel
