-- Bottom-right buff timers (Slice 12): one pill per active buff with its time left, read from the
-- BuffEnds_<id> attributes: every potion (timers only run while you are online; the server pauses
-- them offline) plus Lightning Luck from capturing lightning-struck spirits. Zone events get a pill
-- too (workspace attributes from ZoneEventService): "<event> in m:ss" during the warning, then
-- "<event> m:ss" while it runs, so players know when to head into the wild.
-- On phones (UIKit compact) the right edge is full (travel bar, Shop/Gifts/Bounties, hunt buttons,
-- jump button), so the timers become short icon + time pills in the free gap between the left
-- buttons and the Shop/Gifts/Bounties row, three to a row (Dec 5, Denis's phone screenshot: the
-- pills climbed over the Shop row).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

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
-- On touch screens the jump button owns the bottom-right corner (the -56 clears the SFX button).
local TOUCH_LIFT = 150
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
	for _, event in Config.ZoneEvents.Events do
		local function soon(): boolean
			return workspace:GetAttribute("ZoneEventSoon") == event.Id
		end
		table.insert(list, {
			Id = `Zone_{event.Id}`,
			Icon = "",
			Color = Color3.fromRGB(event.Color[1], event.Color[2], event.Color[3]),
			Label = function()
				return if soon() then `{event.Name} in` else event.Name
			end,
			Ends = function()
				local ends = workspace:GetAttribute(`ZoneEventEnds_{event.Id}`)
				if type(ends) == "number" then
					return ends
				end
				return if soon() then workspace:GetAttribute("ZoneEventStartsAt") else nil
			end,
		})
	end
	return list
end

function BuffTimers.Start(screen: ScreenGui)
	local player = Players.LocalPlayer
	local lift = if UserInputService.TouchEnabled then TOUCH_LIFT else 0
	local buffs = buffList()

	local holder: Frame = UIKit.create("Frame", {
		Name = "BuffTimers",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -56 - lift),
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
	local function place()
		if compact then
			local top = screen:GetAttribute("TopChipHeight")
			holder.AnchorPoint = Vector2.new(0.5, 0)
			holder.Position = UDim2.new(0.5, COMPACT_SHIFT, 0, math.max(COMPACT_TOP, if type(top) == "number" then top else 0))
		else
			holder.AnchorPoint = Vector2.new(1, 1)
			holder.Position = UDim2.new(1, -12, 1, -56 - lift)
		end
	end
	screen:GetAttributeChangedSignal("TopChipHeight"):Connect(place)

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

	UIKit.watchCompact(function(now: boolean)
		compact = now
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
	end)

	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.2 then
			return
		end
		elapsed = 0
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
				pill.Text = if compact
					then ItemConfig.formatTime(left)
					else `{buff.Label(player)}  {ItemConfig.formatTime(left)}`
				local second = math.ceil(left)
				if left < WARN_SECONDS and second ~= lastSecond[buff.Id] then
					Motion.punch(pill, 1.5)
				end
				lastSecond[buff.Id] = second
			end
		end
	end)
end

return BuffTimers
