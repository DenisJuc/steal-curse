-- Number and odds formatting shared by UI and tests (handles values up to quadrillions and beyond).

local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qd", "Qn", "Sx", "Sp", "Oc", "No", "Dc" }
-- Past the last suffix numbers switch to e-notation ("5.0e55") so they never outgrow their label.
local E_NOTATION_FROM = 1e36

local function trimZeros(text: string): string
	if string.find(text, ".", 1, true) then
		text = (string.gsub(text, "0+$", ""))
		text = (string.gsub(text, "%.$", ""))
	end
	return text
end

-- `round`: nil rounds to nearest; math.floor / math.ceil round down / up at the shown precision.
local function shortDecimal(value: number, round: ((number) -> number)?): string
	local places = if value < 10 then 2 elseif value < 100 then 1 else 0
	if round then
		local factor = 10 ^ places
		-- The small nudge keeps 2.3 (stored as 2.2999...) from flooring to 2.29.
		value = round(value * factor + (if round == math.floor then 1e-7 else -1e-7)) / factor
	end
	if places == 0 then
		return string.format("%.0f", value)
	end
	return trimZeros(string.format(`%.{places}f`, value))
end

local function number(value: number, round: ((number) -> number)?): string
	if value ~= value then
		return "0"
	end
	if value < 0 then
		return "-" .. number(-value, round)
	end
	if value == math.huge then
		return "∞"
	end
	if value >= E_NOTATION_FROM then
		local exponent = math.floor(math.log10(value))
		local mantissa = value / 10 ^ exponent
		if mantissa >= 9.95 then
			mantissa /= 10
			exponent += 1
		end
		return string.format("%.1fe%d", mantissa, exponent)
	end
	local suffixIndex = 1
	while value >= 1000 and suffixIndex < #SUFFIXES do
		value /= 1000
		suffixIndex += 1
	end
	local text = shortDecimal(value, round)
	if text == "1000" and suffixIndex < #SUFFIXES then
		text = "1"
		suffixIndex += 1
	end
	return text .. SUFFIXES[suffixIndex]
end

function Format.number(value: number): string
	return number(value)
end

-- Rounded down at the shown precision: a value the player HAS, next to a requirement, never reads
-- as meeting it when it does not (199.6 luck shows "199", not "200").
function Format.numberDown(value: number): string
	return number(value, math.floor)
end

-- Rounded up at the shown precision: a requirement never reads as lower than it is.
function Format.numberUp(value: number): string
	return number(value, math.ceil)
end

function Format.odds(probability: number): string
	if probability <= 0 then
		return "never"
	end
	local oneIn = 1 / probability
	-- A chance so small 1/p overflows (Common at very high luck) is "never", not "1 in ∞".
	if oneIn ~= oneIn or oneIn == math.huge then
		return "never"
	end
	return "1 in " .. Format.number(oneIn)
end

-- A multiplier without the "x": 1.6 -> "1.6", 2 -> "2", 1.25 -> "1.25".
function Format.multiplier(value: number): string
	return trimZeros(string.format("%.2f", value))
end

function Format.seconds(seconds: number): string
	return trimZeros(string.format("%.1f", seconds)) .. "s"
end

-- Whole-unit duration for longer spans: "2h 5m", "45m", "30s".
function Format.duration(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	local hours = total // 3600
	local minutes = (total % 3600) // 60
	if hours > 0 then
		return if minutes > 0 then `{hours}h {minutes}m` else `{hours}h`
	elseif minutes > 0 then
		return `{minutes}m`
	end
	return `{total}s`
end

-- Income per second: "42/s", "5.1/s", "1.67K/s".
function Format.rate(perSecond: number): string
	return Format.number(perSecond) .. "/s"
end

-- CE is fractional internally; players see whole CE.
function Format.ce(amount: number): string
	return Format.number(math.floor(amount + 1e-9))
end

return Format
