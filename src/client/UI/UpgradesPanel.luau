-- Upgrades menu, Dec 30: cards in the Shop's own look (Denis approved the demo; the tile tower was too
-- tall and three drawn trees "too weird"). Three tabs (SkillCards.Tabs), each with one big card for its
-- main upgrade and smaller ones for the rest, all on one screen: nothing to scroll, drag or zoom.
--
-- A card is its upgrade's picture, plain name, "now -> next", a row of bars and the CE price. The whole
-- card buys: tap for one, hold to keep buying. Every rank is a step you see: the next bar lights, the
-- number jumps, the picture bounces and sparks fly; a full row slams a star on (SkillCards.progress).
-- The price is green when you can pay it. A padlock says what opens the card: the upgrade before it or
-- a later Rebirth. The "i" turns the card over: what the upgrade does and its rank.
-- The server re-checks every purchase (SkillService) and answers with the fresh ranks; one request
-- is in flight at a time. Effect texts come from SkillListPanel, the old list menu kept as a
-- fallback (Config.SkillTreeUI = false).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Format = require(ReplicatedStorage.Shared.Format)
local SkillCards = require(ReplicatedStorage.Shared.SkillCards)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Settings = require(script.Parent.Parent.Settings)
local SkillListPanel = require(script.Parent.SkillListPanel)
local Sounds = require(script.Parent.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SkillAction = Remotes:WaitForChild("SkillAction") :: RemoteFunction

local UpgradesPanel = {}

local WHITE = Color3.new(1, 1, 1)
local TAB_HEIGHT = 46
local GAP = 14
local COMPACT_GAP = 8
-- The cards are drawn at least this big and then scaled to the window (width, height), and grow with
-- it up to the second pair.
local STAGE_MIN, STAGE_MAX = Vector2.new(900, 470), Vector2.new(1000, 580)
local COMPACT_MIN, COMPACT_MAX = Vector2.new(740, 262), Vector2.new(900, 340)
-- Hold-to-buy: the first repeat after HOLD_DELAY, then one every HOLD_EVERY.
local HOLD_DELAY = 0.35
local HOLD_EVERY = 0.16
-- Taps that landed while the server was still answering the last one are bought after it.
local MAX_WAITING = 3
-- Buys closer together than this climb in pitch.
local COMBO_SECONDS = 1.5
-- A full row stays lit this long before it starts again.
local ROW_FLASH = 0.24
local STAR_FLY = 0.26
local NOTE_SECONDS = 8

local BAR_OFF = Color3.fromRGB(58, 45, 98)
local BAR_ON = ColorSequence.new(Color3.fromRGB(255, 240, 154), Color3.fromRGB(255, 181, 43))
local NEXT_COLOR = Color3.fromRGB(255, 244, 143)
local RIBBON_COLOR = Color3.fromRGB(255, 232, 64)
-- A star's colour by SkillCards.starStep: empty, then one colour per five stars.
local STAR_EMPTY = Color3.fromRGB(74, 60, 120)
local STAR_COLORS = {
	Color3.fromRGB(255, 196, 60),
	Color3.fromRGB(255, 104, 180),
	Color3.fromRGB(94, 214, 255),
	Color3.fromRGB(190, 130, 255),
}

type CardView = {
	Node: SkillConfig.Node,
	Hero: boolean,
	Frame: TextButton,
	Paint: UIGradient,
	Rays: ImageLabel,
	Icon: ImageLabel?,
	Name: TextLabel,
	Stars: Frame,
	StarImages: { ImageLabel },
	Value: Frame,
	Now: TextLabel,
	Arrow: ImageLabel,
	Next: TextLabel,
	Bars: Frame,
	BarFills: { Frame },
	Price: Frame,
	PriceIcon: ImageLabel?,
	PriceText: TextLabel,
	Plus: Frame,
	Info: GuiButton,
	Note: TextButton,
	NoteText: TextLabel,
	-- Set by place(): text sizes and the width the value and the price have.
	ValueSize: number,
	ValueRoom: number,
	PriceSize: number,
	PriceRoom: number,
	CoinSize: number,
	State: string,
	-- Bumped by every buy: the end of an older row flash is skipped.
	Flash: number,
	Flashing: boolean,
	-- Ranks the press that is on it now has already bought by being held.
	Held: number,
}
type Page = { Frame: Frame, Cards: { CardView } }

local function costOverride(nodeId: string): SkillConfig.CostOverride?
	return if nodeId == "CoreLuck" then BalanceTrials.coreLuckCostOverride() else nil
end

-- The player chose Low effects: no slams or floating words. (Phones on Auto keep them: they are the
-- reward of a buy, and cheap; only the sparks go, Settings.LowEffects.)
local function calm(): boolean
	return Settings.Get("Effects") == "Low"
end

local function textWidth(text: string, size: number): number
	return TextService:GetTextSize(text, size, Enum.Font.FredokaOne, Vector2.new(4000, 200)).X
end

function UpgradesPanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local bright = UIKit.Bright
	local ranks: { [string]: number } = {}
	local tab = SkillCards.Tabs[1].Id
	local pages: { [string]: Page } = {}
	local byNode: { [string]: CardView } = {}
	-- What the server is being asked right now: an upgrade's id, or "Get" (the first read).
	local inFlight: string? = nil
	-- The upgrades tapped while it was still answering, in order.
	local waiting: { string } = {}
	-- The card being held down, and a token so a released hold never comes back to life.
	local holding: CardView? = nil
	local holdInput: InputObject? = nil
	local holdToken = 0
	local combo, comboAt = 0, 0
	local clock = 0
	local send: (string, ...any) -> ()

	local window, content = UIKit.window(screen, "SkillsMenu", "Upgrades", Vector2.new(980, 680))
	-- What you can still spend, beside the title (Dec 14 tester: "when i upgrade idk how much i have left").
	window:SetAttribute("ShowCE", true)

	local function stopHold()
		holding = nil
		holdInput = nil
		holdToken += 1
	end
	-- What this menu listens to outside its own window; dropped with it.
	local outside: { RBXScriptConnection } = {}
	screen.Destroying:Connect(function()
		stopHold()
		table.clear(waiting)
		for _, connection in outside do
			connection:Disconnect()
		end
		table.clear(outside)
	end)
	-- The game lost focus: the release is never heard then, and a hold would go on buying.
	table.insert(outside, UserInputService.WindowFocusReleased:Connect(stopHold))
	-- Is the finger (mouse, gamepad selection) that holds `target` still on it?
	local function pointerOn(target: GuiObject, input: InputObject): boolean
		local at: Vector2
		if input.UserInputType == Enum.UserInputType.Touch then
			at = Vector2.new(input.Position.X, input.Position.Y)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			local inset = GuiService:GetGuiInset()
			at = UserInputService:GetMouseLocation() - inset
		else
			return GuiService.SelectedObject == target
		end
		local from, size = target.AbsolutePosition, target.AbsoluteSize
		return at.X >= from.X and at.Y >= from.Y and at.X <= from.X + size.X and at.Y <= from.Y + size.Y
	end

	local function rebirths(): number
		local value = player:GetAttribute("Rebirths")
		return if type(value) == "number" then value else 0
	end
	local function capOf(node: SkillConfig.Node): number
		return BalanceTrials.skillMaxRank(node.Id, rebirths())
	end
	-- The last rank any number of Rebirths opens (Luck lists more ranks than its caps ever reach).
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
		local cost = SkillConfig.cost(node, ranks[node.Id] or 0, costOverride(node.Id), rebirths()) or 0
		local ce = player:GetAttribute("CE") or 0
		return cost, ce + 1e-9 >= cost
	end

	-- "Done" (every rank there is), "Locked" (the upgrade before it first), "Gated" (its next rank opens at
	-- a later Rebirth), "Ready" (affordable) or "Open".
	local function nodeState(node: SkillConfig.Node): string
		local rank = ranks[node.Id] or 0
		if rank >= lastRank(node) then
			return "Done"
		elseif not SkillConfig.unlocked(node.Id, ranks) then
			return "Locked"
		elseif rank >= capOf(node) then
			return "Gated"
		end
		local _, affordable = quote(node)
		return if affordable then "Ready" else "Open"
	end

	---------------------------------------------------------------------------------------------
	-- Tabs and the stage the cards stand on.
	---------------------------------------------------------------------------------------------
	local tabRow = UIKit.create("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, TAB_HEIGHT),
		ZIndex = 5,
		Parent = content,
	})
	type TabView = { Button: TextButton, Icon: ImageLabel?, Label: TextLabel, Badge: Frame }
	local tabViews: { TabView } = {}
	local showTab: (string) -> ()
	for index, info in SkillCards.Tabs do
		local name = info.Id
		for _, branch in SkillConfig.Branches do
			if branch.Id == info.Id then
				name = branch.Name
			end
		end
		local button = UIKit.button({ Name = `{info.Id}Tab`, Text = "", Parent = tabRow }, function()
			if tab ~= info.Id then
				showTab(info.Id)
			end
		end);
		(button:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0, 14)
		local icon = Icons.image(button, info.Icon, 30)
		if icon then
			icon.AnchorPoint = Vector2.new(0, 0.5)
		end
		local label = UIKit.inkLabel({
			Name = "Label",
			Text = name,
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(1, 1),
			Parent = button,
		}, 3)
		tabViews[index] = { Button = button, Icon = icon, Label = label, Badge = UIKit.countBadge(button, 24) }
	end

	local stage = UIKit.create("Frame", {
		Name = "Cards",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = content,
	})
	local stageScale = UIKit.create("UIScale", { Name = "Fit", Parent = stage })
	-- Sparks fly over every card.
	local sparkLayer = UIKit.create("Frame", {
		Name = "Sparks",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = stage,
	})
	-- Offsets inside the menu are scaled by its UIScale: screen pixels per offset unit, measured.
	local probe = UIKit.create("Frame", {
		Name = "ScaleProbe",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(100, 0),
		Parent = content,
	})

	---------------------------------------------------------------------------------------------
	-- One card.
	---------------------------------------------------------------------------------------------
	local press: (CardView, InputObject) -> ()
	local tapped: (CardView) -> ()

	local function closeNotes()
		for _, view in byNode do
			view.Note.Visible = false
		end
	end

	local function writeNote(view: CardView)
		local node = view.Node
		local rank, cap, last = ranks[node.Id] or 0, capOf(node), lastRank(node)
		local more = if cap < last then `<font color="#{RIBBON_COLOR:ToHex()}">More levels with Rebirths</font>` else nil
		view.NoteText.Text = `{node.Summary}\n<font color="#{bright.TextSoft:ToHex()}">Level {rank} of {math.max(cap, rank)}</font>`
			.. (if more then `\n{more}` else "")
	end

	local function openNote(view: CardView)
		stopHold()
		local wasOpen = view.Note.Visible
		closeNotes()
		if wasOpen then
			return
		end
		writeNote(view)
		view.Note.Visible = true
		Motion.pop(view.Note, 0, 0.85)
		local shown = os.clock()
		view.Note:SetAttribute("Shown", shown)
		task.delay(NOTE_SECONDS, function()
			if view.Note:GetAttribute("Shown") == shown then
				view.Note.Visible = false
			end
		end)
	end

	local function makeCard(parent: Instance, node: SkillConfig.Node, hero: boolean): CardView
		local frame = UIKit.create("TextButton", {
			Name = `{node.Id}_Card`,
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = WHITE,
			Parent = parent,
		}, { UIKit.corner(18) })
		local paint = UIKit.create("UIGradient", { Name = "Paint", Rotation = if hero then 10 else 90, Parent = frame })
		UIKit.ink(frame, 4, true)
		frame:SetAttribute("NoGlow", true)
		Motion.button(frame)
		local rays = UIKit.create("ImageLabel", {
			Name = "Rays",
			Image = UIKit.Images.Rays,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = frame,
		})
		local icon = Icons.image(frame, node.Icon, 100)
		if icon then
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.ZIndex = 2
		end
		local name = UIKit.inkLabel({ Name = "Title", Text = node.Name, ZIndex = 3, Parent = frame }, 3.5)
		local stars = UIKit.create("Frame", { Name = "Stars", BackgroundTransparency = 1, ZIndex = 4, Parent = frame })
		local starImages = {}
		for index = 1, SkillCards.starPlaces(SkillCards.progress(0, lastRank(node)).MaxStars) do
			starImages[index] = UIKit.create("ImageLabel", {
				Name = `Star{index}`,
				Image = UIKit.Images.Star,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Parent = stars,
			})
		end

		local value = UIKit.create("Frame", { Name = "Value", BackgroundTransparency = 1, ZIndex = 3, Parent = frame }, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		local function valueLabel(order: number, color: Color3, labelName: string): TextLabel
			return UIKit.inkLabel({
				Name = labelName,
				Text = "",
				TextColor3 = color,
				LayoutOrder = order,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				ZIndex = 3,
				Parent = value,
			}, 3)
		end
		local now = valueLabel(1, WHITE, "Now")
		local arrow = UIKit.create("ImageLabel", {
			Name = "Arrow",
			Image = UIKit.Images.Arrow,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			ZIndex = 3,
			Parent = value,
		})
		local after = valueLabel(3, NEXT_COLOR, "Next")

		local bars = UIKit.create("Frame", {
			Name = "Bars",
			BackgroundColor3 = bright.Track,
			ZIndex = 3,
			Parent = frame,
		}, { UIKit.corner(10) })
		UIKit.ink(bars, 2.5, true)
		local fills = {}
		for index = 1, SkillCards.BARS do
			fills[index] = UIKit.create("Frame", {
				Name = `Bar{index}`,
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = BAR_OFF,
				BorderSizePixel = 0,
				ZIndex = 4,
				Parent = bars,
			}, {
				UIKit.corner(6),
				UIKit.create("UIGradient", { Name = "Lit", Rotation = 90, Color = BAR_ON, Enabled = false }),
			})
		end

		local price = UIKit.create("Frame", {
			Name = `{node.Id}_Price`,
			AnchorPoint = Vector2.new(1, 1),
			ZIndex = 3,
			Parent = frame,
		}, { UIKit.corner(14) })
		UIKit.skinChunky(price, "Green")
		local priceRow = UIKit.create("Frame", {
			Name = "Row",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
			Parent = price,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 5),
			}),
		})
		local priceIcon = Icons.image(priceRow, "CursedEnergy", 28)
		if priceIcon then
			priceIcon.LayoutOrder = 1
			priceIcon.ZIndex = 4
		end
		local priceText = UIKit.inkLabel({
			Name = "Amount",
			Text = "",
			LayoutOrder = 2,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			ZIndex = 4,
			Parent = priceRow,
		}, 3)
		-- How many ranks your CE buys right now ("+3"), on the big card (Dec 14: the same cue as the Luck
		-- chip on the Upgrades button).
		local plus = UIKit.countBadge(price, 30)
		plus.BackgroundColor3 = bright.Green
		plus.ZIndex = 6

		local note = UIKit.create("TextButton", {
			Name = "Note",
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = bright.BodyLow,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 20,
			Visible = false,
			Parent = frame,
		}, { UIKit.corner(18) })
		-- The upgrade's own name stays on top of the words, so the turned card is still that card.
		local noteTitle = UIKit.inkLabel({
			Name = "Title",
			Text = node.Name,
			TextColor3 = NEXT_COLOR,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 10),
			Size = UDim2.new(1, -24, 0.2, 0),
			ZIndex = 21,
			Parent = note,
		}, 3)
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 10, Parent = noteTitle })
		local noteText = UIKit.bodyLabel({
			Name = "Text",
			Text = "",
			RichText = true,
			TextColor3 = bright.Text,
			TextWrapped = true,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -24, 0.8, -22),
			ZIndex = 21,
			Parent = note,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 26, MinTextSize = 10, Parent = noteText })
		note.Activated:Connect(function()
			Sounds.Play("Click")
			note.Visible = false
		end)

		local view: CardView
		local info = UIKit.chunkyButton({ Name = `{node.Id}_Info`, Text = "i", TextSize = 20, Corner = 9, Parent = frame }, "Blue", function()
			openNote(view)
		end)
		info.ZIndex = 8
		view = {
			Node = node,
			Hero = hero,
			Frame = frame,
			Paint = paint,
			Rays = rays,
			Icon = icon,
			Name = name,
			Stars = stars,
			StarImages = starImages,
			Value = value,
			Now = now,
			Arrow = arrow,
			Next = after,
			Bars = bars,
			BarFills = fills,
			Price = price,
			PriceIcon = priceIcon,
			PriceText = priceText,
			Plus = plus,
			Info = info,
			Note = note,
			NoteText = noteText,
			ValueSize = 28,
			ValueRoom = 200,
			PriceSize = 24,
			PriceRoom = 150,
			CoinSize = 28,
			State = "",
			Flash = 0,
			Flashing = false,
			Held = 0,
		}
		frame.InputBegan:Connect(function(input)
			press(view, input)
		end)
		frame.Activated:Connect(function()
			tapped(view)
		end)
		byNode[node.Id] = view
		return view
	end

	---------------------------------------------------------------------------------------------
	-- Where everything sits. All numbers are stage units (see STAGE_MIN).
	---------------------------------------------------------------------------------------------
	local function placeStars(view: CardView, size: number, align: number)
		-- `align`: 0 left, 0.5 centred, 1 right.
		local count = #view.StarImages
		local step = size * 0.92
		for index, star in view.StarImages do
			star.Size = UDim2.fromOffset(size, size)
			star.Position = UDim2.new(align, (index - 0.5) * step - count * step * align, 0.5, 0)
		end
	end

	local function placeRow(view: CardView, align: Enum.HorizontalAlignment, size: number, room: number)
		view.ValueSize, view.ValueRoom = size, room;
		(view.Value:FindFirstChildOfClass("UIListLayout") :: UIListLayout).HorizontalAlignment = align
	end

	local function placeHero(view: CardView, height: number, compact: boolean)
		local icon = view.Icon
		if compact then
			-- A tall card on the left: picture beside the name, then the value, the bars and the price.
			local bars, price = 34, 56
			local barsTop = height - 12 - price - 10 - bars
			local valueTop = barsTop - 40
			local middle = valueTop / 2 + 2
			local side = math.min(valueTop - 8, 108)
			local left = 20 + side + 10
			if icon then
				icon.Size = UDim2.fromOffset(side, side)
				icon.Position = UDim2.fromOffset(16 + side / 2, middle)
			end
			view.Rays.Size = UDim2.fromOffset(side * 1.35, side * 1.35)
			view.Rays.Position = UDim2.fromOffset(16 + side / 2, middle)
			view.Name.TextXAlignment = Enum.TextXAlignment.Left
			view.Name.Position = UDim2.fromOffset(left, middle - 34)
			view.Name.Size = UDim2.new(1, -left - 10, 0, 34)
			view.Name.TextSize = 27
			view.Stars.Position = UDim2.fromOffset(left - 2, middle + 4)
			view.Stars.Size = UDim2.new(1, -left - 8, 0, 24)
			placeStars(view, 26, 0)
			view.Value.Position = UDim2.fromOffset(12, valueTop)
			view.Value.Size = UDim2.new(1, -24, 0, 36)
			placeRow(view, Enum.HorizontalAlignment.Center, 27, view.Frame.Size.X.Offset - 28)
			view.Bars.Position = UDim2.fromOffset(12, barsTop)
			view.Bars.Size = UDim2.new(1, -24, 0, bars)
			view.Price.Position = UDim2.new(1, -12, 1, -12)
			view.Price.Size = UDim2.new(1, -24, 0, price)
			view.PriceSize, view.PriceRoom, view.CoinSize = 27, view.Frame.Size.X.Offset - 44, 32
			view.Info.AnchorPoint = Vector2.new(1, 0)
			view.Info.Position = UDim2.new(1, -8, 0, 8)
			view.Info.Size = UDim2.fromOffset(26, 26)
			return
		end
		local side = math.min(height - 34, 156)
		local left = 236
		if icon then
			icon.Size = UDim2.fromOffset(side, side)
			icon.Position = UDim2.new(0, 122, 0.5, 0)
		end
		view.Rays.Size = UDim2.fromOffset(height * 1.02, height * 1.02)
		view.Rays.Position = UDim2.new(0, 122, 0.5, 0)
		view.Name.TextXAlignment = Enum.TextXAlignment.Left
		view.Name.Position = UDim2.fromOffset(left, 12)
		view.Name.Size = UDim2.new(1, -left - 230, 0, 44)
		view.Name.TextSize = 40
		view.Stars.AnchorPoint = Vector2.new(1, 0)
		view.Stars.Position = UDim2.new(1, -16, 0, 14)
		view.Stars.Size = UDim2.fromOffset(200, 42)
		placeStars(view, 42, 1)
		view.Value.Position = UDim2.fromOffset(left, 58)
		view.Value.Size = UDim2.new(1, -left - 20, 0, 52)
		placeRow(view, Enum.HorizontalAlignment.Left, 44, 460)
		view.Bars.AnchorPoint = Vector2.new(0, 1)
		view.Bars.Position = UDim2.new(0, left, 1, -20)
		view.Bars.Size = UDim2.new(1, -left - 18 - 280 - 24, 0, 44)
		view.Price.Position = UDim2.new(1, -18, 1, -16)
		view.Price.Size = UDim2.fromOffset(280, 66)
		view.PriceSize, view.PriceRoom, view.CoinSize = 33, 250, 40
		view.Info.Position = UDim2.fromOffset(12, 12)
		view.Info.Size = UDim2.fromOffset(30, 30)
	end

	local function placeSmall(view: CardView, width: number, height: number, compact: boolean)
		local icon = view.Icon
		if compact then
			-- Picture on the left, name, stars and value beside it, the bars and the price below. On a
			-- narrow card the name gets the whole top line, so the "i" never covers it.
			local narrow = width < 200
			local bars, price = 14, 34
			local barsTop = height - 7 - price - 6 - bars
			local top = if narrow then 25 else 5
			local middle = (top + barsTop - 3) / 2
			local side = math.min(barsTop - 3 - top, if narrow then 46 else 64)
			local left = 8 + side + 6
			if icon then
				icon.Size = UDim2.fromOffset(side, side)
				icon.Position = UDim2.fromOffset(8 + side / 2, middle)
			end
			view.Rays.Size = UDim2.fromOffset(side * 1.45, side * 1.45)
			view.Rays.Position = UDim2.fromOffset(8 + side / 2, middle)
			local nameLeft = if narrow then 9 else left
			view.Name.TextXAlignment = Enum.TextXAlignment.Left
			view.Name.Position = UDim2.fromOffset(nameLeft, 4)
			view.Name.Size = UDim2.new(1, -nameLeft - 31, 0, 21)
			view.Name.TextSize = if narrow then 17 else 20
			view.Stars.Position = UDim2.fromOffset(left - 1, if narrow then middle - 18 else 26)
			view.Stars.Size = UDim2.new(1, -left - 4, 0, 16)
			placeStars(view, 17, 0)
			view.Value.Position = UDim2.fromOffset(left, if narrow then middle - 2 else 43)
			view.Value.Size = UDim2.new(1, -left - 4, 0, 21)
			placeRow(view, Enum.HorizontalAlignment.Left, if narrow then 16 else 19, width - left - 6)
			view.Bars.Position = UDim2.fromOffset(8, barsTop)
			view.Bars.Size = UDim2.new(1, -16, 0, bars)
			view.Price.Position = UDim2.new(1, -8, 1, -7)
			view.Price.Size = UDim2.new(1, -16, 0, price)
			view.PriceSize, view.PriceRoom, view.CoinSize = if narrow then 18 else 20, width - 28, 24
			view.Info.AnchorPoint = Vector2.new(1, 0)
			view.Info.Position = UDim2.new(1, -5, 0, 5)
			view.Info.Size = UDim2.fromOffset(22, 22)
			return
		end
		local narrow = width < 200
		local bars, price = 28, 50
		local barsTop = height - 12 - price - 10 - bars
		local valueTop = barsTop - 42
		local iconTop = 68
		local side = math.min(valueTop - iconTop - 2, width * 0.62, 124)
		if icon then
			icon.Size = UDim2.fromOffset(side, side)
			icon.Position = UDim2.new(0.5, 0, 0, (iconTop + valueTop) / 2)
		end
		view.Rays.Size = UDim2.fromOffset(width * 0.98, width * 0.98)
		view.Rays.Position = UDim2.new(0.5, 0, 0, (iconTop + valueTop) / 2)
		view.Name.TextXAlignment = Enum.TextXAlignment.Center
		view.Name.Position = UDim2.fromOffset(6, 8)
		view.Name.Size = UDim2.new(1, -12, 0, 30)
		view.Name.TextSize = if narrow then 23 else 26
		view.Stars.Position = UDim2.fromOffset(0, 38)
		view.Stars.Size = UDim2.new(1, 0, 0, 26)
		placeStars(view, 26, 0.5)
		view.Value.Position = UDim2.fromOffset(6, valueTop)
		view.Value.Size = UDim2.new(1, -12, 0, 38)
		placeRow(view, Enum.HorizontalAlignment.Center, if narrow then 25 else 29, width - 22)
		view.Bars.Position = UDim2.fromOffset(14, barsTop)
		view.Bars.Size = UDim2.new(1, -28, 0, bars)
		view.Price.Position = UDim2.new(1, -14, 1, -12)
		view.Price.Size = UDim2.new(1, -28, 0, price)
		view.PriceSize, view.PriceRoom, view.CoinSize = 25, width - 46, 30
		view.Info.AnchorPoint = Vector2.new(1, 0)
		view.Info.Position = UDim2.new(1, -10, 0, 42)
		view.Info.Size = UDim2.fromOffset(26, 26)
	end

	-- Puts back what the other layout set.
	local function resetAnchors(view: CardView)
		view.Stars.AnchorPoint = Vector2.zero
		view.Bars.AnchorPoint = Vector2.zero
		view.Info.AnchorPoint = Vector2.zero
	end

	---------------------------------------------------------------------------------------------
	-- What the cards say.
	---------------------------------------------------------------------------------------------
	local function paintBars(view: CardView, bars: number, lit: number, white: boolean)
		for index, fill in view.BarFills do
			local on = index <= lit
			fill.Visible = index <= bars
			fill.Position = UDim2.fromScale((index - 0.5) / bars, 0.5)
			fill.Size = UDim2.new(1 / bars, -5, 1, -7)
			fill.BackgroundColor3 = if on then WHITE else BAR_OFF;
			(fill:FindFirstChild("Lit") :: UIGradient).Enabled = on and not white
		end
	end

	local function paintProgress(view: CardView)
		local progress = SkillCards.progress(ranks[view.Node.Id] or 0, lastRank(view.Node))
		if not view.Flashing then
			paintBars(view, progress.Bars, progress.Lit, false)
		end
		for index, star in view.StarImages do
			local step = SkillCards.starStep(progress.Stars, index)
			star.ImageColor3 = if step == 0 then STAR_EMPTY else STAR_COLORS[math.min(step, #STAR_COLORS)]
		end
	end

	-- "x3.8 -> x4.6", as big as its room allows.
	local function writeValue(view: CardView, state: string)
		local node = view.Node
		local rank = ranks[node.Id] or 0
		local showNext = state == "Ready" or state == "Open"
		local now = SkillListPanel.valueText(node.Id, rank)
		local after = if showNext then SkillListPanel.valueText(node.Id, rank + 1) else ""
		local size = view.ValueSize
		local gap = math.round(size * 0.2)
		local arrow = math.round(size * 0.85)
		local need = textWidth(now, size) + (if showNext then textWidth(after, size) + arrow + 2 * gap else 0)
		local fit = math.min(1, view.ValueRoom / math.max(need, 1))
		size = math.floor(size * fit)
		arrow = math.floor(arrow * fit);
		(view.Value:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Padding = UDim.new(0, math.floor(gap * fit))
		view.Now.Text = now
		view.Now.TextSize = size
		view.Next.Text = after
		view.Next.TextSize = size
		view.Next.Visible = showNext
		view.Arrow.Visible = showNext
		view.Arrow.Size = UDim2.fromOffset(arrow, arrow)
		view.Value.Visible = state ~= "Locked" and not (state == "Gated" and rank == 0)
		local ink = math.clamp(size / 8, 1.5, 5)
		for _, label in { view.Now, view.Next } do
			local stroke = label:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Thickness = ink
			end
		end
	end

	local function writePrice(view: CardView, state: string)
		local node = view.Node
		local rank = ranks[node.Id] or 0
		local text, iconKey, kind
		if state == "Ready" or state == "Open" then
			text, iconKey = Format.number((quote(node))), "CursedEnergy"
			kind = if state == "Ready" then "Green" else "Gray"
		elseif state == "Locked" then
			local required = SkillConfig.ById[node.Requires :: string]
			text, iconKey, kind = `{if required then required.Name else "Last one"} first`, "Lock", "Gray"
		elseif state == "Gated" then
			local at = rebirthFor(node, rank + 1)
			text, iconKey, kind = if at then `Rebirth {at}` else "Later", "Lock", "Gray"
		else
			text, iconKey, kind = "MAX", nil, "Gold"
		end
		local coin = if iconKey then view.CoinSize + 5 else 0
		local need = textWidth(text, view.PriceSize)
		local size = math.floor(view.PriceSize * math.min(1, (view.PriceRoom - coin) / math.max(need, 1)))
		view.PriceText.Text = text
		view.PriceText.TextSize = size
		local icon = view.PriceIcon
		if icon then
			icon.Visible = iconKey ~= nil
			icon.Size = UDim2.fromOffset(view.CoinSize, view.CoinSize)
			if iconKey and icon:GetAttribute("Key") ~= iconKey then
				icon:SetAttribute("Key", iconKey)
				icon.Image = Icons.id(iconKey) or icon.Image
			end
		end
		if view.Price:GetAttribute("Kind") ~= kind then
			view.Price:SetAttribute("Kind", kind)
			UIKit.skinChunky(view.Price, kind)
		end
		local count = 0
		if view.Hero and state == "Ready" then
			count = SkillConfig.affordable(node, rank, player:GetAttribute("CE") or 0, capOf(node) - rank, costOverride(node.Id), rebirths())
		end
		view.Plus.Visible = count > 1
		if count > 1 then
			(view.Plus:FindFirstChild("Label") :: TextLabel).Text = `+{math.min(count, 99)}`
			view.Plus.Size = UDim2.fromOffset(if count >= 10 then 46 else 36, 30)
		end
	end

	local function paintCard(view: CardView, state: string)
		if view.State == state then
			return
		end
		view.State = state
		local colors = SkillCards.Colors[view.Node.Id]
		local top, low = Color3.fromHex(colors[1]), Color3.fromHex(colors[2])
		-- Not open yet: a slate version of itself.
		local closed = state == "Locked" or (state == "Gated" and (ranks[view.Node.Id] or 0) == 0)
		if closed then
			top, low = top:Lerp(bright.Track, 0.72), low:Lerp(bright.Track, 0.72)
		end
		view.Paint.Color = ColorSequence.new(top, low)
		view.Rays.ImageTransparency = if closed then 0.9 else 0.6
		if view.Icon then
			view.Icon.ImageColor3 = if closed then Color3.fromRGB(110, 104, 134) else WHITE
		end
		view.Name.TextColor3 = if closed then bright.TextSoft else WHITE
	end

	local function refreshCard(view: CardView)
		local state = nodeState(view.Node)
		paintCard(view, state)
		paintProgress(view)
		writeValue(view, state)
		writePrice(view, state)
		if view.Note.Visible then
			writeNote(view)
		end
	end

	local function refreshTabs()
		for index, info in SkillCards.Tabs do
			local ready = 0
			for _, node in SkillCards.cards(info.Id, BalanceTrials.skillNodeEnabled) do
				if nodeState(node) == "Ready" then
					ready += 1
				end
			end
			UIKit.setBadge(tabViews[index].Badge, if info.Id == tab then 0 else ready)
		end
	end

	local function refresh()
		local page = pages[tab]
		if page then
			for _, view in page.Cards do
				refreshCard(view)
			end
		end
		refreshTabs()
	end

	---------------------------------------------------------------------------------------------
	-- Layout.
	---------------------------------------------------------------------------------------------
	local laidOut = ""
	local function layout()
		local perUnit = probe.AbsoluteSize.X / 100
		local page = pages[tab]
		if perUnit <= 0 or not page then
			return
		end
		local compact = UIKit.isCompact()
		local top = if compact then 0 else TAB_HEIGHT + 16
		local width = math.round(content.AbsoluteSize.X / perUnit)
		local height = math.round(content.AbsoluteSize.Y / perUnit) - top
		if width <= 0 or height <= 0 then
			return
		end
		-- The window springs open: only a real change of size moves things.
		local key = `{tab} {compact} {width} {height}`
		if key == laidOut then
			return
		end
		laidOut = key

		-- Phones: the tabs share the window's title row, between the CE chip and the X.
		local room = if compact then math.clamp(width - 350, 120, 330) else 3 * 154
		local tabGap = if compact then 8 else 12
		local tabWidth = room / #tabViews - tabGap
		tabRow.AnchorPoint = Vector2.new(if compact then 1 else 0, 0)
		tabRow.Position = if compact then UDim2.new(1, -56, 0, -47) else UDim2.new()
		tabRow.Size = UDim2.fromOffset(room, if compact then 40 else TAB_HEIGHT)
		local words = tabWidth >= 78
		for index, view in tabViews do
			view.Button.Position = UDim2.fromOffset((index - 1) * (tabWidth + tabGap), 0)
			view.Button.Size = UDim2.new(0, tabWidth, 1, 0)
			local side = if compact then 24 else 32
			local textSize = if compact then 17 else 23
			local label = textWidth(view.Label.Text, textSize)
			local start = if words then math.max(4, (tabWidth - side - 5 - label) / 2) else (tabWidth - side) / 2
			if view.Icon then
				view.Icon.Size = UDim2.fromOffset(side, side)
				view.Icon.Position = UDim2.new(0, start, 0.5, 0)
			end
			view.Label.Visible = words
			view.Label.TextSize = textSize
			view.Label.Position = UDim2.fromOffset(start + side + 5, 0)
		end

		local low, high = if compact then COMPACT_MIN else STAGE_MIN, if compact then COMPACT_MAX else STAGE_MAX
		local scale = math.clamp(math.min(width / low.X, height / low.Y), 0.2, 1.2)
		local w, h = math.min(width / scale, high.X), math.min(height / scale, high.Y)
		stageScale.Scale = scale
		stage.Size = UDim2.fromOffset(w, h)
		stage.Position = UDim2.new(0.5, 0, 0, top + (height - h * scale) / 2)

		local gap = if compact then COMPACT_GAP else GAP
		local hero = page.Cards[1]
		local others = #page.Cards - 1
		-- Desktop: the big card on top, the others in one row. Phone: it stands on the left, the others in
		-- two rows beside it.
		local heroSize = if others < 1
			then Vector2.new(w, h)
			elseif compact then Vector2.new(math.round(w * 0.36), h)
			else Vector2.new(w, math.round((h - gap) * 0.39))
		local rows = if compact then math.min(2, others) else 1
		local columns = math.max(1, math.ceil(others / math.max(rows, 1)))
		local area = if compact then Vector2.new(w - heroSize.X - gap, h) else Vector2.new(w, h - heroSize.Y - gap)
		local smallHeight = (area.Y - gap * (rows - 1)) / math.max(rows, 1)
		for index, view in page.Cards do
			resetAnchors(view)
			if index == 1 then
				hero.Frame.Size = UDim2.fromOffset(heroSize.X, heroSize.Y)
				hero.Frame.Position = UDim2.fromOffset(heroSize.X / 2, heroSize.Y / 2)
				placeHero(hero, heroSize.Y, compact)
			else
				local column, row = (index - 2) % columns, (index - 2) // columns
				-- A last row with fewer cards has wider ones, so no hole is left.
				local inRow = math.min(columns, others - row * columns)
				local smallWidth = (area.X - gap * (inRow - 1)) / inRow
				local x = (if compact then heroSize.X + gap else 0) + column * (smallWidth + gap)
				local y = (if compact then 0 else heroSize.Y + gap) + row * (smallHeight + gap)
				view.Frame.Size = UDim2.fromOffset(smallWidth, smallHeight)
				view.Frame.Position = UDim2.fromOffset(x + smallWidth / 2, y + smallHeight / 2)
				placeSmall(view, smallWidth, smallHeight, compact)
			end
			-- Titles that would run off their card get smaller.
			local nameRoom = view.Frame.Size.X.Offset + view.Name.Size.X.Offset
			local need = textWidth(view.Name.Text, view.Name.TextSize)
			view.Name.TextSize = math.floor(view.Name.TextSize * math.min(1, nameRoom / math.max(need, 1)))
		end
		refresh()
	end
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	UIKit.watchCompact(layout)

	function showTab(id: string)
		stopHold()
		combo = 0
		tab = id
		closeNotes()
		local page = pages[id]
		if not page then
			local frame = UIKit.create("Frame", {
				Name = `{id}Page`,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Parent = stage,
			})
			page = { Frame = frame, Cards = {} }
			for index, node in SkillCards.cards(id, BalanceTrials.skillNodeEnabled) do
				page.Cards[index] = makeCard(frame, node, index == 1)
			end
			pages[id] = page
		end
		for pageId, each in pages do
			each.Frame.Visible = pageId == id
		end
		for index, info in SkillCards.Tabs do
			UIKit.skinChunky(tabViews[index].Button, if info.Id == id then "Gold" else bright.Inset)
		end
		laidOut = ""
		layout()
		refresh()
		for index, view in page.Cards do
			Motion.pop(view.Frame, (index - 1) * 0.04, 0.75)
		end
	end

	---------------------------------------------------------------------------------------------
	-- Buying.
	---------------------------------------------------------------------------------------------
	-- One rank of `view`'s upgrade, if it is affordable.
	local function tryBuy(view: CardView, quiet: boolean): boolean
		local state = nodeState(view.Node)
		if state ~= "Ready" then
			if not quiet then
				Motion.deny(view.Price)
			end
			return false
		elseif inFlight then
			-- Tapped faster than the server answers: every tap still buys, one after the other.
			if not quiet and #waiting < MAX_WAITING then
				table.insert(waiting, view.Node.Id)
			end
			return false
		end
		inFlight = view.Node.Id
		-- Press feedback right away; the reward lands with the server's answer.
		if view.Icon then
			Motion.punch(view.Icon, 2)
		end
		send("Buy", view.Node.Id, 1)
		return true
	end

	function press(view: CardView, input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch and input.KeyCode ~= Enum.KeyCode.ButtonA then
			return
		end
		stopHold()
		view.Held = 0
		-- The "i" lies on the card: pressing it is not pressing the card.
		if pointerOn(view.Info, input) or view.Note.Visible or nodeState(view.Node) ~= "Ready" then
			return
		end
		holding = view
		holdInput = input
		local token = holdToken
		-- A hold keeps buying until you let go, slide off the card or run out of CE (or hit the
		-- Rebirth cap).
		task.delay(HOLD_DELAY, function()
			while holding == view and holdToken == token and window.Visible do
				if not pointerOn(view.Frame, input) then
					stopHold()
					break
				elseif tryBuy(view, true) then
					view.Held += 1
				elseif not inFlight then
					break
				end
				task.wait(HOLD_EVERY)
			end
		end)
	end
	table.insert(outside, UserInputService.InputEnded:Connect(function(input)
		local held = holdInput
		if not held then
			return
		end
		local mouse = Enum.UserInputType.MouseButton1
		if input == held or (held.UserInputType == mouse and input.UserInputType == mouse) or (held.KeyCode == Enum.KeyCode.ButtonA and input.KeyCode == held.KeyCode) then
			stopHold()
		end
	end))

	function tapped(view: CardView)
		if holding == view then
			stopHold()
		end
		-- A hold that bought something has used up this tap.
		if view.Held > 0 then
			view.Held = 0
			return
		end
		tryBuy(view, false)
	end

	---------------------------------------------------------------------------------------------
	-- The reward.
	---------------------------------------------------------------------------------------------
	local function sparks(at: GuiObject, count: number, reach: number, size: number, color: Color3)
		if Settings.LowEffects() or stage.Size.X.Offset <= 0 then
			return
		end
		local perUnit = stage.AbsoluteSize.X / stage.Size.X.Offset
		if perUnit <= 0 then
			return
		end
		local from = (at.AbsolutePosition + at.AbsoluteSize / 2 - stage.AbsolutePosition) / perUnit
		for index = 1, count do
			local angle = (index + math.random() * 0.6) / count * math.pi * 2
			local far = reach * (0.6 + math.random() * 0.5)
			local spark = UIKit.create("ImageLabel", {
				Name = "Spark",
				Image = UIKit.Images.Star,
				ImageColor3 = color,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(from.X, from.Y),
				Size = UDim2.fromOffset(size, size),
				Rotation = math.random(0, 70),
				ZIndex = 50,
				Parent = sparkLayer,
			})
			local tween = TweenService:Create(spark, TweenInfo.new(0.5 + math.random() * 0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(from.X + math.cos(angle) * far, from.Y + math.sin(angle) * far),
				Rotation = spark.Rotation + 160,
				ImageTransparency = 1,
				Size = UDim2.fromOffset(size * 0.5, size * 0.5),
			})
			tween.Completed:Once(function()
				spark:Destroy()
			end)
			tween:Play()
		end
	end

	-- The row stays lit in white for a moment, then starts again; the new star slams on from big.
	local function starUp(view: CardView, rank: number, compact: boolean)
		local last = lastRank(view.Node)
		local full = SkillCards.progress(rank - 1, last)
		local stars = SkillCards.progress(rank, last).Stars
		view.Flash += 1
		local flash = view.Flash
		view.Flashing = true
		paintBars(view, full.Bars, full.Bars, true)
		Motion.punch(view.Bars, 1.2)
		task.delay(ROW_FLASH, function()
			if view.Flash == flash then
				view.Flashing = false
				paintProgress(view)
			end
		end)
		local star = view.StarImages[SkillCards.newestStar(stars)]
		if star and calm() then
			Sounds.Play("Shine", nil, 1 + math.min(stars, 12) * 0.03)
		elseif star then
			local scale = star:FindFirstChildOfClass("UIScale") or UIKit.create("UIScale", { Name = "Juice", Parent = star })
			scale.Scale = 4
			star.ImageTransparency = 0.6
			star.ZIndex = 9
			TweenService:Create(star, TweenInfo.new(STAR_FLY), { ImageTransparency = 0 }):Play()
			local slam = TweenService:Create(scale, TweenInfo.new(STAR_FLY, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 1 })
			slam.Completed:Once(function(state)
				if state ~= Enum.PlaybackState.Completed then
					return
				end
				star.ZIndex = 1
				Motion.punch(star, 5)
				Motion.punch(view.Frame, 0.6)
				Motion.shine(view.Frame, 0.6)
				Sounds.Play("Shine", nil, 1 + math.min(stars, 12) * 0.03)
				sparks(star, 12, if compact then 50 else 100, if compact then 15 else 28, STAR_COLORS[1])
			end)
			slam:Play()
		end
	end

	local function floatWord(view: CardView, words: string)
		local label = UIKit.inkLabel({
			Name = "Word",
			Text = words,
			TextSize = 30,
			TextColor3 = RIBBON_COLOR,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.new(1, 0, 0, 34),
			Rotation = -6,
			ZIndex = 30,
			Parent = view.Frame,
		}, 4)
		if calm() then
			task.delay(1, function()
				label:Destroy()
			end)
			return
		end
		Motion.pop(label, 0, 0.3)
		task.delay(0.7, function()
			local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad)
			local stroke = label:FindFirstChildOfClass("UIStroke")
			if stroke then
				TweenService:Create(stroke, info, { Transparency = 1 }):Play()
			end
			TweenService:Create(label, info, { TextTransparency = 1, Position = UDim2.fromScale(0.5, 0.25) }):Play()
			task.delay(0.4, function()
				label:Destroy()
			end)
		end)
	end

	local function celebrate(nodeId: string, before: { [string]: number })
		local view = byNode[nodeId]
		local old = before[nodeId] or 0
		local new = ranks[nodeId] or 0
		if not view or new <= old then
			return
		end
		local compact = UIKit.isCompact()
		local now = os.clock()
		combo = if now - comboAt < COMBO_SECONDS then combo + 1 else 0
		comboAt = now
		Sounds.Play("Upgrade", nil, 1 + math.min(combo, 12) * 0.045)
		local last = lastRank(view.Node)
		local was, is = SkillCards.progress(old, last), SkillCards.progress(new, last)
		-- Bought for a tab that was left meanwhile: the sound is enough.
		local page = view.Frame.Parent
		if not window.Visible or not (page and (page :: Frame).Visible) then
			return
		end
		-- The next buy ends the full row's flash, so its own bar shows at once.
		if view.Flashing then
			view.Flash += 1
			view.Flashing = false
			paintProgress(view)
		end
		Motion.punch(view.Now, 3)
		if view.Icon then
			Motion.punch(view.Icon, 3)
		end
		if is.Stars > was.Stars then
			starUp(view, new, compact)
		else
			local bar = view.BarFills[is.Lit]
			if bar and is.Lit > 0 then
				Motion.flash(bar, WHITE, 0)
				Motion.punch(bar, 6)
				sparks(bar, 6, if compact then 26 else 54, if compact then 10 else 19, STAR_COLORS[1])
			end
		end
		if new >= last then
			floatWord(view, "MAX!")
		end
		-- Cards that just opened (their first rank before this one).
		if old == 0 then
			for _, other in byNode do
				if other.Node.Requires == nodeId and other.Frame.Visible and nodeState(other.Node) ~= "Gated" then
					task.delay(0.25, function()
						Motion.pop(other.Frame, 0, 0.8)
						floatWord(other, "NEW!")
					end)
				end
			end
		end
	end

	function send(action: string, ...: any)
		local args = table.pack(...)
		-- Ranks before the call: the Skill_<id> attribute usually lands before the reply.
		local before = table.clone(ranks)
		local nodeId = args[1]
		inFlight = if action == "Buy" then nodeId else action
		task.spawn(function()
			local ok, result = pcall(function()
				return SkillAction:InvokeServer(action, table.unpack(args, 1, args.n))
			end)
			inFlight = nil
			if ok and type(result) == "table" and type(result.State) == "table" then
				ranks = result.State.Ranks or ranks
				refresh()
				if action ~= "Buy" or result.Ok then
					if action == "Buy" then
						celebrate(nodeId, before)
					end
					-- Taps from meanwhile, in order.
					while #waiting > 0 do
						local nextView = byNode[table.remove(waiting, 1) :: string]
						if nextView and tryBuy(nextView, true) then
							break
						end
					end
				else
					stopHold()
					table.clear(waiting)
					local view = byNode[nodeId]
					if view then
						Motion.deny(view.Price)
					end
					if type(result.Message) == "string" then
						Toasts.Show(result.Message)
					end
				end
			else
				stopHold()
				table.clear(waiting)
			end
		end)
	end

	-- The sunbursts turn, and the picture of what you can buy sways.
	table.insert(outside, RunService.Heartbeat:Connect(function(dt)
		local page = pages[tab]
		if not window.Visible or not page or Settings.LowEffects() then
			return
		end
		clock += dt
		for index, view in page.Cards do
			view.Rays.Rotation = (view.Rays.Rotation + dt * 14) % 360
			if view.Icon then
				view.Icon.Rotation = if view.State == "Ready" then math.sin(clock * 2.2 + index * 1.7) * 6 else 0
			end
		end
	end))

	-- Ranks also come from the Skill_<id> attributes (rebirth, data reset, debug) so the cards are
	-- right before Get answers and while the menu stays open.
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
		table.insert(outside, player:GetAttributeChangedSignal(`Skill_{node.Id}`):Connect(function()
			readAttributes()
			if window.Visible then
				refresh()
			end
		end))
	end
	for _, attribute in { "CE", "Rebirths" } do
		table.insert(outside, player:GetAttributeChangedSignal(attribute):Connect(function()
			if window.Visible then
				refresh()
			end
		end))
	end
	window:GetPropertyChangedSignal("Visible"):Connect(function()
		if not window.Visible then
			stopHold()
			closeNotes()
		end
	end)

	return {
		Toggle = function()
			if UIKit.toggle(window) then
				showTab(tab)
				-- A purchase still on its way answers with the fresh ranks itself.
				if not inFlight then
					send("Get")
				end
			end
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				window.Visible = false
			end
		end,
	}
end

return UpgradesPanel
