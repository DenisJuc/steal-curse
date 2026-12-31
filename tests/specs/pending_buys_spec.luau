-- PendingBuys: every tap on an upgrade counts at once, the server hears of them in bundles, and what
-- it refuses goes back.

local PendingBuys = require("../../src/shared/PendingBuys")
local expect = require("../lib/expect")

return {
	{
		Name = "taps count at once and are asked for in one bundle",
		Run = function()
			local l = PendingBuys.new()
			PendingBuys.known(l, "CoreLuck", 3)
			for cost = 10, 14 do
				PendingBuys.add(l, "CoreLuck", cost)
			end
			expect.equal(l.Shown.CoreLuck, 8, "shown rank")
			expect.equal(PendingBuys.owed(l), 60, "owed")
			local id, count = PendingBuys.take(l, 25)
			expect.equal(id, "CoreLuck", "id")
			expect.equal(count, 5, "one bundle")
			expect.equal((PendingBuys.take(l, 25)), nil, "nothing left to ask")
		end,
	},
	{
		Name = "what the server has taken stops being owed, taps from meanwhile stay",
		Run = function()
			local l = PendingBuys.new()
			PendingBuys.add(l, "CoreLuck", 10)
			PendingBuys.take(l, 25)
			PendingBuys.add(l, "CoreLuck", 11)
			PendingBuys.add(l, "CoreLuck", 12)
			PendingBuys.known(l, "CoreLuck", 1)
			expect.equal(l.Shown.CoreLuck, 3, "the shown rank does not move")
			expect.equal(PendingBuys.owed(l), 23, "only the first is paid")
			PendingBuys.known(l, "CoreLuck", 1)
			expect.equal(PendingBuys.owed(l), 23, "the same rank again changes nothing")
			expect.equal(PendingBuys.answered(l), 0, "nothing refused")
			local _, count = PendingBuys.take(l, 25)
			expect.equal(count, 2, "the rest goes next")
		end,
	},
	{
		Name = "bundles keep the order across upgrades and the limit",
		Run = function()
			local l = PendingBuys.new()
			for _, id in { "A", "A", "B", "A" } do
				PendingBuys.add(l, id, 1)
			end
			local id, count = PendingBuys.take(l, 25)
			expect.equal(`{id}{count}`, "A2", "first run")
			id, count = PendingBuys.take(l, 25)
			expect.equal(`{id}{count}`, "B1", "then the one it opened")
			id, count = PendingBuys.take(l, 25)
			expect.equal(`{id}{count}`, "A1", "then back")
			for _ = 1, 30 do
				PendingBuys.add(l, "C", 1)
			end
			id, count = PendingBuys.take(l, 25)
			expect.equal(`{id}{count}`, "C25", "no more than the server takes")
		end,
	},
	{
		Name = "a refused buy puts the rank back, with everything built on it",
		Run = function()
			local l = PendingBuys.new()
			PendingBuys.known(l, "CoreLuck", 5)
			for _ = 1, 3 do
				PendingBuys.add(l, "CoreLuck", 10)
			end
			PendingBuys.take(l, 25)
			PendingBuys.add(l, "ScanSpeed", 4)
			-- Only two of the three could be paid.
			PendingBuys.known(l, "CoreLuck", 7)
			expect.equal(PendingBuys.answered(l), 1, "one refused")
			expect.equal(l.Shown.CoreLuck, 7, "back to the server's rank")
			expect.equal(l.Shown.ScanSpeed, 0, "the tap behind it too")
			expect.equal(PendingBuys.owed(l), 0, "nothing owed")
		end,
	},
	{
		Name = "a Rebirth drops what was on its way",
		Run = function()
			local l = PendingBuys.new()
			PendingBuys.known(l, "CoreLuck", 17)
			PendingBuys.add(l, "CoreLuck", 10)
			PendingBuys.take(l, 25)
			PendingBuys.add(l, "CoreLuck", 11)
			PendingBuys.known(l, "CoreLuck", 0)
			expect.equal(l.Shown.CoreLuck, 0, "starts again")
			expect.equal(PendingBuys.answered(l), 0, "no refusal shown for it")
		end,
	},
}
