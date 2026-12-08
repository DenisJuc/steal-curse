local IncomeWindow = require("../../src/shared/IncomeWindow")
local expect = require("../lib/expect")

return {
	{
		Name = "rewards pay the last 5 minutes' average, never above the rate now",
		Run = function()
			local w = IncomeWindow.new(300)
			expect.equal(IncomeWindow.rewardRate(w, 50), 50, "nothing recorded: current rate")
			for _ = 1, 300 do
				IncomeWindow.add(w, 1, 100)
			end
			expect.near(IncomeWindow.average(w, 0), 100, 1e-9, "steady 100")
			-- A big upgrade: income jumps to 10,000 for the last 30 s.
			for _ = 1, 30 do
				IncomeWindow.add(w, 1, 10000)
			end
			local rate = IncomeWindow.rewardRate(w, 10000)
			expect.truthy(rate < 1200 and rate > 1000, `jump is averaged in, got {rate}`)
			-- Income falls (relic swapped out): pay the lower rate now.
			expect.equal(IncomeWindow.rewardRate(w, 20), 20, "never above current")
			expect.truthy(#w.Samples <= 301, "old samples dropped")
		end,
	},
	{
		Name = "window ignores bad samples and keeps its span",
		Run = function()
			local w = IncomeWindow.new(10)
			IncomeWindow.add(w, 0, 5)
			IncomeWindow.add(w, 1, 0 / 0)
			expect.equal(w.Span, 0, "zero dt and NaN ignored")
			for _ = 1, 25 do
				IncomeWindow.add(w, 1, 7)
			end
			expect.truthy(w.Span <= 10 + 1e-9 and w.Span >= 9, `span ~10, got {w.Span}`)
			expect.near(IncomeWindow.average(w, 0), 7, 1e-9, "average 7")
		end,
	},
}
