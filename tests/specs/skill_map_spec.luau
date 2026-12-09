-- Upgrades honeycomb layout (SkillMapLayout): every upgrade has its own column, chains interlock
-- and never overlap, even with every rank open.

local SkillConfig = require("../../src/shared/SkillConfig")
local SkillMapLayout = require("../../src/shared/SkillMapLayout")
local expect = require("../lib/expect")

-- Flat-top hexes, width 1: columns are 0.75 apart, a hex is sqrt(3)/2 tall.
local HEX_H = math.sqrt(3) / 2

return {
	{
		Name = "every upgrade has exactly one column on the map",
		Run = function()
			local seen = {}
			for _, nodeId in SkillMapLayout.Columns do
				if nodeId then
					expect.truthy(SkillConfig.ById[nodeId] ~= nil, `map column names an unknown upgrade: {nodeId}`)
					expect.truthy(not seen[nodeId], `upgrade on two columns: {nodeId}`)
					seen[nodeId] = true
				end
			end
			for _, node in SkillConfig.Nodes do
				expect.truthy(seen[node.Id], `upgrade missing from the map: {node.Id}`)
			end
		end,
	},
	{
		Name = "chains start above their parent and match their column's row parity",
		Run = function()
			local places = SkillMapLayout.places()
			for _, node in SkillConfig.Nodes do
				local place = places[node.Id]
				expect.truthy(place ~= nil, `no place for {node.Id}`)
				expect.equal((place.Column - 1) % 2, place.Start % 2)
				if node.Requires then
					expect.truthy(place.Start > places[node.Requires].Start, `{node.Id} starts below its parent`)
				end
			end
		end,
	},
	{
		Name = "no two hexes overlap with every rank open",
		Run = function()
			local places = SkillMapLayout.places()
			local centres = {}
			for _, node in SkillConfig.Nodes do
				-- Every block up to MaxRank, plus a Rebirth gate hex on top.
				local count = #SkillMapLayout.blocks(node.Id, node.MaxRank) + 1
				for index = 1, count do
					local column, row = SkillMapLayout.centre(places[node.Id], index)
					table.insert(centres, { Id = `{node.Id}#{index}`, X = column * 0.75, Y = row * HEX_H })
				end
			end
			for i = 1, #centres do
				for j = i + 1, #centres do
					local a, b = centres[i], centres[j]
					local dx, dy = math.abs(a.X - b.X), math.abs(a.Y - b.Y)
					-- Same column: a whole hex apart. Neighbouring columns: half a hex apart.
					local clear = dx > 0.76 or (dx > 0.01 and dy >= HEX_H / 2 - 1e-6) or dy >= HEX_H - 1e-6
					expect.truthy(clear, `{a.Id} overlaps {b.Id}`)
				end
			end
		end,
	},
	{
		Name = "rank blocks cover ranks 1..cap with no gaps",
		Run = function()
			for _, node in SkillConfig.Nodes do
				for _, cap in { 0, 1, 3, node.MaxRank } do
					local blocks = SkillMapLayout.blocks(node.Id, math.min(cap, node.MaxRank))
					local nextRank = 1
					for _, block in blocks do
						expect.equal(block.First, nextRank)
						expect.truthy(block.Last >= block.First, `empty block in {node.Id}`)
						nextRank = block.Last + 1
					end
					expect.equal(nextRank - 1, math.min(cap, node.MaxRank))
				end
			end
		end,
	},
}
