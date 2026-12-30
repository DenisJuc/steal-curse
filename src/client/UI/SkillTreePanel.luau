-- Upgrades menu, Dec 10 redesign (Denis: the straight hex columns weren't satisfying; "maybe the
-- upgrade screen goes full screen and you can go around and look at all the upgrades", "clicking
-- on it to upgrade with cost price under", and "subdivisions (those yellow buttons open up new
-- menus)", after a Heroes RNG style honeycomb of named tiles around yellow hub tiles).
--
-- The menu fills the screen. It opens on three big yellow hubs, one per branch, each with what is
-- bought out of the whole branch and a red badge for upgrades you can afford now. A hub opens its
-- branch's own map: the hub tile at the bottom and every upgrade a road of named tiles growing up
-- out of its parent (SkillHoneycomb: one tile per rank, "Luck 1", "Luck 2", ...). Drag to look
-- around (mouse wheel or pinch to zoom). The tile you are on glows and has its price on it: tap it to
-- buy, hold it to keep buying. Every buy is a step up (Dec 29, Denis: "every click you should visually
-- see the upgrade"): the tile lights up with what it gave ("x3.8"), the price climbs to the next one,
-- a new tile grows in at the top and the view follows. Bought tiles are in the branch colour, every
-- 10th of a long road is gold, the road ahead is dim, a padlock marks a road that needs its parent
-- first or ranks that open at a later Rebirth. The footer says what the chosen tile does now ->
-- next. "Next" goes round the upgrades you can afford.
-- The server re-checks every purchase (SkillService) and answers with the fresh ranks; one request
-- is in flight at a time. Effect texts come from SkillListPanel, the old list menu kept as a
-- fallback (Config.SkillTreeUI = false).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Format = require(ReplicatedStorage.Shared.Format)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local SkillHoneycomb = require(ReplicatedStorage.Shared.SkillHoneycomb)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Toasts = require(script.Parent.Toasts)
local SkillListPanel = require(script.Parent.SkillListPanel)
local UIKit = require(script.Parent.UIKit)
local Sounds = require(script.Parent.Parent.Sounds)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SkillAction = Remotes:WaitForChild("SkillAction") :: RemoteFunction

local SkillTreePanel = {}

local TILE_W = 104
-- Tiles you can make out past the one you're on, on every road.
local VISIBLE_AHEAD = 2
local TILE_H = math.round(TILE_W * UIKit.HEX_RATIO)
local TILE_ICON = 40
-- The hub tile in the middle of a branch map (its drag bounds).
local HUB_W = 200
local HUB_H = math.round(HUB_W * UIKit.HEX_RATIO)
-- Hub page cards (Dec 10 glass redesign).
local CARD_W, CARD_H, CARD_GAP = 270, 278, 28
local CARD_HEX_W = 116
local CARD_HEX_H = math.round(CARD_HEX_W * UIKit.HEX_RATIO)
local HUB_ROW_W = 3 * CARD_W + 2 * CARD_GAP
-- How see-through the window is on the hub page (the menu backdrop blurs and dims the world). The
-- top stays solid: the HUD's CE counter and travel bar sit behind it and would show through.
local GLASS = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.26, 0.04),
	NumberSequenceKeypoint.new(0.4, 0.32),
	NumberSequenceKeypoint.new(1, 0.32),
})
local SOLID = NumberSequence.new(0)
local SPARKS = 10
local WHITE = Color3.new(1, 1, 1)
-- Zoom limits and the zoom a branch opens at (phones see more of the map).
local ZOOM_MIN = 0.55
local ZOOM_MAX = 1.4
local ZOOM_DESKTOP = 1
local ZOOM_COMPACT = 0.72
-- A press that moves this far (screen px) is a drag, not a tap.
local DRAG_SLOP = 8
-- Hold-to-buy: the first repeat after HOLD_DELAY, then one every HOLD_EVERY.
local HOLD_DELAY = 0.35
local HOLD_EVERY = 0.16
-- How far past the map's edge it can be dragged: px across, and a share of the view up and down (the
-- tile you are on can always sit mid-screen, however short the tower still is).
local EDGE = 120
local EDGE_Y = 0.55
-- The tower grows up the screen until the tile you are on is this far down it; then the view climbs too.
local CLIMB_LINE = 0.42
-- This soon after a buy, a tap on any tile of the same road buys the next one: you keep tapping where you
-- tapped while the road climbs away from under your finger, or slides down past it.
local TAP_AGAIN_SECONDS = 1.2
-- Taps that landed while the server was still answering the last one are bought after it.
local MAX_WAITING = 3
-- Buys closer together than this climb in pitch.
local COMBO_SECONDS = 1.5

local BRANCH_COLORS = {
	Resonance = Color3.fromRGB(162, 92, 255),
	Sanctuary = Color3.fromRGB(66, 150, 255),
	BindingArts = Color3.fromRGB(255, 128, 48),
}
-- The hub's own icon (the branch root's).
local BRANCH_ICONS = {
	Resonance = "Luck",
	Sanctuary = "Coil",
	BindingArts = "Shoe",
}
local HUB_GOLD = Color3.fromRGB(242, 180, 58)

type TileView = {
	NodeId: string,
	-- The rank it stands for.
	Index: number,
	X: number,
	Y: number,
	Button: ImageButton,
	Icon: ImageLabel?,
	Name: TextLabel,
	-- What this rank gives, once it is bought.
	Value: TextLabel,
	Lock: GuiObject,
	Gate: TextLabel,
	-- How it was last drawn, so a tile that hasn't changed is left alone.
	Look: string?,
}
type Road = {
	Node: SkillConfig.Node,
	Cells: { SkillHoneycomb.Cell },
	-- The tiles on the map so far: they are made as you climb (makeTile).
	Tiles: { TileView },
	Price: TextButton,
	PriceText: TextLabel,
	-- A green "+" on the tile you are on when it is affordable.
	Plus: Frame,
	-- Drawn once already: tiles made after that grow in.
	Drawn: boolean,
}

local function coreLuckCostOverride(nodeId: string): SkillConfig.CostOverride?
	return if nodeId == "CoreLuck" then BalanceTrials.coreLuckCostOverride() else nil
end

function SkillTreePanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local bright = UIKit.Bright
	local ranks: { [string]: number } = {}
	local branch: string? = nil
	-- Bumped on every page change: deferred work for an old page stops.
	local branchGen = 0
	local roads: { [string]: Road } = {}
	local tileList: { TileView } = {}
	local selected: TileView? = nil
	-- The upgrade the server is being asked for right now.
	local inFlight: string? = nil
	-- The tile being held down, and a token so a released hold never comes back to life.
	local holding: TileView? = nil
	local holdInput: InputObject? = nil
	local holdToken = 0
	local heldBuys = 0
	-- The upgrades tapped while it was still answering, in order.
	local waiting: { string } = {}
	local combo, comboAt = 0, 0
	-- The upgrade bought last, and the last one per branch (its map opens there).
	local lastBuy: string? = nil
	local lastBuyIn: { [string]: string } = {}
	local function stopHold()
		holding = nil
		holdInput = nil
		holdToken += 1
	end
	local send: (string, ...any) -> ()

	local window, content = UIKit.window(screen, "SkillsMenu", "Upgrades", Vector2.new(4000, 4000))
	window:SetAttribute("FullScreen", true)

	local function rebirths(): number
		local value = player:GetAttribute("Rebirths")
		return if type(value) == "number" then value else 0
	end

	local function capOf(node: SkillConfig.Node): number
		return BalanceTrials.skillMaxRank(node.Id, rebirths())
	end

	-- The last rank any number of Rebirths opens (Core Luck lists more ranks than its caps ever reach).
	local function lastRank(node: SkillConfig.Node): number
		return BalanceTrials.skillMaxRank(node.Id, 1000)
	end

	-- The Rebirth that opens rank `rank` of `node` (nil if none within reach).
	local function rebirthFor(node: SkillConfig.Node, rank: number): number?
		local have = rebirths()
		for r = have + 1, have + 40 do
			if BalanceTrials.skillMaxRank(node.Id, r) >= rank then
				return r
			end
		end
		return nil
	end

	-- What the next rank costs and whether you can pay it.
	local function quote(node: SkillConfig.Node): (number, boolean)
		local rank = ranks[node.Id] or 0
		local cost = SkillConfig.cost(node, rank, coreLuckCostOverride(node.Id), rebirths()) or 0
		local ce = player:GetAttribute("CE") or 0
		return cost, ce + 1e-9 >= cost
	end

	-- "Maxed" (at its cap for now), "Locked" (parent first), "Ready" (affordable) or "Open".
	local function nodeState(node: SkillConfig.Node): string
		local rank = ranks[node.Id] or 0
		if rank >= capOf(node) then
			return "Maxed"
		elseif not SkillConfig.unlocked(node.Id, ranks) then
			return "Locked"
		end
		local _, affordable = quote(node)
		return if affordable then "Ready" else "Open"
	end

	-- Done (bought), Current (the next rank), Ahead, Locked (the road needs its parent) or Gated (opens
	-- at a later Rebirth).
	local function tileState(view: TileView): string
		local node = SkillConfig.ById[view.NodeId]
		local rank = ranks[view.NodeId] or 0
		if rank >= view.Index then
			return "Done"
		elseif not SkillConfig.unlocked(view.NodeId, ranks) then
			return "Locked"
		elseif view.Index > capOf(node) then
			return "Gated"
		end
		return if view.Index == rank + 1 then "Current" else "Ahead"
	end

	local function visibleNodes(branchId: string): { SkillConfig.Node }
		local list = {}
		for _, node in SkillHoneycomb.branchNodes(branchId) do
			if BalanceTrials.skillNodeEnabled(node.Id) then
				table.insert(list, node)
			end
		end
		return list
	end

	---------------------------------------------------------------------------------------------
	-- Hub page: three yellow hubs.
	---------------------------------------------------------------------------------------------
	local hubPage = UIKit.create("Frame", {
		Name = "Hubs",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = content,
	})
	-- Dec 10 (Denis: the hub page was "bulky", "maybe translucent"): three slim glass cards instead
	-- of the big gold hexes, over a see-through window (setGlass). Each card: a small hex in the
	-- branch colour, the name, what it upgrades, a thin progress bar and the red "can buy" badge.
	-- The whole card opens the branch.
	local hubRow = UIKit.create("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(HUB_ROW_W, CARD_H),
		Parent = hubPage,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, CARD_GAP),
		}),
	})
	local hubScale = UIKit.create("UIScale", { Name = "Fit", Parent = hubRow })
	type HubView = { Frame: GuiObject, Progress: TextLabel, Fill: Frame, Badge: Frame, Hex: GuiObject }
	local hubViews: { [string]: HubView } = {}
	local openBranch: (string) -> ()

	for order, branchId in SkillHoneycomb.BranchOrder do
		local info = nil
		for _, b in SkillConfig.Branches do
			if b.Id == branchId then
				info = b
			end
		end
		local color = BRANCH_COLORS[branchId] or bright.Purple
		-- The card sits in a plain slot so Motion.button can scale it on hover/press (it leaves
		-- buttons that a layout places alone).
		local slot = UIKit.create("Frame", {
			Name = branchId,
			LayoutOrder = order,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(CARD_W, CARD_H),
			Parent = hubRow,
		})
		local card = UIKit.create("TextButton", {
			Name = "Card",
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.12,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Parent = slot,
		}, {
			UIKit.corner(24),
			-- Glass: the branch colour washes down from the top into the night violet.
			UIKit.create("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(color:Lerp(bright.Body, 0.45), bright.BodyLow:Lerp(Color3.new(0, 0, 0), 0.25)),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.25),
					NumberSequenceKeypoint.new(0.55, 0.45),
					NumberSequenceKeypoint.new(1, 0.5),
				}),
			}),
		})
		card:SetAttribute("NoGlow", true)
		local edge = UIKit.create("UIStroke", {
			Color = color:Lerp(WHITE, 0.25),
			Thickness = 2,
			Transparency = 0.45,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = card,
		})
		Motion.button(card)
		card.Activated:Connect(function()
			openBranch(branchId)
		end)
		card.MouseEnter:Connect(function()
			TweenService:Create(edge, TweenInfo.new(0.15), { Transparency = 0, Thickness = 3 }):Play()
		end)
		card.MouseLeave:Connect(function()
			TweenService:Create(edge, TweenInfo.new(0.2), { Transparency = 0.45, Thickness = 2 }):Play()
		end)

		-- A soft halo behind the hex, then the hex itself in the branch colour.
		UIKit.create("ImageLabel", {
			Name = "Halo",
			Image = UIKit.Images.HexTile,
			ImageColor3 = color,
			ImageTransparency = 0.8,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 30 + CARD_HEX_H / 2),
			Size = UDim2.fromOffset(CARD_HEX_W * 1.35, CARD_HEX_H * 1.35),
			Parent = card,
		})
		local hex = UIKit.hexTile({
			Name = "Hub",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(CARD_W / 2, 30),
			Size = UDim2.fromOffset(CARD_HEX_W, CARD_HEX_H),
			Parent = card,
		}, color)
		local icon = Icons.image(hex, BRANCH_ICONS[branchId] or "Upgrades", 64)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
			icon.ZIndex = 3
		end
		local badge = UIKit.countBadge(card, 34)
		badge.Position = UDim2.new(1, -18, 0, 18)

		local nameTop = 30 + CARD_HEX_H + 16
		UIKit.inkLabel({
			Name = "BranchName",
			Text = if info then info.Name else branchId,
			TextSize = 30,
			TextColor3 = color:Lerp(WHITE, 0.45),
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, nameTop),
			Size = UDim2.new(1, 0, 0, 34),
			Parent = card,
		}, 3)
		UIKit.bodyLabel({
			Name = "Blurb",
			Text = if info then info.Blurb else "",
			TextSize = 15,
			TextColor3 = bright.TextSoft,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(18, nameTop + 38),
			Size = UDim2.new(1, -36, 0, 40),
			Parent = card,
		})
		-- Progress: a thin bar in the branch colour with "bought / total" beside it.
		local track = UIKit.create("Frame", {
			Name = "Progress",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 22, 1, -26),
			Size = UDim2.new(1, -110, 0, 8),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.55,
			Parent = card,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local fill = UIKit.create("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = color:Lerp(WHITE, 0.2),
			Parent = track,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local progress = UIKit.inkLabel({
			Name = "Count",
			Text = "",
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -20, 1, -30),
			Size = UDim2.fromOffset(84, 20),
			Parent = card,
		}, 2)
		hubViews[branchId] = { Frame = card, Progress = progress, Fill = fill, Badge = badge, Hex = card }
	end

	local function refreshHubs()
		for branchId, view in hubViews do
			local bought, total, ready = 0, 0, 0
			for _, node in visibleNodes(branchId) do
				bought += math.min(ranks[node.Id] or 0, lastRank(node))
				total += lastRank(node)
				if nodeState(node) == "Ready" then
					ready += 1
				end
			end
			view.Progress.Text = `{bought}/{total}`
			view.Fill.Size = UDim2.fromScale(if total > 0 then bought / total else 0, 1)
			UIKit.setBadge(view.Badge, ready)
		end
	end

	-- The hub page is see-through glass over the blurred world; a branch map is solid so its tiles
	-- read clearly.
	local windowPattern = window:FindFirstChild("Pattern") :: ImageLabel?
	local windowGradient = window:FindFirstChildOfClass("UIGradient")
	local function setGlass(on: boolean)
		if windowGradient then
			windowGradient.Transparency = if on then GLASS else SOLID
		end
		if windowPattern then
			windowPattern.Visible = not on
		end
	end

	-- Offsets inside the menu are scaled by its UIScale: screen pixels per offset unit, measured.
	local probe = UIKit.create("Frame", {
		Name = "ScaleProbe",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(100, 0),
		Parent = content,
	})
	local function unit(): number
		local width = probe.AbsoluteSize.X
		return if width > 0 then width / 100 else 1
	end
	-- An input's position in the same space as AbsolutePosition.
	local screenGui = window:FindFirstAncestorOfClass("ScreenGui")
	local function screenPoint(at: Vector2): Vector2
		if screenGui and screenGui.IgnoreGuiInset then
			local inset = GuiService:GetGuiInset()
			return at + inset
		end
		return at
	end

	-- The hubs shrink to fit a small screen.
	local function fitHubs()
		local width = content.AbsoluteSize.X / unit()
		local height = content.AbsoluteSize.Y / unit()
		if width <= 0 or height <= 0 then
			return
		end
		hubScale.Scale = math.clamp(math.min(width * 0.9 / HUB_ROW_W, height * 0.84 / CARD_H), 0.2, 1.4)
	end
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitHubs)

	---------------------------------------------------------------------------------------------
	-- Branch page: top bar, the map and the footer.
	---------------------------------------------------------------------------------------------
	local branchPage = UIKit.create("Frame", {
		Name = "Branch",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = content,
	})
	local topBar = UIKit.create("Frame", {
		Name = "Top",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 50),
		Parent = branchPage,
	})
	local backButton = UIKit.chunkyButton({
		Name = "Back",
		Text = "< Hubs",
		TextSize = 22,
		Size = UDim2.fromOffset(130, 46),
		Parent = topBar,
	}, "Dark", function()
		openBranch("")
	end)
	local branchTitle = UIKit.inkLabel({
		Name = "BranchTitle",
		Text = "",
		TextSize = 32,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(146, 0),
		Size = UDim2.new(1, -330, 1, 0),
		Parent = topBar,
	}, 3.5)
	local findNext: () -> ()
	local nextButton = UIKit.chunkyButton({
		Name = "Next",
		Text = "Next +",
		TextSize = 22,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(150, 46),
		Parent = topBar,
	}, "Green", function()
		findNext()
	end)

	local viewport = UIKit.create("Frame", {
		Name = "Map",
		BackgroundColor3 = bright.BodyLow,
		Active = true,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -(58 + 96)),
		Parent = branchPage,
	}, { UIKit.corner(18) })
	UIKit.ink(viewport, 3, true)
	-- Faint shrine pattern under the map.
	UIKit.create("ImageLabel", {
		Name = "Pattern",
		Image = UIKit.Images.Pattern,
		ImageColor3 = bright.Inset,
		ImageTransparency = 0.82,
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(160, 160),
		Size = UDim2.fromScale(1, 1),
		Parent = viewport,
	})
	local canvas = UIKit.create("Frame", {
		Name = "Canvas",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		Parent = viewport,
	})
	local zoomScale = UIKit.create("UIScale", { Name = "Zoom", Parent = canvas })

	-- Footer: the chosen tile, what it does now -> next and a note (price, what it needs).
	local footer = UIKit.create("Frame", {
		Name = "Footer",
		BackgroundColor3 = bright.Inset,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 88),
		Parent = branchPage,
	}, { UIKit.corner(16) })
	UIKit.ink(footer, 3, true)
	local footHex = UIKit.hexTile({
		Name = "FootHex",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(84, math.round(84 * UIKit.HEX_RATIO)),
		Parent = footer,
	}, WHITE)
	local footIcon = UIKit.create("Frame", {
		Name = "IconHolder",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = footHex,
	})
	local footName = UIKit.inkLabel({
		Name = "TileName",
		Text = "",
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(106, 8),
		Size = UDim2.new(0.42, -106, 0, 30),
		Parent = footer,
	}, 3)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 26, MinTextSize = 14, Parent = footName })
	footName.TextScaled = true
	local footRank = UIKit.bodyLabel({
		Name = "Rank",
		Text = "",
		TextSize = 17,
		TextColor3 = bright.TextSoft,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(106, 40),
		Size = UDim2.new(0.42, -106, 0, 20),
		Parent = footer,
	})
	local footNote = UIKit.bodyLabel({
		Name = "Note",
		Text = "",
		TextSize = 16,
		TextColor3 = bright.TextSoft,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Position = UDim2.fromOffset(106, 60),
		Size = UDim2.new(0.42, -106, 0, 22),
		Parent = footer,
	})
	local effectChip = UIKit.create("Frame", {
		Name = "Effect",
		BackgroundColor3 = bright.BodyLow,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.new(0.58, -20, 1, -18),
		Parent = footer,
	}, { UIKit.corner(12), UIKit.padding(6) })
	UIKit.ink(effectChip, 2.5, true)
	local effectText = UIKit.bodyLabel({
		Name = "Text",
		Text = "",
		RichText = true,
		TextSize = 22,
		TextScaled = true,
		TextColor3 = bright.Text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = effectChip,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 22, MinTextSize = 11, Parent = effectText })

	-- The current tile's breathing glow (one per road, made with the map).
	local glows: { ImageLabel } = {}

	---------------------------------------------------------------------------------------------
	-- Pan and zoom.
	---------------------------------------------------------------------------------------------
	local pan = Vector2.zero
	local zoom = ZOOM_DESKTOP
	local bounds = { MinX = 0, MinY = 0, MaxX = 0, MaxY = 0 }
	local panTween: Tween? = nil

	-- The map view's size in offset units (not screen pixels).
	local function viewSize(): Vector2
		return viewport.AbsoluteSize / unit()
	end

	local function applyView()
		local size = viewSize()
		-- Keep some of the map on screen: it can be dragged this far past its edges at most.
		local edgeY = size.Y * EDGE_Y
		local minX = size.X - EDGE - bounds.MaxX * zoom
		local maxX = EDGE - bounds.MinX * zoom
		local minY = size.Y - edgeY - bounds.MaxY * zoom
		local maxY = edgeY - bounds.MinY * zoom
		local x = if minX > maxX then (minX + maxX) / 2 else math.clamp(pan.X, minX, maxX)
		local y = if minY > maxY then (minY + maxY) / 2 else math.clamp(pan.Y, minY, maxY)
		pan = Vector2.new(x, y)
		zoomScale.Scale = zoom
		canvas.Position = UDim2.fromOffset(x, y)
	end

	-- Puts canvas point (x, y) at the middle of the map view.
	local function centreOn(x: number, y: number, animate: boolean)
		local size = viewSize()
		local target = Vector2.new(size.X / 2 - x * zoom, size.Y / 2 - y * zoom)
		if panTween then
			panTween:Cancel()
			panTween = nil
		end
		if not animate then
			pan = target
			applyView()
			return
		end
		local value = Instance.new("Vector3Value")
		value.Value = Vector3.new(pan.X, pan.Y, 0)
		value.Changed:Connect(function(v)
			pan = Vector2.new(v.X, v.Y)
			applyView()
		end)
		local tween = TweenService:Create(value, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Value = Vector3.new(target.X, target.Y, 0),
		})
		panTween = tween
		tween:Play()
		tween.Completed:Once(function()
			value:Destroy()
		end)
	end

	-- Keeps the tile you are on in sight as its tower grows: the view climbs once it passes CLIMB_LINE, and
	-- slides over if it leaves the sides.
	local function follow(view: TileView)
		local size = viewSize()
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local x, y = pan.X + view.X * zoom, pan.Y + view.Y * zoom
		local toX = math.clamp(x, math.min(EDGE, size.X / 2), math.max(size.X - EDGE, size.X / 2))
		local low = size.Y * CLIMB_LINE
		-- Zoomed in on a phone, a tile can be taller than the room under that line.
		local toY = math.clamp(y, low, math.max(low, size.Y - TILE_H * zoom))
		if math.abs(toX - x) < 1 and math.abs(toY - y) < 1 then
			return
		end
		centreOn(view.X + (size.X / 2 - toX) / zoom, view.Y + (size.Y / 2 - toY) / zoom, true)
	end

	-- Zoom around a screen point (the cursor or the pinch's middle).
	local function zoomAt(newZoom: number, at: Vector2)
		newZoom = math.clamp(newZoom, ZOOM_MIN, ZOOM_MAX)
		local point = (screenPoint(at) - viewport.AbsolutePosition) / unit()
		local worldX = (point.X - pan.X) / zoom
		local worldY = (point.Y - pan.Y) / zoom
		zoom = newZoom
		pan = Vector2.new(point.X - worldX * zoom, point.Y - worldY * zoom)
		applyView()
	end

	type Drag = { Input: InputObject, Start: Vector2, Origin: Vector2, Moved: boolean }
	local drag: Drag? = nil
	local pinching = false
	local onTileTapped: (TileView, boolean?) -> ()
	-- The last pointer press on a tile: which button took it and which tile was really under it.
	local pressed: { Input: InputObject, Target: TileView?, ViaPrice: boolean }? = nil
	-- A pointer's tap is read when it lets go (below), not from Activated: the map climbs while you tap, so
	-- the button you pressed has often moved from under your finger by then. Activated is left for
	-- gamepad and keyboard presses.
	local function byPointer(): boolean
		local kind = UserInputService:GetLastInputType()
		return kind ~= Enum.UserInputType.Keyboard and string.sub(kind.Name, 1, 7) ~= "Gamepad"
	end
	-- True when the press that just ended was a drag (its tap must not buy).
	local lastWasDrag = false
	-- Forgets every press: the page changed or closed under the finger, or the game lost focus (the
	-- release is never heard then, and a hold would go on buying).
	local function letGo()
		stopHold()
		heldBuys = 0
		table.clear(waiting)
		drag = nil
		pressed = nil
		pinching = false
	end
	UserInputService.WindowFocusReleased:Connect(letGo)
	-- A gamepad or keyboard press (a pointer's is read when it lets go).
	local function padPress(view: TileView, viaPrice: boolean?)
		lastWasDrag = false
		heldBuys = 0
		onTileTapped(view, viaPrice)
	end

	local SQRT3 = math.sqrt(3)
	-- The tile whose hexagon holds a screen point, if any.
	local function tileAt(at: Vector2): TileView?
		local point = (screenPoint(at) - viewport.AbsolutePosition) / unit()
		local x = (point.X - pan.X) / zoom
		local y = (point.Y - pan.Y) / zoom
		local radius = TILE_W / 2
		for _, view in tileList do
			if not view.Button.Visible then
				continue
			end
			local dx = math.abs(x - view.X)
			local dy = math.abs(y - view.Y)
			if dy <= SQRT3 / 2 * radius and SQRT3 * dx + dy <= SQRT3 * radius then
				return view
			end
		end
		return nil
	end

	local function beginDrag(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if drag and input.UserInputType == Enum.UserInputType.Touch and drag.Input ~= input then
			-- A second finger: that's a pinch, not a drag.
			drag.Moved = true
			return
		end
		drag = { Input = input, Start = Vector2.new(input.Position.X, input.Position.Y), Origin = pan, Moved = false }
		lastWasDrag = false
	end
	viewport.InputBegan:Connect(beginDrag)

	UserInputService.InputChanged:Connect(function(input)
		local current = drag
		if not current or not window.Visible or pinching then
			return
		end
		local follows = (current.Input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
			or input == current.Input
		if not follows then
			return
		end
		local delta = Vector2.new(input.Position.X, input.Position.Y) - current.Start
		if not current.Moved and delta.Magnitude >= DRAG_SLOP then
			current.Moved = true
			-- The map may have glided since the press: carry on from where it is.
			if panTween then
				panTween:Cancel()
				panTween = nil
			end
			current.Origin = pan - delta / unit()
		end
		if current.Moved then
			pan = current.Origin + delta / unit()
			applyView()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local current = drag
		if current and (input == current.Input or input.UserInputType == Enum.UserInputType.MouseButton1) then
			lastWasDrag = current.Moved
			drag = nil
		end
		local press = pressed
		if press and (input == press.Input or input.UserInputType == Enum.UserInputType.MouseButton1) then
			pressed = nil
			if press.Target and window.Visible and branchPage.Visible then
				onTileTapped(press.Target, press.ViaPrice)
			end
		end
	end)
	viewport.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoomAt(zoom * (if input.Position.Z > 0 then 1.12 else 1 / 1.12), Vector2.new(input.Position.X, input.Position.Y))
		end
	end)
	local pinchFrom = zoom
	UserInputService.TouchPinch:Connect(function(positions, scale, _velocity, state)
		if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			if pinching then
				pinching = false
				drag = nil
				lastWasDrag = true
			end
			return
		end
		if not (window.Visible and branchPage.Visible) or #positions < 2 then
			return
		end
		if state == Enum.UserInputState.Begin then
			pinchFrom = zoom
			pinching = true
			-- A pinch is never a tap or a hold.
			stopHold()
		end
		if not pinching then
			return
		end
		local middle = (positions[1] + positions[2]) / 2
		zoomAt(pinchFrom * scale, middle)
		if drag then
			drag.Moved = true
		end
	end)
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyView)

	---------------------------------------------------------------------------------------------
	-- Juice.
	---------------------------------------------------------------------------------------------
	-- A tile-shaped flash and sparks out of a tile (soft colours, no white glare).
	local function burst(view: TileView, big: boolean)
		local color = if SkillHoneycomb.isMilestone(view.NodeId, view.Index)
			then HUB_GOLD
			else BRANCH_COLORS[SkillConfig.ById[view.NodeId].Branch] or bright.Purple
		local at = UDim2.fromOffset(view.X, view.Y)
		Motion.punch(view.Button, if big then 3 else 2)
		local flash = UIKit.create("ImageLabel", {
			Image = UIKit.Images.HexTile,
			ImageColor3 = color:Lerp(WHITE, 0.4),
			ImageTransparency = 0.35,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = at,
			Size = UDim2.fromOffset(TILE_W, TILE_H),
			ZIndex = 7,
			Parent = canvas,
		})
		local grow = TweenService:Create(flash, TweenInfo.new(0.45, Enum.EasingStyle.Quad), {
			ImageTransparency = 1,
			Size = UDim2.fromOffset(TILE_W * 1.5, TILE_H * 1.5),
		})
		grow:Play()
		grow.Completed:Once(function()
			flash:Destroy()
		end)
		local count = if big then SPARKS * 2 else SPARKS
		for index = 1, count do
			local angle = (index / count) * math.pi * 2 + math.random() * 0.4
			local spark = UIKit.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = at,
				Size = UDim2.fromOffset(9, 9),
				BackgroundColor3 = if index % 2 == 0 then bright.Gold else color:Lerp(WHITE, 0.3),
				BackgroundTransparency = 0.15,
				ZIndex = 8,
				Parent = canvas,
			}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			local distance = TILE_W * (0.55 + math.random() * 0.5) * (if big then 1.4 else 1)
			local tween = TweenService:Create(spark, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = at + UDim2.fromOffset(math.cos(angle) * distance, math.sin(angle) * distance),
				Size = UDim2.fromOffset(2, 2),
				BackgroundTransparency = 1,
			})
			tween:Play()
			tween.Completed:Once(function()
				spark:Destroy()
			end)
		end
	end

	-- "+1 Luck" (or "MAX!") floating up off a tile.
	local function floatOff(view: TileView, text: string, color: Color3)
		Motion.floatText(canvas, text, color, UDim2.fromOffset(view.X - 18, view.Y - TILE_H / 2), Enum.Font.FredokaOne)
	end

	---------------------------------------------------------------------------------------------
	-- The map.
	---------------------------------------------------------------------------------------------
	local hubProgress: TextLabel? = nil
	local styleAll: () -> ()
	local selectTile: (TileView) -> ()
	local onTilePressed: (TileView, InputObject) -> ()
	local currentTile: (Road) -> TileView?
	local buyTarget: (TileView) -> TileView?

	local function clearMap()
		for _, child in canvas:GetChildren() do
			if not child:IsA("UIScale") then
				child:Destroy()
			end
		end
		roads = {}
		tileList = {}
		glows = {}
		selected = nil
		hubProgress = nil
	end

	-- Rank `index`'s tile, put on the map when its road gets that far.
	local function makeTile(road: Road, index: number): TileView
		local node = road.Node
		local x, y = SkillHoneycomb.centre(road.Cells[index], TILE_W)
		local button = UIKit.hexTile({
			Name = `{node.Id}_{index}`,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(TILE_W, TILE_H),
			ZIndex = 2,
			Parent = canvas,
		}, BRANCH_COLORS[node.Branch] or bright.Purple, function() end) :: ImageButton
		local icon = Icons.image(button, node.Icon, TILE_ICON)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.ZIndex = 4
		end
		local name = UIKit.inkLabel({
			Name = "TileName",
			Text = SkillHoneycomb.tileName(node.Id, index),
			TextSize = 15,
			TextScaled = true,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 5,
			Parent = button,
		}, 2)
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 9, Parent = name })
		-- In the price's place once the rank is bought.
		local value = UIKit.inkLabel({
			Name = "Value",
			Text = SkillListPanel.valueText(node.Id, index),
			TextSize = 18,
			TextScaled = true,
			TextColor3 = bright.Gold,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.65),
			Size = UDim2.fromScale(0.64, 0.24),
			ZIndex = 5,
			Visible = false,
			Parent = button,
		}, 2)
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 9, Parent = value })
		local lock = Icons.image(button, "Lock", 30) or UIKit.create("Frame", { BackgroundTransparency = 1 })
		lock.Name = "Lock"
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.34)
		lock.ZIndex = 6
		lock.Visible = false
		lock.Parent = button
		local gate = UIKit.inkLabel({
			Name = "Gate",
			Text = "",
			TextSize = 15,
			TextColor3 = bright.Gold,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.58),
			Size = UDim2.new(0.8, 0, 0, 18),
			ZIndex = 6,
			Visible = false,
			Parent = button,
		}, 2)
		local view: TileView = {
			NodeId = node.Id,
			Index = index,
			X = x,
			Y = y,
			Button = button,
			Icon = icon,
			Name = name,
			Value = value,
			Lock = lock,
			Gate = gate,
		}
		button.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			beginDrag(input)
			-- The boxes of neighbouring tiles overlap at the corners: press the one really under it.
			local target = tileAt(Vector2.new(input.Position.X, input.Position.Y))
			pressed = { Input = input, Target = target, ViaPrice = false }
			if target then
				onTilePressed(target, input)
			end
		end)
		button.Activated:Connect(function()
			if not byPointer() then
				padPress(view)
			end
		end)
		table.insert(tileList, view)
		return view
	end

	local function buildMap(branchId: string)
		clearMap()
		-- The hub in the middle (the tile below the roots). Tapping it shows the whole branch.
		local hubSize = TILE_W * 1.25
		local hub = UIKit.hexTile({
			Name = "Hub",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.fromOffset(hubSize, hubSize * UIKit.HEX_RATIO),
			ZIndex = 3,
			Parent = canvas,
		}, HUB_GOLD, function()
			if not lastWasDrag or not byPointer() then
				centreOn(0, -TILE_H * 2, true)
			end
		end) :: ImageButton
		hub.InputBegan:Connect(beginDrag)
		local hubIcon = Icons.image(hub, BRANCH_ICONS[branchId] or "Upgrades", 46)
		if hubIcon then
			hubIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			hubIcon.Position = UDim2.fromScale(0.5, 0.36)
			hubIcon.ZIndex = 4
		end
		hubProgress = UIKit.inkLabel({
			Name = "Progress",
			Text = "",
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.64),
			Size = UDim2.new(1, 0, 0, 22),
			ZIndex = 4,
			Parent = hub,
		}, 2.5)

		for _, node in visibleNodes(branchId) do
			local road: Road = {
				Node = node,
				Cells = SkillHoneycomb.cells(node.Id),
				Tiles = {},
				Price = nil :: any,
				PriceText = nil :: any,
				Plus = nil :: any,
				Drawn = false,
			}
			-- The price under the current tile: tap it to buy, too. The pill is wider than the hexagon's
			-- lower half, so its corners lie over the neighbouring tiles: a press there goes to the
			-- hexagon really under it if that is what you are buying (Dec 11 review: a tap on Mutation
			-- I's edge bought Luck I), as a tap on that tile, not on a price.
			local price: GuiButton
			price = UIKit.button({
				Name = `{node.Id}_Price`,
				Text = "",
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.fromOffset(TILE_W - 14, 28),
				ZIndex = 9,
				Visible = false,
				Parent = canvas,
			}, function()
				local view = currentTile(road)
				if view and not byPointer() then
					padPress(view, true)
				end
			end)
			local priceCorner = price:FindFirstChildOfClass("UICorner")
			if priceCorner then
				priceCorner.CornerRadius = UDim.new(1, 0)
			end
			UIKit.skinChunky(price, "Green")
			local priceRow = UIKit.create("Frame", {
				Name = "Row",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 10,
				Parent = price,
			}, {
				UIKit.create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 3),
				}),
			})
			local ce = Icons.image(priceRow, "CursedEnergy", 22)
			if ce then
				ce.LayoutOrder = 1
				ce.ZIndex = 11
			end
			local priceText = UIKit.inkLabel({
				Name = "Amount",
				Text = "",
				TextSize = 17,
				LayoutOrder = 2,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 24),
				ZIndex = 11,
				Parent = priceRow,
			}, 2)
			price.InputBegan:Connect(function(input)
				beginDrag(input)
				if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
					return
				end
				local under = tileAt(Vector2.new(input.Position.X, input.Position.Y))
				local other = under ~= nil and under.NodeId ~= node.Id and buyTarget(under) ~= nil
				local view = if other then under else currentTile(road)
				pressed = { Input = input, Target = view, ViaPrice = not other }
				if view then
					onTilePressed(view, input)
				end
			end)
			road.Price = price
			road.PriceText = priceText
			local plus = UIKit.create("Frame", {
				Name = `{node.Id}_Plus`,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(26, 26),
				BackgroundColor3 = bright.Green,
				ZIndex = 7,
				Visible = false,
				Parent = canvas,
			}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			UIKit.ink(plus, 2.5, true)
			UIKit.inkLabel({
				Name = "Label",
				Text = "+",
				TextSize = 22,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 8,
				Parent = plus,
			}, 2)
			road.Plus = plus
			roads[node.Id] = road

			local glow = UIKit.create("ImageLabel", {
				Name = `{node.Id}_Glow`,
				Image = UIKit.Images.HexGlow,
				ImageColor3 = bright.Gold,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(TILE_W * 1.45, TILE_H * 1.45),
				ZIndex = 1,
				Visible = false,
				Parent = canvas,
			})
			glow:SetAttribute("Node", node.Id)
			table.insert(glows, glow)
		end
	end

	---------------------------------------------------------------------------------------------
	-- Styling.
	---------------------------------------------------------------------------------------------
	function currentTile(road: Road): TileView?
		return road.Tiles[(ranks[road.Node.Id] or 0) + 1]
	end

	-- How far up each road you can see (Denis, Dec 10: "i want it so that they're not there initially,
	-- but they grow as we go"): the tile you are on and the next VISIBLE_AHEAD. Tiles past that aren't
	-- on the map yet; each grows in when you get close enough.
	local function growRoad(road: Road)
		local upTo = math.min((ranks[road.Node.Id] or 0) + 1 + VISIBLE_AHEAD, lastRank(road.Node), #road.Cells)
		for index = #road.Tiles + 1, upTo do
			local view = makeTile(road, index)
			road.Tiles[index] = view
			if road.Drawn then
				Motion.pop(view.Button, 0.12, 0)
			end
		end
		-- A reset can take ranks away again.
		for index, view in road.Tiles do
			view.Button.Visible = index <= upTo
		end
		road.Drawn = true
	end

	local function styleTile(view: TileView)
		local node = SkillConfig.ById[view.NodeId]
		local color = BRANCH_COLORS[node.Branch] or bright.Purple
		local state = tileState(view)
		-- The current tile carries its price pill on its lower half, a bought one what it gives: icon and
		-- name move up for it.
		local filled = state == "Done" or state == "Current"
		-- The padlock: the road's first tile while its parent is unbought, and Rebirth-gated tiles.
		local showLock = (state == "Locked" and view.Index == 1) or state == "Gated"
		local gateAt = if state == "Gated" then rebirthFor(node, view.Index) else nil
		local look = `{state} {showLock} {gateAt}`
		if view.Look == look then
			return
		end
		view.Look = look
		local iconFade = 0
		local nameColor = WHITE
		if state == "Done" then
			view.Button.ImageColor3 = if SkillHoneycomb.isMilestone(view.NodeId, view.Index) then HUB_GOLD else color
		elseif state == "Current" then
			view.Button.ImageColor3 = color:Lerp(bright.BodyLow, 0.62)
		elseif state == "Ahead" then
			view.Button.ImageColor3 = color:Lerp(bright.BodyLow, 0.72)
			iconFade = 0.4
			nameColor = bright.TextSoft
		else
			-- Locked or Gated: dark slate.
			view.Button.ImageColor3 = bright.Track:Lerp(color, 0.18)
			iconFade = 0.7
			nameColor = bright.Unknown
		end
		view.Lock.Visible = showLock
		if view.Icon then
			view.Icon.ImageTransparency = iconFade
			view.Icon.Visible = not showLock
			view.Icon.Position = UDim2.fromScale(0.5, if filled then 0.26 else 0.34)
		end
		view.Gate.Visible = state == "Gated"
		view.Gate.Text = if gateAt then `Rebirth {gateAt}` else "Later"
		view.Value.Visible = state == "Done"
		view.Value.TextColor3 = if SkillHoneycomb.isMilestone(view.NodeId, view.Index) then WHITE else bright.Gold
		view.Name.Visible = not view.Gate.Visible
		view.Name.TextColor3 = nameColor
		view.Name.Position = UDim2.fromScale(0.5, if filled then 0.45 else 0.58)
		view.Name.Size = UDim2.fromScale(0.8, if filled then 0.2 else 0.3)
		view.Button.ZIndex = if state == "Current" then 3 else 2
	end

	-- The glow behind a tile you can't afford yet: the branch colour, quieter than gold.
	local function softGlow(node: SkillConfig.Node): Color3
		return (BRANCH_COLORS[node.Branch] or bright.Purple):Lerp(bright.BodyLow, 0.3)
	end

	-- Moves something to `at`: a glide up the road when it was already on show there.
	local function climb(object: GuiObject, at: UDim2, glide: boolean)
		if not glide then
			object.Position = at
		elseif object:GetAttribute("At") ~= at then
			TweenService:Create(object, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = at }):Play()
		end
		object:SetAttribute("At", at)
	end

	local function styleRoad(road: Road)
		growRoad(road)
		for _, view in road.Tiles do
			if view.Button.Visible then
				styleTile(view)
			end
		end
		local node = road.Node
		local state = nodeState(node)
		local current = currentTile(road)
		local showPrice = current ~= nil and (state == "Ready" or state == "Open")
		local glide = road.Price.Visible and showPrice
		road.Price.Visible = showPrice
		road.Plus.Visible = showPrice and state == "Ready"
		if current and showPrice then
			local cost, affordable = quote(node)
			road.PriceText.Text = Format.number(cost)
			climb(road.Price, UDim2.fromOffset(current.X, current.Y + TILE_H / 2 - 30), glide)
			UIKit.skinChunky(road.Price, if affordable then "Green" else "Dark")
			climb(road.Plus, UDim2.fromOffset(current.X + TILE_W * 0.36, current.Y - TILE_H * 0.36), glide)
			-- Dec 14: Core Luck's "+" says how many ranks your CE buys right now ("+3"), the same cue as
			-- the Luck chip on the Upgrades button.
			if node.Id == "CoreLuck" and state == "Ready" then
				local rank = ranks.CoreLuck or 0
				local n = SkillConfig.affordable(node, rank, player:GetAttribute("CE") or 0, capOf(node) - rank, coreLuckCostOverride("CoreLuck"), rebirths())
				local label = road.Plus:FindFirstChild("Label") :: TextLabel?
				if label then
					label.Text = if n > 1 then `+{math.min(n, 99)}` else "+"
					label.TextSize = if n > 1 then 18 else 22
				end
				road.Plus.Size = UDim2.fromOffset(if n > 1 then 40 else 26, 26)
			end
		end
		for _, glow in glows do
			if glow:GetAttribute("Node") == node.Id then
				glow.Visible = showPrice
				if current then
					climb(glow, UDim2.fromOffset(current.X, current.Y), glide)
				end
				glow.ImageColor3 = if state == "Ready" then bright.Gold else softGlow(node)
			end
		end
	end

	local function refreshFooter()
		local view = selected
		if not view then
			footName.Text = ""
			footRank.Text = ""
			footNote.Text = ""
			effectText.Text = "Tap a tile to see what it does."
			return
		end
		local node = SkillConfig.ById[view.NodeId]
		local color = BRANCH_COLORS[node.Branch] or bright.Purple
		footHex.ImageColor3 = color
		if footIcon:GetAttribute("Node") ~= node.Id then
			footIcon:SetAttribute("Node", node.Id)
			for _, child in footIcon:GetChildren() do
				child:Destroy()
			end
			local icon = Icons.image(footIcon, node.Icon, 44)
			if icon then
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = UDim2.fromScale(0.5, 0.5)
			end
		end
		local rank = ranks[node.Id] or 0
		local cap = capOf(node)
		local state = tileState(view)
		footName.Text = `{node.Name} {view.Index}`
		footRank.Text = `Rank {rank}/{cap}`
		local nodeNow = nodeState(node)
		if state == "Locked" then
			local required = node.Requires and SkillConfig.ById[node.Requires]
			footNote.Text = `Buy {if required then required.Name else "the upgrade before it"} first`
			footNote.TextColor3 = WHITE
		elseif state == "Gated" then
			local at = rebirthFor(node, view.Index)
			footNote.Text = if at then `Opens at Rebirth {at}` else "Opens at a later Rebirth"
			footNote.TextColor3 = bright.Gold
		elseif state == "Done" then
			footNote.Text = if rank >= cap then "MAXED for now!" else "Bought"
			footNote.TextColor3 = bright.Green
		elseif state == "Current" then
			local cost, affordable = quote(node)
			footNote.Text = if affordable
				then `Tap to buy: {Format.number(cost)} CE (hold to keep buying)`
				else `Need {Format.number(cost)} CE`
			footNote.TextColor3 = if affordable then bright.Green else bright.TextSoft
		else
			footNote.Text = "Further up this road"
			footNote.TextColor3 = bright.TextSoft
		end
		-- A bought tile: what you have now. Any other: what it does, from the rank before it.
		local shownRank = if state == "Done" then rank else view.Index - 1
		local now = SkillListPanel.effectText(node.Id, shownRank)
		effectText.Text = if nodeNow == "Maxed" and state == "Done" or shownRank >= node.MaxRank
			then `<b>{now}</b>`
			else `{now}  \u{2192}  <b>{SkillListPanel.effectText(node.Id, shownRank + 1)}</b>`
	end

	function styleAll()
		for _, road in roads do
			styleRoad(road)
		end
		-- The map can be dragged as far as the tiles on show (plus the hub), not the hidden ones.
		if #tileList > 0 then
			local minX, minY, maxX, maxY = -HUB_W / 2, -HUB_H / 2, HUB_W / 2, HUB_H / 2
			for _, view in tileList do
				if view.Button.Visible then
					minX, maxX = math.min(minX, view.X - TILE_W / 2), math.max(maxX, view.X + TILE_W / 2)
					minY, maxY = math.min(minY, view.Y - TILE_H / 2), math.max(maxY, view.Y + TILE_H / 2 + 30)
				end
			end
			bounds = { MinX = minX, MinY = minY, MaxX = maxX, MaxY = maxY }
			applyView()
		end
		if hubProgress and branch then
			local bought, total = 0, 0
			for _, node in visibleNodes(branch) do
				bought += math.min(ranks[node.Id] or 0, lastRank(node))
				total += lastRank(node)
			end
			hubProgress.Text = `{bought}/{total}`
		end
		refreshFooter()
		refreshHubs()
	end

	function selectTile(view: TileView)
		selected = view
		Motion.punch(footHex, 1.5)
		refreshFooter()
	end

	---------------------------------------------------------------------------------------------
	-- Buying.
	---------------------------------------------------------------------------------------------
	-- The tile a press on `view` buys: itself when it is the one you are on, or, right after a buy, the
	-- one you are on for a press anywhere on the same road (TAP_AGAIN_SECONDS).
	function buyTarget(view: TileView): TileView?
		if tileState(view) == "Current" then
			return view
		end
		local road = roads[view.NodeId]
		local current = road and currentTile(road)
		-- The new rank often shows a moment before the server's answer lands: that is right after a buy too.
		local justBought = inFlight == view.NodeId or (lastBuy == view.NodeId and os.clock() - comboAt < TAP_AGAIN_SECONDS)
		if current and justBought then
			return if tileState(current) == "Current" then current else nil
		end
		return nil
	end

	-- One rank of `view`'s upgrade, if it is the current tile and affordable.
	local function tryBuy(view: TileView, quiet: boolean): boolean
		local node = SkillConfig.ById[view.NodeId]
		if tileState(view) ~= "Current" then
			return false
		end
		local state = nodeState(node)
		if state == "Open" then
			if not quiet then
				Motion.deny(view.Button)
				local road = roads[view.NodeId]
				if road then
					Motion.shake(road.Price)
				end
			end
			return false
		elseif state ~= "Ready" then
			return false
		elseif inFlight then
			-- Tapped faster than the server answers: every tap still buys, one after the other.
			if not quiet and #waiting < MAX_WAITING then
				table.insert(waiting, node.Id)
			end
			return false
		end
		inFlight = node.Id
		-- Press feedback right away; the reward lands with the server's answer.
		Motion.punch(view.Button, 1)
		send("Buy", node.Id, 1)
		return true
	end

	function onTilePressed(view: TileView, input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if not buyTarget(view) then
			return
		end
		stopHold()
		holding = view
		holdInput = input
		heldBuys = 0
		local token = holdToken
		-- A hold keeps climbing the road until you let go or run out of CE (or hit the Rebirth cap).
		task.delay(HOLD_DELAY, function()
			while holding == view and holdToken == token and window.Visible and not pinching and not (drag and drag.Moved) do
				local road = roads[view.NodeId]
				local current = road and currentTile(road)
				if current and tryBuy(current, true) then
					heldBuys += 1
				elseif not inFlight then
					if not current or nodeState(SkillConfig.ById[view.NodeId]) ~= "Ready" then
						break
					end
				end
				task.wait(HOLD_EVERY)
			end
		end)
	end
	UserInputService.InputEnded:Connect(function(input)
		local held = holdInput
		if not held then
			return
		end
		if input == held or (held.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1) then
			stopHold()
		end
	end)

	-- `viaPrice`: the tap landed on the price pill, which always buys.
	function onTileTapped(view: TileView, viaPrice: boolean?)
		if lastWasDrag or pinching or (drag and drag.Moved) then
			return
		end
		local target = buyTarget(view)
		-- Tapping on where you just bought is one more buy, even before the next tile is picked.
		local again = target ~= nil and target ~= view and selected ~= nil and selected.NodeId == view.NodeId
		if target then
			view = target
		end
		local fresh = selected ~= view and not again
		selectTile(view)
		-- A hold that bought something has used up this tap.
		if heldBuys > 0 then
			heldBuys = 0
			return
		end
		-- The first tap on a tile only shows what it does in the footer (Dec 14 tester: "i cant read
		-- description without upgrading"); tap it again, or its price, to buy.
		if fresh and not viaPrice then
			return
		end
		tryBuy(view, false)
	end

	-- The reward: the tile lights up with what it gives, "+1" floats off and a chime climbs while you
	-- keep buying; the next tile is picked, so the next tap buys it, and the view goes up with it. A
	-- gold tile bursts bigger; a road it opens pops its first tile in; MAX rings the road.
	local function celebrate(nodeId: string, before: { [string]: number })
		local road = roads[nodeId]
		local old = before[nodeId] or 0
		local new = ranks[nodeId] or 0
		if not road or new <= old then
			return
		end
		local node = road.Node
		local view = road.Tiles[new]
		if view then
			local now = os.clock()
			combo = if now - comboAt < COMBO_SECONDS then combo + 1 else 0
			comboAt = now
			lastBuy = nodeId
			lastBuyIn[node.Branch] = nodeId
			local gold = SkillHoneycomb.isMilestone(nodeId, new)
			Sounds.Play("Upgrade", nil, 1 + math.min(combo, 12) * 0.045)
			burst(view, gold)
			Motion.punch(view.Value, 3)
			floatOff(view, `+1 {SkillHoneycomb.ShortNames[nodeId] or node.Name}`, bright.Green)
			if gold then
				Sounds.Play("Shine")
			end
			local nextView = currentTile(road)
			if nextView then
				if not selected or selected.NodeId == nodeId then
					selected = nextView
				end
				follow(nextView)
			end
			refreshFooter()
		end
		-- A road that just opened (its parent's first rank).
		if old == 0 and new > 0 then
			for _, other in roads do
				if other.Node.Requires == nodeId and other.Tiles[1] then
					task.delay(0.2, function()
						if other.Tiles[1].Button.Parent then
							Motion.pop(other.Tiles[1].Button, 0, 0.3)
							burst(other.Tiles[1], false)
							floatOff(other.Tiles[1], "NEW!", bright.Gold)
						end
					end)
				end
			end
			Sounds.Play("Shine", nil, 1.15)
		end
		-- Maxed for now: a gold wave along the road.
		if new >= capOf(node) then
			for i = math.max(1, new - 14), new do
				local tileView = road.Tiles[i]
				task.delay((i - math.max(1, new - 14)) * 0.05, function()
					if tileView and tileView.Button.Parent then
						Motion.punch(tileView.Button, 1.5)
					end
				end)
			end
			if view then
				floatOff(view, "MAX!", bright.Gold)
			end
		end
	end

	function send(action: string, ...: any)
		local args = table.pack(...)
		-- Ranks before the call: the Skill_<id> attribute usually lands before the reply.
		local before = table.clone(ranks)
		local nodeId = args[1]
		task.spawn(function()
			local ok, result = pcall(function()
				return SkillAction:InvokeServer(action, table.unpack(args, 1, args.n))
			end)
			if action == "Buy" then
				inFlight = nil
			end
			if ok and type(result) == "table" and type(result.State) == "table" then
				ranks = result.State.Ranks or ranks
				styleAll()
				if action == "Buy" then
					if result.Ok then
						celebrate(nodeId, before)
						while #waiting > 0 do
							local road = roads[table.remove(waiting, 1) :: string]
							local current = road and currentTile(road)
							if current and tryBuy(current, true) then
								break
							end
						end
					else
						stopHold()
						table.clear(waiting)
						local road = roads[nodeId]
						if road then
							Motion.deny(road.Price)
						end
						if type(result.Message) == "string" then
							Toasts.Show(result.Message)
						end
					end
				end
			elseif action == "Buy" then
				stopHold()
				table.clear(waiting)
			end
		end)
	end

	-- Goes to the next upgrade you can afford, round and round (or the cheapest one in reach).
	function findNext()
		local ready: { TileView } = {}
		local cheapest: TileView? = nil
		local least = math.huge
		local at = 0
		for _, node in if branch then visibleNodes(branch) else {} do
			local road = roads[node.Id]
			local view = road and currentTile(road)
			local state = nodeState(node)
			if view and state == "Ready" then
				table.insert(ready, view)
			elseif view and state == "Open" then
				local cost = quote(node)
				if cost < least then
					cheapest, least = view, cost
				end
			end
			if selected and selected.NodeId == node.Id then
				-- Ready ones up to and including the chosen road: the next one comes after them.
				at = #ready
			end
		end
		local best = if #ready > 0 then ready[at % #ready + 1] else cheapest
		if best then
			selectTile(best)
			centreOn(best.X, best.Y, true)
			Motion.punch(best.Button, 2)
		else
			Motion.deny(nextButton)
		end
	end

	---------------------------------------------------------------------------------------------
	-- Pages.
	---------------------------------------------------------------------------------------------
	function openBranch(branchId: string)
		letGo()
		combo = 0
		branchGen += 1
		local gen = branchGen
		if panTween then
			panTween:Cancel()
			panTween = nil
		end
		if branchId == "" then
			branch = nil
			clearMap()
			branchPage.Visible = false
			hubPage.Visible = true
			setGlass(true)
			refreshHubs()
			fitHubs()
			for i, view in SkillHoneycomb.BranchOrder do
				local hub = hubViews[view]
				if hub then
					Motion.pop(hub.Hex, (i - 1) * 0.06, 0.5)
				end
			end
			return
		end
		branch = branchId
		hubPage.Visible = false
		setGlass(false)
		branchPage.Visible = true
		local info = nil
		for _, b in SkillConfig.Branches do
			if b.Id == branchId then
				info = b
			end
		end
		branchTitle.Text = if info then info.Name else branchId
		branchTitle.TextColor3 = (BRANCH_COLORS[branchId] or bright.Purple):Lerp(WHITE, 0.35)
		buildMap(branchId)
		zoom = if UIKit.isCompact() then ZOOM_COMPACT else ZOOM_DESKTOP
		styleAll()
		-- Open on the road you were climbing if you can buy more of it, else the lowest one you can buy.
		local start: TileView? = nil
		for _, road in roads do
			local view = currentTile(road)
			if view and nodeState(road.Node) == "Ready" then
				if lastBuyIn[branchId] == road.Node.Id then
					start = view
					break
				elseif not start or view.Y > start.Y then
					start = view
				end
			end
		end
		task.defer(function()
			-- The hub near the bottom with the roads above it, the map centred across; if the tile to
			-- buy next would be off screen that way, it goes in the middle instead.
			if gen ~= branchGen then
				return
			end
			local size = viewSize()
			local fitsAcross = (bounds.MaxX - bounds.MinX) * zoom <= size.X - 40
			local wantX = if fitsAcross then (bounds.MinX + bounds.MaxX) / 2 elseif start then start.X else 0
			pan = Vector2.new(size.X / 2 - wantX * zoom, size.Y - 10 - bounds.MaxY * zoom)
			applyView()
			local function onScreen(view: TileView): boolean
				local y = pan.Y + view.Y * zoom
				local x = pan.X + view.X * zoom
				return y > TILE_H * zoom and y < size.Y - TILE_H * zoom * 0.5 and x > 0 and x < size.X
			end
			if start then
				selectTile(start)
				if not onScreen(start) then
					centreOn(start.X, start.Y, false)
				end
			else
				local root = roads[visibleNodes(branchId)[1] and visibleNodes(branchId)[1].Id or ""]
				local first = root and currentTile(root)
				if first then
					selectTile(first)
				end
			end
			-- The map's tiles pop in from the hub outward.
			for _, view in tileList do
				local ring = math.abs(view.X) + math.abs(view.Y)
				Motion.pop(view.Button, math.min(ring / 2200, 0.35), 0.5)
			end
		end)
		-- No chime here (Dec 10, Denis): opening a branch is quiet.
	end

	-- Phones: the two buttons move up into the window's title row, so the climb gets that room (the
	-- tiles already say which branch this is); the footer and its summary text shrink.
	UIKit.watchCompact(function(compact: boolean)
		local top = if compact then 40 else 50
		local foot = if compact then 64 else 88
		local mapTop = if compact then 0 else top + 6
		topBar.AnchorPoint = Vector2.new(if compact then 1 else 0, 0)
		topBar.Position = if compact then UDim2.new(1, -54, 0, -47) else UDim2.new()
		topBar.Size = if compact then UDim2.fromOffset(222, top) else UDim2.new(1, 0, 0, top)
		backButton.Size = UDim2.fromOffset(if compact then 100 else 130, top - 4)
		nextButton.Size = UDim2.fromOffset(if compact then 110 else 150, top - 4)
		branchTitle.Visible = not compact
		viewport.Position = UDim2.fromOffset(0, mapTop)
		viewport.Size = UDim2.new(1, 0, 1, -(mapTop + foot + 6))
		footer.Size = UDim2.new(1, 0, 0, foot)
		local hexSide = if compact then 56 else 84
		footHex.Size = UDim2.fromOffset(hexSide, math.round(hexSide * UIKit.HEX_RATIO))
		local left = hexSide + 20
		footName.Position = UDim2.fromOffset(left, if compact then 4 else 8)
		footName.Size = UDim2.new(0.42, -left, 0, if compact then 22 else 30)
		footRank.Position = UDim2.fromOffset(left, if compact then 26 else 40)
		footRank.TextSize = if compact then 13 else 17
		footNote.Position = UDim2.fromOffset(left, if compact then 42 else 60)
		footNote.TextSize = if compact then 12 else 16
		footRank.Size = UDim2.new(0.42, -left, 0, 18)
		footNote.Size = UDim2.new(0.42, -left, 0, 20)
	end)

	-- The glows breathe so the eye finds where to tap.
	RunService.Heartbeat:Connect(function()
		if window.Visible and branchPage.Visible then
			local t = 0.35 + 0.25 * (0.5 + 0.5 * math.sin(os.clock() * 3))
			for _, glow in glows do
				if glow.Visible then
					glow.ImageTransparency = t
				end
			end
		end
	end)

	-- Ranks also come from the Skill_<id> attributes (rebirth, data reset, debug) so the map is
	-- right before Get answers and while it stays open.
	local function readAttributes()
		for _, node in SkillConfig.Nodes do
			local value = player:GetAttribute(`Skill_{node.Id}`)
			if type(value) == "number" then
				ranks[node.Id] = value
			end
		end
	end
	readAttributes()
	for _, node in SkillConfig.Nodes do
		player:GetAttributeChangedSignal(`Skill_{node.Id}`):Connect(function()
			readAttributes()
			if window.Visible then
				styleAll()
			end
		end)
	end
	for _, attribute in { "CE", "Rebirths" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if window.Visible then
				styleAll()
			end
		end)
	end
	window:GetPropertyChangedSignal("Visible"):Connect(function()
		if not window.Visible then
			letGo()
		end
	end)

	return {
		Toggle = function()
			if UIKit.toggle(window) then
				openBranch("")
				send("Get")
			end
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				window.Visible = false
			end
		end,
	}
end

return SkillTreePanel
