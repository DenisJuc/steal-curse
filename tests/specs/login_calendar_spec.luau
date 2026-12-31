-- 7-day login calendar (Dec 8): one claim per UTC day, day 7 then back to day 1, no reset for gaps.

local expect = require("../lib/expect")
local LoginCalendar = require("../../src/shared/LoginCalendar")
local Config = require("../../src/shared/Config")

return {
	{
		Name = "login calendar: one claim a day, seven gifts, then it starts over",
		Run = function()
			expect.equal(#Config.LoginCalendar, LoginCalendar.Days, "seven gifts in Config")
			local record = { Streak = 0, LastDay = -1 }
			expect.equal(LoginCalendar.nextDay(record), 1, "starts at day 1")
			expect.equal(LoginCalendar.claim(record, 100), 1, "claims day 1")
			expect.equal(LoginCalendar.claim(record, 100), nil, "only once a day")
			expect.equal(LoginCalendar.ready(record, 100), false, "not ready again today")
			-- A gap of several days doesn't reset it.
			expect.equal(LoginCalendar.claim(record, 105), 2, "after a gap: day 2")
			for day = 3, 7 do
				expect.equal(LoginCalendar.claim(record, 105 + day), day, `day {day}`)
			end
			expect.equal(LoginCalendar.nextDay(record), 1, "after day 7 back to day 1")
			expect.equal(LoginCalendar.claim(record, 200), 1, "new cycle")
		end,
	},
	{
		-- Dec 31: shown locked from the first evening on, it is the reason to come back tomorrow.
		Name = "login calendar: day 2 is a Legendary Slip",
		Run = function()
			expect.equal((Config.LoginCalendar[2] :: any).Slip, "Legendary", "day 2")
		end,
	},
}
