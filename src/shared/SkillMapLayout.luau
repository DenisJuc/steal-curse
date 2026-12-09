-- Where each upgrade sits on the Upgrades honeycomb (pure, so Lune can check it).
-- Every upgrade is one column of flat-top hexes growing upward, one hex per rank (or per block of
-- ranks for the long ones, so Core Luck's 60 ranks stay a readable chain). Branches are groups of
-- neighbouring columns with an empty column between them. A child's chain starts half a hex above
-- its parent's first hex in the next column over, so the map reads as one connected honeycomb.
-- Hex centres in a column sit at (column % 2) * H/2 + n * H: neighbouring columns interlock and a
-- chain's start (in half-hex steps) must share its column's parity.

local SkillConfig = if script ~= nil then require(script.Parent.SkillConfig) else require("./SkillConfig")

local SkillMapLayout = {}

-- Left to right; false = the gap between two branches.
SkillMapLayout.Columns = {
	"SpiritReservoir",
	"SpiritMerchant",
	"EnergyConduction",
	"Kindred",
	"PedestalMastery",
	false,
	"TitanicAttunement",
	"HugeAttunement",
	"ScanSpeed",
	"CoreLuck",
	"MutationResonance",
	false,
	"BindingEfficiency",
	"SwiftStep",
	"SpiritSight",
	"ResonantHarvest",
} :: { string | false }

-- Ranks one hex holds (default 1: one hex per rank). The hex fills from the bottom as its ranks
-- are bought.
SkillMapLayout.RanksPerHex = {
	CoreLuck = 3,
	EnergyConduction = 3,
	ScanSpeed = 2,
	SwiftStep = 2,
	TitanicAttunement = 2,
} :: { [string]: number }

export type Block = { First: number, Last: number }
export type Place = { Column: number, Start: number }

function SkillMapLayout.ranksPerHex(nodeId: string): number
	return SkillMapLayout.RanksPerHex[nodeId] or 1
end

-- The rank blocks shown for ranks 1..cap (the last one can be short).
function SkillMapLayout.blocks(nodeId: string, cap: number): { Block }
	local size = SkillMapLayout.ranksPerHex(nodeId)
	local blocks = {}
	local first = 1
	while first <= cap do
		table.insert(blocks, { First = first, Last = math.min(first + size - 1, cap) })
		first += size
	end
	return blocks
end

-- Which block holds `rank` (1-based), or nil past the cap.
function SkillMapLayout.blockOf(blocks: { Block }, rank: number): number?
	for index, block in blocks do
		if rank >= block.First and rank <= block.Last then
			return index
		end
	end
	return nil
end

-- Column index (1-based) of every node on the map.
function SkillMapLayout.columnOf(): { [string]: number }
	local columns = {}
	for index, nodeId in SkillMapLayout.Columns do
		if nodeId then
			columns[nodeId] = index
		end
	end
	return columns
end

-- Column and start (half-hex steps up from the bottom row) of every node on the map.
function SkillMapLayout.places(): { [string]: Place }
	local columns = SkillMapLayout.columnOf()
	local places: { [string]: Place } = {}
	local function place(nodeId: string): Place?
		if places[nodeId] then
			return places[nodeId]
		end
		local column = columns[nodeId]
		local node = SkillConfig.ById[nodeId]
		if not column or not node then
			return nil
		end
		local start = 0
		local parent = node.Requires and place(node.Requires)
		if parent then
			start = parent.Start + 1
		end
		-- Columns are 1-based here: odd columns sit on whole rows, even ones half a row up.
		local parity = (column - 1) % 2
		if start % 2 ~= parity then
			start += 1
		end
		places[nodeId] = { Column = column, Start = start }
		return places[nodeId]
	end
	for _, node in SkillConfig.Nodes do
		place(node.Id)
	end
	return places
end

-- Centre of hex `index` (1-based) of a chain, in hex units: x in column steps (0.75 hex widths),
-- y in hex heights up from the bottom row's centre.
function SkillMapLayout.centre(place: Place, index: number): (number, number)
	return (place.Column - 1), place.Start / 2 + (index - 1)
end

return SkillMapLayout
