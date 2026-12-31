-- What the two gift screens share (DailyTab, PlaytimeTab; GiftPanel holds them): how a gift looks
-- (picture, name, colour, extra parts), the clocks, a stage that scales to the window, and the page an
-- "i" turns a card to.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local GiftRewards = require(ReplicatedStorage.Shared.GiftRewards)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local CardMotion = require(script.Parent.CardMotion)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Sounds = require(script.Parent.Parent.Sounds)
local UIKit = require(script.Parent.UIKit)

local GiftKit = {}

-- One part of a gift. Icon = IconAssets key, Tint = the colour of a picture drawn in white (lanterns).
export type Part = { Icon: string, Tint: Color3?, Name: string, Color: Color3, Count: number? }
-- A row of the page behind an "i".
export type Row = { Icon: string, Tint: Color3?, Text: string, Color: Color3? }
-- What the screens ask of the menu that holds them.
export type Host = {
	-- Claims through `remote` (one claim at a time): what was paid ({ CE, Potions, Slips, Lantern, Title }),
	-- nil when it was not. Yields.
	Claim: (remote: RemoteFunction, argument: any?) -> any?,
	-- Login gift: ready now, the seconds until the next one, and which day it is (1-7).
	Login: () -> (boolean, number, number),
	-- `page` is what the player is looking at.
	OnScreen: (page: GuiObject) -> boolean,
}

local WHITE = Color3.new(1, 1, 1)
local MYSTERY_COLOR = Color3.fromRGB(150, 84, 236)
local CE_COLOR = Color3.fromRGB(96, 176, 255)
local TITLE_COLOR = Color3.fromRGB(255, 196, 72)

GiftKit.DAY = 86400
-- Pictures only these screens use, loaded ahead.
GiftKit.Pictures = { "GiftMystery", "Lantern", "GiftChain", "GiftStamp", "Lock", "Clock", "Crown", "CursedEnergy" }

local player = Players.LocalPlayer

local lanterns: { [string]: { Name: string, Color: { number } } } = {}
for _, lantern in Config.Lanterns.List do
	lanterns[lantern.Id] = lantern
end

local TIER_IDS: { string } = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end

-- The tier a Fortune Slip comes at for you: Rebirths lift its floor (Config.SlipFloors).
function GiftKit.slipTier(tier: string): string
	return GiftRewards.slipTier(tier, (player:GetAttribute("Rebirths") or 0) :: any, Config.SlipFloors, TIER_IDS)
end

-- The lowest slip your Rebirths allow: when it changes, the pictures do too.
function GiftKit.slipFloor(): string
	return GiftKit.slipTier(TIER_IDS[1])
end

local function slipPart(tier: string): Part
	local real = GiftKit.slipTier(tier)
	local slip = ItemConfig.SlipByTier[real]
	return {
		Icon = if slip then slip.Icon else "SlipRare",
		Name = if slip then slip.Name else `{real} Slip`,
		Color = UIKit.tierColor(real),
	}
end

-- Every part of a gift, the one its card shows big first: a lantern, a slip, the mystery gift, potions,
-- CE, a title.
function GiftKit.parts(gift: any): { Part }
	local parts: { Part } = {}
	if gift.Lantern then
		local entry = lanterns[gift.Lantern]
		local color = if entry then Color3.fromRGB(table.unpack(entry.Color)) else UIKit.Colors.Gold
		table.insert(parts, { Icon = "Lantern", Tint = color:Lerp(WHITE, 0.25), Name = `{if entry then entry.Name else gift.Lantern} Lantern`, Color = color })
	end
	if gift.Slip then
		table.insert(parts, slipPart(gift.Slip))
	end
	if gift.Mystery then
		table.insert(parts, { Icon = "GiftMystery", Name = "Mystery Gift", Color = MYSTERY_COLOR })
	end
	for _, item in ItemConfig.Items do
		local count = gift.Potions and gift.Potions[item.Id]
		if count then
			table.insert(parts, {
				Icon = `Potion{item.Effect}`,
				Name = item.Name,
				Color = Color3.fromRGB(table.unpack(item.Color)),
				Count = count,
			})
		end
	end
	if gift.CEMinutes then
		table.insert(parts, { Icon = "CursedEnergy", Name = `{gift.CEMinutes} min of CE`, Color = CE_COLOR })
	end
	if gift.Title then
		table.insert(parts, { Icon = "Crown", Name = `{gift.Title} title`, Color = TITLE_COLOR })
	end
	return parts
end

-- What a claim paid, as parts: how a Mystery Gift shows what was inside.
function GiftKit.paid(reward: any): { Part }
	local parts = GiftKit.parts({ Lantern = reward.Lantern, Potions = reward.Potions, Title = reward.Title })
	for index, id in if type(reward.Slips) == "table" then reward.Slips else {} do
		local slip = ItemConfig.SlipById[id]
		if slip then
			table.insert(parts, index, { Icon = slip.Icon, Name = slip.Name, Color = UIKit.tierColor(slip.Tier) })
		end
	end
	if type(reward.CE) == "number" and reward.CE > 0 then
		table.insert(parts, { Icon = "CursedEnergy", Name = `{Format.ce(reward.CE)} CE`, Color = CE_COLOR })
	end
	return parts
end

-- A gift in a word or two: its big part, or "2 Potions + CE".
function GiftKit.name(gift: any): string
	local parts = GiftKit.parts(gift)
	local first = parts[1]
	if not first then
		return ""
	elseif not first.Count then
		return first.Name
	end
	local potions, more = 0, false
	for _, part in parts do
		if part.Count then
			potions += part.Count
		else
			more = true
		end
	end
	local name = if potions == 1 then first.Name else `{potions} Potions`
	return if more and gift.CEMinutes then `{name} + CE` else name
end

-- The gift as a claim pays it now: a lantern or title you already have is left out (the 120-minute gift
-- claimed on a later day pays only its potions).
function GiftKit.owed(gift: any): any
	if not gift.Lantern and not gift.Title then
		return gift
	end
	local owed = table.clone(gift)
	if gift.Lantern and table.find(string.split(tostring(player:GetAttribute("LanternsOwned") or ""), ","), gift.Lantern) then
		owed.Lantern = nil
	end
	if gift.Title and table.find(string.split(tostring(player:GetAttribute("TitlesEarned") or ""), "\n"), gift.Title) then
		owed.Title = nil
	end
	return owed
end

-- Changes whenever `owed` or the slips do.
function GiftKit.owedKey(gift: any): string
	local owed = GiftKit.owed(gift)
	return `{owed.Lantern or ""}|{owed.Title or ""}|{GiftKit.slipFloor()}`
end

-- The rows behind an "i": a mystery gift's chances, or everything the gift holds.
function GiftKit.rows(gift: any): { Row }
	local rows: { Row } = {}
	if gift.Mystery then
		-- Rebirths can make two slips of the pool the same one: they share a row.
		local chances: { [string]: number } = {}
		local order: { Part } = {}
		for _, group in GiftRewards.odds((Config.MysteryGifts :: any)[gift.Mystery] or {}) do
			local item = group.Item and ItemConfig.ById[group.Item]
			local part: Part = if group.Kind == "Slip" and group.Tier
				then slipPart(group.Tier)
				elseif item then { Icon = `Potion{item.Effect}`, Name = item.Name, Color = Color3.fromRGB(table.unpack(item.Color)) }
				else { Icon = "CursedEnergy", Name = "CE", Color = CE_COLOR }
			if not chances[part.Name] then
				chances[part.Name] = 0
				table.insert(order, part)
			end
			chances[part.Name] += group.Chance
		end
		for _, part in order do
			table.insert(rows, { Icon = part.Icon, Text = GiftRewards.percent(chances[part.Name]), Color = part.Color:Lerp(WHITE, 0.35) })
		end
		return rows
	end
	for _, part in GiftKit.parts(gift) do
		table.insert(rows, {
			Icon = part.Icon,
			Tint = part.Tint,
			Text = if part.Count and part.Count > 1 then `{part.Count} {part.Name}s` else part.Name,
			Color = part.Color:Lerp(WHITE, 0.35),
		})
	end
	return rows
end

-- "Luck Potion + 2 Haste Potions".
function GiftKit.names(parts: { Part }): string
	local list = {}
	for _, part in parts do
		table.insert(list, if part.Count and part.Count > 1 then `{part.Count} {part.Name}s` else part.Name)
	end
	return table.concat(list, " + ")
end

-- The parts behind the first one of a group: where (in shares of the picture) and how big.
local BEHIND = { { X = -0.36, Y = -0.06, Size = 0.62, Turn = -14 }, { X = 0.36, Y = -0.08, Size = 0.62, Turn = 14 }, { X = 0, Y = -0.34, Size = 0.5, Turn = 0 } }

-- Parts standing together in `picture`, the first in front.
function GiftKit.group(picture: GuiObject, parts: { Part }, z: number): { CardMotion.Art }
	local arts: { CardMotion.Art } = {}
	for index = math.min(#parts, #BEHIND + 1), 1, -1 do
		local part = parts[index]
		local art = CardMotion.art(picture, part.Icon, if index == 1 then z + 1 else z)
		if art then
			local spot = if index > 1 then BEHIND[index - 1] else nil
			local size = if spot then spot.Size elseif #parts == 1 then 1 else 0.86
			art.Image.ImageColor3 = part.Tint or WHITE
			art.Holder.Position = if spot then UDim2.fromScale(0.5 + spot.X, 0.5 + spot.Y) else UDim2.fromScale(0.5, if #parts == 1 then 0.5 else 0.56)
			art.Holder.Size = UDim2.fromScale(size, size)
			art.Holder.Rotation = if spot then spot.Turn else 0
			table.insert(arts, 1, art)
		end
	end
	return arts
end

---------------------------------------------------------------------------------------------
-- Clocks.
---------------------------------------------------------------------------------------------

-- "05:12:33"
function GiftKit.clock(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	return string.format("%02d:%02d:%02d", total // 3600, (total % 3600) // 60, total % 60)
end

-- "07:42" under an hour, "1:28:12" above.
function GiftKit.timer(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	if total >= 3600 then
		return string.format("%d:%02d:%02d", total // 3600, (total % 3600) // 60, total % 60)
	end
	return string.format("%02d:%02d", total // 60, total % 60)
end

---------------------------------------------------------------------------------------------
-- Pieces of a screen.
---------------------------------------------------------------------------------------------

export type Shape = { Low: Vector2, High: Vector2, CompactLow: Vector2, CompactHigh: Vector2 }
export type Stage = {
	Frame: Frame,
	-- Its size in units.
	Size: () -> Vector2,
	-- The largest a TextScaled label's text gets, in units. (A UITextSizeConstraint counts real pixels
	-- whatever UIScale is above it, so the stage keeps them in step.) `grown`: times this while its
	-- card is scaled up.
	Limit: (label: TextLabel, largest: number, grown: number?) -> (),
	-- Call once everything `place` needs has been built.
	Start: () -> (),
}

-- A stage in `page` with its own units, scaled to fit: between Low and High units big on a computer,
-- CompactLow and CompactHigh on a phone. `place(width, height, compact)` puts everything on it, now and
-- whenever the size really changes.
function GiftKit.stage(page: GuiObject, shape: Shape, place: (number, number, boolean) -> ()): Stage
	local scale = UIKit.create("UIScale", { Name = "Fit" })
	local frame = UIKit.create("Frame", {
		Name = "Stage",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = page,
	}, { scale })
	-- Offsets inside the menu are scaled by its UIScale: this many screen pixels per 100 of them.
	local probe = UIKit.create("Frame", { Name = "ScaleProbe", BackgroundTransparency = 1, Size = UDim2.fromOffset(100, 0), Parent = page })
	local size = shape.Low
	local laidOut = ""
	-- Screen pixels per unit, and the text limits that follow it.
	local pixels = 1
	local limits: { [UITextSizeConstraint]: number } = {}
	local function limit(label: TextLabel, largest: number, grown: number?)
		local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
		if not constraint then
			local made = UIKit.create("UITextSizeConstraint", { Parent = label })
			made.Destroying:Once(function()
				limits[made] = nil
			end)
			constraint = made
		end
		limits[constraint] = largest * (grown or 1)
		constraint.MaxTextSize = math.max(1, limits[constraint] * pixels)
	end
	local function fit()
		local perUnit = probe.AbsoluteSize.X / 100
		if perUnit <= 0 then
			return
		end
		local compact = UIKit.isCompact()
		local width, height = math.round(page.AbsoluteSize.X / perUnit), math.round(page.AbsoluteSize.Y / perUnit)
		if width <= 0 or height <= 0 then
			return
		end
		-- The window springs open: only a real change of size moves things.
		local key = `{compact} {width} {height}`
		if key ~= laidOut then
			laidOut = key
			local low = if compact then shape.CompactLow else shape.Low
			local high = if compact then shape.CompactHigh else shape.High
			scale.Scale = math.clamp(math.min(width / low.X, height / low.Y), 0.2, 1.3)
			size = Vector2.new(math.min(width / scale.Scale, high.X), math.min(height / scale.Scale, high.Y))
			frame.Size = UDim2.fromOffset(size.X, size.Y)
			place(size.X, size.Y, compact)
		end
		local now = perUnit * scale.Scale
		if math.abs(now - pixels) > 0.004 then
			pixels = now
			for constraint, largest in limits do
				if constraint.Parent then
					constraint.MaxTextSize = math.max(1, largest * pixels)
				else
					limits[constraint] = nil
				end
			end
		end
	end
	return {
		Frame = frame,
		Size = function()
			return size
		end,
		Limit = limit,
		Start = function()
			page:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
			probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
			fit()
			task.defer(fit)
		end,
	}
end

-- Paints a card in `color`: bright, `quiet` (its turn is still to come) or dark (done).
function GiftKit.paint(gradient: UIGradient, color: Color3, look: "Bright" | "Quiet" | "Dark")
	local bright = UIKit.Bright
	if look == "Bright" then
		gradient.Color = ColorSequence.new(color:Lerp(WHITE, 0.3), color:Lerp(bright.BodyLow, 0.35))
	elseif look == "Quiet" then
		gradient.Color = ColorSequence.new(color:Lerp(bright.Inset, 0.24), color:Lerp(bright.BodyLow, 0.6))
	else
		gradient.Color = ColorSequence.new(bright.Inset, bright.BodyLow)
	end
end

-- A dark pill with a small picture and a line of text; it grows with the text.
export type Pill = { Frame: Frame, Text: TextLabel, Icon: ImageLabel? }
function GiftKit.pill(parent: Instance, iconKey: string, height: number): Pill
	local pill = UIKit.create("Frame", {
		Name = "Pill",
		AnchorPoint = Vector2.new(0.5, 0.5),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		BackgroundColor3 = UIKit.Bright.Track,
		ZIndex = 8,
		Parent = parent,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, math.round(height * 0.28)), PaddingRight = UDim.new(0, math.round(height * 0.38)) }),
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, math.round(height * 0.16)),
		}),
	})
	UIKit.ink(pill, 3, true)
	local icon = Icons.image(pill, iconKey, math.round(height * 0.74))
	if icon then
		icon.LayoutOrder = 1
		icon.ZIndex = 9
	end
	local text = UIKit.inkLabel({
		Name = "Text",
		Text = "",
		LayoutOrder = 2,
		TextSize = math.round(height * 0.64),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 9,
		Parent = pill,
	}, 2.5)
	return { Frame = pill, Text = text, Icon = icon }
end

-- Turns `card` (on `stage`) to a page of `rows` (big picture and a word each) and back. `columns` side
-- by side.
export type Note = { Open: (string, { Row }, number) -> (), Close: () -> (), IsOpen: () -> boolean }
function GiftKit.note(stage: Stage, card: GuiObject, corner: number): Note
	local page = UIKit.create("TextButton", {
		Name = "Note",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = UIKit.Bright.BodyLow,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Visible = false,
		Parent = card,
	}, { UIKit.corner(corner) })
	local body: Frame? = nil
	local function close()
		page.Visible = false
	end
	page.Activated:Connect(function()
		Sounds.Play("Click")
		close()
	end)
	return {
		IsOpen = function()
			return page.Visible
		end,
		Close = close,
		Open = function(title: string, rows: { Row }, columns: number)
			if body then
				body:Destroy()
			end
			local frame = UIKit.create("Frame", {
				Name = "Body",
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(0.05, 0.04),
				Size = UDim2.fromScale(0.9, 0.92),
				Parent = page,
			})
			body = frame
			local heading = UIKit.inkLabel({
				Name = "Title",
				Text = title,
				TextScaled = true,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromScale(1, 0.16),
				Parent = frame,
			}, 3)
			stage.Limit(heading, 34)
			local lines = math.max(1, math.ceil(#rows / columns))
			local list = UIKit.create("Frame", {
				Name = "Rows",
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(0, 0.19),
				Size = UDim2.fromScale(1, 0.81),
				Parent = frame,
			}, {
				UIKit.create("UIGridLayout", {
					CellSize = UDim2.fromScale(1 / columns, math.min(1 / lines, 0.24 * columns)),
					CellPadding = UDim2.new(),
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			})
			for order, row in rows do
				local line = UIKit.create("Frame", { Name = `Row{order}`, LayoutOrder = order, BackgroundTransparency = 1, Parent = list })
				local art = CardMotion.art(line, row.Icon)
				if art then
					art.Holder.AnchorPoint = Vector2.new(0, 0.5)
					art.Holder.Position = UDim2.fromScale(0, 0.5)
					art.Holder.Size = UDim2.fromScale(0.88, 0.88)
					art.Holder.SizeConstraint = Enum.SizeConstraint.RelativeYY
					art.Image.ImageColor3 = row.Tint or WHITE
				end
				local text = UIKit.inkLabel({
					Name = "Text",
					Text = row.Text,
					TextColor3 = row.Color or WHITE,
					TextScaled = true,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Size = UDim2.fromScale(if columns > 1 then 0.54 else 0.76, 0.6),
					Parent = line,
				}, 2.5)
				stage.Limit(text, 26)
			end
			page.Visible = true
			Motion.pop(page, 0, 0.85)
		end,
	}
end

-- The small blue "i" in a card's corner.
function GiftKit.infoButton(card: GuiObject, onPress: () -> ()): TextButton
	local button = UIKit.chunkyButton({ Name = "Info", Text = "i", TextSize = 20, Corner = 9, Size = UDim2.fromOffset(30, 30), Parent = card }, "Blue", onPress)
	button.AnchorPoint = Vector2.new(1, 0)
	button.Position = UDim2.new(1, -9, 0, 9)
	button.ZIndex = 10
	return button
end

return GiftKit
