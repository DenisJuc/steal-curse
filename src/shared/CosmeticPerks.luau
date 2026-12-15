-- Lantern and title perks, and Wardrobe sets (Config.CosmeticPerks, Config.CosmeticSets; Dec 15).
-- Pure (no Roblox APIs) so Lune tests cover it. The server applies the totals (CosmeticPerkService);
-- the Wardrobe shows them.

local Config = if script ~= nil then require(script.Parent.Config) else require("./Config")

local CosmeticPerks = {}

export type Kind = "Luck" | "Income" | "Haste" | "Spawns" | "Bind"
export type Perk = { Kind: Kind, Percent: number, Paid: boolean? }
export type Set = { Id: string, Name: string, Lantern: string, Title: string }

CosmeticPerks.Kinds = { "Luck", "Income", "Haste", "Spawns", "Bind" } :: { Kind }

-- Words on the Wardrobe chip ("+8% Luck") and the colour key for it.
local WORDS: { [string]: string } = {
	Luck = "Luck",
	Income = "Income",
	Haste = "Roll speed",
	Spawns = "Spirit spawns",
	Bind = "Faster binds",
}

local config = Config.CosmeticPerks :: any
local sets: { Set } = Config.CosmeticSets :: any

local setsById: { [string]: Set } = {}
for _, set in sets do
	setsById[set.Id] = set
end
CosmeticPerks.Sets = sets
CosmeticPerks.SetsById = setsById

function CosmeticPerks.lantern(id: string?): Perk?
	return if id then config.Lanterns[id] else nil
end

function CosmeticPerks.title(name: string?): Perk?
	return if name then config.Titles[name] else nil
end

-- The share (0.08 = 8%) of `kind` from the worn lantern and title together (they add).
function CosmeticPerks.total(lanternId: string?, titleName: string?, kind: Kind): number
	local percent = 0
	for _, perk in { CosmeticPerks.lantern(lanternId), CosmeticPerks.title(titleName) } do
		if perk and perk.Kind == kind then
			percent += perk.Percent
		end
	end
	return percent / 100
end

-- What each kind does to the game, from the worn pair:
--   luck / income factor (1.08), roll interval factor (1 / 1.08), spirit regen factor (1 / 1.08),
--   bind hold factor (0.92).
function CosmeticPerks.factors(lanternId: string?, titleName: string?): { [Kind]: number }
	local t = function(kind: Kind)
		return CosmeticPerks.total(lanternId, titleName, kind)
	end
	return {
		Luck = 1 + t("Luck"),
		Income = 1 + t("Income"),
		Haste = 1 / (1 + t("Haste")),
		Spawns = 1 / (1 + t("Spawns")),
		Bind = 1 - t("Bind"),
	}
end

function CosmeticPerks.word(kind: string): string
	return WORDS[kind] or kind
end

-- "+8% Luck", or nil for no perk.
function CosmeticPerks.label(perk: Perk?): string?
	if not perk then
		return nil
	end
	return `+{perk.Percent}% {CosmeticPerks.word(perk.Kind)}`
end

-- A set is wearable once its lantern and its title are both yours.
function CosmeticPerks.setOwned(set: Set, ownsLantern: (string) -> boolean, hasTitle: (string) -> boolean): boolean
	return ownsLantern(set.Lantern) and hasTitle(set.Title)
end

-- How many of the set's two parts you have.
function CosmeticPerks.setParts(set: Set, ownsLantern: (string) -> boolean, hasTitle: (string) -> boolean): number
	return (if ownsLantern(set.Lantern) then 1 else 0) + (if hasTitle(set.Title) then 1 else 0)
end

-- The set's perks in one line ("+12% Spirit spawns, +10% Spirit spawns" reads badly, so same kinds
-- add up: "+22% Spirit spawns").
function CosmeticPerks.setLabel(set: Set): string
	local byKind: { [string]: number } = {}
	local order = {}
	for _, perk in { CosmeticPerks.lantern(set.Lantern), CosmeticPerks.title(set.Title) } do
		if perk then
			if not byKind[perk.Kind] then
				table.insert(order, perk.Kind)
			end
			byKind[perk.Kind] = (byKind[perk.Kind] or 0) + perk.Percent
		end
	end
	local parts = {}
	for _, kind in order do
		table.insert(parts, `+{byKind[kind]}% {CosmeticPerks.word(kind)}`)
	end
	return table.concat(parts, ", ")
end

return CosmeticPerks
