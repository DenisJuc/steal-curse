-- Base interior rules (pure, Lune-tested): which relic rests on the Great Altar, and each owner's
-- garden. Every shrine shares the same frame (walls, gate, binding circle, seals); what makes one
-- base look different from the next comes from its owner:
--   * Great Altar: the owner's best Huge or Titanic relic (Titanic first, then rarer tier).
--   * Garden: one of several themes in the back-left corner, chosen by the owner at the garden
--     (garden picker) or, until they choose, picked from the owner's UserId (so
--     the same player keeps the same garden) and moved to a free theme when a neighbour in the same
--     server already has it. It grows with the owner's Seal ladder rank: more pieces at higher
--     ranks, so a base at hour five looks different from hour one. Unclaimed shrines stay bare.
--   * Crest (Dec 11, batch 3): the owner's symbol, picked at the Showcase's crest tablet (else
--     from the UserId), shown on the hall above the Resonator, the Showcase tablet and the gate
--     sign. Its metal follows the owner's Rebirths (wood, bronze, silver, gold, radiant), and from
--     Rebirth 3 two seal banners hang beside it on the hall.

local BaseDecor = {}

export type Item = { Uid: number?, Id: string, Size: string?, Mutation: string? }
-- Offset {x, z} from the garden anchor (plot space), Stage = first growth stage that shows it.
-- Flat: draw the imported model in this one RGB colour, its texture dropped (for imports whose
-- texture reads as pixelated up close). The garden's path, shrubs, tufts and theme feature come
-- from GardenKit (server) around these pieces; it keeps the court corner (+X, -Z) clear for the path.
export type Piece = { Prop: string, At: { number }, Scale: number?, Turn: number?, Stage: number, Flat: { number }? }
-- Ground: the bed under the garden (a Material name and an RGB colour), so each theme reads as
-- its own place before any prop grows (Dec 11, Denis: the corner looked the same for everyone).
export type Ground = { Material: string, Color: { number } }
-- Accent: the theme's colour on its tile in the garden picker. Rebirths: the Rebirths that unlock it
-- (Dec 11, Denis: lock two themes; none = free from the start).
export type Garden = { Id: string, Name: string, Accent: { number }, Rebirths: number?, Ground: Ground, Pieces: { Piece } }

-- The bed of an unclaimed shrine's garden: plain gravel.
BaseDecor.BareGround = { Material = "Pebble", Color = { 92, 88, 100 } } :: Ground

local SIZE_RANK = { Huge = 1, Titanic = 2 }

-- The inventory item for the Great Altar, or nil when the owner has no Huge or Titanic relic.
-- `tierIndexOf(relicId)` gives the relic's rarity order (higher = rarer).
function BaseDecor.altarPick(items: { Item }, tierIndexOf: (string) -> number): Item?
	local best: Item? = nil
	local bestScore = -math.huge
	for _, item in items do
		local size = item.Size and SIZE_RANK[item.Size]
		if size then
			local score = size * 1000 + tierIndexOf(item.Id) * 10 + (if item.Mutation then 1 else 0)
			if score > bestScore then
				best, bestScore = item, score
			end
		end
	end
	return best
end

-- Dec 14 (Denis: "make it customizable, aka choose your own relic to display and have a button
-- that's like display best"): the owner can pick any relic they hold for the altar. The pick is
-- saved as a key (relic, size, mutation), so any copy of it shows; "" = Display best (altarPick).
function BaseDecor.altarKey(item: Item): string
	return `{item.Id}|{item.Size or ""}|{item.Mutation or ""}`
end

-- What the altar shows: the picked relic while the owner still holds a copy, else the best one.
function BaseDecor.altarChoice(items: { Item }, choice: string?, tierIndexOf: (string) -> number): Item?
	if type(choice) == "string" and choice ~= "" then
		for _, item in items do
			if BaseDecor.altarKey(item) == choice then
				return item
			end
		end
	end
	return BaseDecor.altarPick(items, tierIndexOf)
end

-- The picker's choices: one per relic + size + mutation the owner holds, best first (size, then
-- rarity, then mutated), at most `max`.
function BaseDecor.altarOptions(items: { Item }, tierIndexOf: (string) -> number, max: number): { Item }
	local seen: { [string]: boolean } = {}
	local list: { { Item: Item, Score: number, Key: string } } = {}
	for _, item in items do
		local key = BaseDecor.altarKey(item)
		if not seen[key] then
			seen[key] = true
			local score = (SIZE_RANK[item.Size or ""] or 0) * 1000 + tierIndexOf(item.Id) * 10 + (if item.Mutation then 1 else 0)
			table.insert(list, { Item = item, Score = score, Key = key })
		end
	end
	table.sort(list, function(a, b)
		if a.Score ~= b.Score then
			return a.Score > b.Score
		end
		return a.Key < b.Key
	end)
	local out = {}
	for index = 1, math.min(max, #list) do
		out[index] = list[index].Item
	end
	return out
end

-- stylua: ignore
BaseDecor.Gardens = {
	{ Id = "Sakura", Name = "Sakura Garden", Accent = { 255, 150, 190 }, Ground = { Material = "Grass", Color = { 70, 84, 58 } }, Pieces = {
		{ Prop = "HomeBlossomTree", At = { -1, 1 }, Stage = 1 },
		{ Prop = "SpiderLilyPatch", At = { 6.5, -1.5 }, Stage = 1 },
		{ Prop = "StoneLantern", At = { -6.5, -5 }, Stage = 1 },
		{ Prop = "SpiderLilyPatch", At = { -4.5, 5.5 }, Scale = 0.8, Stage = 2 },
		{ Prop = "MossRock1", At = { 6, 5 }, Scale = 0.7, Stage = 3, Flat = { 96, 100, 92 } },
	} },
	{ Id = "Bamboo", Name = "Bamboo Grove", Accent = { 110, 190, 96 }, Ground = { Material = "Grass", Color = { 48, 70, 44 } }, Pieces = {
		{ Prop = "BambooGrove", At = { -2, 3 }, Stage = 1, Flat = { 58, 100, 54 } },
		{ Prop = "FernBush", At = { 6.5, -1.5 }, Stage = 1 },
		{ Prop = "BambooGrove2", At = { -6, -3 }, Scale = 0.75, Turn = 90, Stage = 1, Flat = { 68, 110, 58 } },
		{ Prop = "StoneLantern", At = { 4.5, 5 }, Stage = 1 },
		{ Prop = "FernBush", At = { -3, -6.5 }, Scale = 0.8, Stage = 2 },
	} },
	{ Id = "Withered", Name = "Withered Grove", Accent = { 214, 140, 76 }, Rebirths = 1, Ground = { Material = "Ground", Color = { 62, 50, 46 } }, Pieces = {
		{ Prop = "DeadTree2", At = { -1, 1 }, Stage = 1 },
		{ Prop = "GlowMushrooms", At = { 6, -1.5 }, Stage = 1 },
		{ Prop = "JizoStatue", At = { -6, -5 }, Stage = 1 },
		{ Prop = "GlowMushrooms", At = { -4.5, 5 }, Scale = 0.8, Stage = 2 },
		{ Prop = "FallenLog", At = { 5, 5 }, Scale = 0.6, Turn = 60, Stage = 3 },
	} },
	{ Id = "Stone", Name = "Stone Garden", Accent = { 176, 172, 164 }, Ground = { Material = "Sand", Color = { 132, 128, 122 } }, Pieces = {
		{ Prop = "MossRock3", At = { 0, 1 }, Stage = 1, Flat = { 92, 90, 96 } },
		{ Prop = "JizoStatue", At = { -6, -5 }, Stage = 1 },
		{ Prop = "MossLantern", At = { -6, 6 }, Stage = 1 },
		{ Prop = "MossSlab", At = { 6, -1 }, Turn = 15, Stage = 2, Flat = { 104, 100, 98 } },
		{ Prop = "MossRock2", At = { 5, 6 }, Scale = 0.8, Turn = 120, Stage = 3, Flat = { 84, 86, 90 } },
	} },
	{ Id = "Rune", Name = "Rune Garden", Accent = { 160, 110, 255 }, Rebirths = 3, Ground = { Material = "Slate", Color = { 56, 48, 74 } }, Pieces = {
		{ Prop = "RuneObelisk", At = { 0, 0 }, Stage = 1 },
		{ Prop = "BrokenPillar2", At = { -6, -4 }, Stage = 1 },
		{ Prop = "BrokenPillar1", At = { 5, 5 }, Stage = 1 },
		{ Prop = "RuneObelisk", At = { -6, 1 }, Scale = 0.6, Stage = 2 },
		{ Prop = "FernBush", At = { 6.5, -1.5 }, Stage = 3 },
	} },
} :: { Garden }

-- Seal ladder tier index (1-12) -> garden growth stage (1-3).
BaseDecor.StageFromTier = { 1, 1, 1, 2, 2, 2, 3, 3, 3, 3, 3, 3 }

function BaseDecor.stageFor(tierIndex: number): number
	return BaseDecor.StageFromTier[math.clamp(tierIndex, 1, #BaseDecor.StageFromTier)]
end

-- The Spirit Resonator monument on the back terrace grows with the owner's Rebirths (Dec 5, Denis:
-- "everyone has it ... according to what tier u have it looks better and better"). Each tier keeps
-- everything below it and adds a layer; unclaimed shrines show tier 1 asleep.
export type ResonatorTier = { Name: string, Rebirths: number }

BaseDecor.ResonatorTiers = {
	{ Name = "Dormant Stone", Rebirths = 0 }, -- plinth, roped pillar, a small crystal in a wood cradle
	{ Name = "Awakened", Rebirths = 1 }, -- bigger crystal, a gold ring turning round it, lanterns
	{ Name = "Consecrated", Rebirths = 3 }, -- a vermilion torii frames it, ofuda circle it, 2 rings
	{ Name = "Radiant", Rebirths = 5 }, -- gold lotus seat, crystal cluster, a halo of gold rays
	{ Name = "Celestial", Rebirths = 8 }, -- grand dais, a beam of light, twin crystals in orbit
} :: { ResonatorTier }

-- The tier index (1..#ResonatorTiers) for `rebirths` Rebirths.
function BaseDecor.resonatorTierFor(rebirths: number): number
	local best = 1
	for index, tier in BaseDecor.ResonatorTiers do
		if rebirths >= tier.Rebirths then
			best = index
		end
	end
	return best
end

-- Whether `garden` is unlocked at this many Rebirths.
function BaseDecor.gardenUnlocked(garden: Garden, rebirths: number): boolean
	return rebirths >= (garden.Rebirths or 0)
end

-- Garden theme for `userId` before they pick one: from the free themes only, its own from the
-- UserId, or the next one not in `taken` (themes other owners in the server already show). With
-- more owners than free themes, repeats.
function BaseDecor.gardenFor(userId: number, taken: { [string]: boolean }): Garden
	local gardens = {}
	for _, garden in BaseDecor.Gardens do
		if BaseDecor.gardenUnlocked(garden, 0) then
			table.insert(gardens, garden)
		end
	end
	local start = math.abs(userId) % #gardens
	for step = 0, #gardens - 1 do
		local garden = gardens[(start + step) % #gardens + 1]
		if not taken[garden.Id] then
			return garden
		end
	end
	return gardens[start + 1]
end

-- The garden theme with this id, or nil.
function BaseDecor.gardenById(id: any): Garden?
	for _, garden in BaseDecor.Gardens do
		if garden.Id == id then
			return garden
		end
	end
	return nil
end

-- The owner's garden: their own pick from the garden picker (Dec 11, Denis), even if a neighbour
-- has it too; else the theme the plot already shows; else gardenFor. A theme counts only while
-- the owner's `rebirths` unlock it. When the pick itself is locked (Rebirths went down), the shown
-- theme is kept only if it is a free one. The pick stays saved and comes back once unlocked again.
function BaseDecor.chooseGarden(choice: string?, current: string?, userId: number, taken: { [string]: boolean }, rebirths: number): Garden
	local picked = BaseDecor.gardenById(choice)
	if picked and BaseDecor.gardenUnlocked(picked, rebirths) then
		return picked
	end
	local shown = BaseDecor.gardenById(current)
	if shown and BaseDecor.gardenUnlocked(shown, if picked then 0 else rebirths) then
		return shown
	end
	return BaseDecor.gardenFor(userId, taken)
end

-- Crests: a kanji in a round metal frame. All free; the Rebirths set the metal (CrestTiers).
-- Simple kanji on purpose (花 not 桜, 竜 not 龍): they have to read on the hall from the gate.
export type Crest = { Id: string, Name: string, Glyph: string, Accent: { number } }
-- stylua: ignore
BaseDecor.Crests = {
	{ Id = "Moon", Name = "Moon", Glyph = "月", Accent = { 140, 170, 255 } },
	{ Id = "Flame", Name = "Flame", Glyph = "炎", Accent = { 255, 128, 72 } },
	{ Id = "Blossom", Name = "Blossom", Glyph = "花", Accent = { 255, 150, 190 } },
	{ Id = "Fox", Name = "Fox", Glyph = "狐", Accent = { 240, 168, 80 } },
	{ Id = "Dragon", Name = "Dragon", Glyph = "竜", Accent = { 80, 200, 168 } },
	{ Id = "Thunder", Name = "Thunder", Glyph = "雷", Accent = { 236, 214, 88 } },
} :: { Crest }
-- The crest of an unclaimed shrine: the plain seal.
BaseDecor.SealGlyph = "封"

-- Crest metal from this many Rebirths (the Resonator's milestones). Banners: the two seal banners
-- on the hall. Glow: the symbol itself shines.
export type CrestTier = { Name: string, Rebirths: number, Metal: { number }, Banners: boolean, Glow: boolean }
-- stylua: ignore
BaseDecor.CrestTiers = {
	{ Name = "Wood", Rebirths = 0, Metal = { 120, 86, 62 }, Banners = false, Glow = false },
	{ Name = "Bronze", Rebirths = 1, Metal = { 184, 120, 68 }, Banners = false, Glow = false },
	{ Name = "Silver", Rebirths = 3, Metal = { 204, 208, 222 }, Banners = true, Glow = false },
	{ Name = "Gold", Rebirths = 5, Metal = { 236, 184, 78 }, Banners = true, Glow = false },
	{ Name = "Radiant", Rebirths = 8, Metal = { 255, 214, 120 }, Banners = true, Glow = true },
} :: { CrestTier }

-- The crest with this id, or nil.
function BaseDecor.crestById(id: any): Crest?
	for _, crest in BaseDecor.Crests do
		if crest.Id == id then
			return crest
		end
	end
	return nil
end

-- The owner's crest: their pick when it is a known crest, else one from their UserId.
function BaseDecor.chooseCrest(choice: string?, userId: number): Crest
	return BaseDecor.crestById(choice) or BaseDecor.Crests[math.abs(userId) % #BaseDecor.Crests + 1]
end

-- The crest metal tier at this many Rebirths.
function BaseDecor.crestTierFor(rebirths: number): CrestTier
	local found = BaseDecor.CrestTiers[1]
	for _, tier in BaseDecor.CrestTiers do
		if rebirths >= tier.Rebirths then
			found = tier
		end
	end
	return found
end

-- The pieces shown at `stage`.
function BaseDecor.piecesAt(garden: Garden, stage: number): { Piece }
	local shown = {}
	for _, piece in garden.Pieces do
		if piece.Stage <= stage then
			table.insert(shown, piece)
		end
	end
	return shown
end

return BaseDecor
