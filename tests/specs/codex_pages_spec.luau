-- The HUD Codex chip counts every page (Dec 14): sizes and mutations too.

local CodexPages = require("../../src/shared/CodexPages")
local expect = require("../lib/expect")

local tiers = { a = "Common", b = "Legendary" }
local function tierOf(id: string): string?
	return tiers[id]
end
local chance = { Common = { Huge = 0.01 }, Legendary = { Huge = 0.01, Titanic = 0.001 } }

return {
	{
		Name = "pages: Normal for all, sizes only where the tier rolls them, x(1 + mutations)",
		Run = function()
			local _, total = CodexPages.count({ Discovered = {} }, { "a", "b" }, tierOf, chance, { "Huge", "Titanic" }, { "Golden", "Corrupted" })
			-- a: Normal, Huge = 2 pages; b: Normal, Huge, Titanic = 3 pages; each x3.
			expect.equal(total, 15, "total")
			local _, flat = CodexPages.count({ Discovered = {} }, { "a", "b" }, tierOf, nil, { "Huge", "Titanic" }, { "Golden" })
			expect.equal(flat, 4, "sizes off: Normal only")
		end,
	},
	{
		Name = "found: base, sizes and size x mutation pairs",
		Run = function()
			local saved = {
				Discovered = { a = 1, b = 1 },
				Sizes = { b = { Huge = 1 } },
				Variants = { a = { Normal = { Golden = 1 } }, b = { Huge = { Corrupted = 1, Golden = 1 } } },
			}
			local found = CodexPages.count(saved, { "a", "b" }, tierOf, chance, { "Huge", "Titanic" }, { "Golden", "Corrupted" })
			expect.equal(found, 6, "2 base + 1 Huge + 3 variants")
		end,
	},
}
