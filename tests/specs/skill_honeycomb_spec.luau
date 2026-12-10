-- Upgrades honeycomb (SkillHoneycomb): every upgrade has a road of tiles on its branch's map, one
-- tile per block of ranks, roads never overlap the hub or each other, and every road starts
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
		Name = "a road has one tile per block of ranks and its steps are neighbours",
		Run = function()
			for _, node in SkillConfig.Nodes do
				local cells = SkillHoneycomb.cells(node.Id)
				local tiles = SkillHoneycomb.tiles(node.Id)
				expect.equal(#cells, #tiles)
				for index = 2, #cells do
					expect.truthy(SkillHoneycomb.adjacent(cells[index - 1], cells[index]), `{node.Id} jumps at tile {index}`)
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
		Name = "tiles cover ranks 1..MaxRank with no gaps and have short names",
		Run = function()
			for _, node in SkillConfig.Nodes do
				local nextRank = 1
				for index, tile in SkillHoneycomb.tiles(node.Id) do
					expect.equal(tile.First, nextRank)
					expect.truthy(tile.Last >= tile.First, `empty tile in {node.Id}`)
					expect.equal(SkillHoneycomb.tileOf(SkillHoneycomb.tiles(node.Id), tile.First), index)
					nextRank = tile.Last + 1
					expect.truthy(#SkillHoneycomb.tileName(node.Id, index) <= 16, `long tile name {SkillHoneycomb.tileName(node.Id, index)}`)
				end
				expect.equal(nextRank - 1, node.MaxRank)
			end
		end,
	},
}
