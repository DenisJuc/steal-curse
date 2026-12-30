-- Upgrades cards (SkillCards): every upgrade has a card on its own tab, every rank bought changes what
-- the card shows, and a full row of bars is always worth a star.

local SkillCards = require("../../src/shared/SkillCards")
local SkillConfig = require("../../src/shared/SkillConfig")
local expect = require("../lib/expect")

return {
	{
		Name = "every upgrade has one card, on its own tab, with a colour and an icon",
		Run = function()
			local seen = {}
			for _, tab in SkillCards.Tabs do
				for _, nodeId in tab.Cards do
					local node = SkillConfig.ById[nodeId]
					expect.truthy(node ~= nil, `card for an unknown upgrade: {nodeId}`)
					expect.equal(node.Branch, tab.Id, `{nodeId} is on its branch's tab`)
					expect.truthy(not seen[nodeId], `{nodeId} has two cards`)
					expect.truthy(SkillCards.Colors[nodeId] ~= nil, `{nodeId} has a colour`)
					seen[nodeId] = true
				end
			end
			for _, node in SkillConfig.Nodes do
				expect.truthy(seen[node.Id], `no card for {node.Id}`)
			end
			expect.equal(#SkillCards.Tabs, #SkillConfig.Branches, "a tab for every branch")
			for _, tab in SkillCards.Tabs do
				expect.truthy(SkillConfig.ById[tab.Cards[1]].Requires == nil, `{tab.Id}'s big card is open from the start`)
			end
		end,
	},
	{
		Name = "every rank bought lights a bar or earns a star",
		Run = function()
			for last = 1, 100 do
				local before = SkillCards.progress(0, last)
				expect.equal(before.Lit, 0)
				expect.equal(before.Stars, 0)
				for rank = 1, last do
					local now = SkillCards.progress(rank, last)
					if now.Stars > before.Stars then
						expect.equal(now.Stars, before.Stars + 1, `one star at a time ({rank}/{last})`)
						expect.equal(before.Lit, before.Bars - 1, `a star comes from a full row ({rank}/{last})`)
					else
						expect.equal(now.Lit, before.Lit + 1, `one more bar ({rank}/{last})`)
						expect.equal(now.Bars, before.Bars, `the row stays as long as it was ({rank}/{last})`)
					end
					expect.truthy(now.Lit <= now.Bars and now.Bars >= 1, `bars fit their row ({rank}/{last})`)
					before = now
				end
				expect.equal(before.Stars, before.MaxStars, `the last rank earns the last star ({last})`)
				expect.equal(before.Lit, before.Bars, `a finished upgrade shows a full row ({last})`)
			end
		end,
	},
	{
		Name = "short upgrades take one row, long ones six bars a star, tens and fifteens five",
		Run = function()
			expect.equal(SkillCards.rowOf(2), 2)
			expect.equal(SkillCards.rowOf(5), 5)
			expect.equal(SkillCards.rowOf(10), 5)
			expect.equal(SkillCards.rowOf(12), 6)
			expect.equal(SkillCards.rowOf(15), 5)
			expect.equal(SkillCards.rowOf(60), 6)
			expect.equal(SkillCards.rowOf(68), 6)
			-- Luck before the first Rebirth (18 ranks): three stars.
			expect.equal(SkillCards.progress(18, 68).Stars, 3)
			-- Its last row is as long as the ranks left.
			expect.equal(SkillCards.progress(66, 68).Bars, 2)
			expect.equal(SkillCards.progress(68, 68).Stars, 12)
		end,
	},
	{
		Name = "past five stars the places fill again in the next colour",
		Run = function()
			local function steps(stars: number): string
				local list = {}
				for index = 1, SkillCards.STARS do
					table.insert(list, tostring(SkillCards.starStep(stars, index)))
				end
				return table.concat(list)
			end
			expect.equal(steps(0), "00000")
			expect.equal(steps(3), "11100")
			expect.equal(steps(5), "11111")
			expect.equal(steps(7), "22111")
			expect.equal(steps(12), "33222")
			expect.equal(SkillCards.newestStar(1), 1)
			expect.equal(SkillCards.newestStar(5), 5)
			expect.equal(SkillCards.newestStar(6), 1)
			expect.equal(SkillCards.starPlaces(12), 5)
			expect.equal(SkillCards.starPlaces(1), 1)
		end,
	},
	{
		Name = "every upgrade says in a short sentence what it does",
		Run = function()
			for _, node in SkillConfig.Nodes do
				expect.truthy(#node.Summary >= 15 and #node.Summary <= 90, `{node.Id}'s sentence fits its card`)
				expect.truthy(#node.Name <= 14, `{node.Name} fits its card`)
			end
		end,
	},
}
