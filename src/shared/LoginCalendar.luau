-- 7-day login calendar rules (Config.LoginCalendar; PlaytimeService pays, GiftPanel shows it).
-- One claim per UTC day. Each claim moves to the next of the 7 gifts; after day 7 it starts over.
-- Missing days doesn't reset anything: the next gift just waits.

local LoginCalendar = {}

LoginCalendar.Days = 7

export type Record = { Streak: number, LastDay: number }

-- The gift (1..7) the next claim pays.
function LoginCalendar.nextDay(record: Record): number
	return (math.max(0, record.Streak) % LoginCalendar.Days) + 1
end

-- Can a gift be claimed on UTC day `today`?
function LoginCalendar.ready(record: Record, today: number): boolean
	return record.LastDay ~= today
end

-- Claims today's gift; returns which one (1..7), or nil if today's is already taken.
function LoginCalendar.claim(record: Record, today: number): number?
	if not LoginCalendar.ready(record, today) then
		return nil
	end
	local day = LoginCalendar.nextDay(record)
	record.Streak = day
	record.LastDay = today
	return day
end

return LoginCalendar
