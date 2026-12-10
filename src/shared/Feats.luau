-- Feats (Config.Feats): titles and lantern colours for things players do anyway (rolls, binds,
-- Rebirths, Huge/Titanic finds, mutations, lifetime Cursed Energy). TitleService adds the titles
-- to the earned list and grants the lanterns. Pure (no Roblox APIs) so Lune tests cover it.

local Format = if script ~= nil then require(script.Parent.Format) else require("./Format")

local Feats = {}

-- The five mutations that roll (MutationConfig); exclusives (Moonlit, Sunlit) don't count.
Feats.RolledMutations = { "Golden", "Corrupted", "Bloodmoon", "Divine", "Abyssal" }

export type Feat = {
	Id: string,
	Stat: string,
	Need: number,
	Text: string,
	Title: string?,
	Lantern: string?,
}

export type Stats = { [string]: number }

-- Every stat a feat can ask for, read from a profile.
function Feats.stats(data: any): Stats
	local huge, titanic, abyssal = 0, 0, 0
	for _, sizes in data.CodexSizes or {} do
		if type(sizes) == "table" then
			-- A relic found Titanic is past Huge, so it counts toward Huge too (once per relic).
			if sizes.Huge ~= nil or sizes.Titanic ~= nil then
				huge += 1
			end
			if sizes.Titanic ~= nil then
				titanic += 1
			end
		end
	end
	local mutations: { [string]: boolean } = {}
	for _, found in data.CodexMutations or {} do
		if type(found) == "table" then
			for mutation in found do
				mutations[mutation] = true
			end
			if found.Abyssal ~= nil then
				abyssal += 1
			end
		end
	end
	local rolled = 0
	for _, mutation in Feats.RolledMutations do
		if mutations[mutation] then
			rolled += 1
		end
	end
	return {
		Scans = data.TotalScans or 0,
		Captures = data.TotalCaptures or 0,
		Rebirths = data.Rebirths or 0,
		LifetimeCE = data.LifetimeCE or 0,
		Huge = huge,
		Titanic = titanic,
		Mutations = rolled,
		Abyssal = abyssal,
	}
end

function Feats.have(feat: Feat, stats: Stats): number
	return math.min(stats[feat.Stat] or 0, feat.Need)
end

function Feats.done(feat: Feat, stats: Stats): boolean
	return (stats[feat.Stat] or 0) >= feat.Need
end

-- The "how to earn" line: {Need} becomes the number ("Roll 10K charms").
function Feats.text(feat: Feat): string
	return (string.gsub(feat.Text, "{Need}", Format.number(feat.Need)))
end

-- Short unit for the Wardrobe progress bar.
function Feats.unit(feat: Feat): string
	if feat.Stat == "Scans" then
		return "rolls"
	elseif feat.Stat == "Captures" then
		return "spirits"
	elseif feat.Stat == "Rebirths" then
		return "Rebirths"
	elseif feat.Stat == "LifetimeCE" then
		return "CE"
	elseif feat.Stat == "Mutations" then
		return "mutations"
	end
	return "relics"
end

-- Titles earned from feats, in list order.
function Feats.titles(list: { Feat }, stats: Stats): { string }
	local titles = {}
	for _, feat in list do
		if feat.Title and Feats.done(feat, stats) then
			table.insert(titles, feat.Title)
		end
	end
	return titles
end

-- Lantern ids earned from feats, in list order.
function Feats.lanterns(list: { Feat }, stats: Stats): { string }
	local lanterns = {}
	for _, feat in list do
		if feat.Lantern and Feats.done(feat, stats) then
			table.insert(lanterns, feat.Lantern)
		end
	end
	return lanterns
end

-- How many feats are done: a cheap fingerprint to spot a new one between checks.
function Feats.doneCount(list: { Feat }, stats: Stats): number
	local total = 0
	for _, feat in list do
		if Feats.done(feat, stats) then
			total += 1
		end
	end
	return total
end

return Feats
