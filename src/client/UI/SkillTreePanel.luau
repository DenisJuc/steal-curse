-- Upgrades menu, Dec 10 redesign (Denis: the straight hex columns weren't satisfying; "maybe the
-- upgrade screen goes full screen and you can go around and look at all the upgrades", "clicking
-- on it to upgrade with cost price under", and "subdivisions (those yellow buttons open up new
-- menus)", after a Heroes RNG style honeycomb of named tiles around yellow hub tiles).
--
-- The menu fills the screen. It opens on three big yellow hubs, one per branch, each with what is
-- bought out of the whole branch and a red badge for upgrades you can afford now. A hub opens its
-- branch's own map: the hub tile in the middle and every upgrade a road of named tiles winding out
-- of its parent (SkillHoneycomb: one tile per block of ranks, "Luck I", "Luck II", ...). Drag to
-- look around (mouse wheel or pinch to zoom). The tile you are on glows, fills as its ranks are
-- bought and has its price under it: tap it to buy one rank, hold it to keep buying. Bought tiles
-- are in the branch colour, the road ahead is dim, a padlock marks a road that needs its parent
-- first or ranks that open at a later Rebirth. The footer says what the chosen tile does now ->
-- next. "Next" flies to the nearest upgrade you can afford.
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
-- How far past the map's edge it can be dragged (screen px).
local EDGE = 120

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
	Index: number,
	Tile: SkillHoneycomb.Tile,
	X: number,
	Y: number,
	Button: ImageButton,
	Fill: ImageLabel,
	FillGradient: UIGradient,
	Icon: ImageLabel?,
	Name: TextLabel,
	Lock: GuiObject,
	Gate: TextLabel,
	Plus: Frame,
	-- On the map yet (nil until first styled): tiles further down a road appear as you climb it.
	Shown: boolean?,
}
type Road = {
	Node: SkillConfig.Node,
	Tiles: { TileView },
	Price: TextButton,
	PriceText: TextLabel,
}

-- Transparency for a tile filled `fraction` of the way up (the gradient runs bottom to top).
local function fillSequence(fraction: number): NumberSequence
	if fraction <= 0.005 then
		return NumberSequence.new(1)
	elseif fraction >= 0.995 then
		return NumberSequence.new(0)
	end
	local edge = 1 - fraction
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(math.max(edge - 0.001, 0), 1),
		NumberSequenceKeypoint.new(edge, 0),
		NumberSequenceKeypoint.new(1, 0),
	})
end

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
	local inFlight = false
	-- The tile being held down, and a token so a released hold never comes back to life.
	local holding: TileView? = nil
	local holdInput: InputObject? = nil
	local holdToken = 0
	local heldBuys = 0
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

	-- Done (all its ranks bought), Current (the next rank is in it), Ahead, Locked (the road needs
	-- its parent) or Gated (its ranks open at a later Rebirth).
	local function tileState(view: TileView): string
		local node = SkillConfig.ById[view.NodeId]
		local rank = ranks[view.NodeId] or 0
		if rank >= view.Tile.Last then
			return "Done"
		elseif not SkillConfig.unlocked(view.NodeId, ranks) then
			return "Locked"
		elseif rank + 1 > capOf(node) and rank + 1 >= view.Tile.First then
			return "Gated"
		elseif rank + 1 >= view.Tile.First then
			return "Current"
		end
		return if view.Tile.First > capOf(node) then "Gated" else "Ahead"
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
				bought += math.min(ranks[node.Id] or 0, node.MaxRank)
				total += node.MaxRank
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
		-- Keep some of the map on screen: it can be dragged EDGE px past its edges at most.
		local minX = size.X - EDGE - bounds.MaxX * zoom
		local maxX = EDGE - bounds.MinX * zoom
		local minY = size.Y - EDGE - bounds.MaxY * zoom
		local maxY = EDGE - bounds.MinY * zoom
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
	-- The last pointer press on a tile: which button took it and which tile was really under it.
	local pressed: { Button: GuiObject, Target: TileView? }? = nil
	-- True when the press that just ended was a drag (its tap must not buy).
	local lastWasDrag = false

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
		if panTween then
			panTween:Cancel()
			panTween = nil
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
	end)
	viewport.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoomAt(zoom * (if input.Position.Z > 0 then 1.12 else 1 / 1.12), Vector2.new(input.Position.X, input.Position.Y))
		end
	end)
	local pinchFrom = zoom
	UserInputService.TouchPinch:Connect(function(positions, scale, _velocity, state)
		if not (window.Visible and branchPage.Visible) or #positions < 2 then
			return
		end
		if state == Enum.UserInputState.Begin then
			pinchFrom = zoom
			pinching = true
			-- A pinch is never a tap or a hold.
			stopHold()
		end
		local middle = (positions[1] + positions[2]) / 2
		zoomAt(pinchFrom * scale, middle)
		if drag then
			drag.Moved = true
		end
		if state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			pinching = false
			drag = nil
			lastWasDrag = true
		end
	end)
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyView)

	---------------------------------------------------------------------------------------------
	-- Juice.
	---------------------------------------------------------------------------------------------
	-- A tile-shaped flash and sparks out of a tile (soft colours, no white glare).
	local function burst(view: TileView, big: boolean)
		local color = BRANCH_COLORS[SkillConfig.ById[view.NodeId].Branch] or bright.Purple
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

	-- "+1" (or "MAX!") floating up off a tile.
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
	local onTileTapped: (TileView, boolean?) -> ()
	local currentTile: (Road) -> TileView?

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

	local function buildMap(branchId: string)
		clearMap()
		local color = BRANCH_COLORS[branchId] or bright.Purple
		local minX, minY, maxX, maxY = -HUB_W / 2, -HUB_H / 2, HUB_W / 2, HUB_H / 2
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
			if not lastWasDrag then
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
			local cells = SkillHoneycomb.cells(node.Id)
			local tiles = SkillHoneycomb.tiles(node.Id)
			local road: Road = { Node = node, Tiles = {}, Price = nil :: any, PriceText = nil :: any }
			for index, tile in tiles do
				local cell = cells[index]
				if not cell then
					continue
				end
				local x, y = SkillHoneycomb.centre(cell, TILE_W)
				minX, maxX = math.min(minX, x - TILE_W / 2), math.max(maxX, x + TILE_W / 2)
				minY, maxY = math.min(minY, y - TILE_H / 2), math.max(maxY, y + TILE_H / 2 + 30)
				local button = UIKit.hexTile({
					Name = `{node.Id}_{index}`,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(x, y),
					Size = UDim2.fromOffset(TILE_W, TILE_H),
					ZIndex = 2,
					Parent = canvas,
				}, color, function() end) :: ImageButton
				-- The bought part of the current tile, rising from the bottom.
				local fill = UIKit.create("ImageLabel", {
					Name = "Fill",
					Image = UIKit.Images.HexTile,
					ImageColor3 = color,
					BackgroundTransparency = 1,
					ScaleType = Enum.ScaleType.Fit,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 2,
					Parent = button,
				})
				local fillGradient = UIKit.create("UIGradient", { Rotation = 90, Parent = fill })
				local icon = Icons.image(button, node.Icon, TILE_ICON)
				if icon then
					icon.AnchorPoint = Vector2.new(0.5, 0.5)
					icon.Position = UDim2.fromScale(0.5, 0.34)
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
					Position = UDim2.fromScale(0.5, 0.58),
					Size = UDim2.fromScale(0.8, 0.3),
					ZIndex = 5,
					Parent = button,
				}, 2)
				UIKit.create("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 9, Parent = name })
				local lock = Icons.image(button, "Lock", 30) or UIKit.create("Frame", { BackgroundTransparency = 1 })
				lock.Name = "Lock"
				lock.AnchorPoint = Vector2.new(0.5, 0.5)
				lock.Position = UDim2.fromScale(0.5, 0.34)
				lock.ZIndex = 6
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
				-- A green "+" when the next rank here is affordable.
				local plus = UIKit.create("Frame", {
					Name = "Plus",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.86, 0.14),
					Size = UDim2.fromOffset(26, 26),
					BackgroundColor3 = bright.Green,
					ZIndex = 7,
					Visible = false,
					Parent = button,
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
				local view: TileView = {
					NodeId = node.Id,
					Index = index,
					Tile = tile,
					X = x,
					Y = y,
					Button = button,
					Fill = fill,
					FillGradient = fillGradient,
					Icon = icon,
					Name = name,
					Lock = lock,
					Gate = gate,
					Plus = plus,
				}
				button.InputBegan:Connect(function(input)
					if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
						return
					end
					beginDrag(input)
					-- The boxes of neighbouring tiles overlap at the corners: press the one really under it.
					local target = tileAt(Vector2.new(input.Position.X, input.Position.Y))
					pressed = { Button = button, Target = target }
					if target then
						onTilePressed(target, input)
					end
				end)
				button.Activated:Connect(function()
					-- A pointer press goes to the tile it was really on; a gamepad press to this one.
					local press = pressed
					pressed = nil
					local target = if press and press.Button == button then press.Target else view
					if target then
						onTileTapped(target)
					end
				end)
				table.insert(road.Tiles, view)
				table.insert(tileList, view)
			end
			-- The price under the current tile: tap it to buy, too. The pill is wider than the hexagon's
			-- lower half, so its corners lie over the neighbouring tiles: like a tile press, a press
			-- goes to the hexagon really under it (Dec 11 review: a tap on Mutation I's edge bought
			-- Luck I).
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
				local press = pressed
				pressed = nil
				local view = if press and press.Button == price then press.Target else currentTile(road)
				if view then
					onTileTapped(view, true)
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
				local view = tileAt(Vector2.new(input.Position.X, input.Position.Y)) or currentTile(road)
				pressed = { Button = price, Target = view }
				if view then
					onTilePressed(view, input)
				end
			end)
			road.Price = price
			road.PriceText = priceText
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
		bounds = { MinX = minX, MinY = minY, MaxX = maxX, MaxY = maxY }
	end

	---------------------------------------------------------------------------------------------
	-- Styling.
	---------------------------------------------------------------------------------------------
	function currentTile(road: Road): TileView?
		local rank = ranks[road.Node.Id] or 0
		local index = SkillHoneycomb.tileOf(SkillHoneycomb.tiles(road.Node.Id), rank + 1)
		return index and road.Tiles[index] or nil
	end

	-- How far down each road you can see (Denis, Dec 10: "i want it so that they're not there
	-- initially, but they grow as we go"): the tile you are on and the next VISIBLE_AHEAD. Tiles past
	-- that aren't on the map yet; each grows in when you get close enough.
	-- A tile further down a road appears: it grows out of the road with a sparkle and a chime.
	local function growIn(view: TileView)
		Motion.pop(view.Button, 0.12, 0)
		task.delay(0.4, function()
			if view.Button.Parent and view.Button.Visible then
				burst(view, false)
			end
		end)
		Sounds.Play("Shine", nil, 1.3)
	end

	local function veiled(view: TileView): boolean
		local road = roads[view.NodeId]
		if not road then
			return false
		end
		local current = currentTile(road)
		local frontier = if current then current.Index else #road.Tiles
		return view.Index > frontier + VISIBLE_AHEAD
	end

	local function styleTile(view: TileView)
		local node = SkillConfig.ById[view.NodeId]
		local color = BRANCH_COLORS[node.Branch] or bright.Purple
		local state = tileState(view)
		local show = not veiled(view)
		local was = view.Shown
		view.Shown = show
		view.Button.Visible = show
		if not show then
			return
		end
		if was == false then
			growIn(view)
		end
		local rank = ranks[view.NodeId] or 0
		local span = view.Tile.Last - view.Tile.First + 1
		local owned = math.clamp(rank - view.Tile.First + 1, 0, span)
		local button = view.Button
		local iconFade = 0
		local nameColor = WHITE
		if state == "Done" then
			button.ImageColor3 = color
			view.FillGradient.Transparency = NumberSequence.new(1)
		elseif state == "Current" or (state == "Gated" and owned > 0) then
			-- Dim tile, the bought share filled in the branch colour from the bottom.
			button.ImageColor3 = color:Lerp(bright.BodyLow, 0.62)
			view.FillGradient.Transparency = fillSequence(owned / span)
		elseif state == "Ahead" then
			button.ImageColor3 = color:Lerp(bright.BodyLow, 0.72)
			view.FillGradient.Transparency = NumberSequence.new(1)
			iconFade = 0.4
			nameColor = bright.TextSoft
		else
			-- Locked or Gated: dark slate.
			button.ImageColor3 = bright.Track:Lerp(color, 0.18)
			view.FillGradient.Transparency = NumberSequence.new(1)
			iconFade = 0.7
			nameColor = bright.Unknown
		end
		if view.Icon then
			view.Icon.ImageTransparency = iconFade
		end
		view.Name.TextColor3 = nameColor
		-- The padlock: the road's first tile while its parent is unbought, and Rebirth-gated tiles.
		local showLock = (state == "Locked" and view.Index == 1) or (state == "Gated" and owned == 0)
		view.Lock.Visible = showLock
		if view.Icon then
			view.Icon.Visible = not showLock
		end
		view.Gate.Visible = state == "Gated"
		view.Name.Visible = not view.Gate.Visible
		if view.Gate.Visible then
			local at = rebirthFor(node, math.max(view.Tile.First, rank + 1))
			view.Gate.Text = if at then `Rebirth {at}` else "Later"
		end
		view.Plus.Visible = state == "Current" and nodeState(node) == "Ready"
		-- Dec 14: Core Luck's "+" says how many ranks your CE buys right now ("+3"), the same cue
		-- as the Luck chip on the Upgrades button.
		if view.NodeId == "CoreLuck" and view.Plus.Visible then
			local room = capOf(node) - (ranks.CoreLuck or 0)
			local n = SkillConfig.affordable(node, ranks.CoreLuck or 0, player:GetAttribute("CE") or 0, room, coreLuckCostOverride("CoreLuck"), rebirths())
			local label = view.Plus:FindFirstChild("Label") :: TextLabel?
			if label then
				label.Text = if n > 1 then `+{math.min(n, 99)}` else "+"
				label.TextSize = if n > 1 then 18 else 22
			end
			view.Plus.Size = UDim2.fromOffset(if n > 1 then 40 else 26, 26)
		end
		view.Button.ZIndex = if state == "Current" then 3 else 2
		-- The current tile carries its price pill on its lower half: icon and name move up for it.
		local priced = state == "Current" and (nodeState(node) == "Ready" or nodeState(node) == "Open")
		if view.Icon then
			view.Icon.Position = UDim2.fromScale(0.5, if priced then 0.26 else 0.34)
		end
		view.Name.Position = UDim2.fromScale(0.5, if priced then 0.45 else 0.58)
		view.Name.Size = UDim2.fromScale(0.8, if priced then 0.2 else 0.3)
	end

	-- The glow behind a tile you can't afford yet: the branch colour, quieter than gold.
	local function softGlow(node: SkillConfig.Node): Color3
		return (BRANCH_COLORS[node.Branch] or bright.Purple):Lerp(bright.BodyLow, 0.3)
	end

	local function styleRoad(road: Road)
		for _, view in road.Tiles do
			styleTile(view)
		end
		local node = road.Node
		local state = nodeState(node)
		local current = currentTile(road)
		local showPrice = current ~= nil and (state == "Ready" or state == "Open")
		road.Price.Visible = showPrice
		if current and showPrice then
			local cost, affordable = quote(node)
			road.PriceText.Text = Format.number(cost)
			road.Price.Position = UDim2.fromOffset(current.X, current.Y + TILE_H / 2 - 30)
			UIKit.skinChunky(road.Price, if affordable then "Green" else "Dark")
		end
		for _, glow in glows do
			if glow:GetAttribute("Node") == node.Id then
				glow.Visible = current ~= nil and (state == "Ready" or state == "Open")
				if current then
					glow.Position = UDim2.fromOffset(current.X, current.Y)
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
		footName.Text = `{node.Name} {if #SkillHoneycomb.tiles(node.Id) > 1 then SkillHoneycomb.roman(view.Index) else ""}`
		footRank.Text = `Rank {rank}/{cap}  ·  ranks {view.Tile.First}-{view.Tile.Last} on this tile`
		if view.Tile.First == view.Tile.Last then
			footRank.Text = `Rank {rank}/{cap}`
		end
		local nodeNow = nodeState(node)
		if state == "Locked" then
			local required = node.Requires and SkillConfig.ById[node.Requires]
			footNote.Text = `Buy {if required then required.Name else "the upgrade before it"} first`
			footNote.TextColor3 = WHITE
		elseif state == "Gated" then
			local at = rebirthFor(node, math.max(view.Tile.First, rank + 1))
			footNote.Text = if at then `Opens at Rebirth {at}` else "Opens at a later Rebirth"
			footNote.TextColor3 = bright.Gold
		elseif state == "Done" then
			footNote.Text = if rank >= cap then "MAXED for now!" else "Bought"
			footNote.TextColor3 = bright.Green
		elseif state == "Current" then
			local cost, affordable = quote(node)
			footNote.Text = if affordable
				then `Tap again or the price to buy: {Format.number(cost)} CE (hold to keep buying)`
				else `Need {Format.number(cost)} CE`
			footNote.TextColor3 = if affordable then bright.Green else bright.TextSoft
		else
			footNote.Text = "Further down this road"
			footNote.TextColor3 = bright.TextSoft
		end
		local shownRank = math.clamp(math.max(rank, view.Tile.First - 1), 0, node.MaxRank)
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
				if view.Shown then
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
				bought += math.min(ranks[node.Id] or 0, node.MaxRank)
				total += node.MaxRank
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
		elseif state ~= "Ready" or inFlight then
			return false
		end
		inFlight = true
		-- Press feedback right away; the reward lands with the server's answer.
		Motion.punch(view.Button, 1)
		send("Buy", node.Id, 1)
		return true
	end

	function onTilePressed(view: TileView, input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if tileState(view) ~= "Current" then
			return
		end
		stopHold()
		holding = view
		holdInput = input
		heldBuys = 0
		local token = holdToken
		-- A hold keeps buying along the road, past the end of this tile, until you let go or run out
		-- of CE (or hit the Rebirth cap).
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
		local fresh = selected ~= view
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

	-- The reward: the tile fills and pops, "+1" floats off, a chime that climbs as the tile fills;
	-- a finished tile bursts bigger; a road it opens pops its first tile in; MAX rings the road.
	local function celebrate(nodeId: string, before: { [string]: number })
		local road = roads[nodeId]
		local old = before[nodeId] or 0
		local new = ranks[nodeId] or 0
		if not road or new <= old then
			return
		end
		local node = road.Node
		local tiles = SkillHoneycomb.tiles(nodeId)
		local index = SkillHoneycomb.tileOf(tiles, new)
		local view = index and road.Tiles[index]
		if view then
			local done = new == view.Tile.Last
			local step = new - view.Tile.First
			Sounds.Play("Upgrade", nil, 1 + math.min(step, 10) * 0.045)
			burst(view, done)
			floatOff(view, "+1", bright.Green)
			if done then
				Sounds.Play("Shine")
				local nextView = road.Tiles[index + 1]
				if nextView then
					Motion.pop(nextView.Button, 0.1, 0.4)
				end
			end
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
			for i, tileView in road.Tiles do
				task.delay(i * 0.05, function()
					if tileView.Button.Parent then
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
				inFlight = false
			end
			if ok and type(result) == "table" and type(result.State) == "table" then
				ranks = result.State.Ranks or ranks
				styleAll()
				if action == "Buy" then
					if result.Ok then
						celebrate(nodeId, before)
					else
						stopHold()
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
			end
		end)
	end

	-- Flies to the nearest upgrade you can afford (or the cheapest one in reach) and picks it.
	function findNext()
		local best: TileView? = nil
		local bestScore = math.huge
		local size = viewSize()
		local cx = (size.X / 2 - pan.X) / zoom
		local cy = (size.Y / 2 - pan.Y) / zoom
		for _, road in roads do
			local view = currentTile(road)
			local state = nodeState(road.Node)
			if view and (state == "Ready" or state == "Open") then
				local cost = quote(road.Node)
				local distance = math.sqrt((view.X - cx) ^ 2 + (view.Y - cy) ^ 2)
				-- Affordable ones first, then the cheapest.
				local score = if state == "Ready" then distance else 1e6 + cost
				if score < bestScore then
					best, bestScore = view, score
				end
			end
		end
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
		stopHold()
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
		-- Open on the road you can buy next (or the hub).
		local start: TileView? = nil
		for _, road in roads do
			local view = currentTile(road)
			if view and nodeState(road.Node) == "Ready" and (not start or view.Y > start.Y) then
				start = view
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

	-- Phones: smaller top bar and footer; the footer's summary text shrinks.
	UIKit.watchCompact(function(compact: boolean)
		local top = if compact then 40 else 50
		local foot = if compact then 64 else 88
		topBar.Size = UDim2.new(1, 0, 0, top)
		backButton.Size = UDim2.fromOffset(if compact then 100 else 130, top - 4)
		nextButton.Size = UDim2.fromOffset(if compact then 110 else 150, top - 4)
		branchTitle.Position = UDim2.fromOffset(if compact then 112 else 146, 0)
		branchTitle.Size = UDim2.new(1, if compact then -240 else -330, 1, 0)
		branchTitle.TextSize = if compact then 24 else 32
		viewport.Position = UDim2.fromOffset(0, top + 6)
		viewport.Size = UDim2.new(1, 0, 1, -(top + 6 + foot + 6))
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
			stopHold()
			drag = nil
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
