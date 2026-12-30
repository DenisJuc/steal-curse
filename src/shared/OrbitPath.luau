-- The AFK camera's circle (client Effects/AfkOrbit): how far out the camera may stand at each angle.
-- A list holds one distance per angle, evenly spaced all the way round.

local OrbitPath = {}

-- Rounds the measured free distances off, so the camera glides past a wall instead of jumping to it:
-- every angle takes the tightest spot within `reach` places, then the average of those around it. No
-- angle ever ends up further out than it was measured.
function OrbitPath.smooth(free: { number }, reach: number): { number }
	local count = #free
	local function near(list: { number }, index: number): number
		return list[(index - 1) % count + 1]
	end
	local tight = table.create(count, 0)
	for index = 1, count do
		local least = math.huge
		for step = -reach, reach do
			least = math.min(least, near(free, index + step))
		end
		tight[index] = least
	end
	local path = table.create(count, 0)
	for index = 1, count do
		local total, weights = 0, 0
		for step = -reach, reach do
			local weight = reach + 1 - math.abs(step)
			total += near(tight, index + step) * weight
			weights += weight
		end
		path[index] = total / weights
	end
	return path
end

-- How far out along `angle` the camera can go before it comes within `room` studs of something at the
-- flat offset (x, z) from the middle; math.huge when it never does.
function OrbitPath.reachBefore(x: number, z: number, room: number, angle: number): number
	local along = x * math.sin(angle) + z * math.cos(angle)
	local aside = x * x + z * z - along * along
	if along <= 0 or aside >= room * room then
		return math.huge
	end
	return math.max(0, along - math.sqrt(room * room - aside))
end

-- The distance at `angle` (radians), between the two nearest places.
function OrbitPath.at(path: { number }, angle: number): number
	local count = #path
	local place = (angle / (2 * math.pi)) % 1 * count
	local index = math.floor(place)
	local from, to = path[index % count + 1], path[(index + 1) % count + 1]
	return from + (to - from) * (place - index)
end

return OrbitPath
