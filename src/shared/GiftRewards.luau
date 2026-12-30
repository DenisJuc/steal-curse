-- Free gift rules shared by the server (PlaytimeService pays) and the Gifts menu (GiftPanel shows).
-- A gift (Config.PlaytimeGifts, Config.LoginCalendar, a Config.MysteryGifts outcome) is a table of
-- parts:
--   Potions = { [itemId] = count }    CEMinutes = minutes of current income
--   Slip = tier id                    a Fortune Slip: a free roll that can't land below that tier
--   Mystery = pool id                 one weighted outcome of Config.MysteryGifts[pool]
--   Lantern = Config.Lanterns id      Title = a title earned for good
-- Pure (no Roblox services), so specs can check the config and the odds.

local GiftRewards = {}

export type Gift = {
	Potions: { [string]: number }?,
	CEMinutes: number?,
	Slip: string?,
	Mystery: string?,
	Lantern: string?,
	Title: string?,
}
export type Outcome = Gift & { Weight: number }

-- The tier a Fortune Slip of `tier` really rolls at after `rebirths` Rebirths: `floors` (Config.
-- SlipFloors, { Rebirths, Tier } rising) can lift it, never lower it. `tierIds` is common -> rare.
-- `held`: for a slip already in the Backpack, which a NewOnly floor leaves as it is.
function GiftRewards.slipTier(
	tier: string,
	rebirths: number,
	floors: { { Rebirths: number, Tier: string, NewOnly: boolean? } },
	tierIds: { string },
	held: boolean?
): string
	local best = table.find(tierIds, tier) or 1
	for _, floor in floors do
		local index = table.find(tierIds, floor.Tier)
		if rebirths >= floor.Rebirths and not (held and floor.NewOnly) and index and index > best then
			best = index
		end
	end
	return tierIds[best] or tier
end

-- One outcome of a mystery pool by weight, and its index.
function GiftRewards.pick(pool: { Outcome }, nextNumber: () -> number): (Outcome, number)
	local total = 0
	for _, outcome in pool do
		total += outcome.Weight
	end
	local target = nextNumber() * total
	for index, outcome in pool do
		target -= outcome.Weight
		if target < 0 then
			return outcome, index
		end
	end
	return pool[#pool], #pool
end

export type OddsGroup = { Kind: string, Tier: string?, Item: string?, Chance: number }

-- A pool's odds grouped the way the tile shows them: each potion, CE, each Fortune Slip tier.
-- Chances add up to 1, in pool order of first appearance. A potion outcome is expected to hold one
-- kind of potion (gift_rewards_spec checks the config).
function GiftRewards.odds(pool: { Outcome }): { OddsGroup }
	local total = 0
	for _, outcome in pool do
		total += outcome.Weight
	end
	local groups: { OddsGroup } = {}
	local byKey: { [string]: OddsGroup } = {}
	for _, outcome in pool do
		local kind, tier, item
		if outcome.Slip then
			kind, tier = "Slip", outcome.Slip
		elseif outcome.Potions then
			kind = "Potion"
			for id in outcome.Potions do
				item = if item == nil or id < item then id else item
			end
		elseif outcome.CEMinutes then
			kind = "CE"
		else
			kind = "Other"
		end
		local key = kind .. (tier or "") .. (item or "")
		local group = byKey[key]
		if not group then
			group = { Kind = kind, Tier = tier, Item = item, Chance = 0 }
			byKey[key] = group
			table.insert(groups, group)
		end
		group.Chance += if total > 0 then outcome.Weight / total else 0
	end
	return groups
end

-- "60%", "9%", "1%", "0.5%"
function GiftRewards.percent(chance: number): string
	local value = chance * 100
	if value >= 1 or value == 0 then
		return `{math.floor(value + 0.5)}%`
	end
	return `{string.format("%.1f", value)}%`
end

-- Problems with gift config (unknown tier, pool, lantern, potion), for specs. `known` gives the
-- valid ids: { Tiers, Pools, Lanterns, Items } as sets.
function GiftRewards.validate(gifts: { Gift }, known: { [string]: { [string]: boolean } }, where: string): { string }
	local problems = {}
	for index, gift in gifts do
		local at = `{where}[{index}]`
		if gift.Slip and not known.Tiers[gift.Slip] then
			table.insert(problems, `{at}: unknown Slip tier {gift.Slip}`)
		end
		if gift.Mystery and not known.Pools[gift.Mystery] then
			table.insert(problems, `{at}: unknown Mystery pool {gift.Mystery}`)
		end
		if gift.Lantern and not known.Lanterns[gift.Lantern] then
			table.insert(problems, `{at}: unknown Lantern {gift.Lantern}`)
		end
		for id in gift.Potions or {} do
			if not known.Items[id] then
				table.insert(problems, `{at}: unknown potion {id}`)
			end
		end
		if not (gift.Potions or gift.CEMinutes or gift.Slip or gift.Mystery or gift.Lantern or gift.Title) then
			table.insert(problems, `{at}: gives nothing`)
		end
	end
	return problems
end

return GiftRewards
