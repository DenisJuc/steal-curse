-- RelicVfxPicks (/vfxassign export): every key is a real relic, every value names a purchased-pack
-- candidate file in assets/VFX-candidates/<pack>/; every relic is either picked or listed in None.

local fs = require("@lune/fs")
local RelicConfig = require("../../src/shared/RelicConfig")
local RelicVfxPicks = require("../../src/shared/RelicVfxPicks")
local expect = require("../lib/expect")

local function candidateExists(name: string): boolean
	for _, pack in { "Pack150", "Aura1" } do
		if fs.isFile(`assets/VFX-candidates/{pack}/{name}.rbxmx`) then
			return true
		end
	end
	return false
end

return {
	{
		Name = "every VFX pick is a real relic with an existing purchased-pack candidate",
		Run = function()
			for relicId, template in RelicVfxPicks.Picks do
				expect.truthy(RelicConfig.ById[relicId] ~= nil, `{relicId} is not a relic id`)
				expect.truthy(candidateExists(template), `{relicId}: no candidate file named {template}`)
			end
		end,
	},
	{
		Name = "every relic has a VFX pick or a deliberate None entry",
		Run = function()
			local none = {}
			for _, relicId in RelicVfxPicks.None do
				expect.truthy(RelicConfig.ById[relicId] ~= nil, `None lists {relicId}, which is not a relic id`)
				none[relicId] = true
			end
			for _, relic in RelicConfig.Relics do
				expect.truthy(
					RelicVfxPicks.Picks[relic.Id] ~= nil or none[relic.Id],
					`{relic.Id} has no VFX pick and is not in RelicVfxPicks.None`
				)
			end
		end,
	},
}
