-- Collection goals (HUD): steps read from the Codex save, advance on their own, closest shown first.

local CollectionGoals = require("../../src/shared/CollectionGoals")
local Config = require("../../src/shared/Config")
local RelicConfig = require("../../src/shared/RelicConfig")
local expect = require("../lib/expect")

local relics = {
	{ Id = "A", Tier = "Legendary" },
	{ Id = "B", Tier = "Legendary" },
	{ Id = "M1", Tier = "Mythic" },
	{ Id = "M2", Tier = "Mythic" },
	{ Id = "M3", Tier = "Mythic" },
}
local options: CollectionGoals.Options = {
	Shown = 2,
	Tracks = {
		{ Id = "Huges", Kind = "SizeUnique", Size = "Huge", Steps = { 1, 2, 9 }, Text = "Find {goal} different Huge relics" },
		{ Id = "Mythics", Kind = "TierUnique", Tier = "Mythic", Steps = { 2, 5 }, Text = "Find {goal} of the {total} Mythics" },
		{ Id = "HugeTiers", Kind = "SizeTier", Size = "Huge", Tiers = { "Legendary", "Mythic" }, Text = "Find a Huge {tier}" },
		{ Id = "MutatedTiers", Kind = "MutatedTier", Tiers = { "Legendary", "Mythic" }, Text = "Find a mutated {tier}" },
	},
}

return {
	{
		Name = "steps advance from the Codex save, several at once, and stop at the first missing one",
		Run = function()
			local saved = {
				Discovered = { A = 1, M1 = 1, M2 = 1 },
				CodexSizes = { A = { Huge = 1 }, B = { Huge = 1 }, M1 = { Titanic = 1 } },
				CodexMutations = { M1 = { Divine = 1 } },
			}
			local done, finished = CollectionGoals.advance(options, saved, relics, {})
			expect.equal(done.Huges, 2, "two Huges: steps 1 and 2")
			expect.equal(done.Mythics, 1, "2 of 3 Mythics")
			expect.equal(done.HugeTiers, 1, "Huge Legendary, no Huge Mythic (a Titanic is not a Huge)")
			expect.equal(done.MutatedTiers, 0, "no mutated Legendary yet, so the Mythic step waits")
			expect.equal(#finished, 4, "four steps finished")
			-- Nothing new: nothing finishes again.
			local again, none = CollectionGoals.advance(options, saved, relics, done)
			expect.equal(#none, 0, "no repeats")
			expect.equal(again.Huges, 2)
		end,
	},
	{
		Name = "goals cap at what exists and the closest ones are shown first",
		Run = function()
			local saved = { Discovered = { M1 = 1, M2 = 1 }, CodexSizes = {}, CodexMutations = {} }
			local have, goal, text = CollectionGoals.measure(options.Tracks[2], 2, saved, relics)
			expect.equal(goal, 3, "5 Mythics capped at the 3 there are")
			expect.equal(have, 2)
			expect.equal(text, "Find 3 of the 3 Mythics")
			local shown = CollectionGoals.shown(options, saved, relics, { Mythics = 1 })
			expect.equal(#shown, 2, "Shown = 2")
			expect.equal(shown[1].TrackId, "Mythics", "2/3 is closest")
			expect.equal(shown[2].TrackId, "Huges", "ties keep config order")
			local all = CollectionGoals.shown(options, saved, relics, { Huges = 3, Mythics = 2, HugeTiers = 2, MutatedTiers = 2 })
			expect.equal(#all, 0, "every track finished")
		end,
	},
	{
		Name = "the real tracks: every step is reachable and ladders only climb",
		Run = function()
			local tiers = {}
			for _, relic in RelicConfig.Relics do
				tiers[relic.Tier] = (tiers[relic.Tier] or 0) + 1
			end
			for _, track in Config.CollectionGoals.Tracks do
				expect.truthy(CollectionGoals.stepCount(track) > 0, `{track.Id} has steps`)
				if track.Steps then
					for i = 2, #track.Steps do
						expect.truthy(track.Steps[i] > track.Steps[i - 1], `{track.Id} climbs`)
					end
				end
				if track.Kind == "TierUnique" then
					expect.equal(track.Steps[#track.Steps], tiers[track.Tier], `{track.Id} ends at the whole tier`)
				end
				for _, tier in track.Tiers or {} do
					expect.truthy(tiers[tier] ~= nil, `{track.Id}: {tier} exists`)
				end
			end
		end,
	},
}
