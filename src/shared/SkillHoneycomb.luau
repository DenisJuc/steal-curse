-- Where every upgrade tile sits on the Upgrades honeycomb (pure, so Lune can check it).
-- Dec 10 redesign (Denis: the straight columns weren't satisfying; his Heroes RNG reference packs
-- named hex tiles around yellow hub tiles that open their own area). The Upgrades screen opens on
-- three yellow hubs, one per branch; each hub opens that branch's own map. On a branch map the hub
-- sits at cell (0, 0) and every upgrade is a chain of tiles winding out of its parent: one tile per
-- block of ranks ("Luck I", "Luck II", ...), so a chain is the upgrade's whole road at a glance.
--
-- Cells are axial coordinates (q, r) on a flat-top hex grid: q steps right by 3/4 of a tile's
-- width, r steps down by a tile's height, and a cell's centre is at
-- x = q * 0.75 * width, y = (r + q / 2) * height.
-- A chain is a start cell (touching a tile of its parent, or the hub for a root) and moves.

local SkillConfig = if script ~= nil then require(script.Parent.SkillConfig) else require("./SkillConfig")

local SkillHoneycomb = {}

export type Cell = { Q: number, R: number }
export type Tile = { First: number, Last: number }
export type Chain = { Start: { number }, Moves: string }

-- Flat-top neighbours.
SkillHoneycomb.Directions = {
	N = { 0, -1 },
	S = { 0, 1 },
	NE = { 1, -1 },
	SE = { 1, 0 },
	NW = { -1, 0 },
	SW = { -1, 1 },
} :: { [string]: { number } }

-- Branch order on the hub page (SkillConfig.Branches has the names).
SkillHoneycomb.BranchOrder = { "Resonance", "Sanctuary", "BindingArts" }

-- Ranks per tile (default 1). Long upgrades get bigger tiles so their chain stays a short road.
SkillHoneycomb.RanksPerTile = {
	CoreLuck = 10,
	EnergyConduction = 6,
	ScanSpeed = 2,
	HugeAttunement = 3,
	TitanicAttunement = 2,
	SwiftStep = 2,
} :: { [string]: number }

-- Short names for the tiles (the footer shows the full name).
SkillHoneycomb.ShortNames = {
	CoreLuck = "Luck",
	ScanSpeed = "Scan Speed",
	MutationResonance = "Mutation",
	HugeAttunement = "Huge",
	TitanicAttunement = "Titanic",
	EnergyConduction = "Energy",
	PedestalMastery = "Pedestal",
	SpiritMerchant = "Merchant",
	SpiritReservoir = "Reservoir",
	Kindred = "Kindred",
	SwiftStep = "Swift Step",
	SpiritSight = "Sight",
	ResonantHarvest = "Harvest",
	BindingEfficiency = "Binding",
	SpiritHaven = "Haven",
	SpiritLure = "Lure",
} :: { [string]: string }

-- The roads, drawn by hand (previewed as images): chains bend instead of running straight.
SkillHoneycomb.Chains = {
	-- Resonance
	CoreLuck = { Start = { 0, -1 }, Moves = "NE N NW N NE N NW N NE" },
	MutationResonance = { Start = { 1, -1 }, Moves = "SE NE SE NE" },
	ScanSpeed = { Start = { -1, -1 }, Moves = "NW N NW N NW" },
	HugeAttunement = { Start = { -2, -3 }, Moves = "N NE N N" },
	TitanicAttunement = { Start = { -1, -8 }, Moves = "NE N NE N NE" },
	-- Sanctuary
	EnergyConduction = { Start = { 0, -1 }, Moves = "N NE N NW N NE N NW N" },
	PedestalMastery = { Start = { 1, -1 }, Moves = "SE NE SE NE" },
	Kindred = { Start = { -1, 0 }, Moves = "SW NW SW" },
	SpiritMerchant = { Start = { -1, -1 }, Moves = "NW N NW N" },
	SpiritReservoir = { Start = { -3, -4 }, Moves = "NW" },
	-- Binding Arts
	SwiftStep = { Start = { 0, -1 }, Moves = "N NE N NW" },
	SpiritSight = { Start = { -1, -1 }, Moves = "NW N NW N" },
	ResonantHarvest = { Start = { -3, -4 }, Moves = "N NE N NE" },
	BindingEfficiency = { Start = { 1, -2 }, Moves = "SE NE SE NE" },
	SpiritHaven = { Start = { -2, 0 }, Moves = "SW NW" },
	SpiritLure = { Start = { -3, 2 }, Moves = "SW NW" },
} :: { [string]: Chain }

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV" }

function SkillHoneycomb.roman(n: number): string
	return ROMAN[n] or tostring(n)
end

function SkillHoneycomb.ranksPerTile(nodeId: string): number
	return SkillHoneycomb.RanksPerTile[nodeId] or 1
end

-- The tiles of an upgrade at its full MaxRank (the last one can be short).
function SkillHoneycomb.tiles(nodeId: string): { Tile }
	local node = SkillConfig.ById[nodeId]
	local size = SkillHoneycomb.ranksPerTile(nodeId)
	local tiles = {}
	local first = 1
	while node and first <= node.MaxRank do
		table.insert(tiles, { First = first, Last = math.min(first + size - 1, node.MaxRank) })
		first += size
	end
	return tiles
end

-- Which tile holds `rank` (1-based), or nil outside 1..MaxRank.
function SkillHoneycomb.tileOf(tiles: { Tile }, rank: number): number?
	for index, tile in tiles do
		if rank >= tile.First and rank <= tile.Last then
			return index
		end
	end
	return nil
end

-- "Luck III"
function SkillHoneycomb.tileName(nodeId: string, index: number): string
	local node = SkillConfig.ById[nodeId]
	local short = SkillHoneycomb.ShortNames[nodeId] or (if node then node.Name else nodeId)
	if #SkillHoneycomb.tiles(nodeId) <= 1 then
		return short
	end
	return `{short} {SkillHoneycomb.roman(index)}`
end

-- The cells of an upgrade's chain, in order (one per tile).
function SkillHoneycomb.cells(nodeId: string): { Cell }
	local chain = SkillHoneycomb.Chains[nodeId]
	if not chain then
		return {}
	end
	local q, r = chain.Start[1], chain.Start[2]
	local cells = { { Q = q, R = r } }
	for move in string.gmatch(chain.Moves, "%S+") do
		local step = SkillHoneycomb.Directions[move]
		if step then
			q += step[1]
			r += step[2]
			table.insert(cells, { Q = q, R = r })
		end
	end
	return cells
end

-- Upgrades of one branch, in SkillConfig order.
function SkillHoneycomb.branchNodes(branchId: string): { SkillConfig.Node }
	local list = {}
	for _, node in SkillConfig.Nodes do
		if node.Branch == branchId then
			table.insert(list, node)
		end
	end
	return list
end

-- A cell's centre for tiles `width` wide (flat-top: height = width * sqrt(3) / 2).
function SkillHoneycomb.centre(cell: Cell, width: number): (number, number)
	local height = width * math.sqrt(3) / 2
	return cell.Q * 0.75 * width, (cell.R + cell.Q / 2) * height
end

function SkillHoneycomb.adjacent(a: Cell, b: Cell): boolean
	local dq, dr = b.Q - a.Q, b.R - a.R
	for _, step in SkillHoneycomb.Directions do
		if step[1] == dq and step[2] == dr then
			return true
		end
	end
	return false
end

return SkillHoneycomb
