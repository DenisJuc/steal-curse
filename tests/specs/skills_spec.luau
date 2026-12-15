-- Skill tree (GDD 6.6): every node, its cost curve, rank-0 effects and validated bulk buying.

local Config = require("../../src/shared/Config")
local DataTemplate = require("../../src/server/Data/DataTemplate")
local Formulas = require("../../src/shared/Formulas")
local MutationConfig = require("../../src/shared/MutationConfig")
local SkillConfig = require("../../src/shared/SkillConfig")
local expect = require("../lib/expect")

local nodes = SkillConfig.ById

return {
	{
		Name = "every node has a branch, a cost for each rank, and a saved rank in the data template",
		Run = function()
			local branches = {}
			for _, branch in SkillConfig.Branches do
				branches[branch.Id] = true
			end
			local count = 0
			for _, node in SkillConfig.Nodes do
				count += 1
				expect.truthy(branches[node.Branch], `{node.Id} has an unknown branch`)
				expect.truthy(node.MaxRank >= 1, `{node.Id} max rank`)
				for rank = 0, node.MaxRank - 1 do
					local cost = SkillConfig.cost(node, rank)
					expect.truthy(cost and cost > 0, `{node.Id} rank {rank} has no cost`)
				end
				expect.equal(SkillConfig.cost(node, node.MaxRank), nil, `{node.Id} maxed cost`)
				expect.equal(DataTemplate.Template.Skills[node.Id], 0, `{node.Id} missing from DataTemplate.Skills`)
			end
			for id in DataTemplate.Template.Skills do
				expect.truthy(nodes[id], `DataTemplate.Skills.{id} is not a skill node`)
			end
			expect.equal(count, 16, "GDD 6.6 nodes + Swift Step + Studio PedestalMastery + v0.1 Huge/Titanic/Kindred + Dec 14 Haven/Lure, minus Frequency Focus (Dec 8)")
			expect.truthy(nodes.PedestalMastery ~= nil, "PedestalMastery node exists")
			expect.equal(nodes.PedestalMastery.MaxRank, 5, "PedestalMastery max")
		end,
	},
	{
		Name = "cost curves follow the GDD",
		Run = function()
			expect.equal(nodes.CoreLuck.MaxRank, Config.Luck.CoreLuckMaxRank, "Core Luck max rank")
			for rank = 0, nodes.CoreLuck.MaxRank - 1 do
				-- Ranks past 18 have fixed prices (SkillConfig.CoreLuckCosts, Dec 7 economy step 3).
				local fixed = SkillConfig.CoreLuckCosts[rank + 1]
				expect.equal(SkillConfig.cost(nodes.CoreLuck, rank), fixed or Formulas.coreLuckCost(rank), `Core Luck rank {rank}`)
			end
			for rank = 19, SkillConfig.CoreLuckCaps[#SkillConfig.CoreLuckCaps] do
				expect.truthy(SkillConfig.CoreLuckCosts[rank] ~= nil, `Core Luck rank {rank} has a fixed price`)
			end
			-- Listed prices x CostScale (Dec 5), x RebirthGrowth more per Rebirth.
			local k = SkillConfig.CostScale
			-- Ranks 3-5 wait for Rebirths and have fixed prices (Dec 11).
			local merchant = { 2000, 5000 }
			for rank, cost in merchant do
				expect.equal(SkillConfig.cost(nodes.SpiritMerchant, rank - 1), cost * k, `Spirit Merchant rank {rank}`)
			end
			for rank = 3, 5 do
				expect.equal(
					SkillConfig.cost(nodes.SpiritMerchant, rank - 1),
					math.ceil((nodes.SpiritMerchant.RankCosts :: any)[rank]),
					`Spirit Merchant rank {rank} fixed`
				)
			end
			expect.truthy(nodes.FrequencyFocus == nil, "Frequency Focus was removed (Dec 8)")
			expect.equal(SkillConfig.cost(nodes.ScanSpeed, 0), 250 * k, "Scan Speed first rank")
			expect.equal(SkillConfig.cost(nodes.EnergyConduction, 0), 500 * k, "Energy Conduction first rank")
			expect.equal(SkillConfig.cost(nodes.PedestalMastery, 0), 180000 * k, "Pedestal Mastery first rank")
			expect.equal(SkillConfig.cost(nodes.SpiritReservoir, 0), 1000000 * k, "Spirit Reservoir rank 1")
			expect.equal(SkillConfig.cost(nodes.SpiritReservoir, 1), 50000000 * k, "Spirit Reservoir rank 2")
			expect.equal(SkillConfig.cost(nodes.ScanSpeed, 0, nil, 2), math.ceil(250 * k * SkillConfig.RebirthGrowth ^ 2), "2 Rebirths")
			expect.equal(SkillConfig.cost(nodes.CoreLuck, 0, nil, 3), 100, "Core Luck ignores Rebirths")
			expect.equal(SkillConfig.cost(nodes.MutationResonance, 0, nil, 3), 250000, "Mutation Resonance unscaled")
			expect.equal(SkillConfig.cost(nodes.CoreLuck, 0), 100, "Core Luck first rank")
			expect.equal(SkillConfig.cost(nodes.CoreLuck, 10), math.ceil(100 * 1.6 ^ 10 - 1e-9), "Core Luck rank 11")
			-- Costs never go down from one rank to the next.
			for _, node in SkillConfig.Nodes do
				for rank = 1, node.MaxRank - 1 do
					local previous = SkillConfig.cost(node, rank - 1) :: number
					expect.truthy((SkillConfig.cost(node, rank) :: number) >= previous, `{node.Id} cost drops at {rank}`)
				end
			end
		end,
	},
	{
		Name = "rank 0 effects equal the base game values, max ranks match their systems",
		Run = function()
			expect.equal(SkillConfig.scanInterval(0), Config.Scan.BaseIntervalSeconds, "scan interval")
			expect.near(SkillConfig.scanInterval(nodes.ScanSpeed.MaxRank), Config.Luck.FastestScanSeconds, 1e-9, "fastest scan")
			expect.equal(SkillConfig.sightRange(0), Config.SpiritSight.RevealRange, "reveal range")
			expect.equal(SkillConfig.pulseCooldown(0), Config.SpiritSight.PulseCooldownSeconds, "pulse cooldown")
			expect.equal(SkillConfig.holdSeconds(0), Config.Bind.HoldSeconds, "hold to bind")
			expect.equal(SkillConfig.offlineCapSeconds(0), Config.Offline.CapSeconds, "offline cap")
			expect.equal(SkillConfig.offlineCapSeconds(2), 4 * 3600, "offline cap at max")
			expect.equal(SkillConfig.incomeBonus(0), 0, "income bonus")
			expect.equal(SkillConfig.sellBonus(0), 0, "sell bonus")
			expect.equal(SkillConfig.harvestMultiplier(0), 1, "harvest")
			expect.equal(SkillConfig.walkSpeed(0), Config.World.WalkSpeed, "walk speed")
			expect.near(SkillConfig.walkSpeed(nodes.SwiftStep.MaxRank), 56, 1e-9, "Swift Step max")
			expect.equal(nodes.MutationResonance.MaxRank, MutationConfig.MaxRank, "mutation ranks")
			expect.near(SkillConfig.incomeBonus(nodes.EnergyConduction.MaxRank), 1.20, 1e-9, "Energy Conduction max (60 ranks)")
			expect.near(SkillConfig.sellBonus(nodes.SpiritMerchant.MaxRank), 0.50, 1e-9, "Spirit Merchant max")
			expect.equal(SkillConfig.signalMax(0), Config.Signals.MaxCount, "spirits at once")
			expect.equal(SkillConfig.signalRegenSeconds(0), Config.Signals.RegenSeconds, "spirit regen")
			-- Dec 14 Spirit Haven / Lure: kept modest (GPT 6.2 sizing): 8 spirits, 90 s at most.
			expect.equal(SkillConfig.signalMax(nodes.SpiritHaven.MaxRank), 8, "Spirit Haven max")
			expect.equal(SkillConfig.signalRegenSeconds(nodes.SpiritLure.MaxRank), 90, "Spirit Lure max")
			for rank = 1, nodes.SpiritLure.MaxRank do
				expect.truthy(SkillConfig.signalRegenSeconds(rank) < SkillConfig.signalRegenSeconds(rank - 1), `lure rank {rank}`)
			end
		end,
	},
	{
		Name = "effects improve every rank and stay positive at max",
		Run = function()
			for rank = 1, nodes.ScanSpeed.MaxRank do
				expect.truthy(SkillConfig.scanInterval(rank) < SkillConfig.scanInterval(rank - 1), `scan rank {rank}`)
			end
			expect.truthy(SkillConfig.pulseCooldown(nodes.SpiritSight.MaxRank) > 0, "pulse cooldown stays positive")
			expect.truthy(SkillConfig.holdSeconds(nodes.BindingEfficiency.MaxRank) >= Config.Bind.DebugMinHoldSeconds, "hold")
			expect.truthy(SkillConfig.sightRange(nodes.SpiritSight.MaxRank) > SkillConfig.sightRange(0), "sight range")
			for rank = 1, nodes.SwiftStep.MaxRank do
				expect.truthy(SkillConfig.walkSpeed(rank) > SkillConfig.walkSpeed(rank - 1), `walk speed rank {rank}`)
			end
			-- Resonant Harvest raises bonus finds by whole relics (rounded up).
			local base = Formulas.bonusRolls(Config.Scan.BaseIntervalSeconds, Config.Signals.RegenSeconds, Config.Hunt)
			local boosted = math.ceil(base * SkillConfig.harvestMultiplier(nodes.ResonantHarvest.MaxRank) - 1e-9)
			expect.truthy(boosted > base, "harvest adds bonus finds")
		end,
	},
	{
		Name = "bulk buy checks every intermediate cost and never overshoots",
		Run = function()
			local node = nodes.CoreLuck
			local three = 0
			for rank = 0, 2 do
				three += SkillConfig.cost(node, rank) :: number
			end
			local ranks, total = SkillConfig.affordable(node, 0, three, 10)
			expect.equal(ranks, 3, "exact budget buys three")
			expect.equal(total, three, "total spent")
			ranks = SkillConfig.affordable(node, 0, three - 1, 10)
			expect.equal(ranks, 2, "one CE short buys two")
			ranks = SkillConfig.affordable(node, 0, math.huge, 10)
			expect.equal(ranks, 10, "limit respected")
			ranks = SkillConfig.affordable(node, 95, math.huge, node.MaxRank)
			expect.equal(ranks, 5, "stops at max rank")
			ranks, total = SkillConfig.affordable(node, node.MaxRank, math.huge, 10)
			expect.equal(ranks, 0, "maxed buys nothing")
			expect.equal(total, 0, "maxed spends nothing")
			ranks = SkillConfig.affordable(nodes.SpiritReservoir, 0, (1000000 + 49999999) * SkillConfig.CostScale, 2)
			expect.equal(ranks, 1, "no partial purchase")
		end,
	},
	{
		Name = "tree paths: roots open, children need their parent, owned nodes stay open; every node has a place",
		Run = function()
			expect.truthy(SkillConfig.unlocked("CoreLuck", {}), "root open")
			expect.truthy(not SkillConfig.unlocked("ScanSpeed", {}), "child locked")
			expect.truthy(SkillConfig.unlocked("ScanSpeed", { CoreLuck = 1 }), "child open after parent")
			expect.truthy(SkillConfig.unlocked("ScanSpeed", { ScanSpeed = 3 }), "old save keeps an owned node")
			local seen = {}
			for _, node in SkillConfig.Nodes do
				if node.Requires then
					expect.truthy(nodes[node.Requires], `{node.Id} requires an unknown node`)
					expect.equal(nodes[node.Requires].Branch, node.Branch, `{node.Id} requires a node in another branch`)
				end
				local key = `{node.Branch}:{node.Pos[1]}:{node.Pos[2]}`
				expect.truthy(not seen[key], `{node.Id} shares a tree cell`)
				seen[key] = true
			end
			-- Step 7: compounding size chance (x1.25 / x1.3 a rank).
			expect.near(SkillConfig.hugeChanceMult(15), 1.25 ^ 15, 1e-9, "Huge Attunement max")
			expect.near(SkillConfig.titanicChanceMult(12), 1.3 ^ 12, 1e-9, "Titanic Attunement max")
			expect.equal(SkillConfig.hugeChanceMult(0), 1, "no Huge bonus at rank 0")
			expect.near(SkillConfig.kindredBonus(4), 0.04, 1e-9, "Kindred max")
			expect.equal(nodes.Kindred.MaxRank, 4, "Kindred has 4 ranks")
		end,
	},
	{
		Name = "Core Luck cap rises with Rebirths; late Energy and attunement ranks wait for Rebirths",
		Run = function()
			local BalanceTrials = require("../../src/shared/BalanceTrials")
			expect.equal(SkillConfig.coreLuckCap(0), 18, "18 before the first Rebirth")
			expect.equal(SkillConfig.coreLuckCap(1), 25, "25 after it")
			expect.equal(SkillConfig.coreLuckCap(6), 40, "+3 a Rebirth to R6")
			expect.equal(SkillConfig.coreLuckCap(16), 60, "rank 60 at R16")
			-- Dec 15 (Denis: "slow it down"): +1 every 2 Rebirths after R16, rank 68 at R31.
			expect.equal(SkillConfig.coreLuckCap(17), 61, "rank 61 at R17")
			expect.equal(SkillConfig.coreLuckCap(18), 61, "R18 adds nothing")
			expect.equal(SkillConfig.coreLuckCap(24), 64, "rank 64 at R24")
			expect.equal(SkillConfig.coreLuckCap(31), 68, "rank 68 at R31")
			expect.equal(SkillConfig.coreLuckCap(99), 68, "never past the table")
			for r = 1, 16 do
				expect.truthy(SkillConfig.coreLuckCap(r) > SkillConfig.coreLuckCap(r - 1), `Rebirth {r} raises the cap`)
			end
			for r = 17, 31 do
				expect.equal(SkillConfig.coreLuckCap(r), 60 + math.ceil((r - 16) / 2), `cap at R{r}`)
			end
			local titanic = nodes.TitanicAttunement
			expect.equal(SkillConfig.rankCap(titanic, 0), 0, "Titanic waits for R3")
			expect.equal(SkillConfig.rankCap(titanic, 3), 1, "rank 1 at R3")
			expect.equal(SkillConfig.rankCap(titanic, 6), 3, "rank 3 at R6")
			expect.equal(SkillConfig.rankCap(titanic, 27), 12, "all 12 at R27")
			expect.equal(SkillConfig.rankCap(nodes.HugeAttunement, 0), 3, "Huge ranks 1-3 any time")
			expect.equal(SkillConfig.rankCap(nodes.HugeAttunement, 5), 8, "Huge rank 8 at R5")
			expect.equal(SkillConfig.rankCap(nodes.HugeAttunement, 19), 15, "all 15 at R19")
			expect.equal(SkillConfig.rankCap(nodes.EnergyConduction, 0), 12, "Energy 1-12 any time (Dec 11)")
			expect.equal(SkillConfig.rankCap(nodes.EnergyConduction, 1), 14, "two more at R1")
			expect.equal(SkillConfig.rankCap(nodes.EnergyConduction, 4), 20, "Energy stops at 20 before R5")
			expect.equal(SkillConfig.rankCap(nodes.EnergyConduction, 5), 22, "two more at R5")
			expect.equal(SkillConfig.rankCap(nodes.EnergyConduction, 14), 40, "40 at R14")
			expect.equal(SkillConfig.rankCap(nodes.EnergyConduction, 34), 60, "60 at R34")
			expect.equal(BalanceTrials.skillMaxRank("TitanicAttunement", 7), 3, "skillMaxRank honours the gate")
			expect.equal(SkillConfig.rankCap(nodes.ScanSpeed, 0), nodes.ScanSpeed.MaxRank, "ungated node")
			expect.equal(SkillConfig.RebirthGrowth, 1, "prices no longer grow per Rebirth")
		end,
	},
	{
		Name = "Dec 11: Binding Arts and Sanctuary open across Rebirths; gated ranks always cost more",
		Run = function()
			local function maxedAt(id: string): number
				for r = 0, 40 do
					if SkillConfig.rankCap(nodes[id], r) >= nodes[id].MaxRank then
						return r
					end
				end
				return math.huge
			end
			local binding = 0
			for _, node in SkillConfig.Nodes do
				if node.Branch == "BindingArts" then
					binding = math.max(binding, maxedAt(node.Id))
				end
			end
			expect.equal(binding, 7, "Binding Arts is complete at Rebirth 7")
			for _, id in { "SpiritMerchant", "SpiritReservoir", "Kindred", "PedestalMastery" } do
				expect.truthy(maxedAt(id) >= 2 and maxedAt(id) <= 3, `{id} completes at Rebirth 2-3`)
			end
			-- Every rank costs more than the one before it.
			for _, node in SkillConfig.Nodes do
				if node.Id ~= "CoreLuck" then
					local prev = 0
					for rank = 0, node.MaxRank - 1 do
						local cost = SkillConfig.cost(node, rank) or 0
						expect.truthy(cost > prev, `{node.Id} rank {rank + 1} costs more than rank {rank}`)
						prev = cost
					end
				end
			end
			-- Binding Arts as a whole is a long goal now (was ~6.5M CE, maxed at Rebirth 2).
			local total = 0
			for _, node in SkillConfig.Nodes do
				if node.Branch == "BindingArts" then
					for rank = 0, node.MaxRank - 1 do
						total += SkillConfig.cost(node, rank) or 0
					end
				end
			end
			expect.truthy(total > 1e11, `Binding Arts costs {total} in all`)
		end,
	},
}
