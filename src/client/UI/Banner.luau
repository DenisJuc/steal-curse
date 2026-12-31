-- Big announcement in the upper middle of the screen (Server Luck, other players' rare finds,
-- Rebirth, Codex milestones, cleansed shrines, anti-AFK, depth bands). Banners queue: each plays in
-- full (pops in, holds, shrinks away) before the next starts, and a banner with others waiting
-- behind it is cut short, so nothing ever stacks. It never blocks clicks. Banner.Play queues a
-- custom display (ZoneUnlockBanner, SealUpBanner, EventBanner) in the same line.
--
-- Dec 31 (Denis: "big banner should wait for closed menu yes"): the line waits while any menu is open
-- or a purchase show plays. A menu opened under a banner sends it off, and it comes back afterwards if
-- it had only just started. News that gets old (another player's find, a server boost) is dropped after
-- its KeepSeconds; Urgent ones (anti-AFK) wait for nothing.
--
-- Dec 5 redesign (Denis: the plain text card "looks ugly"): built from BannerArt like the zone and
-- seal banners. An emblem (the banner's icon, or a gold-rimmed gem in its colour) pops into a
-- glowing halo with sparks, the title unfurls on a ribbon, and the details sit under it: a list
-- ("+15% Luck, +5% CE income, ...") becomes wrapped reward chips, anything else one short line.

local Sounds = require(script.Parent.Parent.Sounds)
local BannerArt = require(script.Parent.BannerArt)
local Icons = require(script.Parent.Icons)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)
local UnlockShow = require(script.Parent.UnlockShow)

local Banner = {}

-- Important banners (priority 2: events, other players' rare finds, Server Luck, Rebirth,
-- anti-AFK) hold longer. Up to 4 wait in line; when full, the least important one is dropped.
local HOLD = { [1] = 2.6, [2] = 4.2 }
-- With another banner waiting, the current one leaves after this long.
local BUSY_HOLD = 1.5
local MAX_QUEUE = 4
-- The line goes on this long after the last menu closed (often the next one opens right away).
local AFTER_MENU = 0.4
-- A banner sent off by a menu before it was up this long is shown again.
local SEEN_SECONDS = 1.8
local WIDTH = 600
local EMBLEM = 64
local GOLD = BannerArt.Gold
local VIOLET = BannerArt.Violet
local tween = BannerArt.tween

type Entry = {
	Key: string,
	Text: string,
	Color: Color3,
	Priority: number,
	Icon: string?,
	Play: () -> (),
	-- os.clock() after which it is old news, and whether it goes over everything.
	Until: number?,
	Urgent: boolean?,
	-- It was up long enough to be read.
	Done: (() -> ())?,
}
export type Options = { KeepSeconds: number?, Urgent: boolean?, Done: (() -> ())? }

local screenGui: ScreenGui? = nil
local queue: { Entry } = {}
local playing: Entry? = nil
local waiting = false

-- The round emblem: the icon if there is one, else a gem in the banner's colour.
local function emblem(parent: Instance, color: Color3, icon: string?): (Frame, UIScale)
	local holder = UIKit.create("Frame", {
		Name = "Medallion",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(EMBLEM + 12, EMBLEM + 12),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		ZIndex = 46,
		Parent = parent,
	}, {
		UIKit.corner(999),
		UIKit.create("UIStroke", { Color = BannerArt.GoldDark, Thickness = 2.5 }),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.fromRGB(255, 236, 178), Color3.fromRGB(206, 150, 66)),
		}),
	})
	local scale = UIKit.create("UIScale", { Scale = 0, Parent = holder })
	local face = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(EMBLEM, EMBLEM),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 47,
		Parent = holder,
	}, {
		UIKit.corner(999),
		UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 3 }),
		UIKit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.45), color),
		}),
	})
	local image = if icon then Icons.image(face, icon, EMBLEM - 14) else nil
	if image then
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.ZIndex = 48
	else
		-- A cut gem: a diamond in the banner's colour with a light facet.
		local gem = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(26, 26),
			Rotation = 45,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			ZIndex = 48,
			Parent = face,
		}, { UIKit.create("UIStroke", { Color = Color3.fromRGB(255, 246, 226), Thickness = 2 }) })
		UIKit.create("Frame", {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.fromOffset(8, 8),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			ZIndex = 49,
			Parent = gem,
		})
	end
	return holder, scale
end

-- "a, b, c" with several parts -> reward chips; otherwise nil.
local function listParts(text: string): { string }?
	if #text < 40 or not string.find(text, ", ", 1, true) then
		return nil
	end
	local parts = {}
	for part in string.gmatch(text, "[^,]+") do
		local trimmed = string.match(part, "^%s*(.-)%s*$")
		if trimmed and trimmed ~= "" then
			table.insert(parts, trimmed)
		end
	end
	return if #parts >= 3 then parts else nil
end

-- The details under the ribbon. Returns the frame and its text labels (faded in later).
local function details(root: Frame, y: number, text: string, _color: Color3): (Frame, { TextLabel })
	local labels = {}
	local box = UIKit.create("Frame", {
		Name = "Details",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.fromOffset(WIDTH - 80, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 46,
		Parent = root,
	})
	local parts = listParts(text)
	if parts then
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Wraps = true,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
			Parent = box,
		})
		for index, part in parts do
			local chip = UIKit.create("Frame", {
				Size = UDim2.fromOffset(0, 26),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 1,
				LayoutOrder = index,
				ZIndex = 46,
				Parent = box,
			}, {
				UIKit.corner(13),
				UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
				UIKit.create("UIStroke", { Color = UIKit.Ink, Thickness = 2.5, Transparency = 1 }),
			})
			table.insert(
				labels,
				UIKit.label({
					Text = part,
					TextSize = 16,
					FontFace = UIKit.TitleFont,
					TextColor3 = if string.sub(part, 1, 1) == "+" then GOLD else Color3.new(1, 1, 1),
					TextStrokeTransparency = 0.4,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					TextTransparency = 1,
					ZIndex = 47,
					Parent = chip,
				})
			)
		end
	else
		local pill = UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1,
			ZIndex = 46,
			Parent = box,
		}, {
			UIKit.corner(12),
			UIKit.create("UIPadding", {
				PaddingLeft = UDim.new(0, 14),
				PaddingRight = UDim.new(0, 14),
				PaddingTop = UDim.new(0, 5),
				PaddingBottom = UDim.new(0, 5),
			}),
		})
		table.insert(
			labels,
			UIKit.label({
				Text = text,
				TextSize = 18,
				TextWrapped = true,
				TextColor3 = Color3.new(1, 1, 1),
				TextStrokeTransparency = 0.45,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextTransparency = 1,
				ZIndex = 47,
				Parent = pill,
			})
		)
	end
	return box, labels
end

local function playText(entry: Entry)
	local screen = screenGui
	if not screen then
		return
	end
	local important = entry.Priority >= 2
	local root, juice = BannerArt.root(screen, "Banner", Vector2.new(WIDTH, 210))
	local halo = BannerArt.halo(root, 50, entry.Color)
	local medal, medalScale = emblem(halo.Frame, entry.Color, entry.Icon)
	local ribbon = BannerArt.ribbon(root, 120, if important then WIDTH - 70 else WIDTH - 130, entry.Key)
	ribbon.Label.TextColor3 = entry.Color:Lerp(Color3.fromRGB(255, 250, 240), 0.55)
	local box: Frame?, labels: { TextLabel } = nil, {}
	if entry.Text ~= "" then
		box, labels = details(root, 156, entry.Text, entry.Color)
	end

	task.delay(0.12, function()
		Spring.target(medalScale, 4, 0.4, { Scale = 1 })
		Spring.impulse(halo.Scale, 4, 0.35, { Scale = 2 })
		BannerArt.sparks(halo.Frame, 0.52, { GOLD, entry.Color, VIOLET }, if important then 12 else 8)
		Sounds.Play("Shine")
		medal.Rotation = -12
		tween(medal, 0.35, { Rotation = 0 }, Enum.EasingStyle.Back)
	end)
	task.delay(0.3, function()
		ribbon.Unfurl()
	end)
	task.delay(0.55, function()
		if not box then
			return
		end
		for _, frame in box:GetDescendants() do
			if frame:IsA("Frame") and frame.BackgroundTransparency == 1 and frame.Parent ~= root then
				tween(frame, 0.3, { BackgroundTransparency = 0.04 })
			elseif frame:IsA("UIStroke") and frame.Name ~= "AutoInk" then
				tween(frame, 0.3, { Transparency = 0 })
			end
		end
		for index, label in labels do
			task.delay((index - 1) * 0.06, function()
				tween(label, 0.25, { TextTransparency = 0 })
			end)
		end
	end)

	-- Hold, cut short once another banner is waiting.
	local hold = HOLD[entry.Priority] or HOLD[1]
	local waited = 0
	while waited < hold do
		task.wait(0.1)
		waited += 0.1
		if #queue > 0 and waited >= BUSY_HOLD then
			break
		end
	end
	BannerArt.finish(root, juice, 0, halo.Stop)
end

local menuSeen = -math.huge

local function menuOpen(): boolean
	return screenGui ~= nil and UIKit.windowOpen(screenGui)
end

local function blocked(): boolean
	if menuOpen() then
		menuSeen = os.clock()
	end
	return os.clock() - menuSeen < AFTER_MENU or UnlockShow.IsPlaying()
end

-- The next one that may play now, taken out of the line.
local function pick(): Entry?
	local now = os.clock()
	for index = #queue, 1, -1 do
		local stop = queue[index].Until
		if stop and now > stop then
			table.remove(queue, index)
		end
	end
	for index, entry in queue do
		if entry.Urgent then
			return table.remove(queue, index)
		end
	end
	return if blocked() then nil else table.remove(queue, 1)
end

local function waitingFor(key: string): boolean
	for _, entry in queue do
		if entry.Key == key then
			return true
		end
	end
	return false
end

local playNext: () -> ()

function playNext()
	if playing or waiting then
		return
	end
	waiting = true
	local entry = pick()
	while not entry and #queue > 0 do
		task.wait(0.1)
		entry = pick()
	end
	waiting = false
	if not entry then
		return
	end
	playing = entry
	local done, again = false, false
	task.spawn(function()
		local ok, err = pcall(entry.Play)
		if not ok then
			warn("[Banner]", err)
		end
		done = true
		playing = nil
		if not again then
			if entry.Done then
				entry.Done()
			end
		elseif not waitingFor(entry.Key) then
			table.insert(queue, 1, entry)
		end
		playNext()
	end)
	-- A menu that opens now gets the screen.
	local start = os.clock()
	while not done and not entry.Urgent do
		if menuOpen() then
			again = os.clock() - start < SEEN_SECONDS
			BannerArt.away()
			break
		end
		task.wait()
	end
end

local function enqueue(entry: Entry)
	table.insert(queue, entry)
	while #queue > MAX_QUEUE do
		-- News goes before what is yours, then the least important.
		local function worth(queued: Entry): number
			return queued.Priority + (if queued.Until then 0 else 10) + (if queued.Urgent then 100 else 0)
		end
		local drop = 1
		for index, queued in queue do
			if worth(queued) < worth(queue[drop]) then
				drop = index
			end
		end
		table.remove(queue, drop)
	end
	task.spawn(playNext)
end

function Banner.Start(screen: ScreenGui)
	screenGui = screen
end

-- A custom display in the banner line: `play` runs when its turn comes and returns when done.
-- `key` skips a duplicate already waiting. `play` can run twice (a menu sent it off early).
function Banner.Play(key: string, play: () -> (), priority: number?, options: Options?)
	if waitingFor(key) then
		return
	end
	local keep = options and options.KeepSeconds
	enqueue({
		Key = key,
		Text = "",
		Color = GOLD,
		Priority = priority or 1,
		Play = play,
		Until = if keep then os.clock() + keep else nil,
		Urgent = options and options.Urgent,
		Done = options and options.Done,
	})
end

-- priority: 1 = normal, 2 = important (rare finds, rebirth, events); low ones are dropped first.
-- icon: an IconAssets.Color key for the emblem (a gem in `color` without one).
function Banner.Show(title: string, text: string, color: Color3, priority: number?, icon: string?, options: Options?)
	-- Skip a duplicate of what's already playing or last in the queue.
	local last = queue[#queue]
	if last and last.Key == title and last.Text == text then
		return
	end
	if playing and playing.Key == title and playing.Text == text then
		return
	end
	local keep = options and options.KeepSeconds
	local entry: Entry
	entry = {
		Key = title,
		Text = text,
		Color = color,
		Priority = priority or 1,
		Icon = icon,
		Play = function()
			playText(entry)
		end,
		Until = if keep then os.clock() + keep else nil,
		Urgent = options and options.Urgent,
	}
	enqueue(entry)
end

return Banner
