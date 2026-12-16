-- Paid random items policy (Dec 15, Denis: "grey out for restricted and add details too").
-- Roblox treats luck boosts sold for Robux as paid random items: the odds have to be shown as
-- percentages before the purchase, with what the boost changes, and players whose region restricts
-- paid random items (PolicyService ArePaidRandomItemsRestricted) can't buy them. This module is the
-- pure part: which shop items count (Config.PaidRandom), the rarity odds for one luck value, the
-- luck a boost would give, and the percent text. No Roblox APIs, so Lune specs require it directly.

local requireShared = if script ~= nil
	then function(name: string): any
		return require((script :: any).Parent[name])
	end
	else function(name: string): any
		return (require :: any)(`./{name}`)
	end
local Config = requireShared("Config")
local RarityConfig = requireShared("RarityConfig")
local RelicConfig = requireShared("RelicConfig")
local RollMath = requireShared("RollMath")

local LuckOdds = {}

export type Row = { Id: string, Name: string, Probability: number }

-- What buying `name` changes (nil = not a paid random item).
function LuckOdds.effectOf(name: string): any
	return Config.PaidRandom.Items[name]
end

function LuckOdds.isRegulated(name: string): boolean
	return Config.PaidRandom.Items[name] ~= nil
end

-- Chance of each rarity for one roll in `ctx`, in rarity order. They sum to 1 (the sampler's own
-- mass, so Ladder and SoftCap both match what the server rolls).
function LuckOdds.tierRows(ctx: RollMath.Context): { Row }
	local byTier: { [string]: number } = {}
	for _, outcome in RollMath.distribution(ctx) do
		local relic = RelicConfig.ById[outcome.RelicId]
		if relic then
			byTier[relic.Tier] = (byTier[relic.Tier] or 0) + outcome.Probability
		end
	end
	local rows = {}
	for _, tier in RarityConfig.Tiers do
		table.insert(rows, { Id = tier.Id, Name = tier.Name or tier.Id, Probability = byTier[tier.Id] or 0 })
	end
	return rows
end

-- The full luck you'd have with this luck boost. `sources` = the LuckSources attribute list
-- ({ Name, Value }). `active` = this very boost is already running: buying it again adds time, never
-- more luck. A potion or Server Luck replaces its source's factor (they don't stack); an event
-- multiplies with the other running events, under Config.Luck.MaxEvent.
function LuckOdds.luckWith(
	fullLuck: number,
	sources: { { Name: string, Value: number } },
	source: string,
	factor: number,
	active: boolean?
): number
	if active then
		return fullLuck
	end
	local current = 1
	for _, entry in sources do
		if type(entry) == "table" and entry.Name == source and type(entry.Value) == "number" and entry.Value > 0 then
			current = entry.Value
		end
	end
	local nextFactor = if source == "Event" then math.min(Config.Luck.MaxEvent, current * factor) else factor
	return fullLuck / current * math.max(current, nextFactor)
end

export type RelicRow = { Id: string, Name: string, Probability: number, Found: boolean }

-- Each relic's chance for one roll in `ctx`, by rarity, the way RollService picks it: the rarity
-- by the sampler, then inside the rarity relics you haven't found yet weigh x`undiscoveredWeight`
-- (SoftCapRarity.favourUndiscovered; nothing changes when the rarity is all found or all new).
-- Also returns each mutation's chance per roll: a relic's first find is never mutated.
function LuckOdds.relicRows(
	ctx: RollMath.Context,
	discovered: { [string]: any },
	undiscoveredWeight: number
): ({ [string]: { RelicRow } }, { [string]: number })
	local base: { [string]: number } = {}
	for _, outcome in RollMath.distribution(ctx) do
		base[outcome.RelicId] = (base[outcome.RelicId] or 0) + outcome.Probability
	end
	local byTier: { [string]: { RelicRow } } = {}
	local mutations: { [string]: number } = {}
	for _, tier in RarityConfig.Tiers do
		local rows: { RelicRow } = {}
		local mass, weighted, hasNew, hasOld = 0, 0, false, false
		for _, relic in RelicConfig.Relics do
			if relic.Tier == tier.Id then
				local found = discovered[relic.Id] ~= nil
				local p = base[relic.Id] or 0
				mass += p
				weighted += p * (if found then 1 else undiscoveredWeight)
				hasNew = hasNew or not found
				hasOld = hasOld or found
				table.insert(rows, { Id = relic.Id, Name = relic.Name, Probability = p, Found = found })
			end
		end
		if hasNew and hasOld and weighted > 0 then
			for _, row in rows do
				row.Probability = mass * row.Probability * (if row.Found then 1 else undiscoveredWeight) / weighted
			end
		end
		local mutationOdds = RollMath.mutationProbabilities(ctx, tier.Id)
		for _, row in rows do
			if row.Found then
				for id, share in mutationOdds do
					if id ~= "Normal" then
						mutations[id] = (mutations[id] or 0) + row.Probability * share
					end
				end
			end
		end
		table.sort(rows, function(a, b)
			if a.Probability ~= b.Probability then
				return a.Probability > b.Probability
			end
			return a.Name < b.Name
		end)
		byTier[tier.Id] = rows
	end
	return byTier, mutations
end

-- Percent text with at least 4 significant digits under 1% (Roblox's disclosure guidance for long
-- decimals): "82.40%", "0.4200%", "0.00000000000001818%". Only an exact 0 / 1 reads "0%" / "100%".
function LuckOdds.percent(p: number): string
	if p ~= p or p <= 0 then
		return "0%"
	elseif p >= 1 then
		return "100%"
	end
	local pct = p * 100
	if pct >= 1 then
		local text = string.format("%.2f%%", pct)
		return if text == "100.00%" then "99.99%" else text
	end
	local digits = math.min(40, -math.floor(math.log10(pct)) + 3)
	return string.format(`%.{digits}f%%`, pct)
end

return LuckOdds
