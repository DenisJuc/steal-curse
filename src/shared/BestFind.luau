-- A player's best find for the hub's Best Find board and plinth (Dec 14, Denis: "instead of
-- showing only rarest find show the absolute best, for example a huge with a divine mutation, the
-- chance it got"). Every find the Codex remembers (a relic, a size of it, a size with a mutation)
-- is scored by its whole chance: 1 in (relic odds / size chance / mutation share). Exclusive
-- variants (Moonlit, Sunlit) are bought or gifted, so their mutation adds nothing.
-- Pure so Lune tests cover it.

local BestFind = {}

export type Saved = {
	Discovered: { [string]: any },
	Sizes: { [string]: { [string]: any } }?,
	Variants: { [string]: { [string]: { [string]: any } } }?,
}

export type Odds = {
	-- 1 in N for the relic itself (0 when unknown).
	OneIn: (relicId: string) -> number,
	-- Chance a find of this relic is this size, "Normal" included (nil or 0 = unknown / can't roll).
	SizeChance: (relicId: string, size: string) -> number?,
	-- Share of this relic's finds with this mutation (nil = not a rolling mutation).
	MutationChance: (relicId: string, mutation: string) -> number?,
}

export type Find = { RelicId: string, Size: string?, Mutation: string?, OneIn: number }

function BestFind.oneIn(relicId: string, size: string?, mutation: string?, odds: Odds): number
	local n = odds.OneIn(relicId)
	if not (n > 0) then
		return 0
	end
	if size then
		local chance = odds.SizeChance(relicId, size)
		if chance and chance > 0 then
			n /= chance
		end
	end
	if mutation then
		local chance = odds.MutationChance(relicId, mutation)
		if chance and chance > 0 then
			n /= chance
		end
	end
	return n
end

-- The best find in `saved`, or nil when there is none.
function BestFind.best(saved: Saved, odds: Odds): Find?
	local best: Find? = nil
	local function consider(relicId: string, size: string?, mutation: string?)
		local n = BestFind.oneIn(relicId, size, mutation, odds)
		if n > 0 and (best == nil or n > (best :: Find).OneIn) then
			best = { RelicId = relicId, Size = size, Mutation = mutation, OneIn = n }
		end
	end
	for relicId in saved.Discovered do
		consider(relicId, nil, nil)
	end
	for relicId, sizes in saved.Sizes or {} do
		for size in sizes do
			consider(relicId, size, nil)
		end
	end
	for relicId, sizes in saved.Variants or {} do
		for size, mutations in sizes do
			for mutation in mutations do
				consider(relicId, size, mutation)
			end
		end
	end
	return best
end

-- "Huge Divine Tengen's Nichirin Cleavers" (Normal and no mutation: just the name).
function BestFind.title(name: string, size: string?, mutationName: string?): string
	local parts = {}
	if size and size ~= "Normal" then
		table.insert(parts, size)
	end
	if mutationName then
		table.insert(parts, mutationName)
	end
	table.insert(parts, name)
	return table.concat(parts, " ")
end

-- Ordered data stores keep whole numbers (int64): the board saves log10(1 in N) x Scale, so a
-- Titanic mutated Cosmic still fits and the order is the same.
BestFind.Scale = 1e6

function BestFind.encode(oneIn: number): number
	return if oneIn > 1 then math.floor(math.log10(oneIn) * BestFind.Scale + 0.5) else 0
end

function BestFind.decode(value: number): number
	return if value > 0 then 10 ^ (value / BestFind.Scale) else 0
end

-- What the best-find store saves next to the score: "relic|size|mutation".
function BestFind.pack(find: Find): string
	return `{find.RelicId}|{find.Size or ""}|{find.Mutation or ""}`
end

function BestFind.unpack(text: string): (string?, string?, string?)
	local relicId, size, mutation = string.match(text, "^([^|]+)|([^|]*)|([^|]*)$")
	if not relicId then
		return nil, nil, nil
	end
	return relicId, if size == "" then nil else size, if mutation == "" then nil else mutation
end

return BestFind
