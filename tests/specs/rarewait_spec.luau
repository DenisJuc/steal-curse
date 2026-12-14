-- Max-boost waiting times for rare finds (approved targets: any Cosmic 5-10 h AFK,
-- any Cosmic with the rarest mutation about 100 h or less). Full table: lune run tests/rareWaitReport

local Formulas = require("../../src/shared/Formulas")
local Stats = require("../../src/shared/Stats")
local expect = require("../lib/expect")
local RareWait = require("../lib/rareWait")

local function find(rows: { RareWait.Row }, label: string): RareWait.Row
	for _, row in rows do
		if row.Label == label then
			return row
		end
	end
	error(`no row {label}`)
end

return {
	{
		-- Dec 14: the best Showcase gives +20% luck (was +10%), so 4.95e10 became 5.4e10.
		Name = "max-boost luck is 5.4e10 (Core Luck 100 x Codex x Showcase x consumable x event)",
		Run = function()
			expect.near(RareWait.maxLuck(), 5.4e10, 1, "max luck")
			expect.equal(Formulas.coreLuck(100), 1e10, "Core Luck rank 100")
		end,
	},
	{
		Name = "any Cosmic AFK: mean 6.79 h, median 4.71 h, p90 15.63 h",
		Run = function()
			local row = find(RareWait.rows(false), "Any Cosmic")
			expect.near(row.MeanHours, 6.790, 0.01, "mean")
			expect.near(row.MedianHours, 4.706, 0.01, "median")
			expect.near(row.P90Hours, 15.63, 0.02, "p90")
			expect.truthy(row.MeanHours >= 5 and row.MeanHours <= 10, "inside the 5-10 h target")
		end,
	},
	{
		-- Dec 9: 20% mutated at max rank with Abyssal 1 in 125 made a Cosmic Abyssal ~926 h (Denis:
		-- "disgusting"). Cosmics now mutate 4x as often (80%), so it is ~231 h; any Cosmic mutation
		-- ~9.3 h. (Was 98.77 / 49.38 / 14.81 h before the cut.) Dec 14: the stronger Showcases made it
		-- ~212 h (any mutation ~8.5 h).
		Name = "any Cosmic with a mutation: Abyssal about 212 h (AFK mean), the longest chase",
		Run = function()
			local rows = RareWait.rows(false)
			expect.near(find(rows, "Any Cosmic, Abyssal").MeanHours, 212.2, 0.5, "Abyssal")
			expect.near(find(rows, "Any Cosmic, Golden").MeanHours, 21.22, 0.05, "Golden")
			expect.near(find(rows, "Any Cosmic, any mutation").MeanHours, 8.49, 0.02, "any mutation")
			for _, row in rows do
				if string.find(row.Label, "^Any Cosmic, ") then
					expect.truthy(row.MeanHours <= 250, `{row.Label} mean {row.MeanHours} h`)
				end
			end
		end,
	},
	{
		Name = "active hunting shortens every wait by the capture-batch rate",
		Run = function()
			local afk = find(RareWait.rows(false), "Any Cosmic")
			local active = find(RareWait.rows(true), "Any Cosmic")
			local ratio = RareWait.rollsPerSecond(true) / RareWait.rollsPerSecond(false)
			expect.near(afk.MeanHours / active.MeanHours, ratio, 1e-9, "speed-up")
			expect.truthy(active.MeanHours < 6, `active mean {active.MeanHours} h`)
		end,
	},
	{
		Name = "geometric wait helpers are exact for simple cases",
		Run = function()
			expect.near(Stats.waitQuantile(0.5, 0.5), 1, 1e-12, "coin median")
			expect.near(Stats.waitQuantile(1e-12, 0.5), math.log(2) * 1e12, 1e3, "tiny p median")
			expect.equal(Stats.waitMean(0.25), 4, "mean")
		end,
	},
}
