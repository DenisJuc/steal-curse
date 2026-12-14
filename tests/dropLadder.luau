-- Drop ladder (Dec 14): every tier x size, ordered by how rare it is at a given luck, with the
-- AFK hours (1 roll per second) and the median relic's income. Live trial forced in Lune.
-- Run from the repo root: lune run tests/dropLadder

local BalanceTrials = require("../src/shared/BalanceTrials")
BalanceTrials.AllowNonStudioActive = true
BalanceTrials.Active = BalanceTrials.StudioTrialId
local Format = require("../src/shared/Format")
local RelicConfig = require("../src/shared/RelicConfig")
local SizeConfig = require("../src/shared/SizeConfig")
local SoftCapRarity = require("./lib/softCapRarity")
local RelicIncome = require("./lib/relicIncome")
SoftCapRarity.syncFromTrials()
SoftCapRarity.invalidateSampler()
RelicIncome.syncFromTrials()
if SizeConfig.syncFromTrials then
	SizeConfig.syncFromTrials()
end

local TIERS = { "Epic", "Legendary", "Mythic", "Ethereal", "Celestial", "Cosmic" }
local function median(tier: string): string
	local list = {}
	for _, relic in RelicConfig.Relics do
		if relic.Tier == tier then
			table.insert(list, relic)
		end
	end
	table.sort(list, function(a, b)
		return RelicIncome.base(a.Id) < RelicIncome.base(b.Id)
	end)
	return list[math.ceil(#list / 2)].Id
end

for _, luck in { 1.3e4, 6e4 } do
	local _, byTier = SoftCapRarity.probabilities(luck)
	local rows = {}
	for _, tier in TIERS do
		local row = SizeConfig.ChanceByTier[tier] or {}
		local id = median(tier)
		for _, size in { "Normal", "Huge", "Titanic" } do
			local chance = if size == "Normal" then 1 - (row.Huge or 0) - (row.Titanic or 0) else row[size] or 0
			local p = (byTier[tier] or 0) * chance
			if p > 0 then
				table.insert(rows, {
					Label = if size == "Normal" then tier else `{size} {tier}`,
					OneIn = 1 / p,
					Income = RelicIncome.of(id, nil, if size == "Normal" then nil else size),
				})
			end
		end
	end
	table.sort(rows, function(a, b)
		return a.OneIn < b.OneIn
	end)
	print(`\nLuck {Format.number(luck)}: rarer going down (AFK hours at 1 roll/s, median relic CE/s)`)
	for _, row in rows do
		local hours = row.OneIn / 3600
		print(string.format("  %-18s 1 in %-8s %10s   %s CE/s", row.Label, Format.number(row.OneIn), if hours < 1 then string.format("%.0f min", hours * 60) else string.format("%.1f h", hours), Format.number(row.Income)))
	end
end
