-- The free first upgrade: who gets it, and how long the best relics place themselves.

local BalanceTrials = require("../../src/shared/BalanceTrials")
local Config = require("../../src/shared/Config")
local DataTemplate = require("../../src/server/Data/DataTemplate")
local FirstUpgrade = require("../../src/shared/FirstUpgrade")
local SkillConfig = require("../../src/shared/SkillConfig")
local expect = require("../lib/expect")

local function fakePlayer(attributes: { [string]: any }): any
	return {
		GetAttribute = function(_, name: string)
			return attributes[name]
		end,
	}
end

return {
	{
		Name = "a new save earns the gift with the third roll",
		Run = function()
			local ranks = DataTemplate.Template.Skills
			expect.equal(FirstUpgrade.state(0, 0, ranks), "Soon", "state")
			expect.equal(FirstUpgrade.state(FirstUpgrade.Rolls - 1, 0, ranks), "Soon", "state")
			expect.equal(FirstUpgrade.state(FirstUpgrade.Rolls, 0, ranks), "Ready", "state")
			expect.equal(FirstUpgrade.state(500, 0, ranks), "Ready", "a returning player who never bought still gets it")
		end,
	},
	{
		Name = "any skill rank or a Rebirth ends it for good",
		Run = function()
			for _, node in SkillConfig.Nodes do
				expect.equal(FirstUpgrade.state(10, 0, { [node.Id] = 1 }), "Done", node.Id)
			end
			-- A Rebirth sets every rank back to 0: the gift must not come back.
			expect.equal(FirstUpgrade.state(500, 1, DataTemplate.Template.Skills), "Done", "state")
			expect.equal(FirstUpgrade.state(0, 1, {}), "Done", "state")
		end,
	},
	{
		Name = "the gift is a real skill a new player may own",
		Run = function()
			expect.equal(SkillConfig.ById[FirstUpgrade.NodeId] ~= nil, true, "holds")
			expect.equal(SkillConfig.unlocked(FirstUpgrade.NodeId, DataTemplate.Template.Skills), true, "holds")
			expect.equal(BalanceTrials.skillNodeEnabled(FirstUpgrade.NodeId), true, "holds")
			expect.equal(BalanceTrials.skillMaxRank(FirstUpgrade.NodeId, 0) >= 1, true, "holds")
		end,
	},
	{
		Name = "it comes no earlier than the beginner's-luck Rare",
		Run = function()
			expect.equal(FirstUpgrade.Rolls >= Config.BeginnerLuck.ByRoll, true, "the Rare should be on a pedestal by then")
		end,
	},
	{
		Name = "best relics place themselves only on the starting board",
		Run = function()
			local start = DataTemplate.Template.Pedestals
			expect.equal(#start, FirstUpgrade.StartingPedestals, "state")
			expect.equal(FirstUpgrade.autoPlaces("Soon", start), true, "holds")
			expect.equal(FirstUpgrade.autoPlaces("Ready", start), true, "holds")
			expect.equal(FirstUpgrade.autoPlaces("Done", start), false, "after the gift it is the pass's perk again")
			expect.equal(FirstUpgrade.autoPlaces("Ready", { { Level = 1 }, { Level = 2 }, { Level = 1 } }), false, "upgraded board")
			expect.equal(FirstUpgrade.autoPlaces("Ready", { { Level = 1 }, { Level = 1 }, { Level = 1 }, { Level = 1 } }), false, "added pedestal")
		end,
	},
	{
		Name = "the client reads the same state from the attributes",
		Run = function()
			expect.equal(FirstUpgrade.ofPlayer(fakePlayer({})), nil, "nothing loaded yet")
			expect.equal(FirstUpgrade.ofPlayer(fakePlayer({ TotalScans = 5 })), nil, "ranks not loaded yet")
			expect.equal(FirstUpgrade.ofPlayer(fakePlayer({ TotalScans = 2, Skill_CoreLuck = 0 })), "Soon", "state")
			expect.equal(FirstUpgrade.ofPlayer(fakePlayer({ TotalScans = 3, Skill_CoreLuck = 0 })), "Ready", "state")
			expect.equal(FirstUpgrade.ofPlayer(fakePlayer({ TotalScans = 3, Skill_CoreLuck = 1 })), "Done", "state")
			expect.equal(FirstUpgrade.ofPlayer(fakePlayer({ TotalScans = 9, Skill_CoreLuck = 0, Skill_ScanSpeed = 1 })), "Done", "state")
			expect.equal(FirstUpgrade.ofPlayer(fakePlayer({ TotalScans = 9, Skill_CoreLuck = 0, Rebirths = 2 })), "Done", "state")
			expect.equal(FirstUpgrade.rankSum(fakePlayer({ Skill_CoreLuck = 1, Skill_ScanSpeed = 2 })), 3, "state")
		end,
	},
}
