-- Seal ladder menu (Dec 14, Denis: "jade/blood seal progress should be viewed somewhere"). Opened by
-- tapping the luck pill (HUD). Your seal stands at the top with a bar to the next one, then every
-- seal of Config.SealLadder as a coloured disc, weakest first: reached ones lit with a tick, the
-- next one marked, the rest dimmed. Seals follow Lasting Luck (Config.LastingLuck: Core Luck, Rebirths, passes,
-- Codex, Showcases; potions and events don't count), so the bar measures that, on a log scale
-- (each seal is about x3 the last).
-- Dec 14 (Denis: "show details of your luck such as what your base luck is and every add on
-- multiplying (don't forget gamepasses)"): now Your Luck, two tabs. Luck lists every multiplier
-- behind the total (MultiplierService mirrors them as the LuckSources attribute): the lasting ones
-- that set your seal, then the boosts running now; ones you could have but don't (the 2x Luck pass,
-- a potion, Server Luck, friends) show dimmed with where to get them. Seals is the ladder above.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local SealLadder = require(ReplicatedStorage.Shared.SealLadder)
local Icons = require(script.Parent.Icons)
local UIKit = require(script.Parent.UIKit)

local SealPanel = {}

local GOLD = Color3.fromRGB(255, 214, 120)
local GOLD_DARK = Color3.fromRGB(150, 100, 40)
local ROW_HEIGHT = 58

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- Light seals get dark ink, dark seals get cream ink.
local function inkFor(color: Color3): Color3
	local luma = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
	return if luma > 0.6 then Color3.fromRGB(40, 30, 50) else Color3.fromRGB(250, 240, 222)
end

-- A seal disc: gold bezel, the tier's colour, 封. `dim` greys it out (not reached yet).
function SealPanel.disc(parent: Instance, color: Color3, size: number, dim: boolean?): Frame
	local face = if dim then color:Lerp(Color3.fromRGB(60, 52, 76), 0.7) else color
	local holder = UIKit.create("Frame", {
		Name = "Seal",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = if dim then Color3.fromRGB(110, 100, 120) else GOLD,
		BorderSizePixel = 0,
		Parent = parent,
	}, {
		UIKit.corner(999),
		UIKit.create("UIStroke", { Color = if dim then Color3.fromRGB(70, 62, 84) else GOLD_DARK, Thickness = 2 }),
	})
	local inner = math.floor(size * 0.82)
	local disc = UIKit.create("Frame", {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(inner, inner),
		BackgroundColor3 = face,
		BorderSizePixel = 0,
		Parent = holder,
	}, {
		UIKit.corner(999),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(face:Lerp(Color3.new(1, 1, 1), 0.25), face:Lerp(Color3.new(0, 0, 0), 0.3)),
		}),
	})
	local ink = inkFor(face)
	UIKit.label({
		Text = "\u{5C01}",
		TextSize = math.floor(inner * 0.55),
		FontFace = UIKit.TitleFont,
		TextColor3 = ink,
		TextTransparency = if dim then 0.45 else 0,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = disc,
	})
	return holder
end

-- Shared with the luck pill's bar.
SealPanel.progress = SealLadder.progress

-- How each Luck source reads in Your Luck. Hint: shown, dimmed, while it is x1 (one you could get);
-- sources without one are left out at x1.
local SOURCES: { [string]: { Name: string, Icon: string, Order: number, Hint: string? } } = {
	CoreLuck = { Name = "Luck upgrades", Icon = "Upgrades", Order = 1 },
	Rebirth = { Name = "Rebirths", Icon = "Rebirth", Order = 2 },
	Codex = { Name = "Codex milestones", Icon = "Codex", Order = 3 },
	Showcase = { Name = "Showcases", Icon = "Shrine", Order = 4 },
	Pass = { Name = "2x Luck pass", Icon = "Shop", Order = 5, Hint = "Get it in the Shop" },
	Wardrobe = { Name = "Lantern and title", Icon = "Crown", Order = 6, Hint = "Wear a luck lantern or title in the Wardrobe" },
	Potion = { Name = "Luck Potion", Icon = "PotionLuck", Order = 10, Hint = "Drink one from your Backpack" },
	ServerLuck = { Name = "Server Luck", Icon = "Shop", Order = 11, Hint = "Anyone can start it from the Shop" },
	Friends = { Name = "Friends here", Icon = "Hub", Order = 12, Hint = "Invite friends to play with you" },
	Lightning = { Name = "Lightning strike", Icon = "Lightning", Order = 13 },
	Event = { Name = "World event", Icon = "Streak", Order = 14 },
	Debug = { Name = "Debug", Icon = "Settings", Order = 99 },
}

local function luckSources(): { { Name: string, Value: number } }
	local raw = Players.LocalPlayer:GetAttribute("LuckSources")
	if type(raw) ~= "string" then
		return {}
	end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok and type(list) == "table" then list else {}
end

local function lastingLuck(): number
	local value = Players.LocalPlayer:GetAttribute("LastingLuck")
	return if type(value) == "number" and value == value then value else 1
end

function SealPanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	local panel, content = UIKit.modal(screen, "SealMenu", "Your Luck", colors.Gold, Vector2.new(520, 600), "Luck")
	local tab = "Luck"
	local render: () -> ()
	UIKit.tabBar(content, { { Id = "Luck", Text = "Luck" }, { Id = "Seals", Text = "Seals" } }, tab, function(id)
		tab = id
		render()
	end)
	local holder = UIKit.create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, UIKit.TAB_HEIGHT + 8),
		Size = UDim2.new(1, 0, 1, -(UIKit.TAB_HEIGHT + 8)),
		Parent = content,
	})
	local body = UIKit.scrollList(holder, 8)
	local keepScroll = false -- a live update re-renders: keep the player's scroll

	local function clear()
		for _, child in body:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	-- One multiplier row: icon, name (and hint), its factor on the right.
	local function sourceRow(order: number, info: { Name: string, Icon: string, Hint: string? }, value: number)
		local active = math.abs(value - 1) > 1e-9
		local row = UIKit.create("Frame", {
			Name = info.Name,
			LayoutOrder = order,
			Size = UDim2.new(1, -12, 0, 52),
			BackgroundColor3 = Color3.fromRGB(46, 38, 64),
			BackgroundTransparency = if active then 0.35 else 0.6,
			BorderSizePixel = 0,
			Parent = body,
		}, { UIKit.corner(12) })
		local icon = Icons.image(row, info.Icon, 34)
		if icon then
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 10, 0.5, 0)
			icon.ImageTransparency = if active then 0 else 0.55
		end
		UIKit.label({
			Text = info.Name,
			TextSize = 18,
			FontFace = UIKit.TitleFont,
			TextColor3 = if active then colors.Text else colors.SubText,
			Position = UDim2.fromOffset(54, if active or not info.Hint then 15 else 6),
			Size = UDim2.new(1, -150, 0, 22),
			Parent = row,
		})
		if not active and info.Hint then
			UIKit.label({
				Text = info.Hint,
				TextSize = 14,
				TextColor3 = colors.SubText,
				Position = UDim2.fromOffset(54, 28),
				Size = UDim2.new(1, -150, 0, 18),
				Parent = row,
			})
		end
		UIKit.label({
			Text = `x{Format.number(value)}`,
			TextSize = 22,
			FontFace = UIKit.TitleFont,
			TextColor3 = if active then GOLD else colors.SubText,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(110, 26),
			Parent = row,
		})
	end

	local function header(order: number, text: string, value: number?)
		local frame = UIKit.create("Frame", {
			Name = text,
			LayoutOrder = order,
			Size = UDim2.new(1, -12, 0, 26),
			BackgroundTransparency = 1,
			Parent = body,
		})
		UIKit.label({
			Text = text,
			TextSize = 16,
			FontFace = UIKit.TitleFont,
			TextColor3 = GOLD,
			Size = UDim2.new(1, -110, 1, 0),
			Parent = frame,
		})
		if value then
			UIKit.label({
				Text = `x{Format.number(value)}`,
				TextSize = 16,
				FontFace = UIKit.TitleFont,
				TextColor3 = GOLD,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -14, 0, 0),
				Size = UDim2.fromOffset(110, 26),
				Parent = frame,
			})
		end
	end

	local function renderLuck()
		local player = Players.LocalPlayer
		local total = player:GetAttribute("EffectiveLuck")
		total = if type(total) == "number" and total == total then total else 1
		-- The total, big, as the product of what follows.
		local hero = UIKit.create("Frame", {
			Name = "Total",
			LayoutOrder = 1,
			Size = UDim2.new(1, -12, 0, 70),
			BackgroundTransparency = 1,
			Parent = body,
		})
		local clover = Icons.image(hero, "Luck", 60)
		if clover then
			clover.Position = UDim2.fromOffset(4, 5)
		end
		UIKit.label({
			Text = `x{Format.number(total)} Luck`,
			TextSize = 32,
			FontFace = UIKit.TitleFont,
			TextColor3 = GOLD,
			Position = UDim2.fromOffset(76, 6),
			Size = UDim2.new(1, -80, 0, 36),
			Parent = hero,
		})
		UIKit.label({
			Text = "Every multiplier below, multiplied together",
			TextSize = 15,
			TextColor3 = colors.SubText,
			Position = UDim2.fromOffset(76, 42),
			Size = UDim2.new(1, -80, 0, 18),
			Parent = hero,
		})
		local lastingRows, boostRows = {}, {}
		local boosts = 1
		for _, entry in luckSources() do
			local value = tonumber(entry.Value) or 1
			local active = math.abs(value - 1) > 1e-9
			-- A source this table doesn't know still shows when active, so the rows always add up.
			local info = SOURCES[entry.Name]
				or (if active then { Name = tostring(entry.Name), Icon = "Streak", Order = 90 } else nil)
			if info and (active or info.Hint) then
				local lasting = Config.LastingLuck.Sources[entry.Name] == true
				table.insert(if lasting then lastingRows else boostRows, { Info = info, Value = value })
				if not lasting then
					boosts *= value
				end
			end
		end
		local function byOrder(a, b)
			return a.Info.Order < b.Info.Order
		end
		table.sort(lastingRows, byOrder)
		table.sort(boostRows, byOrder)
		header(2, "Lasting Luck (sets your seal)", lastingLuck())
		for index, row in lastingRows do
			sourceRow(10 + index, row.Info, row.Value)
		end
		header(50, "Boosts right now", boosts)
		for index, row in boostRows do
			sourceRow(60 + index, row.Info, row.Value)
		end
		UIKit.label({
			LayoutOrder = 100,
			Text = "Spirit captures add their own hunt luck on top for that capture.",
			TextSize = 14,
			TextColor3 = colors.SubText,
			TextWrapped = true,
			Size = UDim2.new(1, -12, 0, 36),
			Parent = body,
		})
	end

	local function renderSeals()
		local ladder = Config.SealLadder
		local luck = lastingLuck()
		local index, tier = SealLadder.tierFor(ladder, luck)
		local fraction, nextTier = SealPanel.progress(ladder, luck)

		-- Your seal and the bar to the next.
		local hero = UIKit.create("Frame", {
			Name = "Current",
			LayoutOrder = 1,
			Size = UDim2.new(1, -12, 0, 112),
			BackgroundTransparency = 1,
			Parent = body,
		})
		local big = SealPanel.disc(hero, rgb(tier.Color), 92)
		big.Position = UDim2.fromOffset(4, 10)
		UIKit.label({
			Text = tier.Name,
			TextSize = 26,
			FontFace = UIKit.TitleFont,
			Position = UDim2.fromOffset(110, 8),
			Size = UDim2.new(1, -116, 0, 30),
			Parent = hero,
		})
		UIKit.label({
			Text = `x{Format.number(luck)} Lasting Luck`,
			TextSize = 17,
			TextColor3 = colors.SubText,
			Position = UDim2.fromOffset(110, 38),
			Size = UDim2.new(1, -116, 0, 22),
			Parent = hero,
		})
		UIKit.brightBar({
			Position = UDim2.fromOffset(110, 64),
			Size = UDim2.new(1, -116, 0, 16),
			Parent = hero,
		}, fraction, GOLD)
		UIKit.label({
			Text = if nextTier
				then `Next: {nextTier.Name} at x{Format.number(nextTier.Luck)}`
				else "The highest seal there is",
			TextSize = 16,
			Position = UDim2.fromOffset(110, 84),
			Size = UDim2.new(1, -116, 0, 20),
			Parent = hero,
		})

		-- Every seal, weakest at the top and stronger going down (like Showcases).
		local currentRow: Frame? = nil
		for i = 1, #ladder do
			local each = ladder[i]
			local reached = i <= index
			local row = UIKit.create("Frame", {
				Name = each.Name,
				LayoutOrder = 10 + i,
				Size = UDim2.new(1, -12, 0, ROW_HEIGHT),
				BackgroundColor3 = if i == index then Color3.fromRGB(255, 220, 140) else Color3.fromRGB(46, 38, 64),
				BackgroundTransparency = if i == index then 0.72 else 0.35,
				BorderSizePixel = 0,
				Parent = body,
			}, { UIKit.corner(12) })
			if i == index then
				UIKit.create("UIStroke", { Color = GOLD, Thickness = 2, Parent = row })
				currentRow = row
			end
			local disc = SealPanel.disc(row, rgb(each.Color), 44, not reached)
			disc.Position = UDim2.fromOffset(8, (ROW_HEIGHT - 44) / 2)
			UIKit.label({
				Text = each.Name,
				TextSize = 19,
				FontFace = UIKit.TitleFont,
				TextColor3 = if reached then colors.Text else colors.SubText,
				Position = UDim2.fromOffset(62, 6),
				Size = UDim2.new(1, -150, 0, 24),
				Parent = row,
			})
			UIKit.label({
				Text = `x{Format.number(each.Luck)} Lasting Luck`,
				TextSize = 14,
				TextColor3 = colors.SubText,
				Position = UDim2.fromOffset(62, 30),
				Size = UDim2.new(1, -150, 0, 18),
				Parent = row,
			})
			UIKit.label({
				Text = if i == index then "YOU" elseif reached then "\u{2713}" elseif i == index + 1 then "NEXT" else "",
				TextSize = if reached and i ~= index then 24 else 16,
				FontFace = UIKit.TitleFont,
				TextColor3 = if i == index or reached then GOLD else colors.Text,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -12, 0.5, 0),
				Size = UDim2.fromOffset(80, 26),
				Parent = row,
			})
		end
		UIKit.label({
			LayoutOrder = 100,
			Text = "Lasting Luck: the Luck upgrade, Rebirths, passes, the Codex and Showcases. Potions and events don't count.",
			TextSize = 15,
			TextColor3 = colors.SubText,
			TextWrapped = true,
			Size = UDim2.new(1, -12, 0, 40),
			Parent = body,
		})
		-- Scrolled only as far as needed for your seal to show whole (from the top otherwise).
		body.CanvasPosition = Vector2.zero
		local row = currentRow
		if row and not keepScroll then
			task.defer(function()
				if not row.Parent then
					return
				end
				-- Absolute sizes are on screen (the menu has a UIScale); the canvas is not.
				local scale = row.AbsoluteSize.Y / ROW_HEIGHT
				local overflow = (row.AbsolutePosition.Y + row.AbsoluteSize.Y)
					- (body.AbsolutePosition.Y + body.AbsoluteSize.Y)
				if scale > 0 and overflow > 0 then
					body.CanvasPosition = Vector2.new(0, math.ceil(overflow / scale) + 12)
				end
			end)
		end
	end

	render = function()
		clear()
		if tab == "Luck" then
			renderLuck()
			body.CanvasPosition = Vector2.zero
		else
			renderSeals()
		end
	end

	-- Live updates (a potion running out, Server Luck) keep the scroll where the player left it.
	for _, attribute in { "LastingLuck", "LuckSources", "EffectiveLuck" } do
		Players.LocalPlayer:GetAttributeChangedSignal(attribute):Connect(function()
			if panel.Visible then
				local scroll = body.CanvasPosition
				keepScroll = true
				render()
				keepScroll = false
				body.CanvasPosition = scroll
			end
		end)
	end

	return {
		Toggle = function()
			if panel.Visible then
				panel.Visible = false
			else
				render()
				UIKit.show(panel)
			end
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return SealPanel
