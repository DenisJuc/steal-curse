-- Number and odds formatting.

local Format = require("../../src/shared/Format")
local expect = require("../lib/expect")

return {
	{
		Name = "numbers use short suffixes up to quadrillions",
		Run = function()
			expect.equal(Format.number(0), "0")
			expect.equal(Format.number(7), "7")
			expect.equal(Format.number(45), "45")
			expect.equal(Format.number(999), "999")
			expect.equal(Format.number(1500), "1.5K")
			expect.equal(Format.number(25000), "25K")
			expect.equal(Format.number(1e7), "10M")
			expect.equal(Format.number(1e11), "100B")
			expect.equal(Format.number(1.32e15), "1.32Qd")
			expect.equal(Format.number(999999), "1M")
			expect.equal(Format.number(2.2222), "2.22")
			expect.equal(Format.number(4.5e31), "45No")
			expect.equal(Format.number(5e55), "5.0e55")
			expect.equal(Format.number(math.huge), "∞")
		end,
	},
	{
		Name = "odds read as 1 in X",
		Run = function()
			expect.equal(Format.odds(1 / 45), "1 in 45")
			expect.equal(Format.odds(1 / 1.32e15), "1 in 1.32Qd")
			expect.equal(Format.odds(0), "never")
			-- So small that 1/p overflows: "never", not "1 in ∞".
			expect.equal(Format.odds(1e-320), "never")
		end,
	},
	{
		Name = "seconds trim trailing zeros",
		Run = function()
			expect.equal(Format.seconds(4), "4s")
			expect.equal(Format.seconds(2.26), "2.3s")
		end,
	},
	{
		Name = "durations and whole CE",
		Run = function()
			expect.equal(Format.duration(45), "45s")
			expect.equal(Format.duration(600), "10m")
			expect.equal(Format.duration(7200), "2h")
			expect.equal(Format.duration(7500), "2h 5m")
			expect.equal(Format.duration(-3), "0s")
			expect.equal(Format.ce(499.999), "499")
			expect.equal(Format.ce(0.9999999999), "1")
			expect.equal(Format.ce(1500.7), "1.5K")
		end,
	},
	{
		Name = "luck you have rounds down, a requirement rounds up",
		Run = function()
			expect.equal(Format.number(199.6), "200")
			expect.equal(Format.numberDown(199.6), "199")
			expect.equal(Format.numberDown(200), "200")
			expect.equal(Format.numberDown(2.3), "2.3")
			expect.equal(Format.numberDown(9.999), "9.99")
			expect.equal(Format.numberDown(1999.9), "1.99K")
			expect.equal(Format.numberUp(199.2), "200")
			expect.equal(Format.numberUp(200), "200")
			expect.equal(Format.numberUp(2.3), "2.3")
		end,
	},
}
