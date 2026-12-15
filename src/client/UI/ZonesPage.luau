-- Zones page of the Codex (moved from the old Journal on 2026-11-09): each wild zone's curse
-- progress (cleansed shrines), its mastery level and next perk, and the lore pages found at the
-- shrines already cleansed there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Curse = require(ReplicatedStorage.Shared.Curse)
local WildLayout = require(ReplicatedStorage.Shared.WildLayout)
local ZoneMastery = require(ReplicatedStorage.Shared.ZoneMastery)
local Icons = require(script.Parent.Icons)
local UIKit = require(script.Parent.UIKit)

local ZonesPage = {}

-- Each zone's hex colour on its card.
-- A purified zone's card, and the light blue of the next mastery perk (readable on both cards).
local PURIFIED = Color3.fromRGB(98, 66, 92)
local NEXT_PERK = Color3.fromRGB(150, 200, 255)

local ZONE_COLORS = {
	HauntedForest = Color3.fromRGB(96, 186, 84),
	AbandonedVillage = Color3.fromRGB(236, 146, 58),
	AncientRuins = Color3.fromRGB(122, 112, 230),
}
-- Each zone's own picture (tools/draw_codex_icons.py); they all used the torii before.
local ZONE_ICONS = {
	HauntedForest = "ZoneForest",
	AbandonedVillage = "ZoneVillage",
	AncientRuins = "ZoneRuins",
}
local ZONE_HEX = 100
local PIP = 26

local MASTERY = Config.Mastery :: ZoneMastery.Options

-- Dec 15 (Denis: "you need to do both hunt and cleanse shrines in the same menu ... i cleansed but i
-- didnt hunt enough, make the distinction clear"): each card has two titled parts, SHRINES (the
-- curse, done by cleansing) and HUNT MASTERY (levels, done by catching spirits there).
local SECTION_SHRINES = Color3.fromRGB(255, 204, 92)
local SECTION_HUNT = Color3.fromRGB(196, 160, 255)

local function sectionTitle(parent: Instance, order: number, title: string, hint: string, color: Color3)
	UIKit.bodyLabel({
		LayoutOrder = order,
		Text = `<b>{title}</b>  <font color="#{UIKit.Bright.TextSoft:ToHex()}">{hint}</font>`,
		RichText = true,
		TextSize = 15,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		TextColor3 = color,
		Size = UDim2.new(1, 0, 0, 18),
		Parent = parent,
	})
end

-- Rebuilds `list` (a bright scroll list with a UIListLayout) with one light card per zone.
function ZonesPage.render(list: ScrollingFrame)
	local bright = UIKit.Bright
	local player = Players.LocalPlayer
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local cleansed = {}
	local text = player:GetAttribute("Cleansed")
	if type(text) == "string" and text ~= "" then
		for _, id in string.split(text, ",") do
			cleansed[id] = true
		end
	end
	local order = 1
	-- Said once here instead of on every zone card.
	UIKit.bodyLabel({
		LayoutOrder = order,
		Text = "Every zone has two goals: cleanse its shrines to lift the curse, and catch spirits there to level its hunt mastery.",
		TextSize = 17,
		TextWrapped = true,
		TextColor3 = bright.Text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 44),
		Parent = list,
	})
	for _, area in Config.Areas do
		local done, total = Curse.progress(cleansed, WildLayout.CursedShrines, area.Id)
		local xp = player:GetAttribute(`Mastery_{area.Id}`)
		xp = if type(xp) == "number" then xp else 0
		local level, into, size = ZoneMastery.level(xp, MASTERY)
		local nextPerk = ZoneMastery.nextPerk(level, MASTERY)
		local purified = done == total
		order += 1
		local frame = UIKit.create("Frame", {
			Name = area.Id,
			LayoutOrder = order,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			-- Dec 15 (Denis: "when completing zones it kinda hurts eyes cause its so bright and text is
			-- not that lisible"): a purified zone is a warm deep plum, not cream, so the light text
			-- stays readable; the gold hex, pips and "Purified!" say it is done.
			BackgroundColor3 = if purified then PURIFIED else bright.Inset,
			Parent = list,
		}, {
			UIKit.corner(16),
			UIKit.padding(12),
		})
		UIKit.ink(frame, 3, true)
		-- The zone's hex with its mastery level, then the text column beside it.
		local zoneColor = ZONE_COLORS[area.Id] or bright.Purple
		local hex = UIKit.hexTile({
			Name = "ZoneHex",
			Size = UDim2.fromOffset(ZONE_HEX, math.round(ZONE_HEX * UIKit.HEX_RATIO)),
			Parent = frame,
		}, if purified then bright.Gold else zoneColor)
		local zoneIcon = Icons.image(hex, ZONE_ICONS[area.Id] or "Shrine", 70)
		if zoneIcon then
			zoneIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			zoneIcon.Position = UDim2.fromScale(0.5, 0.42)
		end
		UIKit.inkLabel({
			Name = "Level",
			Text = if size > 0 then `Lv {level}` else `Lv {level} MAX`,
			TextSize = 19,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, 4),
			Size = UDim2.new(1, 0, 0, 20),
			Parent = hex,
		}, 2.5)
		local card = UIKit.create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(ZONE_HEX + 14, 0),
			Size = UDim2.new(1, -(ZONE_HEX + 14), 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = frame,
		}, {
			UIKit.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
		})
		local head = UIKit.create("Frame", { LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), Parent = card })
		UIKit.inkLabel({
			Text = area.Name,
			TextSize = 24,
			Size = UDim2.fromScale(1, 1),
			Parent = head,
		}, 3)
		local purifyGain = math.floor(((Config.Curse.PurifiedBonus or 1) - 1) * 100 + 0.5)
		sectionTitle(
			card,
			2,
			"SHRINES",
			if purified then "curse lifted" else "cleanse them in the wild to lift the curse",
			SECTION_SHRINES
		)
		-- One small hex per shrine: lit when cleansed.
		local pips = UIKit.create("Frame", {
			Name = "Shrines",
			LayoutOrder = 3,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, math.round(PIP * UIKit.HEX_RATIO)),
			Parent = card,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 4),
			}),
		})
		for index = 1, total do
			UIKit.hexTile({
				LayoutOrder = index,
				Size = UDim2.fromOffset(PIP, math.round(PIP * UIKit.HEX_RATIO)),
				Parent = pips,
			}, if index <= done then bright.Gold else bright.Unknown)
		end
		UIKit.bodyLabel({
			LayoutOrder = total + 1,
			Text = if purified then `Purified! +{purifyGain}% rolls per capture here` else `{done}/{total} cleansed`,
			TextSize = 16,
			TextColor3 = if purified then bright.Gold else bright.Text,
			Size = UDim2.fromOffset(300, 20),
			Parent = pips,
		})
		sectionTitle(
			card,
			20,
			if size > 0 then `HUNT MASTERY  Lv {level}` else "HUNT MASTERY  MAX",
			if size > 0 then `catch spirits here: {math.floor(into)}/{math.floor(size)} XP to Lv {level + 1}` else "every level reached",
			SECTION_HUNT
		)
		UIKit.brightBar({ LayoutOrder = 21, Size = UDim2.new(1, -4, 0, 14), Parent = card }, if size > 0 then into / size else 1, bright.Purple)
		UIKit.bodyLabel({
			LayoutOrder = 22,
			Text = if nextPerk then `Next at Lv {nextPerk.Level}: {ZoneMastery.perkText(nextPerk)}` else "All perks unlocked",
			TextSize = 16,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			TextColor3 = NEXT_PERK,
			Size = UDim2.new(1, 0, 0, 20),
			Parent = card,
		})
		-- The lore pages come from the cleansed shrines, so they sit under SHRINES (orders 4..19).
		local loreOrder = 3
		for _, shrine in WildLayout.CursedShrines do
			local lore = Config.Curse.Lore[shrine.Id]
			if shrine.Area ~= area.Id or not cleansed[shrine.Id] or not lore then
				continue
			end
			loreOrder += 1
			UIKit.bodyLabel({
				LayoutOrder = loreOrder,
				Text = `"{lore}"`,
				TextSize = 15,
				TextWrapped = true,
				AutomaticSize = Enum.AutomaticSize.Y,
				TextColor3 = bright.TextSoft,
				Size = UDim2.new(1, 0, 0, 18),
				Parent = card,
			})
		end
	end
end

return ZonesPage
