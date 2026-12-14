-- Settings menu (GDD 12.1): effects quality, reveals, camera effects, sound volume, interface size,
-- Welcome Back summary and beginner hints (ClientSettings, saved by the server). One short label
-- per row; option settings show every option as pills (On/Off reads as a switch); range settings
-- (sound volume) are sliders that can be dragged, or moved with the -/+ buttons (gamepad).
-- Below them: a code box (CodeService) and, once Config.Group has an id, the group reward.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ClientSettings = require(ReplicatedStorage.Shared.ClientSettings)
local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Motion = require(script.Parent.Motion)
local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)
local GroupInvite = require(script.Parent.GroupInvite)
local RewardPop = require(script.Parent.RewardPop)
local UIKit = require(script.Parent.UIKit)

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RedeemCode = Remotes:WaitForChild("RedeemCode") :: RemoteFunction

local SettingsPanel = {}

local ROW_HEIGHT = 60
local OPTION_WIDTH = 96
local SLIDER_WIDTH = 270
-- Shorter names for the menu rows (ClientSettings keeps the full ones).
local SHORT_LABELS = {
	["Visual effects"] = "Effects",
	["Camera effects"] = "Camera shake",
	["Sound volume"] = "Sound",
	["Interface size"] = "Menu size",
	["Welcome Back summary"] = "Welcome Back",
	["Beginner hints"] = "Tutorial",
}

function SettingsPanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	local panel, content =
		UIKit.modal(screen, "SettingsMenu", "SETTINGS", colors.Accent, Vector2.new(560, 560), "Settings")
	local list = UIKit.scrollList(content, 6)

	local function row(order: number, label: string, controlWidth: number): Frame
		local frame = UIKit.create("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, -10, 0, ROW_HEIGHT),
			BackgroundColor3 = colors.Card,
			Parent = list,
		}, { UIKit.corner(10), UIKit.padding(8) })
		UIKit.skinCard(frame)
		UIKit.label({
			Text = SHORT_LABELS[label] or label,
			TextSize = 20,
			Size = UDim2.new(1, -controlWidth - 12, 1, 0),
			Parent = frame,
		})
		return frame
	end

	-- Every option visible at once as pills; the chosen one is filled gold (On/Off is a switch).
	local function optionsControl(frame: Frame, setting: ClientSettings.Setting)
		local options = setting.Options :: { ClientSettings.Value }
		local tabs = {}
		for _, option in options do
			table.insert(tabs, { Id = tostring(option), Text = ClientSettings.display(setting.Key, option) })
		end
		local locked: { [string]: boolean } = {}
		local bar, buttons, selectOption
		bar, buttons, selectOption = UIKit.tabBar(frame, tabs, tostring(Settings.Get(setting.Key)), function(id)
			if locked[id] then
				Motion.deny(buttons[id])
				selectOption(tostring(Settings.Get(setting.Key)))
				return
			end
			for _, option in options do
				if tostring(option) == id then
					Settings.Set(setting.Key, option)
					for key, value in (setting.Also and setting.Also[id]) or {} do
						Settings.Set(key, value)
					end
				end
			end
		end, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(#options * OPTION_WIDTH, ROW_HEIGHT - 16),
		})
		bar.Name = setting.Key
		for _, button in buttons do
			button.TextSize = 18
		end
		-- Options still locked behind a Rebirth count: dimmed, with a small gold "R5" tag; picking
		-- one shakes it and keeps the current choice.
		local tags: { [string]: TextLabel } = {}
		for _, option in options do
			local need = ClientSettings.rebirthsFor(setting.Key, option)
			local button = buttons[tostring(option)]
			if need > 0 and button then
				tags[tostring(option)] = UIKit.create("TextLabel", {
					Name = "Needs",
					Text = `R{need}`,
					TextSize = 13,
					FontFace = UIKit.TitleFont,
					TextColor3 = Color3.fromRGB(40, 24, 10),
					BackgroundColor3 = Color3.fromRGB(242, 180, 58),
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, 4, 0, -6),
					Size = UDim2.fromOffset(30, 18),
					ZIndex = button.ZIndex + 2,
					Parent = button,
				}, { UIKit.corner(9) }) :: TextLabel
			end
		end
		local function refreshLocks()
			local rebirths = player:GetAttribute("Rebirths")
			for id, tag in tags do
				local isLocked = not ClientSettings.allowed(setting.Key, id, if type(rebirths) == "number" then rebirths else 0)
				locked[id] = isLocked
				tag.Visible = isLocked
				buttons[id].TextTransparency = if isLocked then 0.45 else 0
			end
		end
		if next(tags) then
			refreshLocks()
			player:GetAttributeChangedSignal("Rebirths"):Connect(refreshLocks)
		end
		player:GetAttributeChangedSignal(`Setting_{setting.Key}`):Connect(function()
			local id = tostring(Settings.Get(setting.Key))
			selectOption(id)
			if buttons[id] then
				Motion.punch(buttons[id], 1.5)
			end
		end)
	end
	local function sliderControl(frame: Frame, setting: ClientSettings.Setting)
		local range = setting.Range :: ClientSettings.Range
		local holder = UIKit.create("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(SLIDER_WIDTH, 38),
			Parent = frame,
		})
		local function nudgeButton(text: string, x: number, steps: number)
			local nudge = UIKit.button({
				Text = text,
				TextSize = 18,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0, x + 15, 0.5, 0),
				Size = UDim2.fromOffset(30, 30),
				Parent = holder,
			}, function()
				local value = ClientSettings.nudge(setting.Key, Settings.Get(setting.Key), steps * 2)
				if value ~= nil then
					Settings.Set(setting.Key, value)
				end
			end)
			UIKit.skinButton(nudge, "Dark")
		end
		nudgeButton("-", 0, -1)
		nudgeButton("+", SLIDER_WIDTH - 82, 1)
		local valueLabel = UIKit.label({
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(52, 22),
			Parent = holder,
		})

		local track = UIKit.create("Frame", {
			Name = "Track",
			BackgroundColor3 = colors.Panel,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 42, 0.5, 0),
			Size = UDim2.fromOffset(SLIDER_WIDTH - 136, 8),
			Parent = holder,
		}, { UIKit.corner(4) })
		local fill = UIKit.create("Frame", {
			BackgroundColor3 = colors.Accent,
			Size = UDim2.fromScale(1, 1),
			Parent = track,
		}, { UIKit.corner(4) })
		local knob = UIKit.create("Frame", {
			BackgroundColor3 = colors.Gold,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(18, 18),
			ZIndex = 2,
			Parent = track,
		}, { UIKit.corner(9) })
		-- A taller invisible hit area so the thin track is easy to grab on touch screens.
		local hit = UIKit.create("TextButton", {
			Text = "",
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Selectable = false,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, -8, 0.5, 0),
			Size = UDim2.new(1, 16, 0, 34),
			ZIndex = 3,
			Parent = track,
		})

		local dragging = false
		local function setFromX(x: number)
			local width = math.max(track.AbsoluteSize.X, 1)
			local alpha = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
			Settings.Set(setting.Key, range.Min + alpha * (range.Max - range.Min))
		end
		local function isPress(input: InputObject): boolean
			return input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
		end
		hit.InputBegan:Connect(function(input)
			if isPress(input) then
				dragging = true
				list.ScrollingEnabled = false
				setFromX(input.Position.X)
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if
				dragging
				and (
					input.UserInputType == Enum.UserInputType.MouseMovement
					or input.UserInputType == Enum.UserInputType.Touch
				)
			then
				setFromX(input.Position.X)
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if dragging and isPress(input) then
				dragging = false
				list.ScrollingEnabled = true
				Sounds.Play("Click")
			end
		end)

		Settings.Watch(setting.Key, function(value)
			local number = if type(value) == "number" then value else range.Max
			local alpha = (number - range.Min) / (range.Max - range.Min)
			fill.Size = UDim2.fromScale(alpha, 1)
			knob.Position = UDim2.fromScale(alpha, 0.5)
			valueLabel.Text = ClientSettings.display(setting.Key, value)
		end)
	end

	for order, setting in ClientSettings.Schema do
		if setting.Hidden then
			continue
		elseif setting.Range then
			sliderControl(row(order, setting.Label, SLIDER_WIDTH), setting)
		else
			local count = #(setting.Options :: { any })
			optionsControl(row(order, setting.Label, count * OPTION_WIDTH), setting)
		end
	end

	-- Code and community rows answer on the button itself (Dec 5, Denis: no more toasts): it shows
	-- the result for a moment ("Redeemed!", "Unknown code"), gold flash or red shake, then goes back.
	-- Rewards show on the reward pop.
	local function flashButton(button: TextButton, text: string, ok: boolean, restore: () -> ())
		button.Text = text
		if ok then
			Motion.purchased(button)
		else
			Motion.deny(button)
		end
		task.delay(1.6, restore)
	end

	local codeRow = row(#ClientSettings.Schema + 1, "Code", 330)
	-- Like goal (Config.Social.LikeGoal, Dec 13): "Code" moves up and the goal sits under it.
	if Config.Social.LikeGoal > 0 then
		local codeTitle = codeRow:FindFirstChildOfClass("TextLabel")
		if codeTitle then
			codeTitle.Size = UDim2.new(codeTitle.Size.X.Scale, codeTitle.Size.X.Offset, 0.55, 0)
		end
		UIKit.label({
			Name = "LikeGoal",
			Text = `👍 {Format.number(Config.Social.LikeGoal)} likes = new code!`,
			TextSize = 13,
			TextColor3 = colors.Gold,
			TextScaled = true,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, -342, 0.42, 0),
			Parent = codeRow,
		})
	end
	local codeBox = UIKit.create("TextBox", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -142, 0.5, 0),
		Size = UDim2.fromOffset(186, 38),
		BackgroundColor3 = colors.Panel,
		Font = UIKit.Font,
		TextSize = 18,
		TextColor3 = UIKit.Bright.Text,
		PlaceholderText = "Enter code",
		Text = "",
		ClearTextOnFocus = false,
		Parent = codeRow,
	}, { UIKit.corner(8) })
	local codeStroke = UIKit.stroke(colors.Trim, 2.5, 0)
	codeStroke.Parent = codeBox
	local redeeming = false
	local redeem: TextButton
	redeem = UIKit.button({
		Text = "Redeem",
		TextSize = 17,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(134, 38),
		Parent = codeRow,
	}, function()
		if redeeming then
			return
		end
		redeeming = true
		redeem.Text = "..."
		local ok, result = pcall(RedeemCode.InvokeServer, RedeemCode, codeBox.Text)
		local answer = if ok and type(result) == "table" and type(result.Text) == "string" then result else nil
		local good = answer ~= nil and answer.Ok == true
		if good then
			codeBox.Text = ""
			-- A code pays like a gift: the gift chest shows what came out, and a Fortune Slip closes
			-- Settings so its roll shows (as the Gifts menu does).
			local entries = if type(answer.Reward) == "table" then RewardPop.entries(answer.Reward) else {}
			if #entries > 0 then
				RewardPop.Show(entries, colors.Gold, true)
			end
			if answer.Rolled == true then
				task.delay(0.6, function()
					panel.Visible = false
				end)
			end
		else
			codeStroke.Color = colors.Red
			Motion.shake(codeBox, 90)
		end
		flashButton(redeem, if answer then answer.Text else "Try again", good, function()
			redeeming = false
			redeem.Text = "Redeem"
			codeStroke.Color = colors.Trim
		end)
	end)
	UIKit.skinButton(redeem, "Gold")

	if Config.Group.GroupId > 0 then
		-- Join (Roblox's prompt, then claim), Claim (already a member), or Claimed once taken.
		local groupRow = row(#ClientSettings.Schema + 2, "Community reward", 150)
		local claiming = false
		local claim: TextButton
		local function idle()
			if GroupInvite.claimed() then
				claim.Text = "Claimed"
				Motion.setDisabled(claim, true)
				UIKit.skinButton(claim, "Dark")
			else
				claim.Text = if GroupInvite.isMember() then "Claim" else "Join"
				Motion.setDisabled(claim, false)
				UIKit.skinButton(claim, "Gold")
			end
		end
		claim = UIKit.button({
			Text = "Join",
			TextSize = 17,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(134, 38),
			Parent = groupRow,
		}, function()
			if claiming or GroupInvite.claimed() then
				return
			end
			claiming = true
			claim.Text = "..."
			local answer = GroupInvite.join()
			if answer then
				flashButton(claim, answer.Text, answer.Ok, function()
					claiming = false
					idle()
				end)
			else
				claiming = false
				idle()
			end
		end)
		idle()
		player:GetAttributeChangedSignal("GroupClaimed"):Connect(function()
			if not claiming then
				idle()
			end
		end)
	end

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

return SettingsPanel
