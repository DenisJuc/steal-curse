-- Beginner's luck (Dec 19): a new player's first Rare+ by roll Config.BeginnerLuck.ByRoll, once.

local BeginnerLuck = require("../../src/shared/BeginnerLuck")
local Config = require("../../src/shared/Config")
local RarityConfig = require("../../src/shared/RarityConfig")
local expect = require("../lib/expect")

local BY = Config.BeginnerLuck.ByRoll

return {
	{
		Name = "beginner luck: no Rare+ in the first rolls lifts roll ByRoll, and only that one",
		Run = function()
			local state = { Rolls = 0, Done = false }
			for roll = 1, BY - 1 do
				expect.equal(BeginnerLuck.step(state, false, BY), false, `roll {roll} stays as rolled`)
			end
			expect.equal(BeginnerLuck.step(state, false, BY), true, "roll ByRoll is lifted")
			expect.equal(state.Done, true, "once per account")
			for _ = 1, 100 do
				expect.equal(BeginnerLuck.step(state, false, BY), false, "normal odds after")
			end
		end,
	},
	{
		Name = "beginner luck: a natural Rare+ first ends it with nothing forced",
		Run = function()
			local state = { Rolls = 0, Done = false }
			expect.equal(BeginnerLuck.step(state, false, BY), false, "first roll plain")
			expect.equal(BeginnerLuck.step(state, true, BY), false, "a natural Rare is never replaced")
			expect.equal(state.Done, true, "done after the natural Rare")
			expect.equal(state.Rolls, 2, "counted")
		end,
	},
	{
		Name = "beginner luck: config is on, the floor is a real tier, and the guarantee comes within about a minute",
		Run = function()
			expect.equal(Config.BeginnerLuck.Enabled, true, "on at launch")
			local found = false
			for _, tier in RarityConfig.Tiers or RarityConfig do
				if type(tier) == "table" and tier.Id == Config.BeginnerLuck.FloorTier then
					found = true
				end
			end
			expect.truthy(found, "floor tier exists")
			expect.truthy(BY * Config.Scan.BaseIntervalSeconds <= 60, "by roll ByRoll at the base scan is a minute or less")
		end,
	},
}
