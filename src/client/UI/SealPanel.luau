-- Seal ladder menu (Dec 14, Denis: "jade/blood seal progress should be viewed somewhere"). Opened by
-- tapping the luck pill (HUD). Your seal stands at the top with a bar to the next one, then every
-- seal of Config.SealLadder as a coloured disc, weakest first: reached ones lit with a tick, the
-- next one marked, the rest dimmed. Seals follow Lasting Luck (Config.LastingLuck: Core Luck, Rebirths, passes,
-- Codex, Showcases; potions and events don't count), so the bar measures that, on a log scale
-- (each seal is about x3 the last).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local SealLadder = require(ReplicatedStorage.Shared.SealLadder)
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

local function lastingLuck(): number
	local value = Players.LocalPlayer:GetAttribute("LastingLuck")
	return if type(value) == "number" and value == value then value else 1
end

function SealPanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	local panel, content = UIKit.modal(screen, "SealMenu", "Seal Ladder", colors.Gold, Vector2.new(520, 600), "Luck")
	local body = UIKit.scrollList(content, 8)

	local function render()
		for _, child in body:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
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
			Text = "Lasting Luck: Core Luck, Rebirths, passes, the Codex and Showcases. Potions and events don't count.",
			TextSize = 15,
			TextColor3 = colors.SubText,
			TextWrapped = true,
			Size = UDim2.new(1, -12, 0, 40),
			Parent = body,
		})
		-- Scrolled only as far as needed for your seal to show whole (from the top otherwise).
		body.CanvasPosition = Vector2.zero
		local row = currentRow
		if row then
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

	Players.LocalPlayer:GetAttributeChangedSignal("LastingLuck"):Connect(function()
		if panel.Visible then
			render()
		end
	end)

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
