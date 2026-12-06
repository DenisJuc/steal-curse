-- Auto-sell decision table (GDD 9.2, 9.3).

local AutoSell = require("../../src/shared/AutoSell")
local DataTemplate = require("../../src/server/Data/DataTemplate")
local RarityConfig = require("../../src/shared/RarityConfig")
local expect = require("../lib/expect")

local TIER_IDS = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end

local function rules(overrides: { [string]: any }?): AutoSell.Rules
	local result = AutoSell.defaults(TIER_IDS)
	for key, value in overrides or {} do
		(result :: any)[key] = value
	end
	return result
end

local function withTier(tierId: string, mode: AutoSell.Mode, overrides: { [string]: any }?): AutoSell.Rules
	local result = rules(overrides)
	result.Tiers[tierId] = mode
	return result
end

local function facts(overrides: { [string]: any }?): AutoSell.Facts
	local result = {
		Tier = "Common",
		BaseOneIn = 2,
		First = false,
		Mutated = false,
		Duplicate = false,
		Favorite = false,
	}
	for key, value in overrides or {} do
		(result :: any)[key] = value
	end
	return result
end

return {
	{
		Name = "saved defaults equal AutoSell.defaults: auto-sell is off, everything is kept",
		Run = function()
			local defaults = AutoSell.defaults(TIER_IDS)
			local saved = DataTemplate.Template.Settings.AutoSell
			for _, tierId in TIER_IDS do
				expect.equal(saved.Tiers[tierId], defaults.Tiers[tierId], `saved {tierId} mode`)
			end
			for _, key in { "SellAllDuplicates", "SellEasierThan", "ProtectFirst", "ProtectMutated" } do
				expect.equal((saved :: any)[key], (defaults :: any)[key], `saved {key}`)
			end
			for _, tierId in TIER_IDS do
				local sell = AutoSell.decide(defaults, facts({ Tier = tierId, Duplicate = true }))
				expect.equal(sell, false, `default rules keep a {tierId} duplicate`)
				local keep = AutoSell.decide(defaults, facts({ Tier = tierId }))
				expect.equal(keep, false, `default rules keep a new {tierId}`)
				local mutated = AutoSell.decide(defaults, facts({ Tier = tierId, Duplicate = true, Mutated = true }))
				expect.equal(mutated, false, `default rules keep a mutated {tierId}`)
			end
		end,
	},
	{
		Name = "sell all empties the backpack except locked, favorite and floating copies",
		Run = function()
			local function copy(uid: number, extra: { [string]: any }?): AutoSell.Copy
				local result = { Uid = uid, Displayed = false, Locked = false, Favorite = false, Floating = false }
				for key, value in extra or {} do
					(result :: any)[key] = value
				end
				return result
			end
			local sold = {}
			for _, uid in
				AutoSell.sellAll({
					copy(1),
					copy(2, { Displayed = true }),
					copy(3, { Locked = true }),
					copy(4, { Favorite = true }),
					copy(5, { Floating = true }),
					copy(6),
				})
			do
				sold[uid] = true
			end
			expect.truthy(sold[1] and sold[6], "plain backpack copies sold")
			expect.truthy(not sold[2], "pedestal relics are not in the backpack")
			expect.truthy(not sold[3], "locked kept")
			expect.truthy(not sold[4], "favorite kept")
			expect.truthy(not sold[5], "floating kept")
		end,
	},
	{
		Name = "decision table follows the documented precedence",
		Run = function()
			-- { name, rules, facts, expected sell, expected reason }
			local cases: { { any } } = {
				{ "favorite beats Sell All", withTier("Common", "SellAll"), facts({ Favorite = true }), false, "Favorite" },
				{ "favorite beats odds rule", rules({ SellEasierThan = 100 }), facts({ Favorite = true }), false, "Favorite" },
				{ "protected first beats Sell All", withTier("Common", "SellAll"), facts({ First = true }), false, "FirstDiscovery" },
				{
					"unprotected first is sold by Sell All",
					withTier("Common", "SellAll", { ProtectFirst = false }),
					facts({ First = true }),
					true,
					"RarityRule",
				},
				{ "protected mutation beats Sell All", withTier("Common", "SellAll"), facts({ Mutated = true }), false, "Mutated" },
				{
					"unprotected mutation is sold by Sell All",
					withTier("Common", "SellAll", { ProtectMutated = false }),
					facts({ Mutated = true }),
					true,
					"RarityRule",
				},
				{ "Sell All sells non-duplicates", withTier("Common", "SellAll"), facts(), true, "RarityRule" },
				{ "Sell Duplicates sells a duplicate", withTier("Common", "SellDuplicates"), facts({ Duplicate = true }), true, "Duplicate" },
				{ "Sell Duplicates keeps a non-duplicate", withTier("Common", "SellDuplicates"), facts(), false, "NoRule" },
				{ "rule of another tier does nothing", withTier("Rare", "SellAll"), facts(), false, "NoRule" },
				{ "global duplicates toggle overrides Keep All", rules({ SellAllDuplicates = true }), facts({ Duplicate = true }), true, "Duplicate" },
				{ "global duplicates toggle keeps a non-duplicate", rules({ SellAllDuplicates = true }), facts(), false, "NoRule" },
				{ "odds rule sells more common finds", rules({ SellEasierThan = 100 }), facts({ BaseOneIn = 50 }), true, "OddsThreshold" },
				{ "odds rule is strict at the boundary", rules({ SellEasierThan = 100 }), facts({ BaseOneIn = 100 }), false, "NoRule" },
				{ "odds rule keeps rarer finds", rules({ SellEasierThan = 100 }), facts({ BaseOneIn = 5000 }), false, "NoRule" },
				{ "odds rule 0 is off", rules({ SellEasierThan = 0 }), facts({ BaseOneIn = 1 }), false, "NoRule" },
				{ "protected first beats odds rule", rules({ SellEasierThan = 100 }), facts({ First = true }), false, "FirstDiscovery" },
			}
			for _, case in cases do
				local sell, reason = AutoSell.decide(case[2], case[3])
				expect.equal(sell, case[4], `{case[1]}: sell`)
				expect.equal(reason, case[5], `{case[1]}: reason`)
			end
		end,
	},
	{
		Name = "sanitize rejects bad client input and keeps the previous value",
		Run = function()
			local base = withTier("Common", "SellDuplicates", { SellEasierThan = 10 })
			local clean = AutoSell.sanitize({
				Tiers = { Common = "Explode", Uncommon = "SellAll", Bogus = "SellAll" },
				SellAllDuplicates = "yes",
				SellEasierThan = -5,
				ProtectFirst = false,
			}, TIER_IDS, base)
			expect.equal(clean.Tiers.Common, "SellDuplicates", "invalid mode keeps previous")
			expect.equal(clean.Tiers.Uncommon, "SellAll", "valid mode applied")
			expect.equal((clean.Tiers :: any).Bogus, nil, "unknown tier dropped")
			expect.equal(clean.SellAllDuplicates, false, "non-boolean toggle keeps previous")
			expect.equal(clean.SellEasierThan, 10, "negative threshold keeps previous")
			expect.equal(clean.ProtectFirst, false, "valid toggle applied")
			local nan = AutoSell.sanitize({ SellEasierThan = 0 / 0 }, TIER_IDS, base)
			expect.equal(nan.SellEasierThan, 10, "NaN threshold keeps previous")
			local garbage = AutoSell.sanitize("nope", TIER_IDS, base)
			expect.equal(garbage.Tiers.Common, "SellDuplicates", "non-table input keeps previous")
		end,
	},
	{
		Name = "favorite keys separate mutations of the same relic",
		Run = function()
			expect.equal(AutoSell.favoriteKey("A", nil), "A", "plain key")
			expect.equal(AutoSell.favoriteKey("A", "Golden"), "A|Golden", "mutated key")
			expect.equal(AutoSell.favoriteKey("A", nil, "Huge"), "A|Huge", "huge key")
			expect.equal(AutoSell.favoriteKey("A", "Golden", "Titanic"), "A|Golden|Titanic", "mutated titanic key")
		end,
	},
	{
		Name = "first Sized stamp is kept; excess sells under duplicate rules",
		Run = function()
			local rules = withTier("Rare", "SellDuplicates", { SellAllDuplicates = false })
			local keep, keepReason = AutoSell.decide(rules, {
				Tier = "Rare",
				BaseOneIn = 100,
				Duplicate = false,
				First = false,
				Mutated = false,
				Favorite = false,
				Sized = true,
				SizedDuplicate = false,
			})
			expect.equal(keep, false, "keep first sized")
			expect.equal(keepReason, "Sized", "sized reason")
			local sell, sellReason = AutoSell.decide(rules, {
				Tier = "Rare",
				BaseOneIn = 100,
				Duplicate = true,
				First = false,
				Mutated = false,
				Favorite = false,
				Sized = true,
				SizedDuplicate = true,
			})
			expect.equal(sell, true, "sell excess sized")
			expect.equal(sellReason, "Duplicate", "duplicate reason")
		end,
	},
	{
		Name = "sellAll sells Huge and Titanic too unless protected",
		Run = function()
			local uids = AutoSell.sellAll({
				{ Uid = 1, Displayed = false, Locked = false, Favorite = false, Floating = false, Sized = true, IdentityKey = "A|Huge" },
				{ Uid = 2, Displayed = false, Locked = false, Favorite = false, Floating = false, Sized = true, IdentityKey = "A|Huge" },
				{ Uid = 3, Displayed = false, Locked = false, Favorite = false, Floating = false, Sized = true, IdentityKey = "B|Titanic" },
				{ Uid = 4, Displayed = false, Locked = false, Favorite = false, Floating = false, Sized = false, IdentityKey = "C" },
				{ Uid = 5, Displayed = false, Locked = true, Favorite = false, Floating = false, Sized = true, IdentityKey = "D|Titanic" },
				{ Uid = 6, Displayed = false, Locked = false, Favorite = true, Floating = false, Sized = true, IdentityKey = "E|Huge" },
			})
			table.sort(uids)
			expect.equal(#uids, 4, "both Huge, the Titanic and the Normal")
			expect.equal(table.concat(uids, ","), "1,2,3,4", "locked and favorite sized copies kept")
		end,
	},
}
