--!strict
-- Codex fill (Dec 9, Denis: "big games ... you might skip some tiers but you always find the ones
-- you were missing and in the end it evens out in the Codex").
--
-- Two rules, both inside the rarity that was already rolled (rarity odds never change):
-- 1. Missing first: relics you have not found yet weigh more in the pick inside that rarity
--    (Config.CodexFill.UndiscoveredWeight on every roll, Config.Hunt.UndiscoveredWeight on hunts).
-- 2. Guarantee: after Config.CodexFill.RepeatsBeforeMissing repeats in a rarity whose set is not
--    complete, the next find in that rarity is a missing relic. The count is per rarity, saved
--    (data.CodexPity), kept through Rebirths, reset by any new relic of that rarity, and dropped once
--    the set is complete.
-- Pure: RollService applies it, the Lune specs and sims drive it directly.

local CodexFill = {}

export type Pity = { [string]: number }

-- Ids in `ids` with no entry in `discovered`.
function CodexFill.missing(ids: { string }, discovered: { [string]: any }): { string }
	local out = {}
	for _, id in ids do
		if discovered[id] == nil then
			table.insert(out, id)
		end
	end
	return out
end

-- Counts one find of `tier` and says whether it must be swapped for a missing relic.
-- `isNew`: the rolled relic was not found before. `hasMissing`: the tier's set had a gap before
-- this find. Updates `pity` in place.
function CodexFill.step(pity: Pity, tier: string, isNew: boolean, hasMissing: boolean, limit: number): boolean
	if not hasMissing then
		pity[tier] = nil
		return false
	end
	if isNew then
		pity[tier] = 0
		return false
	end
	local repeats = pity[tier] or 0
	if repeats >= limit then
		pity[tier] = 0
		return true
	end
	pity[tier] = repeats + 1
	return false
end

return CodexFill
