-- Seal ladder (Config.SealLadder): a cosmetic rank by Lasting Luck. Pure so Lune tests cover it.

local SealLadder = {}

export type Tier = { Name: string, Luck: number, Color: { number }, Glow: number, Particle: boolean? }

local EPSILON = 1e-9

-- Highest tier whose Luck the player has (tier 1 for anything below the first step).
function SealLadder.tierFor(ladder: { Tier }, luck: number): (number, Tier)
	local index = 1
	for i, tier in ladder do
		if luck + EPSILON >= tier.Luck then
			index = i
		end
	end
	return index, ladder[index]
end

-- The next tier to reach, or nil at the top.
function SealLadder.nextTier(ladder: { Tier }, luck: number): Tier?
	local index = SealLadder.tierFor(ladder, luck)
	return ladder[index + 1]
end

-- How far `luck` is from its seal to the next one (0..1 on a log scale, since each seal is about x3
-- the last; 1 at the top) and that next seal (SealPanel, the luck pill's bar).
function SealLadder.progress(ladder: { Tier }, luck: number): (number, Tier?)
	local index, tier = SealLadder.tierFor(ladder, luck)
	local nextTier = ladder[index + 1]
	if not nextTier then
		return 1, nil
	end
	local from, to = math.max(tier.Luck, 1), nextTier.Luck
	local fraction = math.log(math.max(luck, from) / from) / math.log(to / from)
	return math.clamp(fraction, 0, 1), nextTier
end

return SealLadder
