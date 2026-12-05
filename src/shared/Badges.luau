-- Roblox badges (release review S2): which ones a player has earned, from their saved data.
-- Pure: BadgeService (server) feeds it the data and awards what it returns. Badge ids live in
-- Config.Badges; an id of 0 means "not made yet" and that badge is skipped.

local Badges = {}

export type State = {
	-- Relic id -> first-found time (data.Discovered). Only ids `tierOf` knows count.
	Discovered: { [string]: any },
	Rebirths: number,
	-- Showcase id -> level (data.Showcases.Owned).
	ShowcasesOwned: { [string]: any },
	-- Best hunt streak multiplier seen (session value; the streak is not saved).
	BestStreak: number,
}

export type Rule = {
	Key: string,
	Earned: (state: State, ctx: Context) -> boolean,
}

export type Context = {
	-- Relic id -> rarity tier id ("Common", ..., "Cosmic"), nil for unknown ids.
	tierOf: (id: string) -> string?,
	-- Rarity tier id -> rank (1 = Common), as RarityConfig.IndexById.
	rankOf: { [string]: number },
}

-- Number of distinct known relics found (the Normal Codex count).
function Badges.codexCount(state: State, ctx: Context): number
	local count = 0
	for id in state.Discovered do
		if ctx.tierOf(id) then
			count += 1
		end
	end
	return count
end

-- True when a relic of `tier` or rarer has been found (finding a Mythic first also earns Legendary).
local function foundTier(state: State, ctx: Context, tier: string): boolean
	local need = ctx.rankOf[tier]
	if not need then
		return false
	end
	for id in state.Discovered do
		local relicTier = ctx.tierOf(id)
		local rank = relicTier and ctx.rankOf[relicTier]
		if rank and rank >= need then
			return true
		end
	end
	return false
end

local function codexAt(need: number): (State, Context) -> boolean
	return function(state, ctx)
		return Badges.codexCount(state, ctx) >= need
	end
end

local function tierAt(tier: string): (State, Context) -> boolean
	return function(state, ctx)
		return foundTier(state, ctx, tier)
	end
end

-- The 10 badges, in the order they are usually earned.
Badges.Rules = {
	{ Key = "FirstSeal", Earned = codexAt(1) },
	{ Key = "Codex25", Earned = codexAt(25) },
	{
		Key = "FirstShowcase",
		Earned = function(state)
			return next(state.ShowcasesOwned) ~= nil
		end,
	},
	{
		Key = "HuntStreak2",
		Earned = function(state)
			return state.BestStreak >= 2
		end,
	},
	{ Key = "FirstLegendary", Earned = tierAt("Legendary") },
	{ Key = "Codex50", Earned = codexAt(50) },
	{
		Key = "FirstRebirth",
		Earned = function(state)
			return state.Rebirths >= 1
		end,
	},
	{ Key = "FirstMythic", Earned = tierAt("Mythic") },
	{ Key = "Codex100", Earned = codexAt(100) },
	{ Key = "FirstCosmic", Earned = tierAt("Cosmic") },
} :: { Rule }

-- Badge keys earned by `state`, in Rules order.
function Badges.earned(state: State, ctx: Context): { string }
	local keys = {}
	for _, rule in Badges.Rules do
		if rule.Earned(state, ctx) then
			table.insert(keys, rule.Key)
		end
	end
	return keys
end

-- Earned badges to award now: a real id (> 0) and not already awarded this session.
function Badges.toAward(earned: { string }, ids: { [string]: number }, awarded: { [string]: boolean }): { string }
	local out = {}
	for _, key in earned do
		local id = ids[key]
		if type(id) == "number" and id > 0 and not awarded[key] then
			table.insert(out, key)
		end
	end
	return out
end

return Badges
