-- Every page the Codex can fill (the HUD's Codex chip, Dec 14 Denis: "codex is still x/100 but we
-- have more, this is only for normals"): each relic Normal, Huge and Titanic (a size only for tiers
-- that roll it, as the Codex grid lists them), and each rolling mutation at each of those sizes.
-- Exclusive variants (Moonlit, Sunlit) are left out: they are bought or gifted, not found.
-- Pure so Lune tests cover it.

local CodexPages = {}

export type Saved = {
	Discovered: { [string]: any },
	Sizes: { [string]: { [string]: any } }?,
	Variants: { [string]: { [string]: { [string]: any } } }?,
}

-- ids: every relic id; tierOf: relic id -> tier; sizeChance: [tier][size] = chance (nil when sizes
-- are off); sizes: the non-Normal sizes; mutations: the rolling mutation ids.
function CodexPages.count(
	saved: Saved,
	ids: { string },
	tierOf: (string) -> string?,
	sizeChance: { [string]: { [string]: number } }?,
	sizes: { string },
	mutations: { string }
): (number, number)
	local found, total = 0, 0
	local sizesSeen = saved.Sizes or {}
	local variants = saved.Variants or {}
	for _, id in ids do
		local pages = { "Normal" }
		if sizeChance then
			local tier = tierOf(id)
			local row = tier and sizeChance[tier]
			for _, size in sizes do
				if row and (row[size] or 0) > 0 then
					table.insert(pages, size)
				end
			end
		end
		for _, size in pages do
			total += 1 + #mutations
			local seen = if size == "Normal" then saved.Discovered[id] ~= nil else (sizesSeen[id] or {})[size] ~= nil
			if seen then
				found += 1
			end
			local bySize = variants[id] and variants[id][size]
			if bySize then
				for _, mutation in mutations do
					if bySize[mutation] ~= nil then
						found += 1
					end
				end
			end
		end
	end
	return found, total
end

return CodexPages
