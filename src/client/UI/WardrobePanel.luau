-- Spirit Wardrobe (Dec 10 rework, Denis: "ugly and not very useful or exciting ... the name is so
-- cool but everything else doesnt keep up"). A dressing room: opening it raises a spirit wardrobe
-- behind your character and the camera turns to face you (DressingRoom); the menu runs down the
-- right side so you stay in view. Three tabs: Titles (TitleService), Lanterns (LanternService) and
-- Companions (the rebirth look, moved here from Settings; Lanterns unlock at Rebirth 5). Tapping any
-- card tries it on your own character (WardrobePreview), locked ones too, and the bar at the bottom
-- says how to earn it or wears it. NEW ribbons mark items not looked at yet ("WardrobeSeen").
-- Found from anywhere: a Wardrobe tile on the HUD (right column) with a red badge ("!" until the
-- first visit, then the count of new items), and newly earned titles and lanterns fly into it. The
-- hub kiosk still opens it too.
-- Dec 15 (Denis approved): every lantern and title can carry one small perk (CosmeticPerks), shown
-- as a coloured "+8% Luck" line on its card and in the bar. A Sets tab pairs a lantern with its
-- title ("filter them by sets so it's easy to re-equip sets"); Wear set puts both on, once both
-- are yours.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ClientSettings = require(ReplicatedStorage.Shared.ClientSettings)
local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticPerks = require(ReplicatedStorage.Shared.CosmeticPerks)
local TitleStyle = require(ReplicatedStorage.Shared.TitleStyle)
local Titles = require(ReplicatedStorage.Shared.Titles)
local DressingRoom = require(script.Parent.Parent.Effects.DressingRoom)
local RebirthWisps = require(script.Parent.Parent.Effects.RebirthWisps)
local SpiritLantern = require(script.Parent.Parent.Effects.SpiritLantern)
local WardrobePreview = require(script.Parent.Parent.Effects.WardrobePreview)
local Settings = require(script.Parent.Parent.Settings)
local Sounds = require(script.Parent.Parent.Sounds)
local HudTile = require(script.Parent.HudTile)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local TitleLook = require(script.Parent.TitleLook)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SetTitle = Remotes:WaitForChild("SetTitle") :: RemoteEvent
local GetTitles = Remotes:WaitForChild("GetTitles") :: RemoteFunction
local SetLantern = Remotes:WaitForChild("SetLantern") :: RemoteEvent
local WardrobeSeen = Remotes:WaitForChild("WardrobeSeen") :: RemoteEvent
local WardrobeOpen = Remotes:WaitForChild("WardrobeOpen") :: RemoteEvent

local player = Players.LocalPlayer

local WardrobePanel = {}

-- The menu shows a moment after the doors start opening.
local SHOW_DELAY = 0.42
local DETAIL_HEIGHT = 112
-- Phones: the side panel is about 280 units tall, so the Collected row goes and the detail bar slims.
local DETAIL_HEIGHT_COMPACT = 78
local OPENED = "_opened"
local PAPER = Color3.fromRGB(246, 236, 214)
local STAMP = Color3.fromRGB(200, 40, 50)

export type Item = {
	Kind: "Title" | "Lantern" | "Look" | "Set",
	Value: string,
	Id: string, -- "Title:<name>" etc., for WardrobeSeen
	Name: string,
	Owned: boolean,
	Default: boolean, -- everyone's (never "new")
	Source: string,
	Have: number,
	Need: number,
	Unit: string,
	Perk: string?, -- "+8% Luck" (CosmeticPerks)
	PerkKind: string?,
	-- Sets only: the two parts.
	Lantern: string?,
	Title: string?,
}

-- The perk line's colour per kind.
local PERK_COLORS: { [string]: Color3 } = {
	Luck = UIKit.Colors.Jade,
	Income = UIKit.Colors.Gold,
	Haste = UIKit.Colors.Azure,
	Spawns = UIKit.Colors.Cyan,
	Bind = UIKit.Colors.Coral,
	-- A title with no perk but its own look (TitleStyle, not Plain or Gold): worn to be seen.
	Prestige = Color3.fromRGB(255, 150, 220),
}

-- A title's perk line and kind: its perk, or "Prestige" for a perk-less title with a special look.
local function titlePerk(title: string): (string?, string?)
	local perk = CosmeticPerks.title(title)
	if perk then
		return CosmeticPerks.label(perk), perk.Kind
	end
	local style = TitleStyle.nameOf(title)
	if style ~= "Plain" and style ~= "Gold" then
		return "Prestige", "Prestige"
	end
	return nil, nil
end

local areaNames: { [string]: string } = {}
for _, area in Config.Areas do
	areaNames[area.Id] = area.Name
end

-- How each lantern is earned, until the server's list (with progress) arrives.
local lanternFallback: { [string]: string } = { [Config.Lanterns.Default] = "Everyone's lantern" }
for area, zone in Config.Mastery.Zones do
	for _, lantern in zone.Lanterns do
		lanternFallback[lantern.Id] = `Reach {areaNames[area] or area} mastery {lantern.Level}`
	end
end
for area, zone in Config.Curse.Zones do
	lanternFallback[zone.Lantern] = `Purify the {areaNames[area] or area}`
end
for _, id in Config.Offerings.Lanterns do
	lanternFallback[id] = "A rare find in Sacred Offerings"
end
lanternFallback[Config.Shop.Starter.Lantern] = "Starter Pack in the Shop"
for _, gift in Config.PlaytimeGifts do
	if (gift :: any).Lantern then
		lanternFallback[(gift :: any).Lantern] = `Claim the {gift.Minutes}-minute playtime gift`
	end
end

local function split(attribute: string, separator: string): { string }
	local text = player:GetAttribute(attribute)
	return if type(text) == "string" and text ~= "" then string.split(text, separator) else {}
end

local function rebirths(): number
	local value = player:GetAttribute("Rebirths")
	return if type(value) == "number" then value else 0
end

local function seenSet(): { [string]: boolean }
	local set = {}
	for _, id in split("WardrobeSeen", "\n") do
		set[id] = true
	end
	return set
end

-- Server lists (fetched when the menu opens): every title with progress, lantern sources.
local catalog: { any }? = nil
local lanternInfo: { [string]: any }? = nil

local function titleItems(): { Item }
	local earned = split("TitlesEarned", "\n")
	local items: { Item } = {
		{
			Kind = "Title",
			Value = Titles.Auto,
			Id = "Title:Auto",
			Name = "Best title",
			Owned = true,
			Default = true,
			Source = "Always shows your best earned title",
			Have = 1,
			Need = 1,
			Unit = "",
		},
		{
			Kind = "Title",
			Value = Titles.Off,
			Id = "Title:Off",
			Name = "No title",
			Owned = true,
			Default = true,
			Source = "Nothing over your head",
			Have = 1,
			Need = 1,
			Unit = "",
		},
	}
	local listed = {}
	for _, entry in catalog or {} do
		local owned = table.find(earned, entry.Title) ~= nil
		listed[entry.Title] = true
		table.insert(items, {
			Kind = "Title",
			Value = entry.Title,
			Id = `Title:{entry.Title}`,
			Name = entry.Title,
			Owned = owned,
			Default = false,
			Source = entry.Source,
			Have = entry.Have,
			Need = entry.Need,
			Unit = entry.Unit,
			Perk = (titlePerk(entry.Title)),
			PerkKind = select(2, titlePerk(entry.Title)),
		})
	end
	-- Earned titles the catalog has not covered yet (it loads after the menu opens).
	for _, title in earned do
		if not listed[title] then
			table.insert(items, 3, {
				Kind = "Title",
				Value = title,
				Id = `Title:{title}`,
				Name = title,
				Owned = true,
				Default = false,
				Source = "Earned",
				Have = 1,
				Need = 1,
				Unit = "",
				Perk = (titlePerk(title)),
				PerkKind = select(2, titlePerk(title)),
			})
		end
	end
	-- Owned first, then the closest to earning.
	local order = {}
	for index, item in items do
		order[item] = index
	end
	table.sort(items, function(a, b)
		if a.Owned ~= b.Owned then
			return a.Owned
		end
		if not a.Owned then
			local fa, fb = a.Have / math.max(a.Need, 1), b.Have / math.max(b.Need, 1)
			if fa ~= fb then
				return fa > fb
			end
		end
		return order[a] < order[b]
	end)
	return items
end

local function lanternItems(): { Item }
	local owned = { [Config.Lanterns.Default] = true }
	for _, id in split("LanternsOwned", ",") do
		owned[id] = true
	end
	local items: { Item } = {}
	for _, lantern in Config.Lanterns.List do
		local info = lanternInfo and lanternInfo[lantern.Id]
		table.insert(items, {
			Kind = "Lantern",
			Value = lantern.Id,
			Id = `Lantern:{lantern.Id}`,
			Name = lantern.Name,
			Owned = owned[lantern.Id] == true,
			Default = lantern.Id == Config.Lanterns.Default,
			Source = if info then info.Source else (lanternFallback[lantern.Id] or "A rare find"),
			Have = if info then info.Have else 0,
			Need = if info then info.Need else 1,
			Unit = if info then info.Unit else "",
			Perk = CosmeticPerks.label(CosmeticPerks.lantern(lantern.Id)),
			PerkKind = (CosmeticPerks.lantern(lantern.Id) or {} :: any).Kind,
		})
	end
	return items
end

local lanternNames: { [string]: string } = {}
for _, lantern in Config.Lanterns.List do
	lanternNames[lantern.Id] = lantern.Name
end

-- Sets (Config.CosmeticSets): wearable once the lantern and the title are both yours. Marked
-- Default so they never count as "new" or in Collected (their parts already do).
local function setItems(): { Item }
	local owned = { [Config.Lanterns.Default] = true }
	for _, id in split("LanternsOwned", ",") do
		owned[id] = true
	end
	local earned = {}
	for _, title in split("TitlesEarned", "\n") do
		earned[title] = true
	end
	local ownsLantern = function(id: string)
		return owned[id] == true
	end
	local hasTitle = function(title: string)
		return earned[title] == true
	end
	local items: { Item } = {}
	for _, set in CosmeticPerks.Sets do
		local parts = CosmeticPerks.setParts(set, ownsLantern, hasTitle)
		local missing = {}
		if not owned[set.Lantern] then
			table.insert(missing, `the {lanternNames[set.Lantern] or set.Lantern} lantern ({lanternFallback[set.Lantern] or "a rare find"})`)
		end
		if not earned[set.Title] then
			table.insert(missing, `the {set.Title} title`)
		end
		table.insert(items, {
			Kind = "Set",
			Value = set.Id,
			Id = `Set:{set.Id}`,
			Name = set.Name,
			Owned = parts == 2,
			Default = true,
			Source = if parts == 2
				then `{lanternNames[set.Lantern] or set.Lantern} lantern and the {set.Title} title`
				else `Needs {table.concat(missing, " and ")}`,
			Have = parts,
			Need = 2,
			Unit = "parts",
			Perk = CosmeticPerks.setLabel(set),
			PerkKind = (CosmeticPerks.lantern(set.Lantern) or {} :: any).Kind,
			Lantern = set.Lantern,
			Title = set.Title,
		})
	end
	-- Wearable sets first, then the closest to done.
	local order = {}
	for index, item in items do
		order[item] = index
	end
	table.sort(items, function(a, b)
		if a.Have ~= b.Have then
			return a.Have > b.Have
		end
		return order[a] < order[b]
	end)
	return items
end

local function lookItems(): { Item }
	local count = rebirths()
	local lanternsAt = ClientSettings.rebirthsFor("RebirthLook", "Lanterns")
	return {
		{
			Kind = "Look",
			Value = "Seals",
			Id = "Look:Seals",
			Name = "Paper Seals",
			Owned = count >= 1,
			Default = true,
			Source = "Ofuda that follow you, one per Rebirth. Unlock with your first Rebirth",
			Have = math.min(count, 1),
			Need = 1,
			Unit = "rebirths",
		},
		{
			Kind = "Look",
			Value = "Lanterns",
			Id = "Look:Lanterns",
			Name = "Shrine Lanterns",
			Owned = count >= lanternsAt,
			Default = false,
			Source = `Glowing lanterns that walk with you. Unlock at Rebirth {lanternsAt}`,
			Have = math.min(count, lanternsAt),
			Need = lanternsAt,
			Unit = "rebirths",
		},
	}
end

local TABS = {
	{ Id = "Titles", Text = "Titles", Items = titleItems },
	{ Id = "Lanterns", Text = "Lanterns", Items = lanternItems },
	{ Id = "Sets", Text = "Sets", Items = setItems },
	{ Id = "Companions", Text = "Companions", Items = lookItems },
}

-- New = owned, not everyone's, and not looked at yet.
local function isNew(item: Item, seen: { [string]: boolean }): boolean
	return item.Owned and not item.Default and not seen[item.Id]
end

-- Items new right now in every tab (the HUD badge), without the server catalog.
local function newCount(): number
	local seen = seenSet()
	local count = 0
	for _, tab in TABS do
		for _, item in tab.Items() do
			if isNew(item, seen) then
				count += 1
			end
		end
	end
	return count
end

local function worn(kind: string): string
	if kind == "Title" then
		local choice = player:GetAttribute("TitleChoice")
		return if type(choice) == "string" then choice else Titles.Auto
	elseif kind == "Lantern" then
		local id = player:GetAttribute("Lantern")
		return if type(id) == "string" then id else Config.Lanterns.Default
	elseif kind == "Set" then
		-- The set whose lantern and title are both on right now ("" for none).
		local lantern, title = player:GetAttribute("Lantern"), player:GetAttribute("Title")
		for _, set in CosmeticPerks.Sets do
			if set.Lantern == lantern and set.Title == title then
				return set.Id
			end
		end
		return ""
	end
	return if rebirths() >= 1 then RebirthWisps.look(player) else ""
end

-- What trying `item` on shows (WardrobePreview value).
local function previewValue(item: Item): any
	if item.Kind == "Title" then
		if item.Value == Titles.Off then
			return false
		elseif item.Value == Titles.Auto then
			return Titles.shown(Titles.Auto, split("TitlesEarned", "\n")) or false
		end
	end
	return item.Value
end

-- A glowing lantern orb, `size` px, dimmed when locked.
local function orb(parent: Instance, color: Color3, size: number, owned: boolean): Frame
	local holder = UIKit.create("Frame", {
		Name = "Orb",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local shown = if owned then color else color:Lerp(Color3.fromRGB(70, 60, 100), 0.65)
	UIKit.create("Frame", {
		Name = "Halo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.35, 1.35),
		BackgroundColor3 = shown,
		BackgroundTransparency = if owned then 0.72 else 0.9,
		Parent = holder,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local ball = UIKit.create("Frame", {
		Name = "Ball",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = shown,
		Parent = holder,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIGradient", {
			Rotation = 60,
			Color = ColorSequence.new(Color3.new(1, 1, 1), shown),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(0.45, 0),
				NumberSequenceKeypoint.new(1, 0),
			}),
		}),
	})
	UIKit.stroke(Color3.fromRGB(20, 14, 30), 2.5, 0).Parent = ball
	-- Cap and base, so it reads as a lantern.
	for _, y in { 0, 1 } do
		UIKit.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.new(0.42, 0, 0, math.max(4, math.floor(size * 0.1))),
			BackgroundColor3 = Color3.fromRGB(40, 26, 36),
			Parent = holder,
		}, { UIKit.corner(3) })
	end
	if not owned then
		Icons.padlock(holder, math.floor(size * 0.42), Color3.fromRGB(235, 225, 255))
	end
	return holder
end

-- Seal or lantern companion art, about `size` px tall.
local function companionArt(parent: Instance, look: string, size: number, owned: boolean): Frame
	local holder = UIKit.create("Frame", {
		Name = "Art",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local dim = if owned then 0 else 0.45
	if look == "Seals" then
		for index, x in { 0.3, 0.7, 0.5 } do
			local paper = UIKit.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(x, if index == 3 then 0.52 else 0.46),
				Size = UDim2.fromScale(0.34, 0.62),
				Rotation = (index - 2) * 14,
				BackgroundColor3 = PAPER,
				BackgroundTransparency = dim,
				ZIndex = index,
				Parent = holder,
			}, { UIKit.corner(3) })
			UIKit.stroke(STAMP, 2, dim).Parent = paper
			UIKit.label({
				Text = "魂", -- matches the companion seals (RebirthWisps)
				TextScaled = true,
				Font = Enum.Font.GothamBlack,
				TextColor3 = STAMP,
				TextTransparency = dim,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.fromScale(0.1, 0.25),
				Size = UDim2.fromScale(0.8, 0.45),
				ZIndex = index,
				Parent = paper,
			})
		end
	else
		for index, x in { 0.28, 0.72, 0.5 } do
			local big = index == 3
			local body = UIKit.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(x, if big then 0.55 else 0.42),
				Size = UDim2.fromScale(if big then 0.42 else 0.3, if big then 0.5 else 0.36),
				BackgroundColor3 = Color3.fromRGB(255, 120, 80):Lerp(Color3.fromRGB(255, 200, 120), if big then 0.4 else 0),
				BackgroundTransparency = dim,
				ZIndex = index,
				Parent = holder,
			}, { UIKit.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
			UIKit.stroke(Color3.fromRGB(40, 22, 30), 2, dim).Parent = body
			for _, y in { 0, 1 } do
				UIKit.create("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, y),
					Size = UDim2.fromScale(0.6, 0.12),
					BackgroundColor3 = Color3.fromRGB(40, 22, 30),
					BackgroundTransparency = dim,
					ZIndex = index,
					Parent = body,
				}, { UIKit.corner(2) })
			end
			UIKit.create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(0, 2, 0.8, 0),
				BackgroundColor3 = Color3.fromRGB(150, 50, 40),
				BackgroundTransparency = 0.4 + dim * 0.5,
				ZIndex = index,
				Parent = body,
			})
		end
	end
	if not owned then
		local lock = Icons.padlock(holder, math.floor(size * 0.3), Color3.fromRGB(235, 225, 255))
		lock.ZIndex = 5
	end
	return holder
end

local function newRibbon(card: GuiObject)
	local ribbon = UIKit.label({
		Name = "New",
		Text = "NEW",
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = UIKit.Colors.Red,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 4, 0, -6),
		Size = UDim2.fromOffset(42, 20),
		Rotation = 8,
		ZIndex = 6,
		Parent = card,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ribbon })
	UIKit.stroke(Color3.fromRGB(20, 14, 30), 2, 0).Parent = ribbon
	Motion.badge(ribbon)
end

-- `onRoom(open)` runs when the dressing room opens and closes (Main hides rolling meanwhile).
function WardrobePanel.Start(
	screen: ScreenGui,
	onTile: () -> (),
	onRoom: ((boolean) -> ())?
): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	local panel, content = UIKit.modal(screen, "WardrobeMenu", "SPIRIT WARDROBE", colors.Gold, Vector2.new(500, 680))
	panel:SetAttribute("NoBackdrop", true)
	panel:SetAttribute("SidePanel", true)
	panel.Position = UDim2.new(1, -14, 0.53, 0)
	DressingRoom.WatchOthers()
	DressingRoom.SetFreeShare(function()
		local camera = workspace.CurrentCamera
		local width = if camera then camera.ViewportSize.X else 0
		return if width > 0 then panel.AbsolutePosition.X / width else 0.5
	end)

	-- Collected: x / y and a bar.
	local collected = UIKit.create("Frame", {
		Name = "Collected",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 26),
		Parent = content,
	})
	local collectedText = UIKit.label({
		Name = "Count",
		Text = "",
		TextSize = 16,
		Size = UDim2.new(0, 150, 1, 0),
		Parent = collected,
	})
	local collectedTrack = UIKit.create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(1, -160, 0, 10),
		BackgroundColor3 = colors.Track,
		Parent = collected,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local collectedFill = UIKit.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.Gold,
		Parent = collectedTrack,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })

	local currentTab = "Titles"
	local selected: { [string]: Item? } = {}
	local render: () -> ()
	local selectItem: (Item) -> ()
	local tabsFrame, tabButtons = UIKit.tabBar(content, TABS :: any, currentTab, function(id: string)
		currentTab = id
		-- The camera swings onto your hip lantern on the Lanterns tab (DressingRoom).
		DressingRoom.SetFocus(if id == "Lanterns" then "Lantern" else "Body")
		render()
	end, { Position = UDim2.fromOffset(0, 32) })
	local tabDots: { [string]: Frame } = {}
	for id, button in tabButtons do
		tabDots[id] = UIKit.create("Frame", {
			Name = "NewDot",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -6, 0, 6),
			Size = UDim2.fromOffset(16, 16),
			BackgroundColor3 = colors.Red,
			Visible = false,
			ZIndex = 5,
			Parent = button,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		UIKit.stroke(colors.Text, 2, 0).Parent = tabDots[id]
	end
	local list = UIKit.scrollList(content, 0)
	local grid = UIKit.create("Frame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -12, 0, 0),
		Parent = list,
	})
	local gridLayout = UIKit.create("UIGridLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		CellPadding = UDim2.fromOffset(10, 12),
		Parent = grid,
	})
	UIKit.create("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 4), Parent = grid })

	-- Detail bar: the item being tried on, how to earn it and the Wear button.
	local detail = UIKit.create("Frame", {
		Name = "Detail",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, DETAIL_HEIGHT),
		BackgroundColor3 = colors.Card,
		Parent = content,
	}, { UIKit.corner(14) })
	UIKit.skinCard(detail)
	local detailName = UIKit.label({
		Name = "ItemName",
		Text = "",
		TextSize = 22,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -170, 0, 28),
		Parent = detail,
	})
	local detailSource = UIKit.label({
		Name = "Source",
		Text = "",
		TextSize = 14,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = colors.SubText,
		Position = UDim2.fromOffset(14, 38),
		Size = UDim2.new(1, -170, 0, 40),
		Parent = detail,
	})
	local detailTrack = UIKit.create("Frame", {
		Name = "Progress",
		Position = UDim2.new(0, 14, 1, -22),
		Size = UDim2.new(1, -230, 0, 10),
		BackgroundColor3 = colors.Track,
		Parent = detail,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local detailFill = UIKit.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.Jade,
		Parent = detailTrack,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local detailCount = UIKit.label({
		Text = "",
		TextSize = 13,
		TextColor3 = colors.SubText,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 8, 0.5, 0),
		Size = UDim2.fromOffset(60, 16),
		Parent = detailTrack,
	})
	local wear: Item? = nil
	local wearButton, wearLabel = UIKit.chunkyButton({
		Name = "Wear",
		Text = "Wear",
		TextSize = 24,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(140, 60),
		Parent = detail,
	}, "Gold", function()
		local item = wear
		if not item then
			return
		end
		if not item.Owned then
			Motion.deny(detail)
			return
		end
		if worn(item.Kind) == item.Value then
			return
		end
		if item.Kind == "Title" then
			SetTitle:FireServer(item.Value)
		elseif item.Kind == "Lantern" then
			SetLantern:FireServer(item.Value)
		elseif item.Kind == "Set" then
			SetLantern:FireServer(item.Lantern)
			SetTitle:FireServer(item.Title)
		else
			Settings.Set("RebirthLook", item.Value)
		end
		Sounds.Play("Shine")
		Motion.punch(detail)
	end)

	local function paintWear(item: Item?)
		wear = item
		if not item then
			wearButton.Visible = false
			return
		end
		wearButton.Visible = true
		local wearing = item.Owned and worn(item.Kind) == item.Value
		local kind = if not item.Owned then "Gray" elseif wearing then "Secondary" else "Gold"
		UIKit.skinChunky(wearButton, kind)
		local wearWord = if item.Kind == "Set" then "Wear set" else "Wear"
		wearLabel.Text = if not item.Owned then (if item.Kind == "Set" then `{item.Have}/2` else "Locked") elseif wearing then "Wearing" else wearWord
	end

	detailSource.RichText = true
	local function paintDetail(item: Item?)
		paintWear(item)
		if not item then
			detailName.Text = ""
			detailSource.Text = ""
			detailTrack.Visible = false
			return
		end
		detailName.Text = item.Name
		local source = if item.Owned and not item.Default then `Yours. {item.Source}` else item.Source
		local perkColor = item.PerkKind and PERK_COLORS[item.PerkKind]
		detailSource.Text = if item.Perk
			then `<font color="#{(perkColor or colors.Jade):ToHex()}"><b>{item.Perk}</b></font>  {source}`
			else source
		local showBar = not item.Owned and item.Need > 1
		detailTrack.Visible = showBar
		if showBar then
			detailFill.Size = UDim2.fromScale(math.clamp(item.Have / item.Need, 0, 1), 1)
			detailCount.Text = `{item.Have}/{item.Need}`
		end
	end

	-- The ribbons stay on what was new when the menu opened, until it closes.
	local newAtOpen: { [string]: boolean } = {}
	local cards: { [string]: GuiButton } = {}

	selectItem = function(item: Item)
		selected[item.Kind] = item
		if item.Kind == "Set" then
			-- Try on both parts.
			WardrobePreview.Set("Lantern", item.Lantern)
			WardrobePreview.Set("Title", item.Title)
		else
			WardrobePreview.Set(item.Kind :: any, previewValue(item))
		end
		for id, card in cards do
			local stroke = card:FindFirstChild("Picked") :: UIStroke?
			if stroke then
				stroke.Enabled = id == item.Id
			end
		end
		paintDetail(item)
	end

	local function makeCard(item: Item, order: number): TextButton
		local isWorn = item.Owned and worn(item.Kind) == item.Value
		local card = UIKit.create("TextButton", {
			Name = item.Id,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = order,
			BackgroundColor3 = if isWorn then Color3.fromRGB(120, 86, 40) else colors.Card,
			BackgroundTransparency = if item.Owned then 0 else 0.35,
			Parent = grid,
		}, { UIKit.corner(14) })
		card:SetAttribute("PopIn", true)
		UIKit.skinCard(card, if isWorn then colors.Gold else nil)
		UIKit.create("UIStroke", {
			Name = "Picked",
			Color = Color3.new(1, 1, 1),
			Thickness = 3,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Enabled = false,
			Parent = card,
		})
		Motion.button(card)
		card.Activated:Connect(function()
			Sounds.Play("Click")
			selectItem(item)
		end)
		local status = if isWorn then "Wearing" elseif item.Owned then "" else (if item.Need > 1 then `{item.Have}/{item.Need}` else "Locked")
		-- The perk in its kind's colour ("+8% Luck"), dimmed while locked.
		local function perkLine(position: UDim2, size: UDim2, align: Enum.TextXAlignment?)
			if not item.Perk then
				return
			end
			UIKit.label({
				Name = "Perk",
				Text = item.Perk,
				TextSize = 13,
				TextColor3 = (item.PerkKind and PERK_COLORS[item.PerkKind]) or colors.Jade,
				TextXAlignment = align or Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextTransparency = if item.Owned then 0 else 0.4,
				Position = position,
				Size = size,
				Parent = card,
			})
		end
		if item.Kind == "Set" then
			-- Lantern orb on the left; the set's name, its title in its own look and the perks.
			local art = orb(card, SpiritLantern.Color(item.Lantern or ""), 44, item.Owned)
			art.Position = UDim2.fromOffset(38, 14)
			UIKit.label({
				Text = item.Name,
				TextSize = 17,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(78, 6),
				Size = UDim2.new(1, -170, 0, 22),
				TextTransparency = if item.Owned then 0 else 0.3,
				Parent = card,
			})
			local title = UIKit.label({
				Text = item.Title or "",
				TextSize = 14,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(78, 28),
				Size = UDim2.new(1, -170, 0, 18),
				TextTransparency = if item.Owned then 0 else 0.35,
				Parent = card,
			})
			TitleLook.apply(title, item.Title or "")
			perkLine(UDim2.fromOffset(78, 48), UDim2.new(1, -170, 0, 16), Enum.TextXAlignment.Left)
			-- How many of the two parts you have, on the right.
			UIKit.label({
				Name = "Parts",
				Text = if isWorn then "Wearing" elseif item.Owned then "Ready" else `{item.Have}/2`,
				TextSize = 16,
				TextColor3 = if isWorn or item.Owned then colors.Gold else colors.SubText,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -12, 0.5, 0),
				Size = UDim2.fromOffset(84, 22),
				Parent = card,
			})
			if not item.Owned then
				local lock = Icons.padlock(card, 14, colors.SubText)
				lock.Position = UDim2.new(1, -34, 0.5, 10)
			end
			status = ""
		elseif item.Kind == "Title" then
			local name = UIKit.label({
				Text = item.Name,
				TextSize = 17,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(6, 12),
				Size = UDim2.new(1, -12, 0, 24),
				TextTransparency = if item.Owned then 0 else 0.35,
				Parent = card,
			})
			if not item.Default then
				TitleLook.apply(name, item.Name)
			end
			perkLine(UDim2.fromOffset(6, 37), UDim2.new(1, -12, 0, 16))
			if not item.Owned then
				local lock = Icons.padlock(card, 14, colors.SubText)
				lock.Position = UDim2.new(0, 18, 1, -15)
			end
		elseif item.Kind == "Lantern" then
			local art = orb(card, SpiritLantern.Color(item.Value), 44, item.Owned)
			art.Position = UDim2.new(0.5, 0, 0, 14)
			UIKit.label({
				Text = item.Name,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.new(0, 4, 1, if item.Perk then -60 else -44),
				Size = UDim2.new(1, -8, 0, 20),
				TextTransparency = if item.Owned then 0 else 0.3,
				Parent = card,
			})
			perkLine(UDim2.new(0, 2, 1, -40), UDim2.new(1, -4, 0, 16))
		else
			local art = companionArt(card, item.Value, 96, item.Owned)
			art.Position = UDim2.new(0.5, 0, 0, 10)
			UIKit.label({
				Text = item.Name,
				TextSize = 18,
				TextXAlignment = Enum.TextXAlignment.Center,
				Position = UDim2.new(0, 4, 1, -48),
				Size = UDim2.new(1, -8, 0, 22),
				Parent = card,
			})
			if not item.Owned then
				local tag = UIKit.label({
					Text = `R{item.Need}`,
					TextSize = 15,
					TextColor3 = Color3.fromRGB(30, 20, 10),
					TextXAlignment = Enum.TextXAlignment.Center,
					BackgroundColor3 = colors.Gold,
					BackgroundTransparency = 0,
					AnchorPoint = Vector2.new(0, 0),
					Position = UDim2.fromOffset(8, 8),
					Size = UDim2.fromOffset(38, 22),
					ZIndex = 6,
					Parent = card,
				})
				UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = tag })
			end
		end
		UIKit.label({
			Name = "Status",
			Text = status,
			TextSize = 13,
			TextColor3 = if isWorn then colors.Gold else colors.SubText,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.new(0, 4, 1, -24),
			Size = UDim2.new(1, -8, 0, 18),
			Parent = card,
		})
		if newAtOpen[item.Id] then
			newRibbon(card)
		end
		cards[item.Id] = card
		return card
	end

	local function refreshCollected()
		local have, total = 0, 0
		for _, tab in TABS do
			for _, item in tab.Items() do
				if not item.Default or item.Kind == "Lantern" then
					total += 1
					if item.Owned then
						have += 1
					end
				end
			end
		end
		collectedText.Text = `Collected {have} / {total}`
		TweenService:Create(collectedFill, TweenInfo.new(0.3), { Size = UDim2.fromScale(if total > 0 then have / total else 0, 1) }):Play()
	end

	local function refreshTabDots()
		local seen = seenSet()
		for _, tab in TABS do
			local any = false
			for _, item in tab.Items() do
				if isNew(item, seen) then
					any = true
					break
				end
			end
			tabDots[tab.Id].Visible = any and tab.Id ~= currentTab
		end
	end

	-- Marks this tab's new items as seen on the server (their ribbons stay until the menu closes).
	local function markSeen(items: { Item })
		local seen = seenSet()
		local ids = {}
		for _, item in items do
			if isNew(item, seen) then
				table.insert(ids, item.Id)
			end
		end
		if not seen[OPENED] then
			table.insert(ids, OPENED)
		end
		if #ids > 0 then
			WardrobeSeen:FireServer(ids)
		end
	end

	-- Desktop or phone sizes, checked on every render (like BountyPanel) so a resized window settles.
	local function fitLayout(): boolean
		local compact = UIKit.isCompact()
		local top = if compact then 0 else 32
		local detailHeight = if compact then DETAIL_HEIGHT_COMPACT else DETAIL_HEIGHT
		collected.Visible = not compact
		tabsFrame.Position = UDim2.fromOffset(0, top)
		local listTop = top + UIKit.TAB_HEIGHT + (if compact then 6 else 10)
		list.Position = UDim2.fromOffset(0, listTop)
		list.Size = UDim2.new(1, 0, 1, -(listTop + detailHeight + 6))
		detail.Size = UDim2.new(1, 0, 0, detailHeight)
		detailName.TextSize = if compact then 18 else 22
		detailName.Position = UDim2.fromOffset(12, if compact then 5 else 8)
		detailName.Size = UDim2.new(1, if compact then -134 else -170, 0, if compact then 22 else 28)
		detailSource.TextSize = if compact then 12 else 14
		detailSource.Position = UDim2.fromOffset(12, if compact then 28 else 38)
		detailSource.Size = UDim2.new(1, if compact then -134 else -170, 0, if compact then 30 else 40)
		detailTrack.Position = UDim2.new(0, 12, 1, if compact then -14 else -22)
		detailTrack.Size = UDim2.new(1, if compact then -190 else -230, 0, if compact then 8 else 10)
		wearButton.Size = UDim2.fromOffset(if compact then 112 else 140, if compact then 50 else 60)
		wearLabel.TextSize = if compact then 20 else 24
		return compact
	end

	render = function()
		local compact = fitLayout()
		for _, child in grid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		table.clear(cards)
		local tab = TABS[1]
		for _, entry in TABS do
			if entry.Id == currentTab then
				tab = entry
			end
		end
		local columns, height = 2, 78
		if tab.Id == "Lanterns" then
			-- Taller since Dec 15 for the perk line under the name.
			columns, height = 3, if compact then 118 else 128
		elseif tab.Id == "Sets" then
			columns, height = 1, 72
		elseif tab.Id == "Companions" then
			columns, height = 2, if compact then 140 else 168
		end
		gridLayout.CellSize = UDim2.new(1 / columns, -math.ceil((10 * (columns - 1) + 6) / columns), 0, height)
		local items = tab.Items()
		local kind = items[1] and items[1].Kind
		local pick: Item? = nil
		local keep = kind and selected[kind]
		local wornValue = kind and worn(kind)
		for index, item in items do
			makeCard(item, index)
			if keep and keep.Id == item.Id then
				pick = item
			end
		end
		if not pick then
			for _, item in items do
				if item.Owned and item.Value == wornValue then
					pick = item
				end
			end
		end
		pick = pick or items[1]
		if pick then
			selectItem(pick)
		else
			paintDetail(nil)
		end
		markSeen(items)
		refreshTabDots()
		refreshCollected()
	end

	-- Fetch the full lists (progress, sources) and redraw if still open.
	local fetchTicket = 0
	local function fetch()
		fetchTicket += 1
		local ticket = fetchTicket
		task.spawn(function()
			local ok, titles, lanterns = pcall(function()
				return GetTitles:InvokeServer()
			end)
			if ok and type(titles) == "table" and ticket == fetchTicket then
				catalog = titles
				lanternInfo = if type(lanterns) == "table" then lanterns else lanternInfo
				if panel.Visible and not panel:GetAttribute("Closing") then
					render()
				end
			end
		end)
	end

	for _, attribute in { "TitlesEarned", "TitleChoice", "Title", "LanternsOwned", "Lantern", "Rebirths", "Setting_RebirthLook" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if panel.Visible and not panel:GetAttribute("Closing") then
				if attribute == "TitlesEarned" or attribute == "LanternsOwned" then
					-- Earned with the menu open: ribbon it now, before render marks its tab seen.
					local seen = seenSet()
					for _, tab in TABS do
						for _, item in tab.Items() do
							if isNew(item, seen) then
								newAtOpen[item.Id] = true
							end
						end
					end
					fetch()
				end
				render()
			end
		end)
	end

	-- Open / close: the dressing room, the try-on and the menu appearing after the doors.
	local roomOpen = false
	local showToken = 0
	local function closeRoom(animated: boolean)
		showToken += 1
		if not roomOpen then
			-- Still sinking from an animated close: someone needs the camera now, so end it.
			if not animated and DressingRoom.IsBusy() then
				DressingRoom.Release()
			end
			return
		end
		roomOpen = false
		WardrobeOpen:FireServer(false)
		if onRoom then
			onRoom(false)
		end
		WardrobePreview.SetActive(false)
		table.clear(selected)
		if animated then
			DressingRoom.Close()
		else
			DressingRoom.Release()
		end
	end
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if not panel.Visible then
			closeRoom(true)
		end
	end)
	-- The character died or left mid try-on: the room is already gone, so close the menu too.
	DressingRoom.SetOnLost(function()
		closeRoom(false)
		panel.Visible = false
	end)
	panel:GetAttributeChangedSignal("Closing"):Connect(function()
		if panel:GetAttribute("Closing") then
			closeRoom(true)
		end
	end)

	local function open()
		newAtOpen = {}
		local seen = seenSet()
		for _, tab in TABS do
			for _, item in tab.Items() do
				if isNew(item, seen) then
					newAtOpen[item.Id] = true
				end
			end
		end
		-- Start on the tab with something new in it.
		currentTab = "Titles"
		for _, tab in TABS do
			for _, item in tab.Items() do
				if newAtOpen[item.Id] then
					currentTab = tab.Id
					break
				end
			end
			if currentTab ~= "Titles" then
				break
			end
		end
		for id, button in tabButtons do
			UIKit.skinTab(button, id == currentTab)
		end
		roomOpen = true
		if onRoom then
			onRoom(true)
		end
		WardrobePreview.SetActive(true)
		DressingRoom.SetFocus(if currentTab == "Lanterns" then "Lantern" else "Body")
		DressingRoom.Open()
		-- Everyone else sees the wardrobe rise behind us (WardrobeService, DressingRoom.WatchOthers).
		WardrobeOpen:FireServer(true)
		showToken += 1
		local mine = showToken
		task.delay(if DressingRoom.IsOpen() then SHOW_DELAY else 0, function()
			if mine ~= showToken then
				return
			end
			UIKit.show(panel)
			render()
			fetch()
		end)
	end

	-- HUD tile (right column, under Bounties) with a badge: "!" until the first visit, then new items.
	local tile = HudTile.make(screen, "WardrobeButton", 4, "Wardrobe", "Crown", onTile)
	local badge = UIKit.label({
		Name = "NewBadge",
		Text = "!",
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = colors.Red,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(26, 26),
		Visible = false,
		ZIndex = 6,
		Parent = tile.Button,
	})
	UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	UIKit.stroke(colors.Text, 2, 0).Parent = badge
	Motion.badge(badge)
	local function refreshBadge()
		if player:GetAttribute("WardrobeSeen") == nil then
			badge.Visible = false
			return
		end
		local count = newCount()
		local opened = seenSet()[OPENED] == true
		local show = count > 0 or not opened
		if show and not badge.Visible then
			Motion.pop(badge, 0, 0.2)
		end
		badge.Visible = show
		badge.Text = if count > 0 then tostring(math.min(count, 99)) else "!"
		UIKit.setIconGlow(tile.Button, if show then colors.Gold else nil)
		if panel.Visible then
			refreshTabDots()
		end
	end
	for _, attribute in { "WardrobeSeen", "TitlesEarned", "LanternsOwned", "Rebirths" } do
		player:GetAttributeChangedSignal(attribute):Connect(refreshBadge)
	end
	refreshBadge()

	-- Newly earned titles and lanterns fly into the Wardrobe tile, one card at a time. They wait for
	-- closed menus like the big banners do (Dec 31).
	local known: { [string]: { [string]: boolean }? } = {}
	local line: { Item } = {}
	local flying = false
	-- Returns false when a menu came up under the card (it goes back in line).
	local function fly(item: Item): boolean
		local card = UIKit.create("Frame", {
			Name = "WardrobeFly",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.38),
			Size = UDim2.fromOffset(220, 120),
			BackgroundColor3 = colors.Panel,
			ZIndex = 40,
			Parent = screen,
		}, { UIKit.corner(18), UIKit.create("UIScale", { Name = "Juice" }) })
		UIKit.skinCard(card, colors.Gold)
		UIKit.label({
			Text = if item.Kind == "Title" then "NEW TITLE" else "NEW LANTERN",
			TextSize = 15,
			TextColor3 = colors.Gold,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(0, 8),
			Size = UDim2.new(1, 0, 0, 18),
			ZIndex = 41,
			Parent = card,
		})
		if item.Kind == "Lantern" then
			local art = orb(card, SpiritLantern.Color(item.Value), 40, true)
			art.Position = UDim2.new(0.5, 0, 0, 32)
			art.ZIndex = 41
		end
		local name = UIKit.label({
			Text = item.Name,
			TextSize = if item.Kind == "Title" then 22 else 16,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(8, if item.Kind == "Title" then 46 else 88),
			Size = UDim2.new(1, -16, 0, 26),
			ZIndex = 41,
			Parent = card,
		})
		if item.Kind == "Title" then
			TitleLook.apply(name, item.Name)
		end
		Motion.pop(card, 0, 0.3)
		Sounds.Play("Shine")
		local start = os.clock()
		while os.clock() - start < 1.3 do
			task.wait()
			if UIKit.windowOpen(screen) then
				card:Destroy()
				return false
			end
		end
		local target = tile.Button.AbsolutePosition + tile.Button.AbsoluteSize / 2
		local inset = if screen.IgnoreGuiInset then Vector2.zero else game:GetService("GuiService"):GetGuiInset()
		local goal = UDim2.fromOffset(target.X - inset.X, target.Y - inset.Y)
		TweenService:Create(card, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Position = goal,
			Size = UDim2.fromOffset(44, 24),
			BackgroundTransparency = 0.4,
		}):Play()
		start = os.clock()
		while os.clock() - start < 0.5 do
			task.wait()
			if UIKit.windowOpen(screen) then
				card:Destroy()
				return true
			end
		end
		card:Destroy()
		Motion.punch(tile.Button)
		Sounds.Play("Collect")
		return true
	end
	local function flyIn(item: Item)
		if not tile.Holder.Visible then
			return
		end
		table.insert(line, item)
		if flying then
			return
		end
		flying = true
		task.spawn(function()
			while #line > 0 do
				while UIKit.anyMenuOpen(screen) do
					task.wait(0.25)
				end
				-- The menu that closed may have been the Wardrobe itself: what was seen there stays there.
				local nextUp = line[1]
				if not isNew(nextUp, seenSet()) or fly(nextUp) then
					table.remove(line, 1)
				end
				task.wait(0.6)
			end
			flying = false
		end)
	end
	local function watchNew(attribute: string, separator: string, kind: string)
		local function update()
			local current = {}
			for _, value in split(attribute, separator) do
				current[value] = true
			end
			local before = known[attribute]
			known[attribute] = current
			if not before or player:GetAttribute("WardrobeSeen") == nil then
				return
			end
			local items = if kind == "Title" then titleItems() else lanternItems()
			for _, item in items do
				if current[item.Value] and not before[item.Value] and not item.Default then
					flyIn(item)
					return
				end
			end
		end
		player:GetAttributeChangedSignal(attribute):Connect(update)
		update()
	end
	watchNew("TitlesEarned", "\n", "Title")
	watchNew("LanternsOwned", ",", "Lantern")

	return {
		Toggle = function()
			if panel.Visible and not panel:GetAttribute("Closing") then
				panel.Visible = false
			elseif roomOpen then
				closeRoom(false)
				panel.Visible = false
			else
				open()
			end
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				-- Another menu, Spirit Sight or sealing takes over: hand the camera back at once.
				closeRoom(false)
				panel.Visible = false
			end
		end,
	}
end

return WardrobePanel
