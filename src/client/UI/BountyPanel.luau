-- Bounties menu (BountyService): today's Easy / Medium / Hard bounty and this week's, with
-- progress, rewards, Claim and the one free reroll a day, plus the claim streak and its next
-- chest. Opened at the Bounty Board kiosk in the hub; the server validates everything and
-- answers with the fresh view.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Toasts = require(script.Parent.Toasts)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local BountyAction = Remotes:WaitForChild("BountyAction") :: RemoteFunction
local BountiesUpdated = Remotes:WaitForChild("BountiesUpdated") :: RemoteEvent

local BountyPanel = {}

local ROW_HEIGHT = 96
-- Extra height for the "how" hint (up to two lines) (Config.Bounties.Hints) under goals that need it.
local HINT_HEIGHT = 30
local ICON_TILE = 60
local DIFFICULTY_COLORS = {
	Easy = Color3.fromRGB(120, 230, 140),
	Medium = Color3.fromRGB(130, 200, 255),
	Hard = Color3.fromRGB(255, 150, 90),
	Weekly = Color3.fromRGB(240, 194, 104),
}

local function defById(id: string?): any?
	for _, def in Config.Bounties.Pool do
		if def.Id == id then
			return def
		end
	end
	return nil
end

-- The goal as a picture (Dec 5: the board was a wall of text).
local function iconFor(def: any?): string
	if not def then
		return "Journal"
	end
	local filter = def.Filter or {}
	if filter.MinStreak then
		return "Streak"
	elseif filter.Struck then
		return "Lightning"
	elseif filter.MinSize then
		return "Crown"
	elseif filter.MinTier then
		return "Diamond"
	elseif filter.Event then
		return "Warning"
	elseif def.Event == "Captured" then
		return if filter.Area or filter.MinBand then "Wild" else "Bind"
	elseif def.Event == "Sealed" then
		return "LuckyBlock"
	elseif def.Event == "OfferingOpened" then
		return "Chest"
	elseif def.Event == "LostOneCaught" then
		return "Gift"
	elseif def.Event == "ShrineCleansed" then
		return "Shrine"
	end
	return "Journal"
end

local HINT_KEYS = { "MinStreak", "Struck", "MinBand", "Event", "MinSize" }
local function hintFor(def: any?): string?
	if not def then
		return nil
	end
	local hints = Config.Bounties.Hints or {}
	for _, key in HINT_KEYS do
		if def.Filter and def.Filter[key] ~= nil and hints[key] then
			return hints[key]
		end
	end
	return hints[def.Event]
end

function BountyPanel.Start(screen: ScreenGui): { Toggle: () -> (), Open: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	local panel, content = UIKit.modal(screen, "BountyMenu", "BOUNTIES", colors.Gold, Vector2.new(520, 560), "Journal")
	local list = UIKit.scrollList(content, 6)
	local busy = false

	local render: (view: any) -> ()
	-- The last view drawn (re-drawn when the phone layout switches while the menu is open).
	local lastView: any = nil

	local function act(action: string, argument: any)
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			local ok, result = pcall(function()
				return BountyAction:InvokeServer(action, argument)
			end)
			busy = false
			if ok and type(result) == "table" then
				-- Success just redraws the board (2026-11-09: no toast for claims and rerolls).
				local message = result.Message
				if
					type(message) == "string"
					and string.find(message, "Bounty claimed", 1, true) ~= 1
					and message ~= "Bounty rerolled."
				then
					Toasts.Show(message)
				end
				render(result.View)
			end
		end)
	end

	local function row(order: number, entry: any, slot: number | string, canReroll: boolean)
		local color = DIFFICULTY_COLORS[entry.Difficulty] or colors.Text
		local done = entry.Progress >= entry.Goal
		local def = defById(entry.Id)
		local hint = hintFor(def)
		local card = UIKit.create("Frame", {
			LayoutOrder = order,
			Size = UDim2.new(1, -10, 0, if hint then ROW_HEIGHT + HINT_HEIGHT else ROW_HEIGHT),
			BackgroundColor3 = colors.Card,
			Parent = list,
		}, { UIKit.corner(10), UIKit.padding(8) })
		UIKit.skinCard(card, if done and not entry.Claimed then colors.Gold else nil)
		-- What to do, as a picture: a round tile in the difficulty's color with the goal's icon.
		local tile = UIKit.create("Frame", {
			Name = "IconTile",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(ICON_TILE, ICON_TILE),
			Parent = card,
		}, { UIKit.corner(ICON_TILE // 2) })
		UIKit.skinTintCard(tile, color, 0.45)
		local image = Icons.image(tile, iconFor(def), ICON_TILE - 14)
		if image then
			image.AnchorPoint = Vector2.new(0.5, 0.5)
			image.Position = UDim2.fromScale(0.5, 0.5)
			if entry.Claimed then
				image.ImageTransparency = 0.5
			end
		end
		local textLeft = ICON_TILE + 12
		local textWidth = UDim2.new(1, -(textLeft + 116), 0, 0)
		-- Difficulty pill, then the goal on the same line.
		local pill = UIKit.create("Frame", {
			Name = "Difficulty",
			Position = UDim2.fromOffset(textLeft, 0),
			Size = UDim2.fromOffset(0, 18),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = color,
			BackgroundTransparency = 0.78,
			Parent = card,
		}, { UIKit.corner(9), UIKit.stroke(color, 1, 0.35) })
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = pill })
		UIKit.label({
			Text = string.upper(entry.Difficulty),
			TextSize = 13,
			TextColor3 = color,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Parent = pill,
		})
		UIKit.label({
			Text = entry.Text,
			TextSize = 16,
			-- Plain ink on the pale card (Dec 9: sentences in the menus are ink, outlined white is for
			-- titles, numbers and text on colour).
			TextColor3 = UIKit.Ink,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(textLeft, 20),
			Size = textWidth + UDim2.fromOffset(0, 20),
			Parent = card,
		})
		local y = 44
		if hint then
			UIKit.label({
				Name = "Hint",
				Text = hint,
				TextSize = 12,
				TextWrapped = true,
				TextColor3 = colors.SubText,
				TextYAlignment = Enum.TextYAlignment.Top,
				Position = UDim2.fromOffset(textLeft, y - 2),
				Size = textWidth + UDim2.fromOffset(0, HINT_HEIGHT),
				Parent = card,
			})
			y += HINT_HEIGHT
		end
		-- Progress bar with the count inside it.
		local track = UIKit.create("Frame", {
			BackgroundColor3 = colors.Track,
			Position = UDim2.fromOffset(textLeft, y),
			Size = textWidth + UDim2.fromOffset(0, 14),
			ClipsDescendants = true,
			Parent = card,
		}, { UIKit.corner(7) })
		UIKit.create("Frame", {
			BackgroundColor3 = color,
			Size = UDim2.fromScale(math.clamp(entry.Progress / math.max(1, entry.Goal), 0, 1), 1),
			Parent = track,
		}, { UIKit.corner(7) })
		UIKit.label({
			Text = `{Format.number(entry.Progress)} / {Format.number(entry.Goal)}`,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
			Parent = track,
		})
		-- Reward: the chest icon, then what it pays.
		local reward = UIKit.create("Frame", {
			Position = UDim2.fromOffset(textLeft, y + 18),
			Size = textWidth + UDim2.fromOffset(0, 18),
			BackgroundTransparency = 1,
			Parent = card,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 5),
			}),
		})
		Icons.image(reward, "Chest", 18)
		UIKit.label({
			Text = entry.Reward,
			TextSize = 14,
			TextColor3 = colors.Gold,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Parent = reward,
		})
		local button: TextButton? = nil
		-- Thumb-sized on phones (Dec 10 phone pass: 34 px buttons were about 30 px on screen).
		local compact = UIKit.isCompact()
		if entry.Claimed then
			UIKit.label({
				Text = "Claimed",
				TextSize = 15,
				TextColor3 = colors.SubText,
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(104, 36),
				Parent = card,
			})
		elseif done then
			button = UIKit.button({
				Text = "Claim",
				TextSize = 16,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(104, if compact then 48 else 38),
				Parent = card,
			}, function()
				act("Claim", slot)
			end)
			UIKit.skinButton(button :: TextButton, "Gold")
			Motion.shine(button :: TextButton, 0.6)
		elseif canReroll then
			button = UIKit.button({
				Text = "Reroll",
				TextSize = if compact then 16 else 14,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(104, if compact then 48 else 34),
				Parent = card,
			}, function()
				act("Reroll", slot)
			end)
			UIKit.skinButton(button :: TextButton, "Dark")
		end
	end

	function render(view: any)
		lastView = view
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if type(view) ~= "table" then
			return
		end
		local order = 1
		local chest = view.NextChest
		UIKit.label({
			LayoutOrder = order,
			Text = `Streak: {view.Streak or 0} day{if view.Streak == 1 then "" else "s"}{if view.DoneToday then " (today done)" else ""}`
				.. (if type(chest) == "table" then `   |   Day {chest.Day} chest: {chest.Reward}` else ""),
			TextSize = 14,
			TextColor3 = colors.Gold,
			TextWrapped = true,
			Size = UDim2.new(1, -10, 0, 34),
			Parent = list,
		})
		order += 1
		UIKit.heading({
			LayoutOrder = order,
			Text = `Today (new bounties in {Format.duration(tonumber(view.ResetsIn) or 0)})`,
			TextSize = 16,
			Size = UDim2.new(1, -10, 0, 26),
			Parent = list,
		})
		for index, entry in view.Slots or {} do
			order += 1
			row(order, entry, index, not view.Rerolled)
		end
		if type(view.Weekly) == "table" then
			order += 1
			UIKit.heading({
				LayoutOrder = order,
				Text = "This week",
				TextSize = 16,
				Size = UDim2.new(1, -10, 0, 26),
				Parent = list,
			})
			order += 1
			row(order, view.Weekly, "Weekly", false)
		end
	end

	local function load()
		act("Get", nil)
	end

	BountiesUpdated.OnClientEvent:Connect(function(view)
		if panel.Visible then
			render(view)
		end
	end)
	-- Buttons are thumb-sized on phones: rebuild if that switches while the menu is open.
	UIKit.watchCompact(function()
		if panel.Visible and lastView then
			render(lastView)
		end
	end)

	return {
		Toggle = function()
			if UIKit.toggle(panel) then
				load()
			end
		end,
		Open = function()
			UIKit.show(panel)
			load()
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return BountyPanel
