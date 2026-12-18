-- Server-only (Dec 15, Denis: "my friends don't want me to reset them"). The Roblox user ids of
-- the friends who tested the game. At launch (Config.Launch.Live with WipeSaves) everyone else starts
-- on the fresh save store; these players keep loading their playtest save (Config.Save.CarryStoreName)
-- when Config.Launch.CarryTesters is on. Taken from the playtest sessions (work/playtests). Remove an
-- id to start that player fresh too; add one to carry them.

local CarriedSaves = {}

local IDS: { [number]: boolean } = {
	-- [153530464] deniss04 (Denis): off the list at launch, Dec 18 ("reset my progress"): fresh save.
	[108374710] = true,
	[233125725] = true,
	[4155921089] = true,
	[4532768990] = true,
	[47597629] = true,
	[94090208] = true,
}

-- Every carried id, for scrubbing them off the public boards (LeaderboardService).
function CarriedSaves.ids(): { number }
	local list = {}
	for id in IDS do
		table.insert(list, id)
	end
	return list
end

function CarriedSaves.has(userId: number): boolean
	return IDS[userId] == true
end

return CarriedSaves
