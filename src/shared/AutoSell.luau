-- Auto-sell rules (GDD 9.2, 9.3). Pure: no Roblox APIs, no requires, so Lune tests it as a
-- decision table. The server runs decide() on every new find; the UI runs the same function for
-- its "what will happen" preview.
--
-- Dec 8 (Denis: "selling dupes is kinda weird, it should sell something you've already discovered
-- that is very weak"): the per-rarity "Sell duplicates / Sell all" modes, the odds threshold and
-- the "sell every duplicate" switch are gone. There is one rule: sell WEAK finds. A find is weak
-- when Equip Best would not put it on your board (it earns less than every relic it would have to
-- replace, or its stack is already full) and every unlocked pedestal already has a relic. A first
-- discovery is never weak: the Codex records it either way, but you'd want to see it.
--
-- Dec 9 (Denis: "why is it that they're not getting auto sold"): keeping EVERY mutated find was
-- on by default (ProtectMutated), so weak mutated Commons piled up. The switch is now KeepMutated,
-- off by default (a new key, so every save starts from the new default). The first copy of each
-- variant (relic + mutation) is still always kept, and a strong mutated find goes on the board, so
-- only weak duplicate variants sell.
--
-- Precedence (first match wins):
--   1. Favorite relic (relic + mutation + size)     -> keep
--   2. First discovery                              -> keep
--   3. First of this variant, or an exclusive one   -> keep
--   4. Mutated, if KeepMutated is on                -> keep
--   5. Huge / Titanic, if ProtectSized is on        -> keep
--   6. Its rarity is KeepFrom or rarer              -> keep
--   7. Weak, with SellWeak on                       -> sell
--   8. Otherwise                                     -> keep
-- Displayed and locked items never reach decide(); the Codex records a find before this runs.
-- CodexSizes is written at grant time and is never cleared by selling.

local AutoSell = {}

export type Rules = {
	-- The one switch: sell finds too weak for your board.
	SellWeak: boolean,
	-- Finds of this rarity or rarer are always kept (a tier id).
	KeepFrom: string,
	-- Keep every mutated find, weak or not (off by default since Dec 9).
	KeepMutated: boolean,
	ProtectSized: boolean,
}

export type Facts = {
	First: boolean,
	-- First time this relic was found with this mutation (a new Codex variant), or an exclusive variant
	-- (shop pack or event; never rolled, so every copy is kept).
	NewVariant: boolean?,
	Favorite: boolean,
	Mutated: boolean,
	-- Huge / Titanic stamp.
	Sized: boolean,
	-- Its rarity is the rules' KeepFrom or rarer (AutoSell.keepsTier).
	KeepTier: boolean,
	-- Equip Best would not place it and the board has no empty pedestal.
	Weak: boolean,
}

export type Reason = "Favorite" | "FirstDiscovery" | "NewVariant" | "Mutated" | "Sized" | "KeepTier" | "Weak" | "NoRule"

AutoSell.ReasonText = {
	Favorite = "favorite",
	FirstDiscovery = "first discovery",
	NewVariant = "new variant",
	Mutated = "mutated",
	Sized = "Huge/Titanic",
	KeepTier = "rarity kept",
	Weak = "too weak for your board",
	NoRule = "auto-sell is off",
	InventoryFull = "inventory full",
} :: { [string]: string }

-- Auto-selling is opt-in (Backpack > Auto-sell); Legendary and rarer are always kept by default.
function AutoSell.defaults(tierIds: { string }): Rules
	return {
		SellWeak = false,
		KeepFrom = if table.find(tierIds, "Legendary") then "Legendary" else tierIds[#tierIds],
		KeepMutated = false,
		ProtectSized = true,
	}
end

-- Builds a clean rule set from untrusted input; anything missing or invalid falls back to `base`.
-- Old saves still carry the pre-Dec 8 fields (Tiers, SellAllDuplicates...) and the pre-Dec 9
-- ProtectMutated; they are ignored.
function AutoSell.sanitize(raw: any, tierIds: { string }, base: Rules): Rules
	local source = if type(raw) == "table" then raw else {}
	local function flag(value: any, fallback: boolean): boolean
		return if type(value) == "boolean" then value else fallback
	end
	local keepFrom = source.KeepFrom
	if type(keepFrom) ~= "string" or not table.find(tierIds, keepFrom) then
		keepFrom = base.KeepFrom
	end
	return {
		SellWeak = flag(source.SellWeak, base.SellWeak),
		KeepFrom = keepFrom,
		KeepMutated = flag(source.KeepMutated, base.KeepMutated),
		ProtectSized = flag(source.ProtectSized, base.ProtectSized),
	}
end

-- True when `tierId` is the rules' KeepFrom rarity or rarer (`tierIds` is common -> rare).
function AutoSell.keepsTier(rules: Rules, tierId: string, tierIds: { string }): boolean
	local index = table.find(tierIds, tierId) or 1
	local from = table.find(tierIds, rules.KeepFrom) or #tierIds
	return index >= from
end

-- Returns (sell?, reason).
function AutoSell.decide(rules: Rules, facts: Facts): (boolean, Reason)
	if facts.Favorite then
		return false, "Favorite"
	end
	if facts.First then
		return false, "FirstDiscovery"
	end
	if facts.NewVariant then
		return false, "NewVariant"
	end
	if facts.Mutated and rules.KeepMutated then
		return false, "Mutated"
	end
	if facts.Sized and rules.ProtectSized then
		return false, "Sized"
	end
	if facts.KeepTier then
		return false, "KeepTier"
	end
	if facts.Weak and rules.SellWeak then
		return true, "Weak"
	end
	return false, "NoRule"
end

export type Copy = {
	Uid: number,
	-- On a pedestal: not in the backpack at all.
	Displayed: boolean,
	Locked: boolean,
	Favorite: boolean,
	Floating: boolean,
	-- Equip Best would not place it (and the board has no empty pedestal).
	Weak: boolean,
	Sized: boolean?,
}

-- The Backpack's "Sell weak" button (was "Sell all", Dec 8): every weak copy in the backpack except
-- locked, favorite and floating ones. Huge and Titanic sell too when weak (the confirm tap names
-- them); lock or favorite a relic to keep it. Relics on pedestals aren't in the backpack.
function AutoSell.sellWeak(copies: { Copy }): { number }
	local sell = {}
	for _, copy in copies do
		if copy.Weak and not (copy.Displayed or copy.Locked or copy.Favorite or copy.Floating) then
			table.insert(sell, copy.Uid)
		end
	end
	return sell
end

-- Favorites are per relic + mutation + size, so future matching copies are protected too.
function AutoSell.favoriteKey(relicId: string, mutationId: string?, sizeId: string?): string
	local key = if mutationId then `{relicId}|{mutationId}` else relicId
	if sizeId == "Huge" or sizeId == "Titanic" then
		return `{key}|{sizeId}`
	end
	return key
end

return AutoSell
