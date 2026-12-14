-- Ethereal check (Dec 14): per-tier odds with the live SoftCap sampler at several luck levels,
-- hours to a first find at 1 roll per second, and pedestal income per tier.
-- Run from the repo root: lune run tests/etherealReport

local BalanceTrials = require("../src/shared/BalanceTrials")
local RelicConfig = require("../src/shared/RelicConfig")
local SoftCapRarity = require("./lib/softCapRarity")
local RelicIncome = require("./lib/relicIncome")
local Format = require("../src/shared/Format")

-- Live servers ship the Studio trial (BalanceTrials.ShipTrial); Lune must opt in to it.
BalanceTrials.AllowNonStudioActive = true
BalanceTrials.Active = BalanceTrials.StudioTrialId
SoftCapRarity.syncFromTrials()
SoftCapRarity.invalidateSampler()
RelicIncome.syncFromTrials()
print(`sampler={BalanceTrials.raritySampler()} profile={SoftCapRarity.activeProfile()} income={RelicIncome.incomeSource()} incomeProfile={BalanceTrials.incomeProfile()}`)

local TIERS = { "Epic", "Legendary", "Mythic", "Ethereal", "Celestial", "Cosmic" }
local LUCKS = { 100, 1000, 3000, 1e4, 1.4e4, 3e4, 1e5, 1e6 }

print("\nChance of a tier per roll, '1 in N' (hours at 1 roll/s in brackets)")
local header = string.format("%-9s", "luck")
for _, tier in TIERS do
	header ..= string.format(" %20s", tier)
end
print(header)
for _, luck in LUCKS do
	local _, byTier = SoftCapRarity.probabilities(luck)
	local line = string.format("%-9s", Format.number(luck))
	for _, tier in TIERS do
		local p = byTier[tier] or 0
		local oneIn = if p > 0 then 1 / p else math.huge
		line ..= string.format(" %20s", `{Format.number(oneIn)} ({string.format("%.1f", oneIn / 3600)}h)`)
	end
	print(line)
end

print("\nBase pedestal income per relic (CE/s, normal size, no mutation)")
for _, tier in TIERS do
	local values = {}
	for _, relic in RelicConfig.Relics do
		if relic.Tier == tier then
			table.insert(values, RelicIncome.base(relic.Id))
		end
	end
	table.sort(values)
	if #values > 0 then
		print(
			string.format(
				"%-10s n=%d  min %s  median %s  max %s",
				tier,
				#values,
				Format.number(values[1]),
				Format.number(values[math.ceil(#values / 2)]),
				Format.number(values[#values])
			)
		)
	end
end

print("\nEthereal relics: base odds (luck 1) and income")
for _, relic in RelicConfig.Relics do
	if relic.Tier == "Ethereal" then
		print(
			string.format(
				"  %-22s 1 in %-10s %s CE/s  (IncomeBonus %s)",
				relic.Id,
				Format.number(RelicIncome.oneIn(relic.Id)),
				Format.number(RelicIncome.base(relic.Id)),
				tostring((relic :: any).IncomeBonus)
			)
		)
	end
end

-- Where a find lands on the board: income with sizes and mutations (median relic of each tier).
local MutationConfig = require("../src/shared/MutationConfig")
print("\nMedian relic income with size x mutation (CE/s)")
local sizes = { "Normal", "Huge", "Titanic" }
local muts = { "none" }
for _, m in MutationConfig.Mutations do
	table.insert(muts, m.Id)
end
for _, tier in { "Legendary", "Mythic", "Ethereal", "Celestial" } do
	local list = {}
	for _, relic in RelicConfig.Relics do
		if relic.Tier == tier then
			table.insert(list, relic)
		end
	end
	table.sort(list, function(a, b)
		return RelicIncome.base(a.Id) < RelicIncome.base(b.Id)
	end)
	local relic = list[math.ceil(#list / 2)]
	for _, size in sizes do
		local line = string.format("%-10s %-8s", tier, size)
		for _, m in muts do
			local v = RelicIncome.of(relic.Id, if m == "none" then nil else m, if size == "Normal" then nil else size)
			line ..= string.format(" %s=%s", m, Format.number(v))
		end
		print(line)
	end
end
