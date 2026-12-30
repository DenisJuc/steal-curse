-- Upgrades honeycomb (SkillHoneycomb): every upgrade has a road of tiles on its branch's map, one
-- tile per rank, roads never overlap the hub or each other, and every road starts
-- touching its parent's road (or the hub for a root).

local SkillConfig = require("../../src/shared/SkillConfig")
local SkillHoneycomb = require("../../src/shared/SkillHoneycomb")
local expect = require("../lib/expect")

local function key(cell): string
	return `{cell.Q},{cell.R}`
end

return {
	{
		Name = "every upgrade has a road and every branch is on the hub page",
		Run = function()
			for _, node in SkillConfig.Nodes do
				expect.truthy(SkillHoneycomb.Chains[node.Id] ~= nil, `no road for {node.Id}`)
				expect.truthy(table.find(SkillHoneycomb.BranchOrder, node.Branch) ~= nil, `branch not on the hub page: {node.Branch}`)
			end
			for nodeId in SkillHoneycomb.Chains do
				expect.truthy(SkillConfig.ById[nodeId] ~= nil, `road for an unknown upgrade: {nodeId}`)
			end
		end,
	},
	{
		Name = "a road has one tile per rank and its steps are neighbours",
		Run = function()
			for _, node in SkillConfig.Nodes do
				local cells = SkillHoneycomb.cells(node.Id)
				expect.equal(#cells, node.MaxRank, `{node.Id}: a tile for every rank`)
				for rank = 2, #cells do
					expect.truthy(SkillHoneycomb.adjacent(cells[rank - 1], cells[rank]), `{node.Id} jumps at tile {rank}`)
				end
			end
		end,
	},
	{
		Name = "the long towers go up with every rank",
		Run = function()
			for _, nodeId in { "CoreLuck", "EnergyConduction", "SwiftStep" } do
				local cells = SkillHoneycomb.cells(nodeId)
				for rank = 2, #cells do
					local _, before = SkillHoneycomb.centre(cells[rank - 1], 100)
					local _, after = SkillHoneycomb.centre(cells[rank], 100)
					expect.truthy(after < before - 1, `{nodeId} {rank} sits higher than {rank - 1}`)
				end
			end
		end,
	},
	{
		Name = "roads never overlap each other or the hub",
		Run = function()
			for _, branch in SkillHoneycomb.BranchOrder do
				local taken = { ["0,0"] = "hub" }
				for _, node in SkillHoneycomb.branchNodes(branch) do
					for index, cell in SkillHoneycomb.cells(node.Id) do
						local at = key(cell)
						expect.truthy(taken[at] == nil, `{node.Id} tile {index} sits on {taken[at]}`)
						taken[at] = node.Id
					end
				end
			end
		end,
	},
	{
		Name = "a road starts touching its parent's road, a root touches the hub",
		Run = function()
			for _, node in SkillConfig.Nodes do
				local first = SkillHoneycomb.cells(node.Id)[1]
				local anchors = if node.Requires then SkillHoneycomb.cells(node.Requires) else { { Q = 0, R = 0 } }
				local touching = false
				for _, cell in anchors do
					touching = touching or SkillHoneycomb.adjacent(cell, first)
				end
				expect.truthy(touching, `{node.Id} starts away from {node.Requires or "the hub"}`)
				if node.Requires then
					expect.equal(SkillConfig.ById[node.Requires].Branch, node.Branch)
				end
			end
		end,
	},
	{
		Name = "tiles have short names, and only the long roads have gold tiles",
		Run = function()
			for _, node in SkillConfig.Nodes do
				for rank = 1, node.MaxRank do
					local name = SkillHoneycomb.tileName(node.Id, rank)
					expect.truthy(#name <= 16, `long tile name {name}`)
				end
			end
			expect.equal(SkillHoneycomb.tileName("CoreLuck", 7), "Luck 7")
			expect.equal(SkillHoneycomb.isMilestone("CoreLuck", 10), true)
			expect.equal(SkillHoneycomb.isMilestone("CoreLuck", 11), false)
			expect.equal(SkillHoneycomb.isMilestone("CoreLuck", 0), false)
			expect.equal(SkillHoneycomb.isMilestone("SwiftStep", 10), false)
		end,
	},
}
