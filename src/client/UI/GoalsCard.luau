-- Collection goals card (Dec 14, Denis: "visible collection goals on the hud"): the three goals
-- closest to done (CollectionGoalsService, GoalsState remote) under the HUD tiles, each with a
-- coloured gem, its count and a bar. A finished step celebrates inside the card itself: the card
-- flashes gold, the step's bar fills, and a "DONE" strip shows the potions it paid, then the next
-- step slides in. Phones show only the closest goal. Hidden before Rebirth MinRebirths (the
-- server sends no goals) and under menus.
-- Dec 15 (Denis: "the goals on the left are abreviated but when you click on it it opens codex"):
-- each row shows the track's short line ("10 Huges", "Huge Mythic") and a tap on a row (or the
-- header) opens Codex > Goals at that track.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Parent.Sounds)
local UIKit = require(script.Parent.UIKit)

local GoalsCard = {}

local WIDTH = 250
local ROW_HEIGHT = 34
local CELEBRATE_SECONDS = 2.6
local GOLD = Color3.fromRGB(255, 214, 120)
local SIZE_COLORS = {
	Huge = Color3.fromRGB(255, 176, 72),
	Titanic = Color3.fromRGB(255, 96, 96),
}
local MUTATED_COLOR = Color3.fromRGB(236, 120, 255)
local POTION_ICONS = { LuckPotion = "PotionLuck", HastePotion = "PotionHaste", FortunePotion = "PotionFortune" }

local trackById: { [string]: any } = {}
for _, track in Config.CollectionGoals.Tracks do
	trackById[track.Id] = track
end

-- The gem colour of a goal: its size, "mutated" pink, or its tier.
local function goalColor(goal: any): Color3
	local track = trackById[goal.TrackId]
	if not track then
		return GOLD
	end
	if track.Kind == "SizeUnique" then
		return SIZE_COLORS[track.Size] or GOLD
	elseif track.Kind == "MutatedUnique" or track.Kind == "MutatedTier" then
		return MUTATED_COLOR
	elseif track.Kind == "TierUnique" then
		return UIKit.tierColor(track.Tier)
	elseif track.Kind == "SizeTier" then
		return UIKit.tierColor((track.Tiers or {})[goal.Step] or "Legendary")
	end
	return GOLD
end

-- A small faceted gem: a rotated square with a light top half.
local function gem(parent: Instance, color: Color3): Frame
	local holder = UIKit.create("Frame", {
		Name = "Gem",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, -2),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	UIKit.create("Frame", {
		Name = "Body",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(13, 13),
		Rotation = 45,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = holder,
	}, {
		UIKit.corner(3),
		UIKit.create("UIGradient", {
			Rotation = -45,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150)),
		}),
		UIKit.stroke(Color3.fromRGB(20, 12, 32), 1.5, 0.2),
	})
	return holder
end

function GoalsCard.Start(column: Instance, order: number, screen: ScreenGui, onOpen: ((trackId: string?) -> ())?)
	local colors = UIKit.Colors
	local card = UIKit.create("Frame", {
		Name = "GoalsCard",
		LayoutOrder = order,
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Parent = column,
	}, {
		UIKit.corner(12),
		UIKit.create("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 6),
			PaddingBottom = UDim.new(0, 8),
		}),
		UIKit.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
	})
	UIKit.skinPanel(card)

	local header = UIKit.create("Frame", {
		Name = "Header",
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Parent = card,
	})
	local headerIcon = Icons.image(header, "Codex", 16)
	if headerIcon then
		headerIcon.AnchorPoint = Vector2.new(0, 0.5)
		headerIcon.Position = UDim2.new(0, 1, 0.5, 0)
	end
	UIKit.label({
		Name = "Title",
		Text = "COLLECTION GOALS  ›",
		FontFace = UIKit.TitleFont,
		TextColor3 = colors.Gold,
		TextSize = 13,
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -22, 1, 0),
		Parent = header,
	})

	local rows: { Frame } = {}
	local goals: { any } = {}
	local headerHit = UIKit.create("TextButton", {
		Name = "Open",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
		Parent = header,
	})
	headerHit.Activated:Connect(function()
		if onOpen then
			Sounds.Play("Click")
			onOpen(nil)
		end
	end)
	local function makeRow(index: number): Frame
		local row = UIKit.create("Frame", {
			Name = `Goal{index}`,
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
			BackgroundTransparency = 1,
			Parent = card,
		})
		UIKit.label({
			Name = "Text",
			Text = "",
			TextSize = 14,
			TextColor3 = colors.Text,
			TextStrokeTransparency = 0.5,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(26, 2),
			Size = UDim2.new(1, -74, 0, 18),
			Parent = row,
		})
		UIKit.label({
			Name = "Count",
			Text = "",
			FontFace = UIKit.TitleFont,
			TextSize = 14,
			TextColor3 = GOLD,
			TextStrokeTransparency = 0.4,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.new(1, -48, 0, 2),
			Size = UDim2.fromOffset(48, 18),
			Parent = row,
		})
		local track = UIKit.create("Frame", {
			Name = "Bar",
			Position = UDim2.fromOffset(26, 23),
			Size = UDim2.new(1, -26, 0, 5),
			BackgroundColor3 = Color3.fromRGB(30, 24, 44),
			BackgroundTransparency = 0.15,
			BorderSizePixel = 0,
			Parent = row,
		}, { UIKit.corner(999) })
		UIKit.create("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = GOLD,
			BorderSizePixel = 0,
			Parent = track,
		}, { UIKit.corner(999) })
		-- The whole row is a button: it opens this track on the Codex Goals tab.
		local hit = UIKit.create("TextButton", {
			Name = "Open",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 5,
			Parent = row,
		})
		hit.Activated:Connect(function()
			local goal = goals[index]
			if onOpen and goal then
				Sounds.Play("Click")
				onOpen(goal.TrackId)
			end
		end)
		return row
	end
	for index = 1, Config.CollectionGoals.Shown do
		rows[index] = makeRow(index)
	end

	-- The "DONE" strip over the card while a step celebrates.
	local done = UIKit.create("Frame", {
		Name = "Done",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(46, 30, 70),
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 20,
		Parent = card,
	}, { UIKit.corner(12), UIKit.stroke(GOLD, 2, 0) })
	local doneTitle = UIKit.label({
		Name = "Title",
		Text = "GOAL DONE!",
		FontFace = UIKit.TitleFont,
		TextColor3 = GOLD,
		TextSize = 18,
		TextStrokeTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 20),
		ZIndex = 21,
		Parent = done,
	})
	local doneText = UIKit.label({
		Name = "Goal",
		Text = "",
		TextSize = 14,
		TextColor3 = colors.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(8, 28),
		Size = UDim2.new(1, -16, 0, 16),
		ZIndex = 21,
		Parent = done,
	})
	local rewardRow = UIKit.create("Frame", {
		Name = "Reward",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 48),
		Size = UDim2.new(1, -16, 0, 28),
		BackgroundTransparency = 1,
		ZIndex = 21,
		Parent = done,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})

	-- The done strip covers the card, so it must not take a list slot: parent it outside the
	-- layout by holding it in a zero-size anchor at the card's top.
	local anchor = UIKit.create("Frame", {
		Name = "DoneAnchor",
		LayoutOrder = -1,
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 1,
		Parent = card,
	})
	done.Parent = anchor

	local compact = UIKit.isCompact()
	local celebrating = false
	local queue: { any } = {}
	local menuOpen = false

	local function render()
		local count = if compact then math.min(1, #goals) else #goals
		header.Visible = not compact
		for index, row in rows do
			local goal = goals[index]
			row.Visible = goal ~= nil and index <= count
			if goal then
				local text = row:FindFirstChild("Text") :: TextLabel
				local countLabel = row:FindFirstChild("Count") :: TextLabel
				local fill = (row:FindFirstChild("Bar") :: Frame):FindFirstChild("Fill") :: Frame
				text.Text = goal.Short or goal.Text
				countLabel.Text = if goal.Goal == 1 then "" else `{goal.Have}/{goal.Goal}`
				local old = row:FindFirstChild("Gem")
				if old then
					old:Destroy()
				end
				gem(row, goalColor(goal))
				local fraction = if goal.Goal > 0 then math.clamp(goal.Have / goal.Goal, 0, 1) else 0
				TweenService:Create(fill, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
					Size = UDim2.fromScale(fraction, 1),
				}):Play()
			end
		end
		card.Visible = #goals > 0 and not menuOpen
	end

	local function celebrate(step: any)
		-- Under a menu the card is hidden: hold the celebration until the menu closes.
		if menuOpen then
			table.insert(queue, 1, step)
			return
		end
		celebrating = true
		doneText.Text = step.Text
		doneTitle.Text = if step.Final then "TRACK COMPLETE!" else "GOAL DONE!"
		for _, child in rewardRow:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local slot = 0
		for id, amount in if type(step.Items) == "table" then step.Items else {} do
			slot += 1
			local key = POTION_ICONS[id]
			local holder = UIKit.create("Frame", {
				Name = id,
				LayoutOrder = slot,
				Size = UDim2.fromOffset(if amount > 1 then 50 else 28, 28),
				BackgroundTransparency = 1,
				ZIndex = 21,
				Parent = rewardRow,
			})
			local icon = if key then Icons.image(holder, key, 28) else nil
			if icon then
				icon.ZIndex = 22
			end
			if amount > 1 then
				UIKit.label({
					Text = `x{amount}`,
					FontFace = UIKit.TitleFont,
					TextSize = 14,
					TextColor3 = GOLD,
					Position = UDim2.fromOffset(28, 6),
					Size = UDim2.fromOffset(22, 16),
					ZIndex = 22,
					Parent = holder,
				})
			end
			Motion.pop(holder, 0.15 + 0.1 * slot)
		end
		local caption = UIKit.label({
			Name = "Caption",
			-- A finished track names its title or lantern; the potions are the icons before it.
			Text = if type(step.Extra) == "string" and slot > 0 then step.Extra else step.Reward or "",
			TextSize = 13,
			TextColor3 = colors.Jade,
			LayoutOrder = 99,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 28),
			ZIndex = 21,
			Parent = rewardRow,
		})
		caption.TextXAlignment = Enum.TextXAlignment.Left
		-- The strip covers the whole card: header and shown rows (in offsets, before the column's
		-- scale), and is never shorter than its three lines.
		local shownRows = 0
		for _, row in rows do
			if row.Visible then
				shownRows += 1
			end
		end
		local height = 14 + (if header.Visible then 20 else 0) + shownRows * (ROW_HEIGHT + 2)
		done.Size = UDim2.new(1, 20, 0, math.max(height, 82))
		done.Position = UDim2.fromOffset(-10, -6)
		done.Visible = true
		card.Visible = not menuOpen
		Motion.pop(done, 0, 0.6)
		-- On the strip, not the card: an overlay on the auto-sized card would grow it each time.
		Motion.flash(done, GOLD, 0.3)
		Motion.shine(done)
		Sounds.Play("Upgrade")
		task.delay(CELEBRATE_SECONDS, function()
			done.Visible = false
			celebrating = false
			render()
			local nextStep = table.remove(queue, 1)
			if nextStep then
				celebrate(nextStep)
			end
		end)
	end

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GoalsState") :: RemoteEvent
	remote.OnClientEvent:Connect(function(state: any)
		if type(state) ~= "table" then
			return
		end
		goals = if type(state.Goals) == "table" then state.Goals else {}
		local finished = if type(state.Finished) == "table" then state.Finished else {}
		for _, step in finished do
			table.insert(queue, step)
		end
		if not celebrating then
			render()
			local first = table.remove(queue, 1)
			if first then
				celebrate(first)
			end
		end
	end)
	remote:FireServer()

	UIKit.watchCompact(function(isCompact: boolean)
		compact = isCompact
		-- A rotation mid-celebration must not hide the strip early (GPT rev22); it redraws after.
		if not celebrating then
			render()
		end
	end)
	UIKit.watchMenus(screen, function(open: boolean)
		menuOpen = open
		card.Visible = (#goals > 0 or celebrating) and not open
		if not open and not celebrating then
			local waiting = table.remove(queue, 1)
			if waiting then
				celebrate(waiting)
			end
		end
	end)
	return card
end

return GoalsCard
