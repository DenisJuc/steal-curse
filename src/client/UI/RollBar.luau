-- Bottom-center ROLL bar (Slice 9): Backpack on the left, Upgrades (skill tree) on the right.
-- With Auto Roll on, the middle is only a slim "AUTO ROLL" pill that fills as the next scan
-- charges (NextScanAt / ScanInterval attributes); rolls fire by themselves and only the roll
-- animation shows. With it off, the ROLL button appears (pill underneath): an omikuji box
-- (OmikujiBox) that fills with gold, rocks with "ROLL!" when charged and waits for a press (click,
-- R key, L1 on a gamepad); pressing rattles it and rolls. Clicking the pill toggles.
-- The server decides everything; this only shows the charge and sends RollNow / SetAutoRoll.
-- Upgrades carries a "!" badge while a skill tree node you can open is affordable (after a look at
-- the tree, only again once CE has doubled).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Format = require(ReplicatedStorage.Shared.Format)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local OmikujiBox = require(script.Parent.OmikujiBox)
local RollReel = require(script.Parent.RollReel)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RollNow = Remotes:WaitForChild("RollNow") :: RemoteEvent
local SetAutoRoll = Remotes:WaitForChild("SetAutoRoll") :: RemoteEvent

local RollBar = {}

export type Callbacks = {
	OnBackpack: () -> (),
	OnUpgrades: () -> (),
}

local ROLL_SIZE = 112
local BOX_SIZE = Vector2.new(78, 102)
-- The charge lights the lacquer up from the bottom (bright red over the dark box).
local CHARGE_COLOR = Color3.fromRGB(235, 82, 58)
local SIDE_SIZE = 76
-- The Auto Roll switch under the box; taller on phones (Dec 10 phone pass: 26 read as a 17-21 px
-- strip, too thin for a thumb; 54 is about 43 px under the HUD's 0.8 scale).
local AUTO_HEIGHT = 26
local AUTO_COMPACT_HEIGHT = 74 -- 44 px on screen at the 0.6 phone scale (Dec 12)

local function sideButton(parent: Instance, name: string, caption: string, order: number): (TextButton, Frame)
	local slot = UIKit.slot(parent, name .. "Slot", UDim2.fromOffset(SIDE_SIZE, SIDE_SIZE), order)
	local button = UIKit.create("TextButton", {
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Parent = slot,
	}, { UIKit.corner(16) })
	UIKit.fill(button)
	-- No box (Dec 9 restyle): the icon floats with its name under it.
	UIKit.floatIcon(button)
	Motion.button(button)
	UIKit.iconCaption(button, caption, 15)
	return button, slot
end

-- The icon centered in a side button at full size (the caption hangs below the button).
local function sideIcon(button: TextButton, key: string)
	local icon = Icons.draw(button, key)
	if not icon then
		return
	end
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0.5, 0, 0.5, -3)
	local scale = icon:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = math.max(scale.Scale, 1.25)
	end
end

-- Transparency sequence that shows the bottom `fraction` of a vertical gradient.
local function fillSequence(fraction: number): NumberSequence
	if fraction <= 0.001 then
		return NumberSequence.new(1)
	elseif fraction >= 0.999 then
		return NumberSequence.new(0)
	end
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(fraction, 0),
		NumberSequenceKeypoint.new(math.min(fraction + 0.001, 0.999), 1),
		NumberSequenceKeypoint.new(1, 1),
	})
end

function RollBar.Start(screen: ScreenGui, callbacks: Callbacks): { Frame: Frame, SetSideVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors

	local bar = UIKit.create("Frame", {
		Name = "RollBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(SIDE_SIZE * 2 + ROLL_SIZE + 40, ROLL_SIZE + 30),
		BackgroundTransparency = 1,
		Parent = screen,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Top,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 20),
		}),
	})
	UIKit.scaler(bar)
	UIKit.hideUnderMenus(screen, bar)

	local backpack, backpackSlot = sideButton(bar, "BackpackButton", "Backpack", 1)
	sideIcon(backpack, "Backpack")
	backpack.Activated:Connect(callbacks.OnBackpack)

	local middle = UIKit.create("Frame", {
		Name = "Middle",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(ROLL_SIZE, ROLL_SIZE + 30),
		BackgroundTransparency = 1,
		Parent = bar,
	})
	-- The ROLL button is the omikuji box (the same one the roll animation rattles): the charge fills
	-- it from the bottom in gold, and the caption on its bottom edge shows the timer, "ROLL!" or FULL.
	-- `roll` holds the box and does the charged rocking; the box is the button (and shakes).
	local roll = UIKit.create("Frame", {
		Name = "RollButton",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(ROLL_SIZE / 2, math.round(ROLL_SIZE * 0.47)),
		Size = UDim2.fromOffset(BOX_SIZE.X, BOX_SIZE.Y),
		Parent = middle,
	})
	local box = OmikujiBox.draw(roll, BOX_SIZE, 1, "TextButton") :: TextButton
	Motion.button(box)
	local rollStroke = box:FindFirstChildOfClass("UIStroke") :: UIStroke
	local charge = UIKit.create("Frame", {
		Name = "Charge",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = CHARGE_COLOR,
		BackgroundTransparency = 0.35,
		ZIndex = 1,
		Parent = box,
	}, { UIKit.corner(math.round(8 * BOX_SIZE.X / 66)) })
	local gradient = UIKit.create("UIGradient", { Rotation = -90, Parent = charge })
	local rollLabel = UIKit.iconCaption(box, "ROLL", 20)

	-- The Auto Roll switch, under the ROLL box: with Auto Roll on it fills up as the next roll
	-- charges; off, it reads "Auto Roll: OFF".
	local auto = UIKit.button({
		Name = "AutoRoll",
		Text = "",
		Parent = middle,
	})
	OmikujiBox.SetLauncher(box, auto)
	local autoFill = UIKit.create("Frame", {
		Name = "Charge",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.Accent,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = auto,
	}, { UIKit.corner(8) })
	local autoLabel = UIKit.label({
		Name = "Label",
		TextSize = 14,
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = auto,
	})

	local upgrades, upgradesSlot = sideButton(bar, "UpgradesButton", "Upgrades", 3)
	sideIcon(upgrades, "Upgrades")
	upgrades.Activated:Connect(callbacks.OnUpgrades)
	local upgradeBadge = UIKit.label({
		Name = "AffordBadge",
		Text = "!",
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = colors.Red,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(24, 24),
		ZIndex = 10,
		Visible = false,
		Parent = upgrades,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = upgradeBadge })
	UIKit.stroke(colors.Text, 2, 0).Parent = upgradeBadge
	Motion.badge(upgradeBadge)
	-- Dec 14 (Denis approved): a gold Luck chip with "+N" on the button's top-left while Core Luck
	-- ranks under this Rebirth's cap are unbought and CE in hand plus CE waiting at home pays for
	-- them. The Dec 13-14 playtests sat at the R6-8 luck plateau with those ranks affordable for
	-- hours (CE left on the pads); tests/progressionRestructure. After a look at the tree it waits
	-- for another rank (or a Rebirth).
	local luckChip = UIKit.create("Frame", {
		Name = "LuckRanksChip",
		BackgroundColor3 = colors.Gold,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(-10, 4),
		Size = UDim2.fromOffset(52, 26),
		ZIndex = 10,
		Visible = false,
		Parent = upgrades,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.stroke(colors.Text, 2, 0).Parent = luckChip
	local luckChipIcon = Icons.image(luckChip, "Luck", 20)
	if luckChipIcon then
		luckChipIcon.AnchorPoint = Vector2.new(0, 0.5)
		luckChipIcon.Position = UDim2.new(0, 3, 0.5, 0)
		luckChipIcon.ZIndex = 11
	end
	local luckChipLabel = UIKit.label({
		Name = "Count",
		Text = "",
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(20, 0),
		Size = UDim2.new(1, -22, 1, 0),
		ZIndex = 11,
		Parent = luckChip,
	})
	Motion.badge(luckChip)
	local luckSeen, luckSeenRebirths, luckSeenRank = 0, -1, 0
	local function luckRanksReady(): number
		local node = SkillConfig.ById.CoreLuck
		local rank = player:GetAttribute("Skill_CoreLuck") or 0
		local rebirths = player:GetAttribute("Rebirths") or 0
		local room = BalanceTrials.skillMaxRank("CoreLuck", rebirths) - rank
		if not node or room <= 0 then
			return 0
		end
		local budget = (player:GetAttribute("CE") or 0) + (player:GetAttribute("StoredCE") or 0)
		local ranks = SkillConfig.affordable(node, rank, budget, room, BalanceTrials.coreLuckCostOverride(), rebirths)
		return ranks
	end
	local function refreshLuckChip()
		local ready = luckRanksReady()
		local rebirths = player:GetAttribute("Rebirths") or 0
		local rank = player:GetAttribute("Skill_CoreLuck") or 0
		if rebirths ~= luckSeenRebirths then
			luckSeen = 0
		elseif rank > luckSeenRank then
			-- Ranks bought since the look lower the mark, so the next new rank shows again. Only
			-- purchases do: collecting pad CE updates StoredCE and CE one after the other, and a
			-- dip in between must not re-pop the chip.
			luckSeen = math.max(0, luckSeen - (rank - luckSeenRank))
		end
		luckSeenRank = rank
		local show = ready > luckSeen
		if show and not luckChip.Visible then
			Motion.pop(luckChip, 0, 0.25)
		end
		luckChip.Visible = show
		luckChipLabel.Text = `+{math.min(ready, 99)}`
	end
	-- After a look at the tree the badge waits until CE has doubled, so it never just stays on.
	local seenAtCE = 0
	local function refreshUpgradeBadge()
		local ce = player:GetAttribute("CE") or 0
		if seenAtCE > 0 and ce < seenAtCE * 2 then
			upgradeBadge.Visible = false
			return
		end
		local ranks = {}
		for _, node in SkillConfig.Nodes do
			ranks[node.Id] = player:GetAttribute(`Skill_{node.Id}`) or 0
		end
		local rebirths = player:GetAttribute("Rebirths") or 0
		local any = false
		for _, node in SkillConfig.Nodes do
			if
				BalanceTrials.skillNodeEnabled(node.Id)
				and SkillConfig.unlocked(node.Id, ranks)
				and ranks[node.Id] < BalanceTrials.skillMaxRank(node.Id, rebirths)
			then
				local override = if node.Id == "CoreLuck" then BalanceTrials.coreLuckCostOverride() else nil
				local cost = SkillConfig.cost(node, ranks[node.Id], override, rebirths)
				if cost and cost <= ce + 1e-9 then
					any = true
					break
				end
			end
		end
		-- The Luck chip says more; one cue on the button at a time.
		upgradeBadge.Visible = any and not luckChip.Visible
	end
	upgrades.Activated:Connect(function()
		seenAtCE = math.max(1, player:GetAttribute("CE") or 0)
		upgradeBadge.Visible = false
		luckSeen = luckRanksReady()
		luckSeenRebirths = player:GetAttribute("Rebirths") or 0
		luckSeenRank = player:GetAttribute("Skill_CoreLuck") or 0
		luckChip.Visible = false
	end)
	local function refreshCues()
		refreshLuckChip()
		refreshUpgradeBadge()
	end
	for _, name in { "CE", "Rebirths" } do
		player:GetAttributeChangedSignal(name):Connect(refreshCues)
	end
	-- Pad CE only moves the chip; the "!" (wallet CE) needs a recheck only when the chip flips.
	player:GetAttributeChangedSignal("StoredCE"):Connect(function()
		local was = luckChip.Visible
		refreshLuckChip()
		if luckChip.Visible ~= was then
			refreshUpgradeBadge()
		end
	end)
	for _, node in SkillConfig.Nodes do
		player:GetAttributeChangedSignal(`Skill_{node.Id}`):Connect(refreshCues)
	end
	refreshCues()

	local function isAuto(): boolean
		return player:GetAttribute("AutoRoll") ~= false
	end
	local wasAuto: boolean? = nil
	local function refreshAuto()
		local on = isAuto()
		-- Dec 5 (Denis): the omikuji box stays in the bar with Auto Roll on too, so every roll still
		-- shoots up out of it; the switch sits under the box either way and fills up as the next
		-- roll charges. (Before, Auto Roll hid the box and left only a wide switch.)
		local compact = UIKit.isCompact()
		local autoHeight = if compact then AUTO_COMPACT_HEIGHT else AUTO_HEIGHT
		local middleSize = Vector2.new(ROLL_SIZE, ROLL_SIZE + 4 + autoHeight)
		middle.Size = UDim2.fromOffset(middleSize.X, middleSize.Y)
		bar.Size = UDim2.fromOffset(SIDE_SIZE * 2 + middleSize.X + 40, middleSize.Y)
		roll.Visible = true
		auto.AnchorPoint = Vector2.new(0.5, 0.5)
		auto.Position = UDim2.new(0.5, 0, 1, -autoHeight / 2)
		auto.Size = UDim2.fromOffset(ROLL_SIZE, autoHeight)
		autoFill.Visible = on
		autoLabel.Text = if on then "AUTO ROLL" else "Auto Roll: OFF"
		autoLabel.TextSize = if compact then 18 else 14
		UIKit.skinButton(auto, "Dark")
		if wasAuto ~= nil and on ~= wasAuto then
			Motion.pop(auto, 0, 0.4)
		end
		wasAuto = on
	end
	player:GetAttributeChangedSignal("AutoRoll"):Connect(refreshAuto)
	UIKit.watchCompact(function()
		refreshAuto()
	end)
	auto.Activated:Connect(function()
		local on = not isAuto()
		player:SetAttribute("AutoRoll", on)
		SetAutoRoll:FireServer(on)
	end)

	local function press()
		if player:GetAttribute("RollCharged") == true then
			RollReel.NoteManualRoll()
			RollNow:FireServer()
			Motion.punch(roll, 3)
			Motion.shake(box, 120)
		end
	end
	box.Activated:Connect(press)
	Motion.shineLoop(box, 1.8, function()
		return player:GetAttribute("RollCharged") == true and player:GetAttribute("ScanPaused") ~= true
	end)
	local wasCharged = player:GetAttribute("RollCharged") == true
	player:GetAttributeChangedSignal("RollCharged"):Connect(function()
		local charged = player:GetAttribute("RollCharged") == true
		if charged and not wasCharged and not isAuto() then
			Motion.punch(roll, 2)
		end
		wasCharged = charged
	end)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonL1 then
			press()
		end
	end)

	local function refreshPaused()
		local paused = player:GetAttribute("ScanPaused") == true
		UIKit.setIconGlow(backpack, if paused then colors.Red else nil)
		if paused then
			Motion.shake(backpack, 120)
		end
	end
	player:GetAttributeChangedSignal("ScanPaused"):Connect(refreshPaused)
	refreshPaused()

	RunService.RenderStepped:Connect(function()
		if isAuto() then
			local paused = player:GetAttribute("ScanPaused") == true
			local nextAt = player:GetAttribute("NextScanAt")
			local interval = player:GetAttribute("ScanInterval")
			local fraction = 0
			if paused then
				fraction = 1
			elseif type(nextAt) == "number" and type(interval) == "number" and interval > 0 then
				fraction = math.clamp(1 - (nextAt - workspace:GetServerTimeNow()) / interval, 0, 1)
			end
			autoFill.Size = UDim2.fromScale(fraction, 1)
			autoFill.BackgroundColor3 = if paused then colors.Red else colors.Accent
			autoLabel.Text = if paused then "FULL: sell relics" else "AUTO ROLL"
			-- The box below shows the same charge (fill and timer).
		end
		if player:GetAttribute("ScanPaused") == true then
			gradient.Transparency = fillSequence(1)
			charge.BackgroundColor3 = colors.Red
			rollStroke.Color = colors.Red
			rollStroke.Thickness = 3
			roll.Rotation = 0
			rollLabel.Text = "FULL"
			rollLabel.TextColor3 = colors.Red
			return
		end
		if player:GetAttribute("RollCharged") == true then
			-- Charged: the box lights up, its rim pulses and it rocks, begging to be shaken.
			local now = os.clock()
			local pulse = 0.5 + 0.5 * math.sin(now * 8)
			gradient.Transparency = fillSequence(1)
			charge.BackgroundColor3 = CHARGE_COLOR
			rollStroke.Color = colors.Gold
			rollStroke.Thickness = 2 + pulse * 3
			roll.Rotation = math.sin(now * 6) * 4
			rollLabel.Text = "ROLL!"
			rollLabel.TextColor3 = colors.Gold
			return
		end
		rollStroke.Thickness = 2
		rollStroke.Color = colors.Gold
		charge.BackgroundColor3 = CHARGE_COLOR
		roll.Rotation = 0
		rollLabel.TextColor3 = colors.Text
		local nextAt = player:GetAttribute("NextScanAt")
		local interval = player:GetAttribute("ScanInterval")
		if type(nextAt) ~= "number" or type(interval) ~= "number" or interval <= 0 then
			gradient.Transparency = fillSequence(0)
			rollLabel.Text = "ROLL"
			return
		end
		local remaining = math.max(0, nextAt - workspace:GetServerTimeNow())
		gradient.Transparency = fillSequence(math.clamp(1 - remaining / interval, 0, 1))
		rollLabel.Text = Format.seconds(remaining)
	end)

	return {
		Frame = bar,
		-- Spirit Sight hides Backpack and Upgrades; the ROLL button stays.
		SetSideVisible = function(visible: boolean)
			backpackSlot.Visible = visible
			upgradesSlot.Visible = visible
		end,
	}
end

return RollBar
