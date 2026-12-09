-- Codex fill rules (Dec 9): missing relics first and the guaranteed missing find.

local CodexFill = require("../../src/shared/CodexFill")
local Config = require("../../src/shared/Config")
local expect = require("../lib/expect")

local LIMIT = Config.CodexFill.RepeatsBeforeMissing

return {
	{
		Name = "config: the approved Dec 9 numbers (x5 every roll, x10 hunts, 12th find guaranteed)",
		Run = function()
			expect.equal(Config.CodexFill.UndiscoveredWeight, 5, "every roll x5")
			expect.equal(Config.Hunt.UndiscoveredWeight, 10, "hunts x10")
			expect.equal(LIMIT, 11, "11 repeats, then the 12th find is missing")
		end,
	},
	{
		Name = "the find after LIMIT repeats is forced to a missing relic",
		Run = function()
			local pity = {}
			for index = 1, LIMIT do
				expect.equal(CodexFill.step(pity, "Common", false, true, LIMIT), false, `repeat {index}`)
			end
			expect.equal(pity.Common, LIMIT, "count")
			expect.equal(CodexFill.step(pity, "Common", false, true, LIMIT), true, "forced")
			expect.equal(pity.Common, 0, "reset after the forced find")
		end,
	},
	{
		Name = "a new relic resets the count; rarities count apart",
		Run = function()
			local pity = {}
			for _ = 1, LIMIT - 1 do
				CodexFill.step(pity, "Common", false, true, LIMIT)
			end
			CodexFill.step(pity, "Rare", false, true, LIMIT)
			expect.equal(CodexFill.step(pity, "Common", true, true, LIMIT), false, "new relic")
			expect.equal(pity.Common, 0, "Common reset")
			expect.equal(pity.Rare, 1, "Rare untouched")
		end,
	},
	{
		Name = "a complete set never forces and drops its count",
		Run = function()
			local pity = { Common = LIMIT }
			expect.equal(CodexFill.step(pity, "Common", false, false, LIMIT), false, "complete set")
			expect.equal(pity.Common, nil, "count dropped")
		end,
	},
	{
		Name = "missing lists only unfound ids",
		Run = function()
			local missing = CodexFill.missing({ "A", "B", "C" }, { B = 1 })
			expect.equal(#missing, 2, "two missing")
			expect.equal(missing[1], "A", "A")
			expect.equal(missing[2], "C", "C")
		end,
	},
	{
		Name = "with the guarantee no rarity goes more than LIMIT repeats without a new relic",
		Run = function()
			-- 17 relics, one far rarer than the rest (like the rarest Common): without the rule the
			-- last one can take hundreds of finds; with it, at most LIMIT repeats in a row.
			local weights = {}
			for index = 1, 17 do
				weights[index] = if index == 17 then 0.02 else 1
			end
			local seed = 12345
			local function nextNumber(): number
				seed = (seed * 1103515245 + 12345) % 2147483648
				return seed / 2147483648
			end
			local function pick(): number
				local total = 0
				for _, w in weights do
					total += w
				end
				local target = nextNumber() * total
				for index, w in weights do
					target -= w
					if target < 0 then
						return index
					end
				end
				return #weights
			end
			local found, pity, dry, worst = {}, {}, 0, 0
			local count = 0
			while count < 17 do
				local index = pick()
				local isNew = found[index] == nil
				if CodexFill.step(pity, "Common", isNew, true, LIMIT) then
					for candidate = 1, 17 do
						if not found[candidate] then
							index, isNew = candidate, true
							break
						end
					end
				end
				if isNew then
					found[index] = true
					count += 1
					dry = 0
				else
					dry += 1
					worst = math.max(worst, dry)
				end
			end
			expect.truthy(worst <= LIMIT, `longest dry run {worst}`)
		end,
	},
}
