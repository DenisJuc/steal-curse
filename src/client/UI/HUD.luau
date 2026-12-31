-- Top-left column: the Spirit Resonator box (totals; the charge lives on the ROLL button), then
-- the Cursed Energy coin counter, then Pedestals, Luck, Rebirth, Codex and Settings. Backpack and Upgrades sit in
-- the bottom RollBar. On small (phone) screens the buttons wrap into rows of three. Reads player
-- attributes only; one UIScale keeps the whole column readable on phones.
-- CE rolls up instead of jumping; a windfall (more than a few seconds of passive income at once,
-- e.g. a sale) also bursts coins into the counter, from the button that earned it (Sell) or the
-- screen center.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local CodexBook = require(ReplicatedStorage.Shared.CodexBook)
local Config = require(ReplicatedStorage.Shared.Config)
local SealLadder = require(ReplicatedStorage.Shared.SealLadder)
local SealPanel = require(script.Parent.SealPanel)
local Format = require(ReplicatedStorage.Shared.Format)
local GoalsCard = require(script.Parent.GoalsCard)
local Rebirth = require(ReplicatedStorage.Shared.Rebirth)
local Icons = require(script.Parent.Icons)
local SocialPrompts = require(script.Parent.SocialPrompts)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local HUD = {}

export type Callbacks = {
	OnShrine: () -> (),
	OnRebirth: () -> (),
	OnCodex: () -> (),
	-- Codex > Goals at a track (the collection goals card; nil = the top of the tab).
	OnGoals: ((trackId: string?) -> ())?,
	OnSettings: () -> (),
	-- Tapping the luck pill: the seal ladder (SealPanel).
	OnSeals: (() -> ())?,
}

local ICON_BUTTON_SIZE = 72
local ICON_GAP = 6
-- Rows also leave room for the caption hanging under each button.
local ROW_GAP = 16
-- Settings: a small pill under the CE counter instead of big tiles (HUD declutter,
-- 2026-11-08), so the big tiles are only the four everyday buttons.
local PILL_SIZE = Vector2.new(132, 40)
local PILL_COMPACT_HEIGHT = 74 -- 44 px on screen at the 0.6 phone scale (Dec 12)
local CE_HEIGHT = 52
-- A CE gain bigger than this many seconds of passive income counts as a windfall.
local WINDFALL_SECONDS = 5

-- Square button: the icon fills it, the name straddles its bottom edge, and a value (if any)
-- goes in a chip on the top-left corner, so no text sits on the icon.
local function iconButton(
	parent: Instance,
	name: string,
	order: number,
	caption: string,
	iconKey: string
): (TextButton, TextLabel, TextLabel)
	local slot = UIKit.slot(parent, name .. "Slot", UDim2.fromOffset(ICON_BUTTON_SIZE, ICON_BUTTON_SIZE), order)
	local button = UIKit.create("TextButton", {
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Parent = slot,
	}, { UIKit.corner(14) })
	UIKit.fill(button)
	-- No box (Dec 9 restyle): the icon floats, a little larger, with its name under it.
	UIKit.floatIcon(button)
	Motion.button(button)
	local icon = Icons.draw(button, iconKey)
	if icon then
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0.5, 0, 0.5, -3)
		local scale = icon:FindFirstChildOfClass("UIScale")
		if scale then
			scale.Scale = math.max(scale.Scale, 1.22)
		end
	end
	local label = UIKit.iconCaption(button, caption, 16)
	local chip = UIKit.iconChip(button)
	chip.Visible = false
	return button, label, chip
end

-- Small pill button: icon + name, for the rarely used entries. Same Name / slot names as the old
-- tiles, so HudUnlocks and other lookups keep working.
local function pillButton(parent: Instance, name: string, order: number, caption: string, iconKey: string): TextButton
	local slot = UIKit.slot(parent, name .. "Slot", UDim2.fromOffset(PILL_SIZE.X, PILL_SIZE.Y), order)
	local button = UIKit.create("TextButton", {
		Name = name,
		Text = caption,
		Font = UIKit.Font,
		TextSize = 18,
		TextColor3 = UIKit.Colors.Text,
		TextStrokeTransparency = 0.5,
		AutoButtonColor = false,
		Parent = slot,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.fill(button)
	UIKit.skinPanel(button)
	Motion.button(button)
	Icons.inline(button, iconKey, 26)
	return button
end

function HUD.Start(screen: ScreenGui, callbacks: Callbacks): { SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors

	local column = UIKit.create("Frame", {
		Name = "LeftColumn",
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(280, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = screen,
	}, {
		UIKit.create("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	UIKit.scaler(column)

	-- (The NEXT objective card that sat here was removed on 2026-11-09: the tutorial guides new
	-- players; after it the screen stays clear.)

	local panel = UIKit.create("Frame", {
		Name = "ResonatorPanel",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(280, 92),
		Parent = column,
	}, {
		UIKit.corner(12),
		UIKit.padding(12),
	})
	UIKit.skinPanel(panel)

	local titleLabel = UIKit.label({
		Name = "Title",
		Text = "SPIRIT RESONATOR",
		FontFace = UIKit.TitleFont,
		TextColor3 = colors.Gold,
		TextSize = 15,
		Size = UDim2.new(1, 0, 0, 18),
		Parent = panel,
	})

	local statsLabel = UIKit.label({
		Name = "Stats",
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = 16,
		Parent = panel,
	})
	local capturesLabel = UIKit.label({
		Name = "Captures",
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = colors.Cyan,
		TextSize = 16,
		Parent = panel,
	})

	-- Cursed Energy: a coin pill in a fixed slot so its bounce never moves the buttons below.
	local ceSlot = UIKit.slot(column, "CursedEnergySlot", UDim2.fromOffset(250, CE_HEIGHT), 2)
	local cePill = UIKit.create("Frame", {
		Name = "CursedEnergy",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = ceSlot,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.skinPanel(cePill, colors.Gold)
	local coinIcon = UIKit.coin(36)
	coinIcon.AnchorPoint = Vector2.new(0, 0.5)
	coinIcon.Position = UDim2.new(0, 7, 0.5, 0)
	coinIcon.Parent = cePill
	local ceLabel = UIKit.label({
		Name = "Amount",
		TextColor3 = colors.Gold,
		TextSize = 28,
		TextStrokeTransparency = 0.4,
		Position = UDim2.fromOffset(50, 3),
		Size = UDim2.new(1, -60, 0, 30),
		Parent = cePill,
	})
	-- Income per second under the total (Dec 9, first-10-minutes pass: new players couldn't see
	-- what their pedestals earn without opening the Pedestals menu).
	local rateLabel = UIKit.label({
		Name = "Rate",
		Text = "",
		TextColor3 = colors.Jade,
		TextSize = 16,
		TextStrokeTransparency = 0.4,
		Position = UDim2.fromOffset(51, 31),
		Size = UDim2.new(1, -60, 0, 16),
		Parent = cePill,
	})
	-- Dec 14 (Denis approved; collecting stays manual): CE waiting on your pads shows beside the
	-- rate once it is more than a few seconds of income ("+2.3B/s · 41B at home"), and turns into
	-- a gold "Collect 41B: Rebirth!" when collecting it would pay for the next Rebirth. Long
	-- testers sat in the wild for hours with their income piling up unseen.
	rateLabel.RichText = true
	local STORED_SECONDS = 20
	local storedPulse: Tween? = nil
	local function refreshRate()
		local perSecond = player:GetAttribute("IncomePerSec") or 0
		local stored = player:GetAttribute("StoredCE")
		stored = if type(stored) == "number" and stored == stored then stored else 0
		local ce = player:GetAttribute("CE") or 0
		local cost = Rebirth.cost(BalanceTrials.rebirthSettings(Config.Rebirth), player:GetAttribute("Rebirths") or 0)
		local showStored = stored > math.max(1, perSecond * STORED_SECONDS)
		-- Any amount that completes the Rebirth counts, even under the "at home" threshold.
		local unlocksRebirth = stored > 0 and ce + 1e-9 < cost and ce + stored + 1e-9 >= cost
		if unlocksRebirth then
			rateLabel.Text = `Collect {Format.ce(stored)}: Rebirth!`
			rateLabel.TextColor3 = colors.Gold
		elseif perSecond <= 0 and not showStored then
			rateLabel.Text = "Place a relic to earn CE"
			rateLabel.TextColor3 = colors.SubText
		else
			local rate = if perSecond > 0 then `+{Format.rate(perSecond)}` else ""
			local home = if showStored
				then `<font color="#{colors.Gold:ToHex()}">{Format.ce(stored)} at home</font>`
				else ""
			rateLabel.Text = rate .. (if rate ~= "" and home ~= "" then " \u{00B7} " else "") .. home
			rateLabel.TextColor3 = colors.Jade
		end
		-- A slow breathing outline while collecting would buy the Rebirth.
		if unlocksRebirth and not storedPulse then
			local pulse = TweenService:Create(
				rateLabel,
				TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ TextStrokeTransparency = 0 }
			)
			pulse:Play()
			storedPulse = pulse
		elseif not unlocksRebirth and storedPulse then
			storedPulse:Cancel()
			storedPulse = nil
			rateLabel.TextStrokeTransparency = 0.4
		end
	end
	for _, name in { "IncomePerSec", "StoredCE", "CE", "Rebirths" } do
		player:GetAttributeChangedSignal(name):Connect(refreshRate)
	end
	refreshRate()
	local setCE = Motion.counter(ceLabel, function(value: number): string
		return `{Format.ce(value)} CE`
	end)

	Motion.setCoinTarget(coinIcon, cePill, function()
		return UIKit.coin(24)
	end)
	local shownCE = player:GetAttribute("CE")
	setCE(shownCE or 0, true)
	local function windfall(gain: number, target: number)
		local count = math.clamp(math.floor(3 + math.log10(gain + 1) * 1.5), 4, 12)
		Motion.floatText(cePill, `+{Format.ce(gain)}`, colors.Gold, UDim2.new(1, 8, 0.5, 0))
		Motion.payout(screen, Motion.coinSource(screen), count, function()
			setCE(target)
		end)
	end
	player:GetAttributeChangedSignal("CE"):Connect(function()
		local ce = player:GetAttribute("CE") or 0
		local before = shownCE
		shownCE = ce
		if before == nil then
			setCE(ce, true)
			return
		end
		local gain = ce - before
		local perSecond = player:GetAttribute("IncomePerSec") or 0
		if gain > math.max(1, perSecond * WINDFALL_SECONDS) then
			windfall(gain, ce)
		else
			setCE(ce)
		end
	end)

	-- Settings pill right under the CE counter.
	local pills = UIKit.create("Frame", {
		Name = "Pills",
		LayoutOrder = 4,
		Size = UDim2.fromOffset(PILL_SIZE.X * 2 + 8, PILL_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = column,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})

	local buttons = UIKit.create("Frame", {
		Name = "Buttons",
		LayoutOrder = 5,
		BackgroundTransparency = 1,
		Parent = column,
	})
	local grid = UIKit.create("UIGridLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		CellSize = UDim2.fromOffset(ICON_BUTTON_SIZE, ICON_BUTTON_SIZE),
		CellPadding = UDim2.fromOffset(ICON_GAP + 6, ROW_GAP),
		FillDirection = Enum.FillDirection.Horizontal,
		Parent = buttons,
	})

	local shrineButton = iconButton(buttons, "ShrineButton", 3, "Pedestals", "Pedestals")
	-- "!" while the next pedestal can be bought (Dec 9, first-10-minutes pass: pedestal 4 is the
	-- biggest early jump and new players didn't find it). Dec 14 (Denis: "like the upgrade
	-- button"): a pedestal level-up lights it too, but like Upgrades, once the menu has been looked
	-- at a level-up waits until CE has doubled, so the dot doesn't just stay on.
	local slotBadge = UIKit.label({
		Name = "SlotBadge",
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
		Parent = shrineButton,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = slotBadge })
	UIKit.stroke(colors.Text, 2, 0).Parent = slotBadge
	Motion.badge(slotBadge)
	local nextSlotPrice: number? = nil
	local cheapestLevel: number? = nil
	local seenAtCE = 0
	local function refreshSlotBadge()
		local ce = (player:GetAttribute("CE") or 0) + 1e-9
		local slotReady = nextSlotPrice ~= nil and ce >= nextSlotPrice
		local levelReady = cheapestLevel ~= nil and ce >= cheapestLevel and (seenAtCE <= 0 or ce >= seenAtCE * 2)
		local ready = slotReady or levelReady
		if ready and not slotBadge.Visible then
			Motion.pop(slotBadge, 0, 0.2)
		end
		slotBadge.Visible = ready
	end
	local shrineState = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ShrineState") :: RemoteEvent
	shrineState.OnClientEvent:Connect(function(state: any)
		nextSlotPrice = nil
		cheapestLevel = nil
		for _, slot in if type(state) == "table" and type(state.Slots) == "table" then state.Slots else {} do
			if not slot.Owned and slot.IsNext and slot.Price and not slot.Gated then
				nextSlotPrice = slot.Price
			end
			if slot.Owned and type(slot.UpgradeCost) == "number" then
				cheapestLevel = math.min(cheapestLevel or math.huge, slot.UpgradeCost)
			end
		end
		refreshSlotBadge()
	end)
	shrineButton.Activated:Connect(function()
		seenAtCE = math.max(1, player:GetAttribute("CE") or 0)
		refreshSlotBadge()
		callbacks.OnShrine()
	end)
	player:GetAttributeChangedSignal("CE"):Connect(refreshSlotBadge)

	-- Luck readout (read-only; the Luck/Focus menu was removed 2026-11-08): "x494 Luck" with the
	-- friends bonus beside it.
	local luckSlot = UIKit.slot(column, "LuckPillSlot", UDim2.fromOffset(250, 34), 3)
	-- Dec 14 (Denis: "make the luck part hoverable like the other buttons"): the pill is a button
	-- (hover grow and glow, press squish) with a small arrow, and opens Your Luck: every multiplier
	-- behind the total, and the Seal ladder.
	local luckPill = UIKit.create("TextButton", {
		Name = "LuckPill",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(170, 34),
		Parent = luckSlot,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.skinPanel(luckPill)
	Motion.button(luckPill)
	UIKit.label({
		Name = "Arrow",
		Text = "\u{203A}",
		FontFace = UIKit.TitleFont,
		TextSize = 22,
		TextColor3 = colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, -1),
		Size = UDim2.fromOffset(14, 24),
		Parent = luckPill,
	})
	local luckIcon = Icons.image(luckPill, "Luck", 26)
	if luckIcon then
		luckIcon.AnchorPoint = Vector2.new(0, 0.5)
		luckIcon.Position = UDim2.new(0, 6, 0.5, 0)
	end
	local luckLabel = UIKit.label({
		Name = "Amount",
		Text = "x1 Luck",
		TextSize = 17,
		TextColor3 = colors.Text,
		TextStrokeTransparency = 0.5,
		Position = UDim2.fromOffset(38, 1),
		Size = UDim2.new(1, -58, 0, 18),
		Parent = luckPill,
	})
	-- Your seal rank under it, in the seal's colour (Dec 14 tester: "make somewhere to be able to
	-- constantly see your jade or bronze or wtv seal"). From Lasting Luck, like SealBadge.
	local sealLabel = UIKit.label({
		Name = "Seal",
		Text = "",
		FontFace = UIKit.TitleFont,
		TextSize = 12,
		TextStrokeTransparency = 0.4,
		Position = UDim2.fromOffset(38, 18),
		Size = UDim2.new(1, -44, 0, 13),
		Parent = luckPill,
	})
	-- Dec 14 (Denis: "seal progress should be viewed somewhere"): a thin bar to the next seal under
	-- the pill, and tapping the pill opens Your Luck (SealPanel: the breakdown and the ladder).
	local sealTrack = UIKit.create("Frame", {
		Name = "SealProgress",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -1),
		Size = UDim2.new(1, -32, 0, 3),
		BackgroundColor3 = Color3.fromRGB(30, 24, 44),
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Parent = luckPill,
	}, { UIKit.corner(999) })
	local sealFill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.fromRGB(255, 214, 120),
		BorderSizePixel = 0,
		Parent = sealTrack,
	}, { UIKit.corner(999) })
	if callbacks.OnSeals then
		luckPill.Activated:Connect(callbacks.OnSeals)
	end
	local function refreshSeal()
		local lasting = player:GetAttribute("LastingLuck")
		local luck = if type(lasting) == "number" and lasting == lasting then lasting else 1
		sealFill.Size = UDim2.fromScale((SealPanel.progress(Config.SealLadder, luck)), 1)
		local _, tier = SealLadder.tierFor(Config.SealLadder, luck)
		local color = Color3.fromRGB(tier.Color[1], tier.Color[2], tier.Color[3])
		-- Dark seals (Ink) would vanish on the dark pill: lifted toward white.
		if 0.299 * color.R + 0.587 * color.G + 0.114 * color.B < 0.3 then
			color = color:Lerp(Color3.new(1, 1, 1), 0.55)
		end
		sealLabel.Text = tier.Name
		sealLabel.TextColor3 = color
	end
	player:GetAttributeChangedSignal("LastingLuck"):Connect(refreshSeal)
	refreshSeal()
	-- Invite (Dec 13, Config.Social.Invite): friends here add luck, so the button sits on the luck
	-- pill and shows the bonus once friends are in ("+3%"); it opens Roblox's invite prompt.
	local inviteButton = UIKit.button({
		Name = "InviteButton",
		Text = "",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 176, 0.5, 0),
		Size = UDim2.fromOffset(72, 30),
		Visible = Config.Social.Invite.Enabled,
		Parent = luckSlot,
	}, function()
		task.spawn(SocialPrompts.invite)
	end)
	UIKit.skinButton(inviteButton, "Buy")
	-- Two friends drawn from frames (no people icon image yet).
	local people = UIKit.create("Frame", {
		Name = "People",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 5, 0.5, 0),
		Size = UDim2.fromOffset(22, 20),
		Parent = inviteButton,
	})
	for _, spec in { { X = 3, Shade = 0.82 }, { X = 10, Shade = 1 } } do
		local shade = Color3.new(spec.Shade, spec.Shade, spec.Shade)
		UIKit.create("Frame", {
			BackgroundColor3 = shade,
			Position = UDim2.fromOffset(spec.X + 2, 1),
			Size = UDim2.fromOffset(8, 8),
			Parent = people,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		UIKit.create("Frame", {
			BackgroundColor3 = shade,
			Position = UDim2.fromOffset(spec.X, 10),
			Size = UDim2.fromOffset(12, 9),
			Parent = people,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	end
	local inviteText = UIKit.label({
		Name = "Text",
		Text = "Invite",
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(26, 0),
		Size = UDim2.new(1, -28, 1, 0),
		Parent = inviteButton,
	})
	local function refreshLuck()
		luckLabel.Text = `x{Format.number(player:GetAttribute("EffectiveLuck") or 1)} Luck`
		local friends = player:GetAttribute("FriendLuckPercent")
		inviteText.Text = if type(friends) == "number" and friends > 0 then `+{friends}%` else "Invite"
	end
	player:GetAttributeChangedSignal("EffectiveLuck"):Connect(refreshLuck)
	player:GetAttributeChangedSignal("FriendLuckPercent"):Connect(refreshLuck)
	refreshLuck()

	-- Rebirth: shines and turns jade once the next Rebirth is affordable; the chip counts Rebirths.
	local rebirthButton, rebirthCaption, rebirthChip = iconButton(buttons, "RebirthButton", 8, "Rebirth", "Rebirth")
	rebirthButton.Activated:Connect(callbacks.OnRebirth)
	local rebirthReady = false
	Motion.shineLoop(rebirthButton, 2.4, function()
		return rebirthReady
	end)
	local function refreshRebirth()
		local count = player:GetAttribute("Rebirths") or 0
		local settings = BalanceTrials.rebirthSettings(Config.Rebirth)
		local cost = Rebirth.cost(settings, count)
		local ce = player:GetAttribute("CE") or 0
		rebirthReady = ce + 1e-9 >= cost
		rebirthChip.Visible = count > 0
		rebirthChip.Text = tostring(count)
		rebirthCaption.TextColor3 = if rebirthReady then colors.Jade else colors.Text
		UIKit.setIconGlow(rebirthButton, if rebirthReady then colors.Jade else nil)
	end
	player:GetAttributeChangedSignal("Rebirths"):Connect(refreshRebirth)
	player:GetAttributeChangedSignal("CE"):Connect(refreshRebirth)
	refreshRebirth()

	local codexButton, _, codexChip = iconButton(buttons, "CodexButton", 7, "Codex", "Codex")
	codexButton.Activated:Connect(function()
		-- Opening the Codex clears the "new relics" badge (DiscoveryFeed counts them).
		player:SetAttribute("CodexNew", 0)
		callbacks.OnCodex()
	end)
	codexChip.Visible = true

	-- Icon only: a gear needs no word (2026-11-09).
	local settingsButton = pillButton(pills, "SettingsButton", 2, "", "Settings")
	local settingsSlot = settingsButton.Parent :: Frame
	settingsSlot.Size = UDim2.fromOffset(PILL_SIZE.Y, PILL_SIZE.Y)
	local gear = settingsButton:FindFirstChild("InlineIcon") :: Frame?
	local inset = settingsButton:FindFirstChildOfClass("UIPadding")
	if inset then
		inset.PaddingLeft = UDim.new(0, 0)
	end
	if gear then
		gear.AnchorPoint = Vector2.new(0.5, 0.5)
		gear.Position = UDim2.fromScale(0.5, 0.5)
	end
	settingsButton.Activated:Connect(callbacks.OnSettings)

	-- Phones: the pills (Settings gear, Feedback) grow to a thumb-sized height (Dec 10 phone pass: at
	-- 40 they were 26-32 px on screen). Pills added later (Feedback) are sized as they arrive.
	local function sizePills()
		local height = if UIKit.isCompact() then PILL_COMPACT_HEIGHT else PILL_SIZE.Y
		pills.Size = UDim2.fromOffset(PILL_SIZE.X * 2 + 8, height)
		for _, slot in pills:GetChildren() do
			if slot:IsA("GuiObject") then
				local width = if slot == settingsSlot then height else slot.Size.X.Offset
				slot.Size = UDim2.fromOffset(width, height)
			end
		end
		if gear then
			local side = math.round(height * 0.65)
			gear.Size = UDim2.fromOffset(side, side)
		end
	end
	pills.ChildAdded:Connect(function()
		task.defer(sizePills)
	end)

	-- Big tiles: Pedestals, Codex, Rebirth.
	local function layoutButtons(compact: boolean)
		sizePills()
		local count = 3
		-- Phones: one row of three tiles.
		local perRow = if not compact then 1 else 3
		local rows = math.ceil(count / perRow)
		grid.FillDirectionMaxCells = perRow
		buttons.Size = UDim2.fromOffset(
			perRow * ICON_BUTTON_SIZE + (perRow - 1) * (ICON_GAP + 6),
			rows * ICON_BUTTON_SIZE + (rows - 1) * ROW_GAP + ROW_GAP / 2
		)
	end
	UIKit.watchCompact(layoutButtons)
	-- Every Codex page found (sizes and mutations too, CodexService), the base relics until known.
	local function refreshCodex()
		local found, total = player:GetAttribute("CodexPagesFound"), player:GetAttribute("CodexPagesTotal")
		codexChip.Text = if type(found) == "number" and type(total) == "number"
			then `{found}/{total}`
			else `{player:GetAttribute("DiscoveredCount") or 0}/{#CodexBook.AllIds}`
	end
	player:GetAttributeChangedSignal("DiscoveredCount"):Connect(refreshCodex)
	player:GetAttributeChangedSignal("CodexPagesFound"):Connect(refreshCodex)
	player:GetAttributeChangedSignal("CodexPagesTotal"):Connect(refreshCodex)
	refreshCodex()

	-- Badge while Codex milestones are waiting to be claimed or new relics wait to be seen; it
	-- breathes and the button shines.
	local badge = UIKit.label({
		Name = "ClaimBadge",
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
		Parent = codexButton,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	UIKit.stroke(colors.Text, 2, 0).Parent = badge
	Motion.badge(badge)
	local claimable = false
	Motion.shineLoop(codexButton, 2.6, function()
		return claimable
	end)
	local function refreshBadge()
		local fresh = player:GetAttribute("CodexNew") or 0
		local now = (player:GetAttribute("CodexClaimable") or 0) > 0 or fresh > 0
		if now and not claimable then
			Motion.pop(badge, 0, 0.2)
		end
		claimable = now
		badge.Visible = now
		-- A count of new relics to look at, or "!" when only a reward is waiting.
		badge.Text = if fresh > 0 then tostring(math.min(fresh, 99)) else "!"
		-- The sunburst only for a reward to claim (new relics alone just show the count).
		UIKit.setIconGlow(codexButton, if (player:GetAttribute("CodexClaimable") or 0) > 0 then colors.Gold else nil)
	end
	player:GetAttributeChangedSignal("CodexClaimable"):Connect(refreshBadge)
	player:GetAttributeChangedSignal("CodexNew"):Connect(refreshBadge)
	refreshBadge()

	local function refreshStats()
		local scans = player:GetAttribute("TotalScans") or 0
		local held = player:GetAttribute("InventoryCount") or 0
		local captures = player:GetAttribute("TotalCaptures") or 0
		statsLabel.Text = `Scans {Format.number(scans)}   |   Relics {Format.number(held)}`
		capturesLabel.Text = `Signals sealed {Format.number(captures)}`
	end
	player:GetAttributeChangedSignal("TotalScans"):Connect(refreshStats)
	player:GetAttributeChangedSignal("InventoryCount"):Connect(refreshStats)
	player:GetAttributeChangedSignal("TotalCaptures"):Connect(refreshStats)
	refreshStats()

	local panelStroke = panel:FindFirstChildOfClass("UIStroke")
	local warning = Icons.image(panel, "Warning", 24)
	if warning then
		warning.AnchorPoint = Vector2.new(1, 0)
		warning.Position = UDim2.new(1, 0, 0, -4)
		warning.Visible = false
	end
	local wasPaused = false
	local menuOpen = false
	local function refreshPaused()
		local paused = player:GetAttribute("ScanPaused") == true
		if warning then
			warning.Visible = paused
		end
		-- The totals box only appears as the inventory-full warning (less text on screen), and
		-- steps aside under a menu so the CE pill moves up clear of wide windows.
		panel.Visible = paused and not menuOpen
		titleLabel.Text = if paused then "INVENTORY FULL - PAUSED" else "SPIRIT RESONATOR"
		titleLabel.TextColor3 = if paused then colors.Red else colors.Gold
		if panelStroke then
			panelStroke.Color = if paused then colors.Red else colors.Trim
		end
		if paused and not wasPaused then
			Motion.shake(panel, 120)
		end
		wasPaused = paused
	end
	player:GetAttributeChangedSignal("ScanPaused"):Connect(refreshPaused)
	refreshPaused()
	-- Collection goals under the tiles (Dec 14; GoalsCard hides itself under menus).
	GoalsCard.Start(column, 6, screen, callbacks.OnGoals)

	-- Under a menu only the CE and Luck pills stay (UIKit.hideUnderMenus).
	UIKit.hideUnderMenus(screen, pills)
	UIKit.hideUnderMenus(screen, buttons)
	UIKit.watchMenus(screen, function(open: boolean)
		menuOpen = open
		refreshPaused()
	end)

	return {
		-- Spirit Sight hides management UI; scanning itself only stops when the inventory is full.
		SetVisible = function(visible: boolean)
			column.Visible = visible
		end,
	}
end

return HUD
