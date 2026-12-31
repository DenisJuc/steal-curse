-- Skill tree (GDD 6.6): three branches plus the Mutation Resonance node, all bought with CE (no
-- skill points). Pure data + math so the server, the menu and Lune tests share every number.
-- Cost of a node = CE to go from rank n to n + 1: Costs[n + 1] when listed, otherwise
-- ceil(CostBase x CostGrowth^n). Effects at rank 0 equal the game's base values (Config), which a
-- Lune test checks.

local SkillConfig = {}

export type Node = {
	Id: string,
	Branch: string,
	Name: string,
	MaxRank: number,
	Costs: { number }?,
	CostBase: number?,
	CostGrowth: number?,
	-- What it does for the player, in one sentence (the "i" on its card in the Upgrades menu).
	Summary: string,
	-- Column 1-3 and row of the node in its branch's old tree (the cards don't use it).
	Pos: { number },
	-- The node above it on the path: it unlocks once that node has rank 1 (nil = branch root).
	Requires: string?,
	-- IconAssets key drawn on the node, and an optional letter badge over it.
	Icon: string,
	Badge: string?,
	-- Rank n needs at least RankRebirths[n] Rebirths (ranks not listed: none).
	RankRebirths: { [number]: number }?,
	-- Absolute CE price of rank n (no CostScale), for late Rebirth-gated ranks (economy step 7,
	-- fitted by tests/economyTune7). Ranks not listed use Costs or CostBase x CostGrowth^rank.
	RankCosts: { [number]: number }?,
}

-- The tabs of the Upgrades menu. Dec 30 (Denis approved with the card menu): every upgrade and tab has
-- a plain name that says what it does ("Income", was "Energy Conduction"); ids stay, saves use them.
SkillConfig.Branches = {
	{ Id = "Resonance", Name = "Luck", Blurb = "Luck, scan speed, mutations and sizes" },
	{ Id = "Sanctuary", Name = "Income", Blurb = "Shrine income, selling and offline time" },
	{ Id = "BindingArts", Name = "Hunting", Blurb = "Spirit Sight, sealing, bonus finds, more spirits and walk speed" },
}

SkillConfig.Nodes = {
	{
		Id = "CoreLuck",
		Pos = { 2, 1 },
		Icon = "Luck",
		Branch = "Resonance",
		Name = "Luck",
		MaxRank = 100,
		-- Costs grow faster than luck (x10 luck costs about x100 CE), so luck can't run away.
		CostBase = 100,
		CostGrowth = 1.6,
		-- Live luck is 10^(rank / 12) (BalanceTrials LuckDivisor 12): about x1.21 a rank.
		Summary = "Find rarer relics on every roll.",
	},
	{
		Id = "ScanSpeed",
		Pos = { 1, 2 },
		Requires = "CoreLuck",
		Icon = "Clock",
		Branch = "Resonance",
		Name = "Scan Speed",
		MaxRank = 12,
		CostBase = 250,
		CostGrowth = 2.2,
		Summary = "Roll faster: less waiting between two rolls.",
	},
	-- Frequency Focus (family pull) was removed Dec 8: no menu picks a Signal Frequency any more, so
	-- it did nothing. Mutation Resonance took its place next to Core Luck.
	{
		Id = "MutationResonance",
		Pos = { 3, 2 },
		Requires = "CoreLuck",
		Icon = "AuraPurple",
		Branch = "Resonance",
		Name = "Mutations",
		MaxRank = 5,
		-- GDD 6.6: "set via balance config". Rank 1 around the first Rebirth, rank 5 late.
		Costs = { 250000, 5000000, 100000000, 2000000000, 40000000000 },
		Summary = "Relics can come out mutated and earn more. Every level opens a new mutation.",
	},
	{
		Id = "EnergyConduction",
		Pos = { 2, 1 },
		Icon = "Coil",
		Branch = "Sanctuary",
		Name = "Income",
		-- Dec 8 economy step 7: ranks 21-40 open two per Rebirth from Rebirth 5 to 14 (mid-game
		-- upgrades), 41-60 one per Rebirth from 15 to 34; prices fitted by tests/economyTune7.
		MaxRank = 60,
		CostBase = 500,
		CostGrowth = 1.7,
		-- Dec 11 (Denis's playtest: Sanctuary maxed by Rebirth 2): ranks 13-20 open two per Rebirth
		-- from Rebirth 1 to 4, priced by tests/economyTuneDec11 like the later ones.
		RankRebirths = {
			[13] = 1, [14] = 1, [15] = 2, [16] = 2, [17] = 3, [18] = 3, [19] = 4, [20] = 4,
			[21] = 5, [22] = 5, [23] = 6, [24] = 6, [25] = 7, [26] = 7, [27] = 8, [28] = 8, [29] = 9, [30] = 9,
			[31] = 10, [32] = 10, [33] = 11, [34] = 11, [35] = 12, [36] = 12, [37] = 13, [38] = 13, [39] = 14, [40] = 14,
			-- Ranks 41-60: one per Rebirth from 15 to 34 (late-game upgrades).
			[41] = 15, [42] = 16, [43] = 17, [44] = 18, [45] = 19, [46] = 20, [47] = 21, [48] = 22, [49] = 23, [50] = 24,
			[51] = 25, [52] = 26, [53] = 27, [54] = 28, [55] = 29, [56] = 30, [57] = 31, [58] = 32, [59] = 33, [60] = 34,
		},
		RankCosts = {
			[13] = 6.1e6, [14] = 6.7e6, [15] = 4.1e8, [16] = 4.5e8, [17] = 1.3e9,
			[18] = 1.4e9, [19] = 6.2e9, [20] = 6.9e9,
			[21] = 3.3e10, [22] = 6.1e10, [23] = 7.6e10, [24] = 1.4e11, [25] = 2.2e11,
			[26] = 4.1e11, [27] = 4.5e11, [28] = 7e11, [29] = 7.7e11, [30] = 1e12,
			[31] = 1.1e12, [32] = 1.9e12, [33] = 2e12, [34] = 3.1e12, [35] = 3.4e12,
			[36] = 5.2e12, [37] = 7.1e12, [38] = 1.3e13, [39] = 1.5e13, [40] = 2.2e13,
			[41] = 4.9e13, [42] = 3.3e15, [43] = 3.6e15, [44] = 4e15, [45] = 4.3e15,
			[46] = 1.7e16, [47] = 5.1e16, [48] = 5.9e16, [49] = 2.1e17, [50] = 5.2e17,
			[51] = 6.9e17, [52] = 9.1e17, [53] = 1.2e18, [54] = 1.6e18, [55] = 2.1e18,
			[56] = 2.8e18, [57] = 3.6e18, [58] = 4.8e18, [59] = 6.3e18, [60] = 8.4e18,
		},
		Summary = "Every relic on your pedestals earns more CE.",
	},
	{
		-- Studio Phase 3 trial only (BalanceTrials.pedestalMasteryEnabled). +4%/rank on pedestal income.
		Id = "PedestalMastery",
		Pos = { 3, 2 },
		Requires = "EnergyConduction",
		Icon = "Pedestals",
		Branch = "Sanctuary",
		Name = "Pedestals",
		MaxRank = 5,
		CostBase = 180000,
		CostGrowth = 2.8,
		-- Dec 11: ranks 4 and 5 wait for Rebirths 2 and 3 (on top of 2 ranks before Rebirth 1).
		RankRebirths = { [4] = 2, [5] = 3 },
		RankCosts = {
			[4] = 2.5e8, [5] = 7.9e8,
		},
		Summary = "Your pedestals earn even more CE.",
	},
	{
		Id = "SpiritMerchant",
		Pos = { 1, 2 },
		Requires = "EnergyConduction",
		Icon = "CoinGold",
		Branch = "Sanctuary",
		Name = "Sell Price",
		MaxRank = 5,
		CostBase = 2000,
		CostGrowth = 2.5,
		RankRebirths = { [3] = 1, [4] = 2, [5] = 3 },
		RankCosts = {
			[3] = 1.8e6, [4] = 1.2e8, [5] = 3.9e8,
		},
		Summary = "Relics sell for more CE.",
	},
	{
		Id = "SpiritReservoir",
		Pos = { 1, 3 },
		Requires = "SpiritMerchant",
		Icon = "Chest",
		Branch = "Sanctuary",
		Name = "Offline Time",
		MaxRank = 2,
		Costs = { 1000000, 50000000 },
		RankRebirths = { [2] = 2 },
		RankCosts = {
			[2] = 2.5e8,
		},
		Summary = "Keep earning CE for longer after you leave the game.",
	},
	{
		Id = "SpiritSight",
		Pos = { 1, 2 },
		Requires = "SwiftStep",
		Icon = "SpiritSight",
		Branch = "BindingArts",
		Name = "Spirit Sight",
		MaxRank = 5,
		CostBase = 2000,
		CostGrowth = 2.2,
		-- Dec 11 (Denis: "i max binding arts way too soon"): Binding Arts opens across Rebirths 1-7.
		RankRebirths = { [3] = 1, [4] = 3, [5] = 5 },
		RankCosts = {
			[3] = 2.4e6, [4] = 5.2e8, [5] = 1.1e10,
		},
		Summary = "See wild spirits from farther away, and look again sooner.",
	},
	{
		Id = "BindingEfficiency",
		Pos = { 3, 2 },
		Requires = "SwiftStep",
		Icon = "Bind",
		Branch = "BindingArts",
		Name = "Faster Seal",
		MaxRank = 5,
		CostBase = 3000,
		CostGrowth = 2.4,
		RankRebirths = { [3] = 2, [4] = 4, [5] = 6 },
		RankCosts = {
			[3] = 1.6e8, [4] = 2.5e9, [5] = 2.8e10,
		},
		Summary = "Hold for less time to seal a wild spirit.",
	},
	{
		Id = "ResonantHarvest",
		Pos = { 2, 3 },
		Requires = "SpiritSight",
		Icon = "LuckyBlock",
		Branch = "BindingArts",
		Name = "Bonus Finds",
		MaxRank = 5,
		CostBase = 5000,
		CostGrowth = 2.6,
		RankRebirths = { [2] = 1, [3] = 3, [4] = 5, [5] = 7 },
		RankCosts = {
			[2] = 2.4e6, [3] = 5.2e8, [4] = 1.1e10, [5] = 5.7e10,
		},
		Summary = "More bonus relics from every spirit you seal.",
	},
	{
		Id = "SwiftStep",
		Pos = { 2, 1 },
		Icon = "Shoe",
		Branch = "BindingArts",
		Name = "Walk Speed",
		MaxRank = 10,
		CostBase = 1000,
		CostGrowth = 1.9,
		RankRebirths = { [5] = 1, [6] = 2, [7] = 3, [8] = 4, [9] = 5, [10] = 6 },
		RankCosts = {
			[5] = 1.8e6, [6] = 1.2e8, [7] = 3.9e8, [8] = 1.9e9, [9] = 7.9e9, [10] = 2.1e10,
		},
		Summary = "Walk faster everywhere.",
	},
	-- Dec 14 (Denis: "build it, make sure not too op"): sized with GPT 6.2. Spirits come back a
	-- little faster (120 s to 90 s, +33% captures at most) and more wait for you (5 to 8), spread
	-- over Rebirths 1-7 at the Binding Arts price points.
	{
		Id = "SpiritHaven",
		Pos = { 1, 4 },
		Requires = "SpiritSight",
		Icon = "Wild",
		Branch = "BindingArts",
		Name = "More Spirits",
		MaxRank = 3,
		CostBase = 2.4e6,
		CostGrowth = 1,
		RankRebirths = { [1] = 1, [2] = 3, [3] = 7 },
		RankCosts = {
			[1] = 2.4e6, [2] = 5.2e8, [3] = 5.7e10,
		},
		Summary = "More wild spirits wait for you at once.",
	},
	{
		Id = "SpiritLure",
		Pos = { 1, 5 },
		Requires = "SpiritHaven",
		Icon = "Pulse",
		Branch = "BindingArts",
		Name = "Spirit Lure",
		MaxRank = 3,
		CostBase = 1.6e8,
		CostGrowth = 1,
		RankRebirths = { [1] = 2, [2] = 4, [3] = 6 },
		RankCosts = {
			[1] = 1.6e8, [2] = 2.5e9, [3] = 2.8e10,
		},
		Summary = "New wild spirits come sooner.",
	},
	{
		-- Overnight v0.1 nodes (Config-free, balance in this file): bigger relics show up more often.
		Id = "HugeAttunement",
		Pos = { 1, 3 },
		Requires = "ScanSpeed",
		Icon = "Diamond",
		Badge = "H",
		Branch = "Resonance",
		Name = "Huge Chance",
		-- Dec 8 economy step 7 (Denis: "end game should be huge/titanics only"): 15 ranks, each
		-- x1.25 Huge chance (x28 at 15), opening with Rebirths so Huges take over the board.
		MaxRank = 15,
		CostBase = 25000,
		CostGrowth = 2.5,
		RankRebirths = {
			[4] = 1, [5] = 2, [6] = 3, [7] = 4, [8] = 5, [9] = 7, [10] = 9, [11] = 11, [12] = 13, [13] = 15, [14] = 17, [15] = 19,
		},
		RankCosts = {
			[6] = 4.1e9, [7] = 1.8e10, [8] = 3.8e10, [9] = 2.5e11, [10] = 6.4e11,
			[11] = 1.9e12, [12] = 8.1e12, [13] = 2.6e13, [14] = 1.4e15, [15] = 1.6e15,
		},
		Summary = "Huge relics turn up more often.",
	},
	{
		Id = "TitanicAttunement",
		Pos = { 2, 4 },
		Requires = "HugeAttunement",
		Icon = "Crown",
		Badge = "T",
		Branch = "Resonance",
		Name = "Titanic Chance",
		-- Step 7: 12 ranks, each x1.3 Titanic chance (x23 at 12), from Rebirth 3 to 27.
		MaxRank = 12,
		Costs = { 500000, 4000000, 30000000 },
		RankRebirths = {
			[1] = 3, [2] = 5, [3] = 6, [4] = 8, [5] = 10, [6] = 12, [7] = 14, [8] = 16, [9] = 18, [10] = 21, [11] = 24, [12] = 27,
		},
		RankCosts = {
			[2] = 3.8e10, [3] = 8.7e10, [4] = 4.3e11, [5] = 1.1e12, [6] = 3.2e12,
			[7] = 1.3e13, [8] = 1.7e15, [9] = 1.9e15, [10] = 2.7e16, [11] = 2.8e17,
			[12] = 3.7e17,
		},
		Summary = "Titanic relics turn up more often.",
	},
	{
		Id = "Kindred",
		Pos = { 2, 3 },
		Requires = "EnergyConduction",
		Icon = "Favorite",
		Branch = "Sanctuary",
		Name = "Friend Luck",
		MaxRank = 4,
		Costs = { 50000, 250000, 1250000, 6000000 },
		RankRebirths = { [3] = 1, [4] = 3 },
		RankCosts = {
			[3] = 1.9e6, [4] = 3.9e8,
		},
		Summary = "More luck for every friend in your server.",
	},
} :: { Node }

SkillConfig.ById = {} :: { [string]: Node }
for _, node in SkillConfig.Nodes do
	SkillConfig.ById[node.Id] = node
end

-- The most ranks one request may buy (the Upgrades menu bundles fast taps).
SkillConfig.MaxBuy = 25

-- Effect numbers. Rank 0 values must match Config (Scan, SpiritSight, Bind, Offline).
SkillConfig.Effects = {
	ScanBaseSeconds = 4,
	ScanFastestSeconds = 1,
	IncomePerConductionRank = 0.02,
	-- Studio Pedestal Mastery (Phase 3): additive with Energy Conduction, applied in PedestalService.
	IncomePerMasteryRank = 0.04,
	SellPerMerchantRank = 0.10,
	OfflineBaseSeconds = 2 * 3600,
	OfflineSecondsPerReservoirRank = 3600,
	SightBaseRange = 90,
	SightRangePerRank = 15,
	PulseBaseCooldown = 6,
	PulseCooldownPerRank = 0.6,
	HoldBaseSeconds = 6,
	HoldSecondsPerRank = 0.5,
	HarvestPerRank = 0.10,
	WalkBaseSpeed = 16,
	WalkSpeedPerRank = 4,
	HugeChancePerRank = 0.25,
	TitanicChancePerRank = 0.25,
	-- When set, each rank multiplies the chance by this instead (compounding; overrides PerRank).
	HugeChanceGrowth = 1.25 :: number?,
	TitanicChanceGrowth = 1.3 :: number?,
	FriendLuckPerKindredRank = 0.01,
	-- Spirit Haven / Spirit Lure (rank 0 = Config.Signals MaxCount / RegenSeconds).
	SignalMaxBase = 5,
	SignalMaxPerHavenRank = 1,
	-- Seconds at rank 0, 1, 2, 3.
	SignalRegenByLureRank = { 120, 110, 100, 90 },
}

export type CostOverride = {
	Base: number,
	Growth: number,
	SoftK: number?,
	SoftPower: number?,
}

-- Dec 5 rebalance (Denis: "about 20 min and almost everything maxed"; the whole tree minus Core
-- Luck and late Mutation Resonance was ~146M CE, under an hour of early income). Every node but
-- Core Luck (its own curve, tuned with the Rebirth pacing) and Mutation Resonance (already priced
-- for the long game) costs CostScale x its listed price, and RebirthGrowth x more per Rebirth:
-- every Rebirth raises income for good (and the shipped trial's Rebirth, BalanceTrials "BPlus",
-- keeps skill ranks), so flat prices went trivial after one or two Rebirths.
-- Dec 7 economy step 3: RebirthGrowth dropped to 1. Under BPlus it only punished Rebirthing
-- early (Denis: "upgrades scale with rebirth bug check?"); late sinks are gated by Rebirth instead.
SkillConfig.CostScale = 5
SkillConfig.RebirthGrowth = 1
local UNSCALED = { CoreLuck = true, MutationResonance = true }

-- Core Luck rank cap by Rebirth count (index = Rebirths + 1; past the end, the last value):
-- 18, 25 after the first, +3 a Rebirth to R6, then +2 a Rebirth to R16 (rank 60 = luck x100,000).
-- Dec 14 (Denis approved, tests/progressionRestructure "Gentle"): +1 a Rebirth from R17 to R24
-- (rank 68, x4.6 luck over rank 60), so the late Rebirths still raise luck and a first Cosmic
-- comes at ~60-120 h played instead of never for a third to two thirds of players.
-- Dec 15 (Denis: "slow it down", tests/progressionMap showed R20+ 15-40% faster than the tester
-- build): the same 8 ranks spread to one every 2 Rebirths, R17, R19 ... R31.
SkillConfig.CoreLuckCaps = {
	18, 25, 28, 31, 34, 37, 40, 42, 44, 46, 48, 50, 52, 54, 56, 58, 60,
	61, 61, 62, 62, 63, 63, 64, 64, 65, 65, 66, 66, 67, 67, 68,
}

function SkillConfig.coreLuckCap(rebirths: number?): number
	local caps = SkillConfig.CoreLuckCaps
	return caps[math.clamp(math.floor(rebirths or 0) + 1, 1, #caps)]
end

-- Fixed prices for Core Luck ranks past 18 (key = rank bought), tuned in the simulator against
-- each Rebirth stage's earnings (tests/economyTune). Ranks 1-18 keep the soft formula.
SkillConfig.CoreLuckCosts = {
	[19] = 3e6, [20] = 4.9e6, [21] = 7.8e6, [22] = 1.2e7, [23] = 1.9e7, [24] = 2.6e7,
	[25] = 3.5e7, [26] = 5.6e7, [27] = 9e7, [28] = 1.4e8, [29] = 2.3e8, [30] = 3.7e8,
	[31] = 5.9e8, [32] = 9.4e8, [33] = 1.5e9, [34] = 2.4e9, [35] = 3.9e9, [36] = 6.2e9,
	[37] = 9.9e9, [38] = 1.6e10, [39] = 2.5e10, [40] = 4.1e10, [41] = 6.5e10, [42] = 1e11,
	[43] = 1.7e11, [44] = 2.7e11, [45] = 4.3e11, [46] = 6.7e11, [47] = 9.1e11, [48] = 1.2e12,
	[49] = 1.5e12, [50] = 2e12, [51] = 2.6e12, [52] = 3.5e12, [53] = 5.6e12, [54] = 8.7e12,
	[55] = 1.1e13, [56] = 1.4e13, [57] = 2e13, [58] = 2.8e13, [59] = 4.4e13, [60] = 7.1e13,
	-- Dec 14: ranks 61-68 (R17-R24) keep x1.6 a rank.
	[61] = 1.1e14, [62] = 1.8e14, [63] = 2.9e14, [64] = 4.7e14, [65] = 7.4e14, [66] = 1.2e15,
	[67] = 1.9e15, [68] = 3e15,
} :: { [number]: number }

function SkillConfig.priceScale(node: Node, rebirths: number?): number
	if UNSCALED[node.Id] then
		return 1
	end
	return SkillConfig.CostScale * SkillConfig.RebirthGrowth ^ math.max(0, rebirths or 0)
end

-- CE to buy rank `rank + 1`; nil when the node is maxed. rebirths: the buyer's Rebirth count.
-- Optional costOverride (base, growth[, softK]) is used by balance trials for CoreLuck.
function SkillConfig.cost(node: Node, rank: number, costOverride: CostOverride?, rebirths: number?): number?
	if rank >= node.MaxRank then
		return nil
	end
	local scale = SkillConfig.priceScale(node, rebirths)
	if node.Id == "CoreLuck" and SkillConfig.CoreLuckCosts[rank + 1] then
		return SkillConfig.CoreLuckCosts[rank + 1]
	end
	if costOverride and node.Id == "CoreLuck" then
		local Formulas = if script ~= nil then require(script.Parent.Formulas) else require("./Formulas")
		if costOverride.SoftK then
			return Formulas.coreLuckCostSoft(
				rank,
				costOverride.Base,
				costOverride.Growth,
				costOverride.SoftK,
				costOverride.SoftPower
			)
		end
		return Formulas.coreLuckCost(rank, costOverride.Base, costOverride.Growth)
	end
	if node.RankCosts and node.RankCosts[rank + 1] then
		return math.ceil(node.RankCosts[rank + 1] - 1e-9)
	end
	if node.Costs then
		return math.ceil(node.Costs[rank + 1] * scale - 1e-9)
	end
	return math.ceil((node.CostBase :: number) * (node.CostGrowth :: number) ^ rank * scale - 1e-9)
end

-- How many ranks `budget` buys from `rank` (at most `limit`), checking every intermediate cost.
function SkillConfig.affordable(
	node: Node,
	rank: number,
	budget: number,
	limit: number,
	costOverride: CostOverride?,
	rebirths: number?
): (number, number)
	local bought, total = 0, 0
	while bought < limit do
		local nextCost = SkillConfig.cost(node, rank + bought, costOverride, rebirths)
		if not nextCost or total + nextCost > budget + 1e-9 then
			break
		end
		total += nextCost
		bought += 1
	end
	return bought, total
end

local effects = SkillConfig.Effects

-- Scan interval: geometric from 4 s at rank 0 to 1 s at max rank (same % faster every rank).
function SkillConfig.scanInterval(rank: number): number
	local node = SkillConfig.ById.ScanSpeed
	local t = math.clamp(rank, 0, node.MaxRank) / node.MaxRank
	return effects.ScanBaseSeconds * (effects.ScanFastestSeconds / effects.ScanBaseSeconds) ^ t
end

function SkillConfig.incomeBonus(rank: number): number
	return effects.IncomePerConductionRank * rank
end

function SkillConfig.sellBonus(rank: number): number
	return effects.SellPerMerchantRank * rank
end

function SkillConfig.offlineCapSeconds(rank: number): number
	return effects.OfflineBaseSeconds + effects.OfflineSecondsPerReservoirRank * rank
end

function SkillConfig.sightRange(rank: number): number
	return effects.SightBaseRange + effects.SightRangePerRank * rank
end

function SkillConfig.pulseCooldown(rank: number): number
	return effects.PulseBaseCooldown - effects.PulseCooldownPerRank * rank
end

function SkillConfig.holdSeconds(rank: number): number
	return effects.HoldBaseSeconds - effects.HoldSecondsPerRank * rank
end

-- Multiplier on hunt bonus discoveries.
function SkillConfig.harvestMultiplier(rank: number): number
	return 1 + effects.HarvestPerRank * rank
end

-- Spirits that can wait in the wild at once.
function SkillConfig.signalMax(rank: number): number
	return effects.SignalMaxBase + effects.SignalMaxPerHavenRank * math.clamp(rank, 0, SkillConfig.ById.SpiritHaven.MaxRank)
end

-- Seconds between new spirits.
function SkillConfig.signalRegenSeconds(rank: number): number
	local list = effects.SignalRegenByLureRank
	return list[math.clamp(rank, 0, SkillConfig.ById.SpiritLure.MaxRank) + 1]
end

-- Humanoid WalkSpeed (studs/s).
function SkillConfig.walkSpeed(rank: number): number
	return effects.WalkBaseSpeed + effects.WalkSpeedPerRank * rank
end

-- Multipliers on the Huge / Titanic size chances (SizeConfig.roll).
function SkillConfig.hugeChanceMult(rank: number): number
	if effects.HugeChanceGrowth then
		return effects.HugeChanceGrowth ^ rank
	end
	return 1 + effects.HugeChancePerRank * rank
end

function SkillConfig.titanicChanceMult(rank: number): number
	if effects.TitanicChanceGrowth then
		return effects.TitanicChanceGrowth ^ rank
	end
	return 1 + effects.TitanicChancePerRank * rank
end

-- Extra luck per friend in the server (on top of Config.Friends.LuckPerFriend).
function SkillConfig.kindredBonus(rank: number): number
	return effects.FriendLuckPerKindredRank * rank
end

-- Can `nodeId` be bought given these ranks? Owned nodes always stay open (old saves).
function SkillConfig.unlocked(nodeId: string, ranks: { [string]: number }): boolean
	local node = SkillConfig.ById[nodeId]
	if not node then
		return false
	end
	if (ranks[nodeId] or 0) > 0 or not node.Requires then
		return true
	end
	return (ranks[node.Requires] or 0) > 0
end

-- Highest rank of `node` buyable after `rebirths` Rebirths (RankRebirths gates, else MaxRank).
function SkillConfig.rankCap(node: Node, rebirths: number?): number
	local gates = node.RankRebirths
	if not gates then
		return node.MaxRank
	end
	local have = rebirths or 0
	for rank = 1, node.MaxRank do
		local need = gates[rank]
		if need and have < need then
			return rank - 1
		end
	end
	return node.MaxRank
end

-- Rebirths needed for rank `rank` of `node` (0 = none).
function SkillConfig.rankRebirths(node: Node, rank: number): number
	return if node.RankRebirths then node.RankRebirths[rank] or 0 else 0
end

return SkillConfig
