-- Beginner's luck (Dec 19, Denis: "yes"). The launch funnel lost 44% of new players between their
-- first roll and their first Rare+ (base 1 in 45 at a roll every 4 s: about 3 minutes on average, 7+
-- for one player in ten). Once per account: if no Rare+ came from the player's own rolls by roll
-- Config.BeginnerLuck.ByRoll, that roll is lifted to at least FloorTier. After that, normal odds forever.
-- Pure, so tests/specs/beginner_luck_spec.luau can check it headless.

local BeginnerLuck = {}

export type State = { Rolls: number, Done: boolean }

-- Counts one roll on `state` and says whether this roll must be lifted to the floor tier.
-- `reachedFloor`: the roll already landed on the floor tier or rarer.
function BeginnerLuck.step(state: State, reachedFloor: boolean, byRoll: number): boolean
	if state.Done then
		return false
	end
	state.Rolls += 1
	if reachedFloor then
		state.Done = true
		return false
	end
	if state.Rolls >= byRoll then
		state.Done = true
		return true
	end
	return false
end

return BeginnerLuck
