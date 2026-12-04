-- RelicVfxPicks: every key (in-review Picks and approved Locked) is a real relic, every value names a
-- purchased-pack candidate file in assets/VFX-candidates/<pack>/; every relic is picked, locked or None.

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
			for _, list in { RelicVfxPicks.Picks, RelicVfxPicks.Locked } do
				for relicId, template in list do
					expect.truthy(RelicConfig.ById[relicId] ~= nil, `{relicId} is not a relic id`)
					expect.truthy(candidateExists(template), `{relicId}: no candidate file named {template}`)
				end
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
					RelicVfxPicks.effectFor(relic.Id) ~= nil or none[relic.Id],
					`{relic.Id} has no VFX pick, no locked pick and is not in RelicVfxPicks.None`
				)
			end
		end,
	},
	{
		Name = "locked relics are hidden from /vfxassign, in-review ones are shown",
		Run = function()
			expect.truthy(RelicVfxPicks.isLocked("VivraCard"), "an approved pick is locked")
			expect.truthy(RelicVfxPicks.isLocked("Kunay"), "an approved None is locked")
			for relicId in RelicVfxPicks.Picks do
				expect.truthy(not RelicVfxPicks.isLocked(relicId), `{relicId} is in review, so not locked`)
			end
		end,
	},
	{
		Name = "every Style tweak names a relic, its current pick and a valid tint",
		Run = function()
			for relicId, style in RelicVfxPicks.Style do
				expect.truthy(RelicConfig.ById[relicId] ~= nil, `Style lists {relicId}, which is not a relic id`)
				expect.truthy(
					RelicVfxPicks.effectFor(relicId) == style.Effect,
					`{relicId}: Style is for {style.Effect}, but the relic wears {RelicVfxPicks.effectFor(relicId)}`
				)
				expect.truthy(candidateExists(style.Effect), `{relicId}: no candidate file named {style.Effect}`)
				if style.Tint then
					expect.truthy(string.match(style.Tint, "^#%x%x%x%x%x%x$") ~= nil, `{relicId}: Tint must be #RRGGBB`)
				end
			end
		end,
	},
	{
		Name = "every effect the game uses is installed in assets/VFX/Auras",
		Run = function()
			for _, list in { RelicVfxPicks.Picks, RelicVfxPicks.Locked } do
				for relicId, template in list do
					expect.truthy(
						fs.isFile(`assets/VFX/Auras/{template}.rbxmx`),
						`{relicId}: {template} is not installed in assets/VFX/Auras`
					)
				end
			end
		end,
	},
}
