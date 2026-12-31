-- Player feedback (Config.Feedback; Dec 5, Denis: a notes button for the friends playtest; back for
-- everyone Dec 31). A "Feedback" pill next to the Settings gear opens a window: pick what kind of note
-- it is (Bug, Confusing, Idea, Fun), write it, press Send. The server filters and saves it with where
-- you are and your progress (FeedbackService); the button answers on itself ("Sent, thanks!") and the
-- box clears for the next note. A small dot on the pill until it's first opened.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local SendFeedback = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SendFeedback") :: RemoteFunction

local FeedbackPanel = {}

local PILL = Vector2.new(136, 40)
local INTRO_HEIGHT = 30
local FOOTER = 50

local HINTS = {
	Bug = "What broke, and what were you doing just before?",
	Confusing = "What didn't make sense, or where did you get stuck?",
	Idea = "What would make it better?",
	Fun = "What did you enjoy most?",
}

function FeedbackPanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> (), Panel: Frame }
	local colors = UIKit.Colors
	local panel, content = UIKit.modal(screen, "FeedbackMenu", "FEEDBACK", colors.Accent, Vector2.new(560, 470), "Info")

	UIKit.label({
		Name = "Intro",
		Text = "Help us make the game better! No personal info, please.",
		TextSize = 16,
		TextWrapped = true,
		-- Body copy in the panel text colour.
		TextColor3 = UIKit.Bright.Text,
		Size = UDim2.new(1, 0, 0, INTRO_HEIGHT),
		Parent = content,
	})

	local category = Config.Feedback.Categories[1]
	local box: TextBox
	local tabs = {}
	for _, id in Config.Feedback.Categories do
		table.insert(tabs, { Id = id, Text = id })
	end
	UIKit.tabBar(content, tabs, category, function(id)
		category = id
		box.PlaceholderText = HINTS[id] or "Write your note"
	end, { Position = UDim2.fromOffset(0, INTRO_HEIGHT) })

	local top = INTRO_HEIGHT + UIKit.TAB_HEIGHT + 10
	box = UIKit.create("TextBox", {
		Name = "Note",
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top - FOOTER - 8),
		BackgroundColor3 = colors.Card,
		Font = UIKit.Font,
		TextSize = 18,
		TextColor3 = UIKit.Bright.Text,
		PlaceholderText = HINTS[category],
		PlaceholderColor3 = UIKit.Bright.TextSoft,
		Text = "",
		MultiLine = true,
		TextWrapped = true,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = content,
	}, { UIKit.corner(10), UIKit.padding(10) })
	local boxStroke = UIKit.stroke(colors.Trim, 2.5, 0)
	boxStroke.Parent = box

	local counter = UIKit.label({
		Name = "Counter",
		Text = "",
		TextSize = 14,
		TextColor3 = UIKit.Bright.TextSoft,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, -170, 0, FOOTER),
		Parent = content,
	})
	local sentCount = 0
	local function updateCounter()
		local length = utf8.len(box.Text) or #box.Text
		local parts = { `{length}/{Config.Feedback.MaxChars}` }
		if sentCount > 0 then
			table.insert(parts, `{sentCount} sent`)
		end
		counter.Text = table.concat(parts, "  ·  ")
		counter.TextColor3 = if length > Config.Feedback.MaxChars then colors.Red:Lerp(Color3.new(1, 1, 1), 0.35) else UIKit.Bright.TextSoft
	end
	box:GetPropertyChangedSignal("Text"):Connect(function()
		-- Letters, not bytes: accents and emoji take several bytes each.
		local length = utf8.len(box.Text)
		local cut = if length and length > Config.Feedback.MaxChars then utf8.offset(box.Text, Config.Feedback.MaxChars + 1) else nil
		if cut then
			box.Text = string.sub(box.Text, 1, cut - 1)
		end
		updateCounter()
	end)
	updateCounter()

	local sending = false
	local sendButton: TextButton
	sendButton = UIKit.button({
		Name = "Send",
		Text = "Send",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, -4),
		Size = UDim2.fromOffset(160, FOOTER - 8),
		Parent = content,
	}, function()
		if sending then
			return
		end
		sending = true
		sendButton.Text = "Sending..."
		local camera = workspace.CurrentCamera
		local device = {
			Touch = UserInputService.TouchEnabled,
			Keyboard = UserInputService.KeyboardEnabled,
			ViewportX = if camera then camera.ViewportSize.X else 0,
			ViewportY = if camera then camera.ViewportSize.Y else 0,
		}
		local note = box.Text
		local ok, result = pcall(SendFeedback.InvokeServer, SendFeedback, category, note, device)
		local reply = if ok and type(result) == "table" and type(result.Text) == "string" then result else nil
		local good = reply ~= nil and reply.Ok == true
		if good then
			sentCount += 1
			if box.Text == note then
				box.Text = ""
			end
			Motion.purchased(sendButton)
		else
			boxStroke.Color = colors.Red
			Motion.deny(sendButton)
		end
		sendButton.Text = if reply then reply.Text else "Try again"
		updateCounter()
		task.delay(1.8, function()
			sending = false
			sendButton.Text = "Send"
			boxStroke.Color = colors.Trim
		end)
	end)
	UIKit.skinButton(sendButton, "Gold")

	return {
		Panel = panel,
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

-- The "Feedback" pill, next to the Settings gear under the CE counter (HUD's LeftColumn.Pills).
function FeedbackPanel.Button(screen: ScreenGui, onOpen: () -> ())
	local column = screen:WaitForChild("LeftColumn", 10)
	local pills = column and column:WaitForChild("Pills", 10)
	if not pills then
		return
	end
	local slot = UIKit.slot(pills, "NotesButtonSlot", UDim2.fromOffset(PILL.X, PILL.Y), 3)
	local button = UIKit.create("TextButton", {
		Name = "NotesButton",
		Text = "Feedback",
		Font = UIKit.Font,
		TextSize = 18,
		TextColor3 = UIKit.Colors.Text,
		TextStrokeTransparency = 0.5,
		AutoButtonColor = false,
		Parent = slot,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.fill(button)
	UIKit.skinPanel(button, UIKit.Colors.Gold)
	Motion.button(button)
	Icons.inline(button, "Info", 24)
	local dot = UIKit.create("Frame", {
		Name = "New",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = UIKit.Colors.Gold,
		ZIndex = 5,
		Parent = button,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	Motion.badge(dot)
	button.Activated:Connect(function()
		dot.Visible = false
		onOpen()
	end)
end

return FeedbackPanel
