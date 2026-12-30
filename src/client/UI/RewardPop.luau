-- Reward pop, in place of text toasts for gifts: a gift chest pops up above your character, wiggles
-- and opens, the rewards come out of it as icons with a small count (potions, Cursed Energy,
-- discoveries, lanterns), then fly into the Backpack button. Spirit Gifts and offering boxes call
-- RewardPop.Show with the box's tier colour; potions granted elsewhere (Codex rewards, first finds,
-- found while binding) arrive on the ItemPop remote and show without the box.
-- One pop at a time; the rest wait their turn, and all of them wait for a find's card, a slip's roll or
-- an UnlockShow to end (and a show waits for the pop that is flying). A Fortune Slip out of a gift box gets its own show after the box (SlipUse).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Format)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local IconAssets = require(script.Parent.IconAssets)
local SlipUse = require(script.Parent.SlipUse)
local UIKit = require(script.Parent.UIKit)
local UnlockShow = require(script.Parent.UnlockShow)

local ItemPop = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemPop") :: RemoteEvent

local RewardPop = {}

-- Label: a short name under the icon (Dec 14, Denis: a box's rolls showed as a "?" block with
-- "x10" and nobody knew what it was).
-- Slip: the Fortune Slip's item id.
export type Entry = { Icon: string, Count: string?, Label: string?, Slip: string? }

local CHIP = 76
local GAP = 12
local GOLD = Color3.fromRGB(255, 205, 120)
local INK = Color3.fromRGB(16, 12, 22)

local layer: Frame? = nil
local queue: { { Entries: { Entry }, Color: Color3?, Box: boolean } } = {}
local busy = false
-- A pop is on the screen (not just waiting).
local up = false

local function tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

-- Turns a reward summary ({ CE, Rolls, Potions, Lantern, Title, Slips }, as the server sends it) into icons.
function RewardPop.entries(reward: { [string]: any }): { Entry }
	local list: { Entry } = {}
	if type(reward.CE) == "number" and reward.CE > 0 then
		table.insert(list, { Icon = "CursedEnergy", Count = `+{Format.ce(reward.CE)}`, Label = "Cursed Energy" })
	end
	if type(reward.Rolls) == "number" and reward.Rolls > 0 then
		-- Rolled on the spot; what they find goes to the Backpack.
		table.insert(list, {
			Icon = "LuckyBlock",
			Count = `x{reward.Rolls}`,
			Label = if reward.Rolls == 1 then "Free roll" else "Free rolls",
		})
	end
	if type(reward.Potions) == "table" then
		for id, count in reward.Potions do
			local item = ItemConfig.ById[id]
			if item and type(count) == "number" and count > 0 then
				table.insert(list, {
					Icon = `Potion{item.Effect}`,
					Count = if count > 1 then `x{count}` else nil,
					Label = item.Name,
				})
			end
			local slip = ItemConfig.SlipById[id]
			if slip and type(count) == "number" and count > 0 then
				table.insert(list, { Icon = slip.Icon, Count = if count > 1 then `x{count}` else nil, Label = slip.Name, Slip = slip.Id })
			end
		end
	end
	if type(reward.Lantern) == "string" then
		table.insert(list, { Icon = "Lantern", Label = "Lantern" })
	end
	if type(reward.Title) == "string" then
		table.insert(list, { Icon = "Crown", Label = "New title" })
	end
	for _, id in if type(reward.Slips) == "table" then reward.Slips else {} do
		local slip = ItemConfig.SlipById[id]
		if slip then
			table.insert(list, { Icon = slip.Icon, Label = slip.Name, Slip = slip.Id })
		end
	end
	return list
end

-- A small paper lantern drawn from frames (there is no lantern image yet).
local function drawLantern(parent: GuiObject)
	local body = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromScale(0.5, 0.6),
		BackgroundColor3 = Color3.fromRGB(240, 150, 70),
		BorderSizePixel = 0,
		Parent = parent,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(0.45, 0) }) })
	UIKit.create("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 225, 150), Color3.fromRGB(210, 90, 50)),
		Rotation = 90,
		Parent = body,
	})
	for _, y in { 0.2, 0.9 } do
		UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.fromScale(0.34, 0.08),
			BackgroundColor3 = Color3.fromRGB(60, 36, 30),
			BorderSizePixel = 0,
			Parent = parent,
		})
	end
end

local function chip(parent: Frame, entry: Entry, color: Color3): Frame
	local frame = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(CHIP, CHIP),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.15,
		ZIndex = 40,
		Parent = parent,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(0, 16) }),
		UIKit.create("UIStroke", { Color = color, Thickness = 2.5, Transparency = 0.1 }),
		UIKit.create("UIScale", { Scale = 0 }),
	})
	local art = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CHIP - 18, CHIP - 18),
		BackgroundTransparency = 1,
		ZIndex = 41,
		Parent = frame,
	})
	local id = IconAssets.Color[entry.Icon]
	if id and id ~= "" then
		UIKit.create("ImageLabel", {
			Image = id,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 41,
			Parent = art,
		})
	else
		drawLantern(art)
	end
	if entry.Label then
		UIKit.create("TextLabel", {
			Name = "Label",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 6),
			Size = UDim2.fromOffset(CHIP + GAP - 2, 20),
			BackgroundTransparency = 1,
			Font = Enum.Font.FredokaOne,
			Text = entry.Label,
			TextSize = 15,
			TextScaled = true,
			TextColor3 = Color3.new(1, 1, 1),
			TextStrokeTransparency = 0.2,
			ZIndex = 42,
			Parent = frame,
		}, { UIKit.create("UITextSizeConstraint", { MaxTextSize = 15 }) })
	end
	if entry.Count then
		UIKit.create("TextLabel", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, 4, 1, 4),
			Size = UDim2.fromOffset(CHIP, 24),
			BackgroundTransparency = 1,
			Font = Enum.Font.FredokaOne,
			Text = entry.Count,
			TextSize = 20,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = Color3.new(1, 1, 1),
			TextStrokeTransparency = 0.2,
			ZIndex = 42,
			Parent = frame,
		})
	end
	return frame
end

local function play(entries: { Entry }, color: Color3?, box: boolean)
	local root = layer
	if not root or #entries == 0 then
		return
	end
	local tint = color or GOLD
	local holder = UIKit.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 40,
		Parent = root,
	})
	-- Above the character's head: clear of the roll result card and the bottom bar.
	local origin = Vector2.new(root.AbsoluteSize.X / 2, root.AbsoluteSize.Y * 0.42)
	if box then
		-- The gift: pops in, wiggles, then bursts open.
		local glow = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(origin.X, origin.Y),
			Size = UDim2.fromOffset(70, 70),
			BackgroundColor3 = tint,
			BackgroundTransparency = 0.55,
			ZIndex = 40,
			Parent = holder,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local gift = UIKit.create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(origin.X, origin.Y),
			Size = UDim2.fromOffset(92, 92),
			BackgroundTransparency = 1,
			Image = IconAssets.Color.Gift or "",
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 41,
			Parent = holder,
		}, { UIKit.create("UIScale", { Scale = 0 }) })
		tween(gift:FindFirstChildOfClass("UIScale") :: UIScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		tween(glow, 0.3, { Size = UDim2.fromOffset(120, 120) }, Enum.EasingStyle.Back)
		task.wait(0.32)
		for _, angle in { 12, -12, 9, -6, 0 } do
			tween(gift, 0.07, { Rotation = angle })
			task.wait(0.07)
		end
		tween(gift:FindFirstChildOfClass("UIScale") :: UIScale, 0.16, { Scale = 1.5 })
		tween(gift, 0.16, { ImageTransparency = 1 })
		tween(glow, 0.3, { Size = UDim2.fromOffset(260, 260), BackgroundTransparency = 1 })
		task.wait(0.12)
	end
	-- The rewards spill out in a row, staggered. A gift's Fortune Slip comes last, with its own show.
	local chips: { Frame } = {}
	local icons: { Entry } = {}
	local slips: { string } = {}
	for _, entry in entries do
		if box and entry.Slip then
			table.insert(slips, entry.Slip)
		else
			table.insert(icons, entry)
		end
	end
	-- Five of them (the Starter Pack) are wider than a phone held upright: the row shrinks to fit.
	local width = #icons * CHIP + (#icons - 1) * GAP
	local fit = math.min(1, math.max(120, root.AbsoluteSize.X - 24) / (width + GAP))
	for index, entry in icons do
		local frame = chip(holder, entry, tint)
		local x = origin.X + (CHIP / 2 - width / 2 + (index - 1) * (CHIP + GAP)) * fit
		frame.Position = UDim2.fromOffset(origin.X, origin.Y)
		tween(frame, 0.35, { Position = UDim2.fromOffset(x, origin.Y - 10) }, Enum.EasingStyle.Back)
		tween(frame:FindFirstChildOfClass("UIScale") :: UIScale, 0.35, { Scale = fit }, Enum.EasingStyle.Back)
		table.insert(chips, frame)
		task.wait(0.07)
	end
	-- Long enough to read the names under the icons.
	task.wait(if #chips > 0 then 1.9 else 0)
	-- Into the backpack (or just up and away when it is hidden).
	local target = UnlockShow.BackpackPoint(root)
	for _, frame in chips do
		local goal = if target then UDim2.fromOffset(target.X, target.Y) else frame.Position - UDim2.fromOffset(0, 60)
		tween(frame, 0.45, { Position = goal }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(frame:FindFirstChildOfClass("UIScale") :: UIScale, 0.45, { Scale = 0.25 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(frame, 0.45, { BackgroundTransparency = 1 })
		local label = frame:FindFirstChild("Label")
		if label then
			tween(label, 0.2, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
		task.wait(0.06)
	end
	task.wait(if #chips > 0 then 0.5 else 0.15)
	holder:Destroy()
	for _, slip in slips do
		SlipUse.Offer(slip)
	end
end

-- A pop is flying right now.
function RewardPop.IsUp(): boolean
	return up
end

-- Shows `entries` (see RewardPop.entries). `box` opens a gift first, glowing in `color`.
function RewardPop.Show(entries: { Entry }, color: Color3?, box: boolean?)
	if #entries == 0 then
		return
	end
	table.insert(queue, { Entries = entries, Color = color, Box = box == true })
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		while #queue > 0 do
			local nextPop = table.remove(queue, 1) :: any
			while UnlockShow.ScreenTaken() or UnlockShow.IsPlaying() do
				-- Long enough for the next card in line to come up.
				task.wait(0.4)
			end
			up = true
			local ok, problem = pcall(play, nextPop.Entries, nextPop.Color, nextPop.Box)
			up = false
			if not ok then
				warn("[RewardPop]", problem)
			end
		end
		busy = false
	end)
end

function RewardPop.Start(screen: ScreenGui)
	layer = UIKit.create("Frame", {
		Name = "RewardPop",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 40,
		Parent = screen,
	})
	ItemPop.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" then
			RewardPop.Show(RewardPop.entries(payload))
		end
	end)
end

return RewardPop
