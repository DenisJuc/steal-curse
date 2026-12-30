-- Rebirth menu (Shared/Rebirth). Before/after cards for the permanent income and luck
-- multipliers, short Lose / Keep lists, a thick CE bar toward the cost and a big jade "Rebirth"
-- price button (it reads "Need X CE" until you can pay) that asks for a second tap to confirm. RESETS/KEEPS follow BalanceTrials.rebirthModel()
-- (Live vs SoftCap_P4 B+). Numbers come from shared Rebirth math; the server re-checks the cost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local ClientSettings = require(ReplicatedStorage.Shared.ClientSettings)
local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Format = require(ReplicatedStorage.Shared.Format)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local Rebirth = require(ReplicatedStorage.Shared.Rebirth)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local RebirthRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Rebirth") :: RemoteFunction

local RebirthPanel = {}

local ARROW = "\u{2192}"
local CONFIRM_SECONDS = 4
local LINE_HEIGHT = 30
local PROGRESS_HEIGHT = 36
-- "Unlocks" row: what the next Rebirth opens (luck rank cap, pedestal level cap, a slot, better slips).
local UNLOCK_HEIGHT = 34
-- "Within reach" pill under it (Config.RebirthChase): the next big find to aim for.
local CHASE_HEIGHT = 34

local LIVE_RESETS = { "CE", "Pedestal levels", "Skill ranks" }
local LIVE_KEEPS = {
	"Relics and slots",
	"Codex and titles",
	"Showcases",
	"Mastery and potions",
}
local BPLUS_RESETS = { "CE" }
local BPLUS_KEEPS = {
	"Skills and pedestals",
	"Relics and Codex",
	"Rebirth bonuses",
}

-- The icon beside each Lose / Keep line (UI pass 2026-11-09), matched on the line's first words.
local LINE_ICONS = {
	{ "CE", "CursedEnergy" },
	{ "Skill", "Upgrades" },
	{ "Pedestal", "Pedestals" },
	{ "Relics", "Backpack" },
	{ "Codex", "Codex" },
	{ "Showcase", "Pedestals" },
	{ "Zone mastery", "Streak" },
	{ "Mastery", "Streak" },
	{ "Rebirth", "Rebirth" },
}
local function lineIcon(line: string): string?
	for _, pair in LINE_ICONS do
		if string.sub(line, 1, #pair[1]) == pair[1] then
			return pair[2]
		end
	end
	return nil
end

local function listsForModel(model: string): ({ string }, { string })
	if model == "BPlus" then
		return BPLUS_RESETS, BPLUS_KEEPS
	end
	if BalanceTrials.coreLoopPresentation() then
		local keeps = {
			"Relics and pedestal slots",
			"Codex, titles and bonuses",
			"Showcases and lanterns",
			"Zone mastery and potions",
		}
		return LIVE_RESETS, keeps
	end
	return LIVE_RESETS, LIVE_KEEPS
end

function RebirthPanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	local settings = BalanceTrials.rebirthSettings(Config.Rebirth)
	local jade = "#" .. colors.Jade:ToHex()
	local model = BalanceTrials.rebirthModel()
	local RESETS, KEEPS = listsForModel(model)

	-- Layout heights (content space). The panel is sized to fit them (it used to leave a big empty
	-- band under the button).
	local STAT_Y, STAT_H = 34, 104
	local LIST_Y = STAT_Y + STAT_H + 12
	local listH = 26 + 8 + math.max(#RESETS, #KEEPS) * LINE_HEIGHT + 20
	local unlockY = LIST_Y + listH + 10
	local chaseY = unlockY + UNLOCK_HEIGHT + 8
	local progressY = chaseY + CHASE_HEIGHT + 10
	local contentH = progressY + PROGRESS_HEIGHT + 32 + 60 + 12
	-- Window chrome: 10 px padding top and bottom plus the 46 px header.
	local panelH = contentH + 20 + 46
	local panel, frame = UIKit.modal(screen, "RebirthMenu", "REBIRTH", colors.Jade, Vector2.new(560, panelH), "Rebirth")
	-- The layout scrolls when the window is shorter than it (Dec 10 phone pass: on a phone the
	-- window is about half as tall and the Rebirth button fell off the bottom). On a big screen the
	-- window fits it and nothing scrolls.
	local content = UIKit.create("ScrollingFrame", {
		Name = "Scroll",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.fromOffset(0, contentH),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = colors.Trim,
		Parent = frame,
	})

	local heading = UIKit.label({
		Name = "Count",
		RichText = true,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 26),
		Parent = content,
	})

	-- A Shop-style tinted card with the thing's own icon (CE gem / luck clover) and its before ->
	-- after value (UI pass 2026-11-09).
	local function statCard(x: number, title: string, tint: Color3, iconKey: string): TextLabel
		local card = UIKit.create("Frame", {
			Position = UDim2.new(x, if x > 0 then 6 else 0, 0, STAT_Y),
			Size = UDim2.new(0.5, -6, 0, STAT_H),
			ClipsDescendants = true,
			Parent = content,
		}, { UIKit.corner(12) })
		UIKit.skinTintCard(card, tint)
		local icon = Icons.image(card, iconKey, 62)
		local left = 10
		if icon then
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 10, 0.5, 0)
			left = 80
		end
		UIKit.label({
			Text = title,
			TextSize = 18,
			TextColor3 = Color3.fromRGB(230, 222, 240),
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(left, 14),
			Size = UDim2.new(1, -left - 8, 0, 22),
			Parent = card,
		})
		return UIKit.label({
			RichText = true,
			TextSize = 30,
			TextScaled = true,
			TextStrokeTransparency = 0.5,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(left, 42),
			Size = UDim2.new(1, -left - 8, 0, 38),
			Parent = card,
		})
	end
	local incomeValue = statCard(0, "Income forever", colors.Gold, "CursedEnergy")
	local luckValue = statCard(0.5, "Luck forever", colors.Accent, "Luck")
	for _, value in { incomeValue, luckValue } do
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 16, Parent = value })
	end

	-- Lose (red) and Keep (green) cards, each line with its own icon.
	local function list(x: number, title: string, color: Color3, lines: { string })
		local column = UIKit.create("Frame", {
			Position = UDim2.new(x, if x > 0 then 6 else 0, 0, LIST_Y),
			Size = UDim2.new(0.5, -6, 0, listH),
			Parent = content,
		}, { UIKit.corner(12), UIKit.padding(10) })
		UIKit.skinTintCard(column, color, 0.35)
		UIKit.label({
			Text = title,
			FontFace = UIKit.TitleFont,
			TextSize = 22,
			TextColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1, 0, 0, 26),
			Parent = column,
		})
		local mark = if color == colors.Red then "\u{00D7}" else "\u{2713}"
		for index, line in lines do
			local y = 34 + (index - 1) * LINE_HEIGHT
			local key = lineIcon(line)
			local icon = if key then Icons.image(column, key, LINE_HEIGHT - 4) else nil
			if icon then
				icon.Position = UDim2.fromOffset(0, y)
			else
				UIKit.label({
					Text = mark,
					TextSize = 20,
					TextColor3 = color,
					TextXAlignment = Enum.TextXAlignment.Center,
					Position = UDim2.fromOffset(0, y),
					Size = UDim2.fromOffset(LINE_HEIGHT - 4, LINE_HEIGHT - 4),
					Parent = column,
				})
			end
			UIKit.label({
				Text = line,
				TextSize = 18,
				TextScaled = true,
				Position = UDim2.fromOffset(LINE_HEIGHT + 2, y + 3),
				Size = UDim2.new(1, -(LINE_HEIGHT + 2), 0, LINE_HEIGHT - 10),
				Parent = column,
			})
		end
	end
	list(0, "Lose", colors.Red, RESETS)
	list(0.5, "Keep", colors.Jade, KEEPS)

	-- One chip per thing the next Rebirth unlocks: its icon, then "before -> after".
	local unlockLayout = UIKit.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	local unlockFit = UIKit.create("UIScale", { Name = "Fit" })
	local unlockRow = UIKit.create("Frame", {
		Name = "Unlocks",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, unlockY + UNLOCK_HEIGHT / 2),
		Size = UDim2.new(1, 0, 0, UNLOCK_HEIGHT),
		Parent = content,
	}, { unlockLayout, unlockFit })
	-- Four chips (Rebirths 1 and 3) are wider than the window: the row shrinks to fit.
	local function fitUnlocks()
		local chips = unlockLayout.AbsoluteContentSize.X
		if chips <= 0 then
			return
		end
		local scale = math.min(1, unlockFit.Scale * content.AbsoluteWindowSize.X / (chips + 4))
		if math.abs(scale - unlockFit.Scale) > 0.01 then
			unlockFit.Scale = scale
		end
	end
	unlockLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitUnlocks)
	content:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fitUnlocks)
	local function unlockChip(order: number, iconKey: string, text: string)
		local chip = UIKit.create("Frame", {
			Name = `Unlock{order}`,
			LayoutOrder = order,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, UNLOCK_HEIGHT),
			BackgroundColor3 = colors.Card,
			Parent = unlockRow,
		}, {
			UIKit.corner(10),
			UIKit.stroke(colors.Jade, 1, 0.5),
			UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 10) }),
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		local icon = Icons.image(chip, iconKey, UNLOCK_HEIGHT - 6)
		if icon then
			icon.LayoutOrder = 1
		end
		UIKit.label({
			Text = text,
			RichText = true,
			TextSize = 17,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, UNLOCK_HEIGHT),
			LayoutOrder = 2,
			Parent = chip,
		})
	end
	local function refreshUnlocks(count: number)
		for _, child in unlockRow:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local eco = Config.Economy
		local luckNow, luckNext = SkillConfig.coreLuckCap(count), SkillConfig.coreLuckCap(count + 1)
		if luckNext > luckNow then
			unlockChip(1, "Luck", `Luck rank {luckNow} {ARROW} <font color="{jade}">{luckNext}</font>`)
		end
		local levelNow, levelNext = Economy.maxLevel(eco, count), Economy.maxLevel(eco, count + 1)
		if levelNext > levelNow then
			unlockChip(2, "Pedestals", `Pedestal Lv {levelNow} {ARROW} <font color="{jade}">{levelNext}</font>`)
		end
		for slot = 1, Config.Plots.MaxPedestals do
			if Economy.slotRebirths(eco, slot) == count + 1 then
				unlockChip(3, "Pedestals", `<font color="{jade}">Pedestal {slot}</font>`)
			end
		end
		-- The Rebirth that unlocks the lantern companions says so.
		if ClientSettings.rebirthsFor("RebirthLook", "Lanterns") == count + 1 then
			unlockChip(4, "Rebirth", `<font color="{jade}">Lantern companions</font>`)
		end
		-- The Fortune Slips gifts give from then on are this tier's.
		for _, floor in Config.SlipFloors do
			local slip = ItemConfig.SlipByTier[floor.Tier]
			if floor.Rebirths == count + 1 and slip then
				unlockChip(5, slip.Icon, `<font color="#{UIKit.tierColor(floor.Tier):ToHex()}">{slip.Name}s</font>`)
			end
		end
	end

	-- Dec 15 (Denis approved): "Within reach: Ethereal relics" in the tier's colour, so every 2-3
	-- Rebirths name the next big find (tests/progressionMap).
	local chaseRow = UIKit.create("Frame", {
		Name = "Chase",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, chaseY),
		Size = UDim2.new(1, 0, 0, CHASE_HEIGHT),
		Parent = content,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local chasePill = UIKit.create("Frame", {
		Name = "Pill",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, CHASE_HEIGHT),
		BackgroundColor3 = colors.Card,
		Visible = false,
		Parent = chaseRow,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(colors.Gold, 1, 0.3),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 14) }),
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local chaseIcon = Icons.image(chasePill, "Codex", CHASE_HEIGHT - 6)
	if chaseIcon then
		chaseIcon.LayoutOrder = 1
	end
	local chaseLabel = UIKit.label({
		Name = "Text",
		RichText = true,
		TextSize = 17,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, CHASE_HEIGHT),
		LayoutOrder = 2,
		Parent = chasePill,
	})
	local function refreshChase(count: number)
		local row = Rebirth.chaseFor(Config.RebirthChase :: any, count + 1)
		chasePill.Visible = row ~= nil
		if row then
			local tier = RarityConfig.Get(row.Tier)
			local color = if tier then tier.Color else "#FFFFFF"
			chaseLabel.Text = `Within reach: <font color="{color}"><b>{row.Text}</b></font>`
		end
	end

	local track = UIKit.create("Frame", {
		Name = "Progress",
		Position = UDim2.fromOffset(0, progressY),
		Size = UDim2.new(1, 0, 0, PROGRESS_HEIGHT),
		BackgroundColor3 = colors.Track,
		BorderSizePixel = 0,
		Parent = content,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(colors.Trim, 1, 0.5),
	})
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.Jade,
		BorderSizePixel = 0,
		Parent = track,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local progressText = UIKit.label({
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = track,
	})

	local status = UIKit.label({
		TextSize = 18,
		TextColor3 = colors.SubText,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, progressY + PROGRESS_HEIGHT + 4),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = content,
	})

	local confirming = false
	local busy = false
	local rebirthButton: TextButton
	local refresh: () -> ()

	local function cost(): number
		return Rebirth.cost(settings, player:GetAttribute("Rebirths") or 0)
	end

	rebirthButton = UIKit.priceButton({
		Name = "RebirthButton",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, progressY + PROGRESS_HEIGHT + 32),
		Size = UDim2.fromOffset(340, 60),
		TextSize = 24,
		Parent = content,
	}, "Rebirth", cost(), function()
		if busy or (player:GetAttribute("CE") or 0) + 1e-9 < cost() then
			Motion.deny(rebirthButton)
			return
		end
		if not confirming then
			confirming = true
			refresh()
			task.delay(CONFIRM_SECONDS, function()
				if confirming then
					confirming = false
					refresh()
				end
			end)
			return
		end
		confirming = false
		busy = true
		task.spawn(function()
			local ok, result = pcall(function()
				return RebirthRemote:InvokeServer("Rebirth")
			end)
			busy = false
			if ok and type(result) == "table" and result.Message then
				status.Text = result.Message
				status.TextColor3 = if result.Ok then colors.Jade else colors.Red
				if result.Ok then
					Motion.purchased(panel)
					-- The menu sits over the character, so it closes for the rebirth burst (LevelUpBurst
					-- waits for it). Dec 5, Denis: "the menu is literally hiding it".
					task.delay(0.3, function()
						panel.Visible = false
						confirming = false
					end)
					if model == "BPlus" then
						status.Text ..= " Keep sealing — Luck and income are permanently higher."
					end
				end
			end
			refresh()
		end)
	end)

	function refresh()
		local count = player:GetAttribute("Rebirths") or 0
		local ce = player:GetAttribute("CE") or 0
		local price = Rebirth.cost(settings, count)
		local modeTag = ""
		heading.Text = `Rebirths: <b>{count}</b> {ARROW} <font color="{jade}">{count + 1}</font>{modeTag}`
		refreshUnlocks(count)
		refreshChase(count)
		incomeValue.Text = `x{Format.multiplier(Rebirth.incomeMultiplier(settings, count))} {ARROW} <font color="{jade}">x{Format.multiplier(
			Rebirth.incomeMultiplier(settings, count + 1)
		)}</font>`
		luckValue.Text = `x{Format.multiplier(Rebirth.luckMultiplier(settings, count))} {ARROW} <font color="{jade}">x{Format.multiplier(
			Rebirth.luckMultiplier(settings, count + 1)
		)}</font>`
		fill.Size = UDim2.fromScale(math.clamp(ce / price, 0, 1), 1)
		progressText.Text = `{Format.ce(ce)} / {Format.ce(price)} CE`
		local affordable = ce + 1e-9 >= price
		if affordable then
			UIKit.setPrice(rebirthButton, if confirming then "Tap again!" else "Rebirth", price)
		else
			UIKit.setPrice(rebirthButton, "Need", price - ce)
		end
		UIKit.setAffordable(rebirthButton, affordable and not busy, price)
		if confirming then
			UIKit.skinButton(rebirthButton, "Danger")
		end
	end

	player:GetAttributeChangedSignal("CE"):Connect(function()
		if panel.Visible then
			refresh()
		end
	end)
	player:GetAttributeChangedSignal("Rebirths"):Connect(refresh)
	refresh()

	return {
		Toggle = function()
			if UIKit.toggle(panel) then
				confirming = false
				-- The Resets / You keep boxes already say what happens; only add what they don't.
				status.Text = ""
				status.TextColor3 = colors.SubText
				refresh()
			end
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
				confirming = false
			end
		end,
	}
end

return RebirthPanel
