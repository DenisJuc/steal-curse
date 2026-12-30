-- Where every upgrade tile sits on the Upgrades honeycomb (pure, so Lune can check it).
-- Dec 10 redesign (Denis: the straight columns weren't satisfying; his Heroes RNG reference packs
-- named hex tiles around yellow hub tiles that open their own area). The Upgrades screen opens on
-- three yellow hubs, one per branch; each hub opens that branch's own map. On a branch map the hub
-- sits at cell (0, 0) and every upgrade is a chain of tiles growing out of its parent.
-- Dec 29 (Denis: "when you upgrade it doesnt always go up ... the tree should either go higher or
-- something"): one tile per rank ("Luck 1", "Luck 2", ...). Luck had 10 ranks on a tile, so nine
-- taps in ten changed nothing you could see. Long roads weave upward two columns wide, half a tile
-- per rank: every rank bought is one step up the tower.
--
-- Cells are axial coordinates (q, r) on a flat-top hex grid: q steps right by 3/4 of a tile's
-- width, r steps down by a tile's height, and a cell's centre is at
-- x = q * 0.75 * width, y = (r + q / 2) * height.
-- A chain is a start cell (touching a tile of its parent, or the hub for a root) and moves.

local SkillConfig = if script ~= nil then require(script.Parent.SkillConfig) else require("./SkillConfig")

local SkillHoneycomb = {}

export type Cell = { Q: number, R: number }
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

-- Every so many ranks a long road has a gold tile.
SkillHoneycomb.MilestoneEvery = 10
-- Shorter roads have no gold tiles.
SkillHoneycomb.MilestoneMinRanks = 20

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

-- The two long towers (Luck, Energy) climb in a weave (every move is half a tile up) and lean over to
-- one side and back every 10 ranks, so they wind instead of standing dead straight.
local STRAIGHT = "NE NW NE NW NE NW NE NW NE NW "
local LEAN_RIGHT = "NE NW NE NW NE NW NE NW NE NE "
local LEAN_LEFT = "NW NE NW NE NW NE NW NE NW NW "
local TOWER = STRAIGHT
	.. LEAN_RIGHT
	.. STRAIGHT
	.. LEAN_LEFT
	.. STRAIGHT
	.. LEAN_LEFT
	.. STRAIGHT
	.. LEAN_RIGHT
	.. STRAIGHT
	.. STRAIGHT

-- The roads, drawn by hand: one tile per rank. A chain may list more moves than its upgrade has
-- ranks; the rest are left out.
SkillHoneycomb.Chains = {
	-- Resonance: Luck is the tower in the middle. Every other road starts along the ground, then goes up:
	-- Scan Speed, Huge and Titanic stand in a row left of it.
	CoreLuck = { Start = { 0, -1 }, Moves = TOWER },
	MutationResonance = { Start = { 1, -1 }, Moves = "SE NE NE NW" },
	ScanSpeed = { Start = { -1, -1 }, Moves = "SW NW NE NW NE NW NE NW NE NW NE" },
	HugeAttunement = { Start = { -4, 1 }, Moves = "SW NW NE NW NE NW NE NW NE NW NE NW NE NW" },
	TitanicAttunement = { Start = { -7, 2 }, Moves = "SW NW NE NW NE NW NE NW NE NW NE" },
	-- Sanctuary
	EnergyConduction = { Start = { 0, -1 }, Moves = TOWER },
	PedestalMastery = { Start = { 1, -1 }, Moves = "SE NE NE NW" },
	Kindred = { Start = { -1, 0 }, Moves = "SW NW SW" },
	SpiritMerchant = { Start = { -1, -1 }, Moves = "SW NW NE NW" },
	SpiritReservoir = { Start = { -4, 0 }, Moves = "NW" },
	-- Binding Arts
	SwiftStep = { Start = { 0, -1 }, Moves = STRAIGHT },
	SpiritSight = { Start = { -1, -1 }, Moves = "SW NW NE NW" },
	ResonantHarvest = { Start = { -4, 0 }, Moves = "NW NE NW NE" },
	BindingEfficiency = { Start = { 1, -1 }, Moves = "SE NE NE NW" },
	SpiritHaven = { Start = { -4, 1 }, Moves = "SW NW" },
	SpiritLure = { Start = { -7, 2 }, Moves = "SW NW" },
} :: { [string]: Chain }

-- "Luck 7"
function SkillHoneycomb.tileName(nodeId: string, rank: number): string
	local node = SkillConfig.ById[nodeId]
	local short = SkillHoneycomb.ShortNames[nodeId] or (if node then node.Name else nodeId)
	return if node and node.MaxRank <= 1 then short else `{short} {rank}`
end

-- A gold tile on a long road (every 10th rank).
function SkillHoneycomb.isMilestone(nodeId: string, rank: number): boolean
	local node = SkillConfig.ById[nodeId]
	return node ~= nil
		and node.MaxRank >= SkillHoneycomb.MilestoneMinRanks
		and rank > 0
		and rank % SkillHoneycomb.MilestoneEvery == 0
end

-- The cells of an upgrade's chain, in order: cell n is rank n's tile.
function SkillHoneycomb.cells(nodeId: string): { Cell }
	local chain = SkillHoneycomb.Chains[nodeId]
	local node = SkillConfig.ById[nodeId]
	if not chain or not node then
		return {}
	end
	local q, r = chain.Start[1], chain.Start[2]
	local cells = { { Q = q, R = r } }
	for move in string.gmatch(chain.Moves, "%S+") do
		if #cells >= node.MaxRank then
			break
		end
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
