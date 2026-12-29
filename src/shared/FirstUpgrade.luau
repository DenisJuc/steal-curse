-- The free first upgrade (Dec 29). 39% of the ad players who rolled never bought an upgrade, and none
-- of those stayed ten minutes, though every one of them could pay for it. So once the third roll is
-- in, the first Luck rank is a gift: one tap on the HUD (UI/FirstUpgradeButton, SkillService
-- "ClaimFirst"). Until it is taken the best relics also go on the pedestals by themselves
-- (PedestalService.AutoEquip); from then on that is Equip Best, or the Auto-equip pass, again.
-- Nothing extra is saved: any skill rank or a Rebirth means the gift is behind the player.
-- Pure, so Lune can test it.

local function shared(name: string)
	if script ~= nil then
		return require(script.Parent[name])
	end
	return require(`./{name}`)
end

local SkillConfig = shared("SkillConfig")

local FirstUpgrade = {}

-- Lifetime rolls that earn it (the beginner's-luck Rare is in by then, Config.BeginnerLuck).
FirstUpgrade.Rolls = 3
-- The skill whose first rank is the gift.
FirstUpgrade.NodeId = "CoreLuck"
-- Pedestals a new save starts with (DataTemplate).
FirstUpgrade.StartingPedestals = 3

export type State = "Soon" | "Ready" | "Done"

function FirstUpgrade.state(totalScans: number, rebirths: number, ranks: { [string]: number }): State
	if rebirths > 0 then
		return "Done"
	end
	for _, rank in ranks do
		if rank > 0 then
			return "Done"
		end
	end
	return if totalScans >= FirstUpgrade.Rolls then "Ready" else "Soon"
end

-- Whether the best relics are placed for free. Only on the starting board (no pedestal added or
-- upgraded), so nobody keeps the pass's perk by leaving the gift untouched.
function FirstUpgrade.autoPlaces(state: State, pedestals: { any }): boolean
	if state == "Done" or #pedestals ~= FirstUpgrade.StartingPedestals then
		return false
	end
	for _, pedestal in pedestals do
		if (pedestal.Level or 1) > 1 then
			return false
		end
	end
	return true
end

-- Skill ranks in total, from the mirrored attributes (1 = nothing but the gift).
function FirstUpgrade.rankSum(player: Player): number
	local sum = 0
	for _, node in SkillConfig.Nodes do
		local rank = player:GetAttribute(`Skill_{node.Id}`)
		sum += if type(rank) == "number" then rank else 0
	end
	return sum
end

-- The state from the mirrored attributes (client). Nil until the save has loaded.
function FirstUpgrade.ofPlayer(player: Player): State?
	local scans = player:GetAttribute("TotalScans")
	if type(scans) ~= "number" or player:GetAttribute(`Skill_{FirstUpgrade.NodeId}`) == nil then
		return nil
	end
	local rebirths = player:GetAttribute("Rebirths")
	return FirstUpgrade.state(scans, if type(rebirths) == "number" then rebirths else 0, { All = FirstUpgrade.rankSum(player) })
end

return FirstUpgrade
