-- Auto-sell decision table (GDD 9.2, 9.3). Since Dec 8 the one selling rule is "weak": Equip Best
-- would not place the find and no pedestal is empty.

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

local function facts(overrides: { [string]: any }?): AutoSell.Facts
	local result = {
		First = false,
		Favorite = false,
		Mutated = false,
		Sized = false,
		KeepTier = false,
		Weak = false,
	}
	for key, value in overrides or {} do
		(result :: any)[key] = value
	end
	return result
end

local function copy(uid: number, extra: { [string]: any }?): AutoSell.Copy
	local result = { Uid = uid, Displayed = false, Locked = false, Favorite = false, Floating = false, Weak = true }
	for key, value in extra or {} do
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
			for _, key in { "SellWeak", "KeepFrom", "ProtectMutated", "ProtectSized" } do
				expect.equal((saved :: any)[key], (defaults :: any)[key], `saved {key}`)
			end
			expect.equal(defaults.SellWeak, false, "auto-sell is opt-in")
			expect.equal(defaults.KeepFrom, "Legendary", "Legendary and rarer kept by default")
			local sell = AutoSell.decide(defaults, facts({ Weak = true }))
			expect.equal(sell, false, "default rules keep a weak find")
		end,
	},
	{
		Name = "decision table follows the documented precedence",
		Run = function()
			local on = rules({ SellWeak = true })
			-- { name, rules, facts, expected sell, expected reason }
			local cases: { { any } } = {
				{ "weak find is sold", on, facts({ Weak = true }), true, "Weak" },
				{ "a find for the board is kept", on, facts(), false, "NoRule" },
				{ "switch off keeps weak finds", rules(), facts({ Weak = true }), false, "NoRule" },
				{ "favorite beats weak", on, facts({ Weak = true, Favorite = true }), false, "Favorite" },
				{ "first discovery is never sold", on, facts({ Weak = true, First = true }), false, "FirstDiscovery" },
				{ "protected mutation kept", on, facts({ Weak = true, Mutated = true }), false, "Mutated" },
				{
					"unprotected mutation sells when weak",
					rules({ SellWeak = true, ProtectMutated = false }),
					facts({ Weak = true, Mutated = true }),
					true,
					"Weak",
				},
				{ "protected Huge/Titanic kept", on, facts({ Weak = true, Sized = true }), false, "Sized" },
				{
					"unprotected Huge sells when weak",
					rules({ SellWeak = true, ProtectSized = false }),
					facts({ Weak = true, Sized = true }),
					true,
					"Weak",
				},
				{ "kept rarity beats weak", on, facts({ Weak = true, KeepTier = true }), false, "KeepTier" },
			}
			for _, case in cases do
				local sell, reason = AutoSell.decide(case[2], case[3])
				expect.equal(sell, case[4], `{case[1]}: sell`)
				expect.equal(reason, case[5], `{case[1]}: reason`)
			end
		end,
	},
	{
		Name = "keepsTier keeps the chosen rarity and everything rarer",
		Run = function()
			local r = rules({ KeepFrom = "Epic" })
			expect.equal(AutoSell.keepsTier(r, "Rare", TIER_IDS), false, "Rare below Epic")
			expect.equal(AutoSell.keepsTier(r, "Epic", TIER_IDS), true, "Epic itself")
			expect.equal(AutoSell.keepsTier(r, "Cosmic", TIER_IDS), true, "Cosmic above")
			local all = rules({ KeepFrom = "Common" })
			expect.equal(AutoSell.keepsTier(all, "Common", TIER_IDS), true, "keep from Common keeps everything")
		end,
	},
	{
		Name = "sanitize rejects bad client input and keeps the previous value",
		Run = function()
			local base = rules({ SellWeak = true, KeepFrom = "Epic" })
			local clean = AutoSell.sanitize({
				SellWeak = "yes",
				KeepFrom = "Bogus",
				ProtectMutated = false,
			}, TIER_IDS, base)
			expect.equal(clean.SellWeak, true, "non-boolean switch keeps previous")
			expect.equal(clean.KeepFrom, "Epic", "unknown tier keeps previous")
			expect.equal(clean.ProtectMutated, false, "valid toggle applied")
			expect.equal(clean.ProtectSized, true, "missing toggle keeps previous")
			local garbage = AutoSell.sanitize("nope", TIER_IDS, base)
			expect.equal(garbage.KeepFrom, "Epic", "non-table input keeps previous")
			-- A pre-Dec 8 save: old fields are ignored, new ones come from the base.
			local old = AutoSell.sanitize({ Tiers = { Common = "SellAll" }, SellAllDuplicates = true }, TIER_IDS, rules())
			expect.equal(old.SellWeak, false, "old rules don't switch selling on")
		end,
	},
	{
		Name = "Sell weak empties weak backpack copies except locked, favorite and floating ones",
		Run = function()
			local sold = {}
			for _, uid in
				AutoSell.sellWeak({
					copy(1),
					copy(2, { Displayed = true }),
					copy(3, { Locked = true }),
					copy(4, { Favorite = true }),
					copy(5, { Floating = true }),
					copy(6, { Sized = true }),
					copy(7, { Weak = false }),
				})
			do
				sold[uid] = true
			end
			expect.truthy(sold[1] and sold[6], "weak copies sold, Huge/Titanic included")
			expect.truthy(not sold[2], "pedestal relics are not in the backpack")
			expect.truthy(not sold[3], "locked kept")
			expect.truthy(not sold[4], "favorite kept")
			expect.truthy(not sold[5], "floating kept")
			expect.truthy(not sold[7], "a copy Equip Best would place is kept")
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
}
