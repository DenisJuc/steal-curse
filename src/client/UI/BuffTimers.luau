-- Bottom-right buff timers (Slice 12): one pill per active buff with its time left, read from the
-- BuffEnds_<id> attributes: every potion (timers only run while you are online; the server pauses
-- them offline), Lightning Luck from capturing lightning-struck spirits and Server Luck. Zone events
-- are not here (Dec 10, Denis: shown twice): the event card at the top (EventZoneChip) has them.
-- On phones (UIKit compact) the right edge is full (travel bar, Shop/Gifts/Bounties, hunt buttons,
-- jump button), so the timers become short icon + time pills in the free gap between the left
-- buttons and the Shop/Gifts/Bounties row, three to a row (Dec 5, Denis's phone screenshot: the
-- pills climbed over the Shop row).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local BuffTimers = {}

local PILL_WIDTH = 196
local COMPACT_WIDTH = 104
local COMPACT_PER_ROW = 3
-- Level with the tile row under the travel bar (HudTile COMPACT_TOP), nudged left of centre.
local COMPACT_TOP = 62
local COMPACT_SHIFT = -24
local PILL_HEIGHT = 30
-- The -56 clears the SFX button; on touch screens the stack also starts above the jump button
-- (measured, UIKit.jumpClearance).
local BOTTOM = 56
-- Under this many seconds left the pill bounces every second.
local WARN_SECONDS = 10

local SHORT_NAMES = {
	Luck = "Luck x2",
	Haste = "Faster rolls",
	Fortune = "Fortune +50%",
}

type Buff = { Id: string, Icon: string, Color: Color3, Label: (Player) -> string, Ends: ((Player) -> any)? }

-- A buff's end time: its own Ends reader, else the player's BuffEnds_<id> attribute.
local function endsOf(buff: Buff, player: Player): any
	if buff.Ends then
		return buff.Ends(player)
	end
	return player:GetAttribute(`BuffEnds_{buff.Id}`)
end

local function buffList(): { Buff }
	local list: { Buff } = {}
	for _, item in ItemConfig.Items do
		local label = SHORT_NAMES[item.Effect] or item.Name
		table.insert(list, {
			Id = item.Id,
			Icon = `Potion{item.Effect}`,
			Color = Color3.fromRGB(item.Color[1], item.Color[2], item.Color[3]),
			Label = function()
				return label
			end,
		})
	end
	table.insert(list, {
		Id = "Lightning",
		Icon = "Lightning",
		Color = Color3.fromRGB(255, 228, 120),
		Label = function(player)
			local factor = player:GetAttribute("LightningLuck")
			return `Lightning x{Format.multiplier(if type(factor) == "number" then factor else 1)}`
		end,
	})
	table.insert(list, {
		Id = "ServerLuck",
		Icon = "PotionLuck",
		Color = Color3.fromRGB(255, 205, 90),
		Label = function()
			return `Server Luck x{Format.multiplier(Config.Shop.ServerLuckFactor)}`
		end,
		Ends = function()
			return workspace:GetAttribute("ServerLuckEndsAt")
		end,
	})
	return list
end

function BuffTimers.Start(screen: ScreenGui)
	local player = Players.LocalPlayer
	local function bottomOffset(): number
		return math.max(BOTTOM, UIKit.jumpClearance(screen))
	end
	local buffs = buffList()

	local holder: Frame = UIKit.create("Frame", {
		Name = "BuffTimers",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -BOTTOM),
		Size = UDim2.fromOffset(PILL_WIDTH, (PILL_HEIGHT + 6) * #buffs),
		BackgroundTransparency = 1,
		Parent = screen,
	}, {
		UIKit.create("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 6),
		}),
	})
	UIKit.scaler(holder)
	UIKit.hideUnderMenus(screen, holder)
	local layout = holder:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	local compact = false
	-- Phones and touch tablets: a row at the top (on a tablet the right column of tiles reaches
	-- down to the jump button, so a corner stack would cover them).
	local touch = UIKit.touchLayout()
	local function topRow(): boolean
		return compact or touch
	end
	local function place()
		if topRow() then
			holder.AnchorPoint = Vector2.new(0.5, 0)
			holder.Position = UDim2.new(0.5, COMPACT_SHIFT, 0, math.max(COMPACT_TOP, UIKit.topStack(screen)))
		else
			holder.AnchorPoint = Vector2.new(1, 1)
			local position = UDim2.new(1, -12, 1, -bottomOffset())
			if holder.Position ~= position then
				holder.Position = position
			end
		end
	end
	UIKit.watchTopStack(screen, place)

	local pills: { [string]: TextLabel } = {}
	local slots: { [string]: Frame } = {}
	local lastSecond: { [string]: number } = {}
	for index, buff in buffs do
		local slot = UIKit.slot(holder, buff.Id, UDim2.fromOffset(PILL_WIDTH, PILL_HEIGHT), index)
		slot.Visible = false
		local pill = UIKit.label({
			Name = "Pill",
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = slot,
		})
		UIKit.fill(pill)
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = pill })
		UIKit.create("UIPadding", { PaddingRight = UDim.new(0, 12), PaddingLeft = UDim.new(0, 30), Parent = pill })
		UIKit.skinPanel(pill, buff.Color)
		slots[buff.Id] = slot
		local icon = Icons.image(pill, buff.Icon, 24)
		if icon then
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, -26, 0.5, 0)
		else
			UIKit.create("Frame", {
				Name = "Dot",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, -22, 0.5, 0),
				Size = UDim2.fromOffset(14, 14),
				BackgroundColor3 = buff.Color,
				Parent = pill,
			}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		end
		pills[buff.Id] = pill
	end

	local function applyLayout()
		local now = topRow()
		local width = if now then COMPACT_WIDTH else PILL_WIDTH
		layout.FillDirection = if now then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
		layout.Wraps = now
		layout.HorizontalAlignment = if now then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Right
		layout.VerticalAlignment = if now then Enum.VerticalAlignment.Top else Enum.VerticalAlignment.Bottom
		holder.Size = if now
			then UDim2.fromOffset((COMPACT_WIDTH + 6) * COMPACT_PER_ROW, (PILL_HEIGHT + 6) * math.ceil(#buffs / COMPACT_PER_ROW))
			else UDim2.fromOffset(PILL_WIDTH, (PILL_HEIGHT + 6) * #buffs)
		for _, slot in slots do
			slot.Size = UDim2.fromOffset(width, PILL_HEIGHT)
		end
		for _, pill in pills do
			pill.TextXAlignment = if now then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right
		end
		place()
	end
	UIKit.watchCompact(function(now: boolean)
		compact = now
		applyLayout()
	end)

	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.2 then
			return
		end
		elapsed = 0
		if UIKit.touchLayout() ~= touch then
			touch = not touch
			applyLayout()
		else
			place()
		end
		local now = workspace:GetServerTimeNow()
		for _, buff in buffs do
			local pill = pills[buff.Id]
			local slot = slots[buff.Id]
			local ends = endsOf(buff, player)
			local left = if type(ends) == "number" then ends - now else 0
			local active = left > 0
			if active and not slot.Visible then
				Motion.pop(pill, 0, 0.3)
			end
			slot.Visible = active
			if active then
				pill.Text = if topRow()
					then ItemConfig.formatTime(left)
					else `{buff.Label(player)}  {ItemConfig.formatTime(left)}`
				local second = math.ceil(left)
				if left < WARN_SECONDS and second ~= lastSecond[buff.Id] then
					Motion.punch(pill, 1.5)
				end
				lastSecond[buff.Id] = second
			end
		end
		-- The top row on touch sits where the find feed starts: tell it how far down the visible
		-- pills reach so new finds start under them (GPT rev22).
		local reserve = 0
		if topRow() then
			local active = 0
			for _, slot in slots do
				if slot.Visible then
					active += 1
				end
			end
			if active > 0 then
				local scale = if holder.Size.Y.Offset > 0 then holder.AbsoluteSize.Y / holder.Size.Y.Offset else 1
				local rows = math.ceil(active / COMPACT_PER_ROW)
				reserve = math.ceil(holder.Position.Y.Offset + rows * (PILL_HEIGHT + 6) * scale)
			end
		end
		if screen:GetAttribute("BuffRowBottom") ~= reserve then
			screen:SetAttribute("BuffRowBottom", reserve)
		end
	end)
end

return BuffTimers
