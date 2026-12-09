-- Upgrades menu as a honeycomb map (Dec 9 restyle after Denis's Heroes RNG reference: an upgrade
-- with 4 levels should "scale up into a direction so it feels like you're progressing", not tick
-- 3/4 -> 4/4). Every upgrade is a column of hexes growing upward (SkillMapLayout): one hex per rank,
-- or per block of ranks on the long chains, filling from the bottom as ranks are bought. Branches
-- are colour groups with their name underneath; a padlock hex on top of a chain says which Rebirth
-- opens more ranks. Hovering a hex names it; tapping one opens its card on the right: what it does
-- now -> next and one Buy button (one rank per tap). A green "+" marks the next rank you can afford.
-- The server re-checks every purchase (SkillService) and answers with the fresh ranks. Effect texts
-- come from SkillListPanel, the old list menu kept as a fallback (Config.SkillTreeUI = false).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Format = require(ReplicatedStorage.Shared.Format)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local SkillMapLayout = require(ReplicatedStorage.Shared.SkillMapLayout)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Toasts = require(script.Parent.Toasts)
local SkillListPanel = require(script.Parent.SkillListPanel)
local UIKit = require(script.Parent.UIKit)
local Sounds = require(script.Parent.Parent.Sounds)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SkillAction = Remotes:WaitForChild("SkillAction") :: RemoteFunction

local SkillTreePanel = {}

local HEX_W = 64
local HEX_H = math.round(HEX_W * UIKit.HEX_RATIO)
local STEP_X = HEX_W * 0.75
local ICON = 32
local MAP_PAD = 24
local BANNER = 44
local CARD_WIDTH = 300
local CARD_WIDTH_COMPACT = 236
local CARD_HEX = 136
local SPARKS = 10
local WHITE = Color3.new(1, 1, 1)

local BRANCH_COLORS = {
	Resonance = Color3.fromRGB(162, 92, 255),
	Sanctuary = Color3.fromRGB(66, 150, 255),
	BindingArts = Color3.fromRGB(255, 128, 48),
}
local GATE_COLOR = Color3.fromRGB(78, 70, 100)
local MUTED_ICON = Color3.fromRGB(150, 145, 165)

type Hex = {
	Base: ImageLabel,
	Fill: UIGradient?,
	Icon: ImageLabel?,
	Lock: GuiObject?,
	Fraction: number,
	Tween: Tween?,
}
type Chain = {
	Node: SkillConfig.Node,
	Hexes: { Hex },
	Blocks: { SkillMapLayout.Block },
	Badge: Frame,
}

local function coreLuckCostOverride(nodeId: string): SkillConfig.CostOverride?
	return if nodeId == "CoreLuck" then BalanceTrials.coreLuckCostOverride() else nil
end

-- Transparency for a hex filled `fraction` of the way up (the gradient runs bottom to top).
local function fillSequence(fraction: number): NumberSequence
	if fraction <= 0.005 then
		return NumberSequence.new(1)
	elseif fraction >= 0.995 then
		return NumberSequence.new(0)
	end
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(fraction, 0),
		NumberSequenceKeypoint.new(fraction + 0.004, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
end

function SkillTreePanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local bright = UIKit.Bright
	local ranks: { [string]: number } = {}
	local selected: string? = nil
	local chains: { [string]: Chain } = {}
	local structure = ""
	local canvasHeight = 0
	-- Map height (layout units) the last build was laid out for; a build never runs inside another
	-- (reading AbsoluteSize mid-build can fire the resize handler right there).
	local builtView = 0
	local building = false
	local queued = false
	local cardWidth = CARD_WIDTH
	local places = SkillMapLayout.places()
	local send: (string, ...any) -> ()

	local window, content = UIKit.window(screen, "SkillsMenu", "Upgrades", Vector2.new(1180, 660))

	local map = UIKit.create("ScrollingFrame", {
		Name = "Map",
		BackgroundColor3 = bright.Inset,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -(CARD_WIDTH + 12), 1, 0),
		ScrollingDirection = Enum.ScrollingDirection.XY,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = bright.InkSoft,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		CanvasSize = UDim2.new(),
		Parent = content,
	}, { UIKit.corner(16) })
	UIKit.ink(map, 3, true)

	-- The selected upgrade's card.
	local card = UIKit.create("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, CARD_WIDTH, 1, 0),
		BackgroundColor3 = bright.Inset,
		Parent = content,
	}, { UIKit.corner(16) })
	UIKit.ink(card, 3, true)
	local cardHex = UIKit.hexTile({
		Name = "CardHex",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(CARD_HEX, math.round(CARD_HEX * UIKit.HEX_RATIO)),
		Parent = card,
	}, WHITE)
	local cardIcon = UIKit.create("Frame", {
		Name = "IconHolder",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = cardHex,
	})
	local cardName = UIKit.inkLabel({
		Name = "UpgradeName",
		Text = "",
		TextSize = 28,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(10, 136),
		Size = UDim2.new(1, -20, 0, 36),
		Parent = card,
	}, 3)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = 14, Parent = cardName })
	local cardRank = UIKit.inkLabel({
		Name = "Rank",
		Text = "",
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(10, 172),
		Size = UDim2.new(1, -20, 0, 24),
		Parent = card,
	}, 2.5)
	local rankTrack, rankFill = UIKit.brightBar({
		Name = "RankBar",
		Position = UDim2.fromOffset(18, 202),
		Size = UDim2.new(1, -36, 0, 16),
		Parent = card,
	}, 0)
	local cardSummary = UIKit.bodyLabel({
		Name = "Summary",
		Text = "",
		TextSize = 17,
		TextColor3 = bright.Ink,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(14, 230),
		Size = UDim2.new(1, -28, 0, 66),
		Parent = card,
	})
	local effectChip = UIKit.create("Frame", {
		Name = "Effect",
		BackgroundColor3 = WHITE,
		Position = UDim2.fromOffset(14, 304),
		Size = UDim2.new(1, -28, 0, 70),
		Parent = card,
	}, { UIKit.corner(12), UIKit.padding(8) })
	UIKit.ink(effectChip, 2.5, true)
	local effectText = UIKit.bodyLabel({
		Name = "Text",
		Text = "",
		RichText = true,
		TextSize = 22,
		TextScaled = true,
		TextColor3 = bright.Ink,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = effectChip,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 22, MinTextSize = 12, Parent = effectText })
	local onBuy: () -> ()
	local buyButton, buyLabel = UIKit.chunkyButton({
		Name = "Buy",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(1, -32, 0, 66),
		Text = "",
		TextSize = 28,
		Corner = 16,
		Parent = card,
	}, "Green", function()
		onBuy()
	end)
	-- The price: a CE icon and the amount.
	buyLabel.Visible = false
	local priceRow = UIKit.create("Frame", {
		Name = "Price",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = buyButton,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
	local ceIcon = Icons.image(priceRow, "CursedEnergy", 34)
	if ceIcon then
		ceIcon.LayoutOrder = 1
	end
	local priceText = UIKit.inkLabel({
		Name = "Amount",
		Text = "",
		TextSize = 28,
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		Parent = priceRow,
	}, 3)
	local cardNote = UIKit.inkLabel({
		Name = "Note",
		Text = "",
		TextSize = 20,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(1, -28, 0, 66),
		Visible = false,
		Parent = card,
	}, 2.5)

	-- Hover tip: the upgrade's name and rank above the hex.
	local tip = UIKit.create("Frame", {
		Name = "Tip",
		AnchorPoint = Vector2.new(0.5, 1),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = WHITE,
		Visible = false,
		ZIndex = 20,
	}, {
		UIKit.corner(10),
		UIKit.create("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 4),
			PaddingBottom = UDim.new(0, 4),
		}),
		UIKit.create("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	UIKit.ink(tip, 2.5, true)
	local tipName = UIKit.inkLabel({
		Name = "TipName",
		Text = "",
		TextSize = 18,
		LayoutOrder = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		ZIndex = 21,
		Parent = tip,
	}, 2.5)
	local tipRank = UIKit.bodyLabel({
		Name = "TipRank",
		Text = "",
		TextSize = 14,
		TextColor3 = bright.Ink,
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 16),
		ZIndex = 21,
		Parent = tip,
	})
	local tipOwner: GuiObject? = nil

	-- Gold glow behind the selected upgrade's current hex.
	local glow = UIKit.create("ImageLabel", {
		Name = "SelectGlow",
		Image = UIKit.Images.HexGlow,
		ImageColor3 = bright.Gold,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(HEX_W * 1.5, HEX_H * 1.5),
		ZIndex = 3,
	})

	local function rebirths(): number
		local value = player:GetAttribute("Rebirths")
		return if type(value) == "number" then value else 0
	end

	local function capOf(node: SkillConfig.Node): number
		return BalanceTrials.skillMaxRank(node.Id, rebirths())
	end

	-- The next Rebirth that raises this node's cap, and the new cap (nil = no further Rebirth does).
	local function nextCapRaise(node: SkillConfig.Node): (number?, number?)
		local have = rebirths()
		local now = capOf(node)
		for r = have + 1, have + 20 do
			local cap = BalanceTrials.skillMaxRank(node.Id, r)
			if cap > now then
				return r, cap
			end
		end
		return nil, nil
	end

	-- What Buy costs now: always one rank (one tap = one upgrade).
	local function quote(node: SkillConfig.Node): (number, boolean)
		local rank = ranks[node.Id] or 0
		local cost = SkillConfig.cost(node, rank, coreLuckCostOverride(node.Id), rebirths()) or 0
		local ce = player:GetAttribute("CE") or 0
		return cost, ce + 1e-9 >= cost
	end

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

	-- Which hex the next rank fills (or the last bought one when capped).
	local function focusIndex(chain: Chain): number
		local rank = ranks[chain.Node.Id] or 0
		local index = SkillMapLayout.blockOf(chain.Blocks, rank + 1) or SkillMapLayout.blockOf(chain.Blocks, rank)
		return index or 1
	end

	local function visibleNodes(): { SkillConfig.Node }
		local list = {}
		for _, nodeId in SkillMapLayout.Columns do
			local node = nodeId and SkillConfig.ById[nodeId]
			if node and BalanceTrials.skillNodeEnabled(node.Id) then
				table.insert(list, node)
			end
		end
		return list
	end

	local function structureKey(): string
		local parts = {}
		for _, node in visibleNodes() do
			local gate = nextCapRaise(node)
			table.insert(parts, `{node.Id}:{capOf(node)}:{gate or 0}`)
		end
		return table.concat(parts, ",")
	end

	-- Layout units per screen pixel: the card's width is a known offset.
	local function viewHeight(): number
		local size = card.AbsoluteSize.X
		if size <= 0 then
			return 0
		end
		return map.AbsoluteSize.Y / (size / cardWidth)
	end

	local function hexPosition(place: SkillMapLayout.Place, index: number): UDim2
		local column, row = SkillMapLayout.centre(place, index)
		return UDim2.fromOffset(MAP_PAD + HEX_W / 2 + column * STEP_X, canvasHeight - BANNER - HEX_H / 2 - 4 - row * HEX_H)
	end

	local function showTip(node: SkillConfig.Node, hex: GuiObject, isGate: boolean)
		tipOwner = hex
		tipName.Text = node.Name
		tipName.TextColor3 = WHITE
		local gateAt, gateCap = nextCapRaise(node)
		tipRank.Text = if isGate and gateAt
			then `Rebirth {gateAt}: up to rank {gateCap}`
			else `Rank {ranks[node.Id] or 0}/{capOf(node)}`
		tip.Position = UDim2.fromOffset(hex.Position.X.Offset, hex.Position.Y.Offset - HEX_H / 2 - 2)
		tip.Parent = map
		tip.Visible = true
	end

	local function hideTip(hex: GuiObject)
		if tipOwner == hex then
			tip.Visible = false
			tipOwner = nil
		end
	end

	local refreshAll: (animate: string?) -> ()

	local function selectNode(nodeId: string)
		selected = nodeId
		Motion.punch(cardHex, 2)
		refreshAll()
	end

	-- Rebuilds every hex (on open, and when a cap or the set of upgrades changes).
	local function build()
		-- The tip and glow are reused: take them off the map before clearing it.
		tip.Parent = nil
		tip.Visible = false
		tipOwner = nil
		glow.Parent = nil
		for _, child in map:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		chains = {}
		local nodes = visibleNodes()
		local topRow = 0
		local plans = {}
		for _, node in nodes do
			local blocks = SkillMapLayout.blocks(node.Id, capOf(node))
			local gateAt = nextCapRaise(node)
			local count = math.max(#blocks + (if gateAt then 1 else 0), 1)
			local _, row = SkillMapLayout.centre(places[node.Id], count)
			topRow = math.max(topRow, row)
			plans[node.Id] = { Blocks = blocks, GateAt = gateAt, Count = count }
		end
		local width = MAP_PAD * 2 + HEX_W + (#SkillMapLayout.Columns - 1) * STEP_X
		builtView = math.floor(viewHeight())
		canvasHeight = math.max(MAP_PAD + (topRow + 1) * HEX_H + BANNER + 4, builtView)
		map.CanvasSize = UDim2.fromOffset(width, canvasHeight)

		for _, node in nodes do
			local plan = plans[node.Id]
			local place = places[node.Id]
			local color = BRANCH_COLORS[node.Branch] or bright.Purple
			-- Overlays (the "+" and padlocks) sit on the map above every hex: inside a hex they would
			-- hide under the next column's hexes.
			local badge = UIKit.create("Frame", {
				Name = `{node.Id}_Ready`,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(24, 24),
				BackgroundColor3 = bright.Green,
				Visible = false,
				ZIndex = 6,
				Parent = map,
			}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			UIKit.ink(badge, 2.5, true)
			UIKit.inkLabel({
				Text = "+",
				TextSize = 22,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 7,
				Parent = badge,
			}, 2.5)
			Motion.badge(badge)
			local chain: Chain = { Node = node, Hexes = {}, Blocks = plan.Blocks, Badge = badge }
			for index = 1, plan.Count do
				local isGate = plan.GateAt ~= nil and index == plan.Count
				local nodeId = node.Id
				local base = UIKit.hexTile({
					Name = `{nodeId}_{index}`,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = hexPosition(place, index),
					Size = UDim2.fromOffset(HEX_W, HEX_H),
					ZIndex = 2,
					Parent = map,
				}, if isGate then GATE_COLOR else bright.InsetEdge) :: ImageLabel
				local grow = UIKit.create("UIScale", { Name = "Juice", Parent = base })
				-- Tap area: the hex's middle 3/4. Neighbouring hexes' areas then tile without
				-- overlapping, so a tap on a visible hex never lands on the one beside it.
				local hit = UIKit.create("TextButton", {
					Name = "Hit",
					Text = "",
					BackgroundTransparency = 1,
					AutoButtonColor = false,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.75, 1),
					ZIndex = 9,
					Parent = base,
				})
				hit:SetAttribute("NoGlow", true)
				Motion.button(hit)
				hit.Activated:Connect(function()
					selectNode(nodeId)
				end)
				local hex: Hex = { Base = base, Fraction = 0 }
				if isGate then
					local lock = Icons.image(base, "Lock", 26)
					if lock then
						lock.AnchorPoint = Vector2.new(0.5, 0.5)
						lock.Position = UDim2.fromScale(0.5, 0.4)
						lock.ZIndex = 3
					end
					UIKit.inkLabel({
						Name = "Rebirth",
						Text = `R{plan.GateAt}`,
						TextSize = 16,
						TextXAlignment = Enum.TextXAlignment.Center,
						AnchorPoint = Vector2.new(0.5, 1),
						Position = UDim2.new(0.5, 0, 1, -4),
						Size = UDim2.new(1, 0, 0, 18),
						ZIndex = 3,
						Parent = base,
					}, 2)
				else
					local fill = UIKit.create("ImageLabel", {
						Name = "Fill",
						Image = UIKit.Images.HexTile,
						ImageColor3 = color,
						BackgroundTransparency = 1,
						ScaleType = Enum.ScaleType.Fit,
						Size = UDim2.fromScale(1, 1),
						ZIndex = 1,
						Parent = base,
					})
					hex.Fill = UIKit.create("UIGradient", { Rotation = -90, Transparency = fillSequence(0), Parent = fill })
					local icon = Icons.image(base, node.Icon, ICON)
					if icon then
						icon.AnchorPoint = Vector2.new(0.5, 0.5)
						icon.Position = UDim2.fromScale(0.5, 0.5)
						icon.ZIndex = 3
						hex.Icon = icon
					end
					if index == 1 and node.Requires then
						local holder = UIKit.create("Frame", {
							Name = `{nodeId}_Lock`,
							BackgroundTransparency = 1,
							AnchorPoint = Vector2.new(0.5, 0.5),
							Position = base.Position + UDim2.fromOffset(HEX_W / 2 - 14, HEX_H / 2 - 12),
							Size = UDim2.fromOffset(22, 22),
							ZIndex = 5,
							Parent = map,
						})
						local lock = Icons.image(holder, "Lock", 22)
						if lock then
							lock.ZIndex = 5
						end
						hex.Lock = holder
					end
				end
				hit.MouseEnter:Connect(function()
					showTip(node, base, isGate)
					TweenService:Create(grow, TweenInfo.new(0.12), { Scale = 1.08 }):Play()
				end)
				hit.MouseLeave:Connect(function()
					hideTip(base)
					TweenService:Create(grow, TweenInfo.new(0.12), { Scale = 1 }):Play()
				end)
				table.insert(chain.Hexes, hex)
			end
			chains[node.Id] = chain
		end

		-- Branch names under their columns.
		local columns = SkillMapLayout.columnOf()
		for _, branch in SkillConfig.Branches do
			local low, high = math.huge, -math.huge
			for _, node in nodes do
				if node.Branch == branch.Id then
					low = math.min(low, columns[node.Id])
					high = math.max(high, columns[node.Id])
				end
			end
			if low <= high then
				local middle = MAP_PAD + HEX_W / 2 + ((low + high) / 2 - 1) * STEP_X
				UIKit.inkLabel({
					Name = `{branch.Id}Banner`,
					Text = branch.Name,
					TextSize = 24,
					TextColor3 = BRANCH_COLORS[branch.Id] or WHITE,
					TextXAlignment = Enum.TextXAlignment.Center,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.fromOffset(middle, canvasHeight - 6),
					Size = UDim2.fromOffset((high - low) * STEP_X + HEX_W + 20, 30),
					Parent = map,
				}, 3)
			end
		end
	end

	-- Fills a hex to `fraction`, tweening up when `animate` is set.
	local function setFill(hex: Hex, fraction: number, animate: boolean)
		local gradient = hex.Fill
		if not gradient or math.abs(hex.Fraction - fraction) < 1e-6 then
			return
		end
		local from = hex.Fraction
		hex.Fraction = fraction
		-- A newer rank update replaces a fill still running.
		if hex.Tween then
			hex.Tween:Cancel()
			hex.Tween = nil
		end
		if not animate then
			gradient.Transparency = fillSequence(fraction)
			return
		end
		local value = Instance.new("NumberValue")
		value.Value = from
		value.Changed:Connect(function(now)
			gradient.Transparency = fillSequence(now)
		end)
		local tween = TweenService:Create(value, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = fraction })
		hex.Tween = tween
		tween.Completed:Once(function()
			if hex.Tween == tween then
				hex.Tween = nil
				gradient.Transparency = fillSequence(fraction)
			end
			value:Destroy()
		end)
		tween:Play()
	end

	local function styleChain(chain: Chain, animate: boolean)
		local node = chain.Node
		local rank = ranks[node.Id] or 0
		local cap = capOf(node)
		local unlocked = SkillConfig.unlocked(node.Id, ranks)
		local _, affordable = quote(node)
		local current = if unlocked and rank < cap then SkillMapLayout.blockOf(chain.Blocks, rank + 1) else nil
		for index, hex in chain.Hexes do
			local block = chain.Blocks[index]
			if not block then
				continue -- the Rebirth gate
			end
			local fraction = math.clamp((rank - block.First + 1) / (block.Last - block.First + 1), 0, 1)
			local lit = fraction > 0 or index == current
			hex.Base.ImageColor3 = if not unlocked then bright.Unknown elseif lit then WHITE else bright.InsetEdge
			setFill(hex, fraction, animate)
			if hex.Icon then
				hex.Icon.ImageColor3 = if lit then WHITE else MUTED_ICON
				hex.Icon.ImageTransparency = if not unlocked then 0.45 elseif lit then 0 else 0.25
			end
			if hex.Lock then
				hex.Lock.Visible = not unlocked
			end
		end
		local target = current and chain.Hexes[current]
		chain.Badge.Visible = target ~= nil and affordable
		if target then
			chain.Badge.Position = target.Base.Position + UDim2.fromOffset(HEX_W / 2 - 12, -HEX_H / 2 + 10)
		end
	end

	local function refreshCard()
		local node = selected and SkillConfig.ById[selected]
		if not node then
			return
		end
		local color = BRANCH_COLORS[node.Branch] or bright.Purple
		cardHex.ImageColor3 = color
		if cardIcon:GetAttribute("Node") ~= node.Id then
			cardIcon:SetAttribute("Node", node.Id)
			for _, child in cardIcon:GetChildren() do
				child:Destroy()
			end
			local icon = Icons.image(cardIcon, node.Icon, 64)
			if icon then
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = UDim2.fromScale(0.5, 0.5)
			end
		end
		local rank = ranks[node.Id] or 0
		local cap = capOf(node)
		local state = nodeState(node)
		cardName.Text = node.Name
		cardRank.Text = `Rank {rank}/{cap}`
		cardRank.TextColor3 = color
		rankFill.BackgroundColor3 = color
		rankFill.Size = UDim2.fromScale(if cap > 0 then math.clamp(rank / cap, 0, 1) else 0, 1)
		cardSummary.Text = node.Summary
		local now = SkillListPanel.effectText(node.Id, rank)
		effectText.Text = if state == "Maxed" then `<b>{now}</b>` else `{now}  \u{2192}  <b>{SkillListPanel.effectText(node.Id, rank + 1)}</b>`
		local buyable = state == "Ready" or state == "Open"
		buyButton.Visible = buyable
		cardNote.Visible = not buyable
		if state == "Maxed" then
			-- Capped for now: say which Rebirth opens more ranks.
			local atRebirth, newCap = nextCapRaise(node)
			cardNote.Text = if atRebirth then `Rebirth {atRebirth} unlocks up to rank {newCap}` else "MAXED!"
			cardNote.TextColor3 = bright.Gold
		elseif state == "Locked" then
			local required = node.Requires and SkillConfig.ById[node.Requires]
			cardNote.Text = `Buy {if required then required.Name else "the upgrade below"} first`
			cardNote.TextColor3 = WHITE
		else
			local cost, affordable = quote(node)
			priceText.Text = Format.number(cost)
			UIKit.skinChunky(buyButton, if affordable then "Green" else "Gray")
		end
	end

	local function placeGlow()
		local chain = selected and chains[selected]
		if not chain then
			glow.Parent = nil
			return
		end
		local hex = chain.Hexes[focusIndex(chain)]
		glow.Position = hex.Base.Position
		glow.Parent = map
	end

	function refreshAll(animate: string?)
		if building then
			queued = true
			return
		end
		local key = structureKey()
		if key ~= structure then
			structure = key
			building = true
			local ok, problem = pcall(build)
			building = false
			if not ok then
				warn(`[SkillTreePanel] map build failed: {problem}`)
			end
			if queued then
				queued = false
				task.defer(refreshAll)
			end
		end
		if not selected or not chains[selected] then
			selected = if chains.CoreLuck then "CoreLuck" else next(chains)
		end
		for nodeId, chain in chains do
			styleChain(chain, nodeId == animate)
			-- The selected chain rises above its neighbours so its gold glow shows around it.
			for _, hex in chain.Hexes do
				hex.Base.ZIndex = if nodeId == selected then 4 else 2
			end
		end
		placeGlow()
		refreshCard()
		if tipOwner and tip.Visible then
			local owner = tipOwner
			for _, chain in chains do
				for _, hex in chain.Hexes do
					if hex.Base == owner then
						tipRank.Text = `Rank {ranks[chain.Node.Id] or 0}/{capOf(chain.Node)}`
					end
				end
			end
		end
	end

	-- Re-anchor to the bottom when the map's height changes (window resize, compact mode).
	map:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if window.Visible and math.abs(math.floor(viewHeight()) - builtView) >= 2 then
			structure = ""
			refreshAll()
		end
	end)

	local function scrollToBottom()
		task.defer(function()
			map.CanvasPosition = Vector2.new(0, math.max(0, map.AbsoluteCanvasSize.Y - map.AbsoluteWindowSize.Y))
		end)
	end

	-- A hex-shaped flash and sparks out of the hex a purchase filled.
	local function burst(hex: Hex, big: boolean)
		local base = hex.Base
		Motion.punch(base, if big then 3 else 2)
		local flash = UIKit.create("ImageLabel", {
			Image = UIKit.Images.HexTile,
			ImageColor3 = WHITE,
			ImageTransparency = 0.15,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = base.Position,
			Size = UDim2.fromOffset(HEX_W, HEX_H),
			ZIndex = 7,
			Parent = map,
		})
		local grow = TweenService:Create(flash, TweenInfo.new(0.45, Enum.EasingStyle.Quad), {
			ImageTransparency = 1,
			Size = UDim2.fromOffset(HEX_W * 1.6, HEX_H * 1.6),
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
				Position = base.Position,
				Size = UDim2.fromOffset(9, 9),
				BackgroundColor3 = if index % 3 == 0 then WHITE else bright.Gold,
				ZIndex = 8,
				Parent = map,
			}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			local distance = HEX_W * (0.7 + math.random() * 0.6) * (if big then 1.4 else 1)
			local tween = TweenService:Create(spark, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = base.Position + UDim2.fromOffset(math.cos(angle) * distance, math.sin(angle) * distance),
				Size = UDim2.fromOffset(2, 2),
				BackgroundTransparency = 1,
			})
			tween:Play()
			tween.Completed:Once(function()
				spark:Destroy()
			end)
		end
	end

	local function celebrate(before: { [string]: number })
		for nodeId, chain in chains do
			local old = before[nodeId] or 0
			local new = ranks[nodeId] or 0
			if new > old then
				local index = SkillMapLayout.blockOf(chain.Blocks, new)
				local hex = index and chain.Hexes[index]
				local block = index and chain.Blocks[index]
				Sounds.Play("Upgrade")
				Motion.punch(cardHex, 2.5)
				if hex and block then
					burst(hex, new == block.Last)
				end
				if new >= capOf(chain.Node) then
					Sounds.Play("Shine")
				end
			end
		end
	end

	function send(action: string, ...: any)
		local args = table.pack(...)
		-- Ranks before the call: the Skill_<id> attribute usually lands before the reply, so a copy
		-- taken after it would already hold the new rank and the buy would look refused.
		local before = table.clone(ranks)
		local nodeId = args[1]
		task.spawn(function()
			local ok, result = pcall(function()
				return SkillAction:InvokeServer(action, table.unpack(args, 1, args.n))
			end)
			if ok and type(result) == "table" and type(result.State) == "table" then
				ranks = result.State.Ranks or ranks
				refreshAll(if action == "Buy" then nodeId else nil)
				if action == "Buy" then
					if result.Ok then
						celebrate(before)
					else
						Motion.deny(buyButton)
						if type(result.Message) == "string" then
							Toasts.Show(result.Message)
						end
					end
				end
			end
		end)
	end

	function onBuy()
		local node = selected and SkillConfig.ById[selected]
		if not node then
			return
		end
		local state = nodeState(node)
		if state == "Open" then
			Motion.deny(buyButton)
			return
		elseif state ~= "Ready" then
			return
		end
		send("Buy", node.Id, 1)
	end

	-- Phones in landscape: a narrower, shorter card (small hex, no summary) so the map keeps room
	-- and Buy never covers the text.
	UIKit.watchCompact(function(compact: boolean)
		cardWidth = if compact then CARD_WIDTH_COMPACT else CARD_WIDTH
		card.Size = UDim2.new(0, cardWidth, 1, 0)
		map.Size = UDim2.new(1, -(cardWidth + 12), 1, 0)
		local hexSize = if compact then 76 else CARD_HEX
		local hexHeight = math.round(hexSize * UIKit.HEX_RATIO)
		cardHex.Position = UDim2.new(0.5, 0, 0, if compact then 6 else 12)
		cardHex.Size = UDim2.fromOffset(hexSize, hexHeight)
		local top = hexHeight + (if compact then 8 else 18)
		cardName.Position = UDim2.fromOffset(10, top)
		cardName.Size = UDim2.new(1, -20, 0, if compact then 28 else 36)
		top += if compact then 28 else 36
		cardRank.Position = UDim2.fromOffset(10, top)
		top += 28
		rankTrack.Position = UDim2.fromOffset(18, top)
		rankTrack.Size = UDim2.new(1, -36, 0, if compact then 12 else 16)
		top += if compact then 20 else 28
		cardSummary.Visible = not compact
		cardSummary.Position = UDim2.fromOffset(14, top)
		if not compact then
			top += 74
		end
		effectChip.Position = UDim2.fromOffset(14, top)
		effectChip.Size = UDim2.new(1, -28, 0, if compact then 52 else 70)
		local footer = if compact then 54 else 66
		buyButton.Size = UDim2.new(1, -32, 0, footer)
		cardNote.Size = UDim2.new(1, -28, 0, footer)
	end)

	-- The selection glow breathes so the eye finds it.
	RunService.Heartbeat:Connect(function()
		if window.Visible and glow.Parent then
			glow.ImageTransparency = 0.15 + 0.25 * (0.5 + 0.5 * math.sin(os.clock() * 3))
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
				refreshAll()
			end
		end)
	end
	for _, attribute in { "CE", "Rebirths" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if window.Visible then
				refreshAll()
			end
		end)
	end

	return {
		Toggle = function()
			if UIKit.toggle(window) then
				structure = ""
				refreshAll()
				scrollToBottom()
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
