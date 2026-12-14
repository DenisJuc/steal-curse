-- Square icon tile for the right side of the HUD (Shop, Gifts, Bounties), in the same style as the
-- left column: the icon fills it, the name straddles the bottom edge, a red dot when something is
-- ready and a small chip (top-left) for a timer. Replaced the text buttons ("GIFT READY!") on
-- 2026-11-08. Stacked down the right edge on desktop. On phones a 2x2 grid in the top-right corner
-- under the travel bar (Dec 12, Denis: the row of four spread across the middle of the screen with
-- "too much space"): Shop and Gifts on top, Bounties and Wardrobe under them.

local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local UIKit = require(script.Parent.UIKit)

local HudTile = {}

local SIZE = 72
local DESKTOP_TOP = 116
local DESKTOP_STEP = 118
-- Phone grid, in unscaled pixels (times the tile's UIScale): columns SIZE + COMPACT_GAP_X apart,
-- rows SIZE + COMPACT_GAP_Y apart (room for the caption under a tile and the timer chip above the
-- next). The grid starts under the travel bar's squares and their captions (TravelBar), or at
-- COMPACT_TOP when the travel bar is not in the top-bar row.
local COMPACT_TOP = 62
local COMPACT_GAP_X = 14
local COMPACT_GAP_Y = 30
local TRAVEL_SQUARE = 56
local TRAVEL_CAPTION = 16
local TRAVEL_GAP = 8
-- Tiles in the desktop stack (Shop, Gifts, Bounties, Wardrobe) and room for a caption under one.
local STACK_COUNT = 4
local CAPTION_ROOM = 16
local JUMP_GAP = 10

export type Tile = { Holder: Frame, Button: TextButton, Dot: Frame, Chip: TextLabel, Caption: TextLabel }

-- `slot` is the tile's place in the stack (1 = top on desktop; on phones 1-2 the top row from the
-- right, 3-4 the row under it).
function HudTile.make(screen: ScreenGui, name: string, slot: number, caption: string, iconKey: string, onActivated: () -> ()): Tile
	local holder = UIKit.create("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundTransparency = 1,
		Parent = screen,
	})
	local holderScale = UIKit.scaler(holder)
	-- The jump button's top edge when the tile was last placed (nil: none).
	local placedJumpTop: number? = nil
	local function place()
		local reach = UIKit.rightReach()
		local seen = UIKit.jumpRect(screen, true)
		placedJumpTop = if seen then seen.Min.Y else nil
		local s = holderScale.Scale
		if not UIKit.isCompact() then
			-- Dec 14 (Denis: the Wardrobe tile was behind the mobile controls): on a touch tablet the
			-- stack of four reaches down onto the jump button, so the tiles go two by two instead.
			local jump = if UIKit.touchLayout() then UIKit.jumpRect(screen, true) else nil
			local stackFoot = DESKTOP_TOP + (STACK_COUNT - 1) * DESKTOP_STEP + (SIZE + CAPTION_ROOM) * s
			if jump and stackFoot + JUMP_GAP > jump.Min.Y then
				local column = (slot - 1) % 2
				local row = (slot - 1) // 2
				holder.Position = UDim2.new(
					1,
					-40 + reach - math.floor(column * (SIZE + 24) * s),
					0,
					DESKTOP_TOP + row * DESKTOP_STEP
				)
				return
			end
			holder.Position = UDim2.new(1, -40 + reach, 0, DESKTOP_TOP + (slot - 1) * DESKTOP_STEP)
			return
		end
		local column = (slot - 1) % 2
		local row = (slot - 1) // 2
		-- Same fit test as TravelBar: four squares and their gaps.
		local barRow = UIKit.topRow((TRAVEL_SQUARE * 4 + TRAVEL_GAP * 3) * s)
		-- The travel squares are centred on the top-bar row (TravelBar), same UIScale as the tiles.
		local top = if barRow
			then math.floor(barRow + (TRAVEL_SQUARE / 2 + TRAVEL_CAPTION) * s + COMPACT_GAP_Y * s / 2)
			else COMPACT_TOP
		holder.Position = UDim2.new(
			1,
			-24 - math.floor(column * (SIZE + COMPACT_GAP_X) * s) + reach,
			0,
			top + math.floor(row * (SIZE + COMPACT_GAP_Y) * s)
		)
	end
	UIKit.watchCompact(place)
	UIKit.watchRightReach(place)
	UIKit.watchTopRow(place)
	holderScale:GetPropertyChangedSignal("Scale"):Connect(place)
	-- Roblox's touch controls come and go (a keyboard plugged in, the jump button made later):
	-- placed again when the jump button's top edge differs from the one it was placed for.
	task.spawn(function()
		while holder.Parent do
			task.wait(1)
			local jump = UIKit.jumpRect(screen, true)
			if (if jump then jump.Min.Y else nil) ~= placedJumpTop then
				place()
			end
		end
	end)
	local button = UIKit.create("TextButton", {
		Name = "Tile",
		Text = "",
		AutoButtonColor = false,
		Parent = holder,
	}, { UIKit.corner(14) })
	UIKit.fill(button)
	-- No box (Dec 9 restyle): the icon floats, a little larger, with its name under it.
	UIKit.floatIcon(button)
	Motion.button(button)
	-- The holder's Visible belongs to HudUnlocks; the tile itself steps aside under a menu.
	UIKit.hideUnderMenus(screen, button)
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
	local dot = UIKit.create("Frame", {
		Name = "Ready",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = UIKit.Colors.Red,
		Visible = false,
		ZIndex = 5,
		Parent = button,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.stroke(UIKit.Colors.Text, 2, 0).Parent = dot
	Motion.badge(dot)
	button.Activated:Connect(onActivated)
	return { Holder = holder, Button = button, Dot = dot, Chip = chip, Caption = label }
end

-- Red dot and a gold sunburst behind the icon while something is waiting.
function HudTile.setReady(tile: Tile, ready: boolean)
	if tile.Dot.Visible ~= ready then
		tile.Dot.Visible = ready
		if ready then
			Motion.pop(tile.Dot, 0, 0.2)
		end
	end
	UIKit.setIconGlow(tile.Button, if ready then UIKit.Colors.Gold else nil)
end

return HudTile
