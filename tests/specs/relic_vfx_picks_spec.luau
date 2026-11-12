-- RelicVfxPicks (/vfxassign export): every key is a real relic, every value names a purchased-pack
-- candidate file in assets/VFX-candidates/<pack>/.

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
}
