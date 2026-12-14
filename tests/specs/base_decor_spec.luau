-- Base interior (BaseDecor + Config.Plots offsets): altar pick, owner gardens, and a layout that
-- keeps the aisle, pads, corners and spawn apart inside the plot.

local BaseDecor = require("../../src/shared/BaseDecor")
local Config = require("../../src/shared/Config")
local MapPropConfig = require("../../src/shared/MapPropConfig")
local expect = require("../lib/expect")

local TIERS = { C = 1, R = 3, L = 5, M = 6 }
local function tierOf(id: string): number
	return TIERS[id] or 1
end

local plots = Config.Plots
local half = plots.Size / 2

-- Footprint radius used for spacing checks (studs, plot space).
local function circle(at: { number }, radius: number, name: string)
	return { X = at[1], Z = at[2], R = radius, Name = name }
end

return {
	{
		Name = "altar: Titanic beats Huge, then the rarer tier; nothing without a Huge or Titanic",
		Run = function()
			expect.equal(BaseDecor.altarPick({ { Id = "M" }, { Id = "L" } }, tierOf), nil, "normal sizes never rest on the altar")
			local pick = BaseDecor.altarPick({
				{ Uid = 1, Id = "M", Size = "Huge" },
				{ Uid = 2, Id = "C", Size = "Titanic" },
				{ Uid = 3, Id = "L", Size = "Huge" },
			}, tierOf)
			expect.equal(pick and pick.Uid, 2, "a Titanic first")
			pick = BaseDecor.altarPick({ { Uid = 1, Id = "R", Size = "Huge" }, { Uid = 2, Id = "M", Size = "Huge" } }, tierOf)
			expect.equal(pick and pick.Uid, 2, "then the rarer tier")
		end,
	},
	{
		Name = "gardens: known props, stable per player, neighbours get a different theme, growth adds pieces",
		Run = function()
			expect.truthy(#BaseDecor.Gardens >= 5, "at least five themes")
			for _, garden in BaseDecor.Gardens do
				expect.truthy(#BaseDecor.piecesAt(garden, 1) >= 1, `{garden.Id} shows something at stage 1`)
				expect.truthy(#BaseDecor.piecesAt(garden, 3) > #BaseDecor.piecesAt(garden, 1), `{garden.Id} grows`)
				for _, piece in garden.Pieces do
					expect.truthy(MapPropConfig.Props[piece.Prop] ~= nil, `{garden.Id} uses known prop {piece.Prop}`)
					-- Stays in the back-left corner: clear of the walls, the aisle rows and the terrace.
					local x, z = plots.GardenOffset[1] + piece.At[1], plots.GardenOffset[2] + piece.At[2]
					expect.truthy(x > -half + 4 and x < -20 and z > 16 and z < half - 4, `{garden.Id} {piece.Prop} in its corner`)
				end
			end
			local first = BaseDecor.gardenFor(153530464, {})
			expect.equal(BaseDecor.gardenFor(153530464, {}).Id, first.Id, "same player, same garden")
			local second = BaseDecor.gardenFor(153530464, { [first.Id] = true })
			expect.truthy(second.Id ~= first.Id, "a neighbour with that theme pushes to another")
			local all = {}
			for _, garden in BaseDecor.Gardens do
				all[garden.Id] = true
			end
			expect.truthy(BaseDecor.gardenFor(7, all) ~= nil, "more owners than themes still get one")
			-- Locked themes (Dec 11): Withered at Rebirth 1, Rune at Rebirth 3; never handed out free.
			local withered, rune = BaseDecor.gardenById("Withered"), BaseDecor.gardenById("Rune")
			expect.truthy(withered and rune, "Withered and Rune exist")
			expect.truthy(not BaseDecor.gardenUnlocked(withered :: any, 0) and BaseDecor.gardenUnlocked(withered :: any, 1), "Withered at Rebirth 1")
			expect.truthy(not BaseDecor.gardenUnlocked(rune :: any, 2) and BaseDecor.gardenUnlocked(rune :: any, 3), "Rune at Rebirth 3")
			for id = 1, 200 do
				local free = BaseDecor.gardenFor(id * 7919, {})
				expect.equal(free.Rebirths, nil, "the automatic pick is a free theme")
			end
			expect.equal(BaseDecor.chooseGarden("Rune", "Rune", 7, {}, 2).Rebirths, nil, "a locked pick or shown theme falls back")
			expect.equal(BaseDecor.chooseGarden("Rune", nil, 7, {}, 3).Id, "Rune", "an unlocked pick wins")
			expect.equal(BaseDecor.chooseGarden("Rune", "Withered", 7, {}, 1).Rebirths, nil, "a locked pick never keeps a gated shown theme")
			expect.equal(BaseDecor.chooseGarden("", "Withered", 7, {}, 1).Id, "Withered", "no pick keeps an unlocked shown theme")
			-- Garden picker: the owner's pick wins (even over a neighbour's theme), then the shown one.
			local picked = BaseDecor.Gardens[2].Id
			expect.equal(BaseDecor.chooseGarden(picked, nil, 153530464, { [picked] = true }, 0).Id, picked, "the pick wins")
			expect.equal(BaseDecor.chooseGarden("", first.Id, 7, {}, 0).Id, first.Id, "no pick keeps the shown theme")
			expect.equal(BaseDecor.chooseGarden("Nope", nil, 153530464, {}, 0).Id, first.Id, "an unknown pick falls back")
			expect.equal(BaseDecor.gardenById(42), nil, "only theme ids")
			for _, garden in BaseDecor.Gardens do
				expect.truthy(#garden.Accent == 3 and #garden.Ground.Color == 3, `{garden.Id} has a tile colour and a ground`)
			end
			-- Crests (batch 3): the pick wins, else one from the UserId; metal by Rebirths.
			expect.equal(BaseDecor.chooseCrest("Fox", 7).Id, "Fox", "the crest pick wins")
			expect.equal(BaseDecor.chooseCrest("", 7).Id, BaseDecor.chooseCrest(nil, 7).Id, "no pick: from the UserId")
			expect.equal(BaseDecor.chooseCrest("Nope", 7).Id, BaseDecor.Crests[7 % #BaseDecor.Crests + 1].Id, "an unknown pick falls back")
			local glyphs = {}
			for _, crest in BaseDecor.Crests do
				expect.truthy(#crest.Glyph > 0 and #crest.Accent == 3 and not glyphs[crest.Glyph], `{crest.Id} has its own symbol and a colour`)
				glyphs[crest.Glyph] = true
			end
			expect.equal(BaseDecor.crestTierFor(0).Name, "Wood", "R0 wood")
			expect.equal(BaseDecor.crestTierFor(2).Name, "Bronze", "R1-2 bronze")
			expect.truthy(BaseDecor.crestTierFor(3).Banners and not BaseDecor.crestTierFor(2).Banners, "banners from R3")
			expect.truthy(BaseDecor.crestTierFor(99).Glow, "the top tier glows")
			for i, tier in BaseDecor.CrestTiers do
				expect.equal(tier.Rebirths, BaseDecor.ResonatorTiers[i].Rebirths, `crest tier {i} follows the Resonator's milestone`)
			end
			expect.equal(BaseDecor.stageFor(1), 1, "Paper Charm: stage 1")
			expect.equal(BaseDecor.stageFor(5), 2, "Bronze: stage 2")
			expect.equal(BaseDecor.stageFor(12), 3, "Eternal: stage 3")
		end,
	},
	{
		Name = "interior layout: pads on two lanes around the pool, corners and spawn clear of each other",
		Run = function()
			-- Every pad sits on its row's lane, clear of its pedestal and of the pool.
			local padR = plots.PadSize / 2
			for slot, offset in plots.PedestalOffsets do
				local padX = (if offset[1] < 0 then -1 else 1) * plots.PadX
				expect.truthy(padR <= plots.LaneWidth / 2, `pad {slot} fits its lane`)
				expect.truthy(math.abs(offset[1]) - 2.75 > math.abs(padX) + padR, `pad {slot} clear of its pedestal`)
				expect.truthy(math.abs(padX) - plots.LaneWidth / 2 >= plots.PoolHalfWidth, `lane {slot} clear of the pool`)
				expect.truthy(offset[2] > plots.LaneFrontZ and offset[2] < plots.LaneBackZ, `pad {slot} between the lane ends`)
			end
			local spots = {
				circle(plots.ShowcaseOffset, 8, "Showcase"),
				circle(plots.SealShrineOffset, 5.5, "Seal Shrine"),
				circle(plots.AltarOffset, 9.5, "Great Altar"),
				circle(plots.GardenOffset, 9, "Garden"),
				circle(plots.ResonatorOffset, 4, "Resonator"),
				circle(plots.SpawnOffset, 3, "Spawn"),
			}
			for slot, offset in plots.PedestalOffsets do
				table.insert(spots, circle(offset, 3.75, `Pedestal {slot}`))
				table.insert(spots, circle({ (if offset[1] < 0 then -1 else 1) * plots.PadX, offset[2] }, padR, `Pad {slot}`))
			end
			for i, a in spots do
				expect.truthy(math.abs(a.X) + a.R <= half - 1 and math.abs(a.Z) + a.R <= half - 1, `{a.Name} inside the walls`)
				for j = i + 1, #spots do
					local b = spots[j]
					do

						local d = math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
						expect.truthy(d >= a.R + b.R, `{a.Name} overlaps {b.Name} ({d})`)
					end
				end
			end
			-- Front corners sit on the street side, back corners on the far side.
			expect.truthy(plots.ShowcaseOffset[2] < 0 and plots.SealShrineOffset[2] < 0, "showcase and seal shrine face the street")
			expect.truthy(plots.AltarOffset[2] > 0 and plots.GardenOffset[2] > 0, "altar and garden at the back")
		end,
	},
	{
		Name = "resonator monument tier climbs with rebirths and never skips",
		Run = function()
			local tiers = BaseDecor.ResonatorTiers
			expect.equal(tiers[1].Rebirths, 0, "tier 1 needs nothing")
			for index = 2, #tiers do
				expect.truthy(tiers[index].Rebirths > tiers[index - 1].Rebirths, "thresholds rise")
			end
			expect.equal(BaseDecor.resonatorTierFor(0), 1, "fresh player: tier 1")
			expect.equal(BaseDecor.resonatorTierFor(1), 2, "first rebirth: tier 2")
			expect.equal(BaseDecor.resonatorTierFor(4), 3, "between thresholds keeps the lower tier")
			expect.equal(BaseDecor.resonatorTierFor(999), #tiers, "caps at the top tier")
		end,
	},
	{
		Name = "altar picks: a held pick shows, a lost one falls back to best; options are unique, best first",
		Run = function()
			local tierOf = function(id: string): number
				return if id == "M" then 6 elseif id == "L" then 5 else 1
			end
			local items = {
				{ Uid = 1, Id = "L" },
				{ Uid = 2, Id = "L" },
				{ Uid = 3, Id = "M", Mutation = "Golden" },
				{ Uid = 4, Id = "C", Size = "Huge" },
			}
			expect.equal(BaseDecor.altarChoice(items, "", tierOf).Uid, 4, "best: the Huge")
			expect.equal(BaseDecor.altarChoice(items, "M||Golden", tierOf).Uid, 3, "the pick")
			expect.equal(BaseDecor.altarChoice(items, "X||", tierOf).Uid, 4, "a pick no longer held: best")
			local options = BaseDecor.altarOptions(items, tierOf, 10)
			expect.equal(#options, 3, "two L copies are one choice")
			expect.equal(options[1].Id, "C", "sized first")
			expect.equal(options[2].Id, "M", "then rarer")
			expect.equal(#BaseDecor.altarOptions(items, tierOf, 2), 2, "capped")
		end,
	},
}
