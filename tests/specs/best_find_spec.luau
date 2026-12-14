-- Best Find (hub board and plinth): a find's whole chance counts its size and mutation.

local BestFind = require("../../src/shared/BestFind")
local expect = require("../lib/expect")

local odds: BestFind.Odds = {
	OneIn = function(relicId)
		return if relicId == "Mythic" then 1e7 elseif relicId == "Legendary" then 25000 else 0
	end,
	SizeChance = function(_relicId, size)
		return if size == "Huge" then 0.01 elseif size == "Titanic" then 0.001 elseif size == "Normal" then 0.989 else nil
	end,
	MutationChance = function(_relicId, mutation)
		return if mutation == "Divine" then 0.002 elseif mutation == "Golden" then 0.05 else nil
	end,
}

return {
	{
		Name = "a Huge Divine Legendary beats a plain Mythic",
		Run = function()
			local best = BestFind.best({
				Discovered = { Mythic = true, Legendary = true },
				Sizes = { Legendary = { Huge = true } },
				Variants = { Legendary = { Huge = { Divine = true }, Normal = { Golden = true } } },
			}, odds) :: BestFind.Find
			expect.equal(best.RelicId, "Legendary")
			expect.equal(best.Size, "Huge")
			expect.equal(best.Mutation, "Divine")
			expect.near(best.OneIn, 25000 / 0.01 / 0.002, 1, "whole chance")
			expect.equal(BestFind.title("Cleavers", best.Size, "Divine"), "Huge Divine Cleavers")
		end,
	},
	{
		Name = "plain finds count the relic only, exclusive mutations add nothing",
		Run = function()
			local best = BestFind.best({
				Discovered = { Mythic = true },
				Variants = { Mythic = { Normal = { Moonlit = true } } },
			}, odds) :: BestFind.Find
			-- The Moonlit page is a Normal-size find: its size counts, its mutation doesn't.
			expect.near(best.OneIn, 1e7 / 0.989, 1, "exclusive adds nothing")
			expect.equal(BestFind.best({ Discovered = { Mythic = true } }, odds).OneIn, 1e7)
			-- A Normal-size mutated find counts the Normal chance too.
			expect.near(BestFind.oneIn("Legendary", "Normal", "Divine", odds), 25000 / 0.989 / 0.002, 1, "normal size")
			expect.equal(BestFind.best({ Discovered = {} }, odds), nil)
		end,
	},
	{
		Name = "board scores keep the order and fit an int64, the saved find round-trips",
		Run = function()
			expect.truthy(BestFind.encode(1e22) > BestFind.encode(1e21), "order")
			expect.truthy(BestFind.encode(1e30) < 2 ^ 53, "fits")
			expect.near(BestFind.decode(BestFind.encode(2.49e7)) / 2.49e7, 1, 1e-5, "round trip")
			local relicId, size, mutation = BestFind.unpack(BestFind.pack({ RelicId = "A", Size = "Huge", OneIn = 5 }))
			expect.equal(relicId, "A")
			expect.equal(size, "Huge")
			expect.equal(mutation, nil)
		end,
	},
}
