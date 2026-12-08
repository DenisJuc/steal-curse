-- Trailing average of a rate over the last `Seconds` (Dec 6 economy plan, step 2). "N minutes of
-- income" rewards (bounties, gifts, codes, offering boxes) pay from this average, not the rate
-- this second, so a reward claimed right after a big upgrade or a lucky drop doesn't balloon.
-- Pure: no Roblox APIs (Lune-tested).

local IncomeWindow = {}

export type Window = {
	Seconds: number,
	-- { seconds, rate } in time order.
	Samples: { { number } },
	Total: number,
	Span: number,
}

function IncomeWindow.new(seconds: number): Window
	return { Seconds = seconds, Samples = {}, Total = 0, Span = 0 }
end

-- Records `rate` held for `dt` seconds, then drops samples older than the window.
function IncomeWindow.add(window: Window, dt: number, rate: number)
	if not (dt > 0) or rate ~= rate then
		return
	end
	rate = math.max(0, rate)
	-- Same rate as the newest sample (income rarely changes tick to tick): extend it.
	local last = window.Samples[#window.Samples]
	if last and last[2] == rate and last[1] < window.Seconds / 10 then
		last[1] += dt
	else
		table.insert(window.Samples, { dt, rate })
	end
	window.Total += dt * rate
	window.Span += dt
	while #window.Samples > 1 and window.Span - window.Samples[1][1] >= window.Seconds do
		local oldest = table.remove(window.Samples, 1) :: { number }
		window.Total -= oldest[1] * oldest[2]
		window.Span -= oldest[1]
	end
	if window.Total < 0 then
		window.Total = 0
	end
end

-- Average rate over what the window holds; `fallback` before anything was recorded.
function IncomeWindow.average(window: Window, fallback: number): number
	if window.Span <= 0 then
		return fallback
	end
	return window.Total / window.Span
end

-- What a reward pays from: the trailing average, never more than the rate right now.
function IncomeWindow.rewardRate(window: Window, current: number): number
	return math.min(current, IncomeWindow.average(window, current))
end

return IncomeWindow
