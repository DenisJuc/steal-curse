-- Community invite (Dec 5, Denis: "when do we even prompt the player to join the group?"). Two ways in:
--   * a small card once per session after a few minutes of play (not during the tutorial, not
--     over a menu, never once the reward is taken): three Luck Potion icons, "Join" and "Later";
--   * the "Community" row in Settings, whose button joins or claims (SettingsPanel calls join).
-- Join opens Roblox's own join prompt (GroupService:PromptJoinAsync) and, once the player is in,
-- claims the reward from CodeService (the potions then show on the reward pop). The player
-- attribute GroupClaimed (set by the server) hides everything once the reward is taken.

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Sounds = require(script.Parent.Parent.Sounds)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local ClaimGroupReward = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimGroupReward") :: RemoteFunction

local GroupInvite = {}

-- Seconds of play before the card shows (then it waits for a quiet moment).
local SHOW_AFTER = 8 * 60
local WIDTH, HEIGHT = 420, 96

export type Answer = { Ok: boolean, Status: string, Text: string }

local player = Players.LocalPlayer

function GroupInvite.claimed(): boolean
	return player:GetAttribute("GroupClaimed") == true
end

function GroupInvite.isMember(): boolean
	local ok, member = pcall(player.IsInGroup, player, Config.Group.GroupId)
	return ok and member == true
end

local function claim(): Answer?
	local ok, result = pcall(ClaimGroupReward.InvokeServer, ClaimGroupReward)
	if ok and type(result) == "table" and type(result.Status) == "string" then
		return result :: Answer
	end
	return nil
end

-- Joins (through Roblox's prompt) if needed, then claims. nil = the prompt was closed or failed.
local joined = false
function GroupInvite.join(): Answer?
	if Config.Group.GroupId <= 0 then
		return nil
	end
	if not joined and not GroupInvite.isMember() then
		local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, Config.Group.GroupId)
		if not ok then
			return nil
		end
		if status == Enum.GroupMembershipStatus.JoinRequestPending then
			return { Ok = false, Status = "Pending", Text = "Request sent" }
		end
		if status ~= Enum.GroupMembershipStatus.Joined and status ~= Enum.GroupMembershipStatus.AlreadyMember then
			return nil
		end
		joined = true
	end
	return claim()
end

function GroupInvite.Start(screen: ScreenGui)
	if Config.Group.GroupId <= 0 then
		return
	end
	local colors = UIKit.Colors
	local started = os.clock()

	local holder = UIKit.create("Frame", {
		Name = "GroupInvite",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, -24, 1, -116),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
		Parent = screen,
	})
	UIKit.scaler(holder)
	-- Just above the Backpack / Roll / Upgrades row (phones: under the timer pills).
	UIKit.watchCompact(function(compact: boolean)
		holder.Position = UDim2.new(0.5, if compact then -24 else 0, 1, if compact then -116 else -230)
	end)
	local card = UIKit.create("Frame", {
		Name = "Card",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = holder,
	}, { UIKit.corner(16) })
	UIKit.skinPanel(card, colors.Gold)
	local pop = UIKit.create("UIScale", { Scale = 1, Parent = card })

	-- One short row (it has to fit between the timers and the roll button on phones): the potions,
	-- the title and line, then Join over Later.
	local potions = UIKit.create("Frame", {
		Name = "Potions",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(96, 48),
		BackgroundTransparency = 1,
		ZIndex = 21,
		Parent = card,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, -14),
		}),
	})
	for _ = 1, math.min(3, Config.Group.Reward.LuckPotion or 0) do
		local slot = UIKit.create("Frame", { Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, ZIndex = 22, Parent = potions })
		local image = Icons.image(slot, "PotionLuck", 44)
		if image then
			image.ZIndex = 22
		end
	end
	local textLeft = 112
	UIKit.label({
		Name = "Title",
		Text = "JOIN THE COMMUNITY",
		FontFace = UIKit.TitleFont,
		TextSize = 17,
		TextColor3 = colors.Gold,
		Position = UDim2.fromOffset(textLeft, 14),
		Size = UDim2.new(1, -textLeft - 112, 0, 22),
		ZIndex = 21,
		Parent = card,
	})
	UIKit.label({
		Name = "Body",
		Text = `Get {Config.Group.Reward.LuckPotion or 0} Luck Potions, once`,
		TextSize = 15,
		TextColor3 = colors.Text,
		TextWrapped = true,
		Position = UDim2.fromOffset(textLeft, 40),
		Size = UDim2.new(1, -textLeft - 112, 0, 40),
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 21,
		Parent = card,
	})

	local joinButton = UIKit.button({
		Name = "Join",
		Text = "Join",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(92, 40),
		ZIndex = 22,
		Parent = card,
	})
	UIKit.skinButton(joinButton, "Gold")
	local later = UIKit.button({
		Name = "Later",
		Text = "Later",
		TextSize = 14,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -8),
		Size = UDim2.fromOffset(92, 30),
		ZIndex = 22,
		Parent = card,
	})
	UIKit.skinButton(later, "Dark")

	local closing = false
	local function close()
		if closing or not holder.Visible then
			return
		end
		closing = true
		local tween = TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.fromOffset(0, HEIGHT + 200),
		})
		tween.Completed:Once(function()
			holder.Visible = false
		end)
		tween:Play()
	end
	later.Activated:Connect(close)
	local busy = false
	joinButton.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		joinButton.Text = "..."
		local result = GroupInvite.join()
		busy = false
		if result and (result.Ok or result.Status == "Used") then
			joinButton.Text = "Joined!"
			Motion.purchased(joinButton)
			task.delay(0.8, close)
		elseif result and result.Status == "Pending" then
			joinButton.Text = "Sent"
			task.delay(1.2, close)
		else
			joinButton.Text = "Join"
			if result then
				Motion.deny(joinButton)
			end
		end
	end)
	player:GetAttributeChangedSignal("GroupClaimed"):Connect(function()
		if GroupInvite.claimed() then
			task.delay(0.8, close)
		end
	end)

	-- Wait for the time, then for a quiet moment: no tutorial bubble, no menu open.
	task.spawn(function()
		while os.clock() - started < SHOW_AFTER do
			task.wait(5)
		end
		while true do
			if GroupInvite.claimed() then
				return
			end
			local tutorial = player:GetAttribute("TutorialShowing") == true or player:GetAttribute("TutorialTarget") ~= nil
			local chip = screen:FindFirstChild("EventZoneChip")
			local chipShown = chip ~= nil and chip:IsA("GuiObject") and chip.Visible
			if not tutorial and not chipShown and not UIKit.anyMenuOpen(screen) then
				break
			end
			task.wait(3)
		end
		holder.Visible = true
		card.Position = UDim2.fromOffset(0, HEIGHT + 200)
		pop.Scale = 0.9
		TweenService:Create(card, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Position = UDim2.fromOffset(0, 0) }):Play()
		TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		Sounds.Play("Shine")
		task.delay(0.5, function()
			Motion.shine(joinButton)
		end)
		-- It doesn't stay forever: a minute, then it slides away by itself.
		task.delay(60, close)
	end)
end

return GroupInvite
