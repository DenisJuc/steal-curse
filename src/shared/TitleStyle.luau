-- How each title looks over heads and in the Spirit Wardrobe (Dec 14, Denis: "all titles are the
-- same, maybe reduce quantity and make some look special"). Rarer titles get richer looks:
--   Plain      paper white                      easy milestones
--   Gold       the gold gradient                zones, Codex sets
--   Spirit     violet-cyan shimmer that moves   long chases (Rebirth 10, Titanic, Abyssal...)
--   Celestial  moving rainbow with a star mark  the whole Codex
-- and the Special ones each have their own colours (codes, the Starter Pack). Any title not listed
-- here is Plain. Pure data so Lune tests can check every name against the configs.

local TitleStyle = {}

export type Style = {
	-- Gradient stops, top to bottom, as RGB. When Moving: a palette the colours loop through.
	Colors: { { number } },
	-- The colours flow sideways through the text in a loop, at this many cycles per second.
	Moving: number?,
	-- A small mark on both sides ("\u{2605} Title \u{2605}"). Only glyphs FredokaOne draws
	-- (checked in Studio Dec 14: \u{2605} \u{25C6} \u{273F} \u{2666} \u{203B} yes; \u{2726} \u{2727} \u{263E} show as boxes).
	Mark: string?,
	-- Glow colour behind the text (a soft text stroke), RGB.
	Glow: { number }?,
}

TitleStyle.Styles = {
	Plain = { Colors = { { 255, 250, 240 }, { 222, 214, 230 } } },
	Gold = { Colors = { { 255, 238, 186 }, { 240, 182, 78 } } },
	Spirit = {
		Colors = { { 196, 150, 255 }, { 120, 230, 255 } },
		Moving = 0.35,
		Glow = { 70, 40, 140 },
	},
	Celestial = {
		Colors = { { 255, 120, 150 }, { 255, 214, 110 }, { 140, 255, 170 }, { 110, 200, 255 }, { 210, 140, 255 } },
		Moving = 0.25,
		Mark = "\u{2605}",
		Glow = { 60, 30, 90 },
	},
	-- One look each.
	Tester = { Colors = { { 150, 255, 210 }, { 60, 200, 170 } }, Moving = 0.4, Mark = "\u{25C6}", Glow = { 10, 70, 60 } },
	DayOne = { Colors = { { 255, 110, 100 }, { 255, 210, 120 } }, Moving = 0.3, Mark = "\u{203B}", Glow = { 90, 20, 20 } },
	EarlySpirit = { Colors = { { 255, 190, 220 }, { 255, 140, 190 }, { 255, 230, 240 } }, Moving = 0.25, Mark = "\u{273F}", Glow = { 90, 30, 60 } },
	ShrineKeeper = { Colors = { { 235, 220, 255 }, { 170, 150, 240 } }, Mark = "\u{2666}", Glow = { 40, 30, 90 } },
	-- Dec 15 prestige titles (Denis: "titles that give buffs and really cool looking titles that
	-- dont"; looks from GPT 6.3): no perk, a look nobody else wears.
	Titan = { Colors = { { 255, 150, 60 }, { 220, 50, 50 }, { 255, 210, 90 } }, Moving = 0.2, Mark = "\u{25C6}", Glow = { 110, 50, 0 } },
	Mythbound = { Colors = { { 240, 170, 150 }, { 255, 245, 230 }, { 255, 160, 200 } }, Moving = 0.18, Mark = "\u{273F}", Glow = { 100, 30, 60 } },
	Colossal = { Colors = { { 100, 130, 255 }, { 60, 230, 255 }, { 255, 255, 255 } }, Moving = 0.35, Mark = "\u{203B}", Glow = { 0, 70, 110 } },
	Supernova = { Colors = { { 160, 90, 255 }, { 240, 60, 200 }, { 255, 210, 90 }, { 255, 255, 255 } }, Moving = 0.5, Mark = "\u{2605}", Glow = { 70, 20, 110 } },
	Eclipse = { Colors = { { 170, 90, 230 }, { 200, 20, 40 }, { 255, 140, 40 } }, Moving = 0.28, Mark = "\u{203B}", Glow = { 100, 10, 20 } },
	Sevenfold = { Colors = { { 240, 70, 50 }, { 255, 210, 110 } }, Moving = 0.18, Mark = "\u{25C6}", Glow = { 90, 20, 10 } },
} :: { [string]: Style }

-- Title -> style name. Not listed = Plain.
TitleStyle.ByTitle = {
	-- Gold: zones and Codex sets.
	["Forest Purifier"] = "Gold",
	["Village Purifier"] = "Gold",
	["Ruins Purifier"] = "Gold",
	["Forest Warden"] = "Gold",
	["Village Keeper"] = "Gold",
	["Ruins Seer"] = "Gold",
	["Archivist"] = "Gold",
	["Twisted Hoarder"] = "Gold",
	["Mutation Sage"] = "Gold",
	-- Spirit: the long chases.
	["Eternal Pilgrim"] = "Spirit",
	["Titan Slayer"] = "Spirit",
	["Abyss Walker"] = "Spirit",

	["Spirit Magnate"] = "Spirit",
	-- Celestial: every relic.
	["Keeper of Every Relic"] = "Celestial",
	-- Special.
	["Tester"] = "Tester",
	["Day One"] = "DayOne",
	["Early Spirit"] = "EarlySpirit",
	["Shrine Keeper"] = "ShrineKeeper",
	-- Prestige (Dec 15): collection goal track ends, Eclipse-Marked, the day-7 calendar title.
	["Titan Keeper"] = "Titan",
	["Mythbound"] = "Mythbound",
	["Colossal Seer"] = "Colossal",
	["Star Twister"] = "Supernova",
	["Eclipse-Marked"] = "Eclipse",
	["Sevenfold Seal"] = "Sevenfold",
	-- Gold: the perk titles of the goal tracks.
	["Giant Collector"] = "Gold",
	["Mutation Collector"] = "Gold",
} :: { [string]: string }

function TitleStyle.nameOf(title: string): string
	return TitleStyle.ByTitle[title] or "Plain"
end

function TitleStyle.of(title: string): Style
	return TitleStyle.Styles[TitleStyle.nameOf(title)]
end

-- The text with its marks ("\u{2605} Keeper of Every Relic \u{2605}").
function TitleStyle.text(title: string): string
	local mark = TitleStyle.of(title).Mark
	return if mark then `{mark} {title} {mark}` else title
end

return TitleStyle
