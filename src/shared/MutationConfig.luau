-- Mutation Resonance (GDD 8). Provisional, editable values from the approved plan.
-- Rank 0 = no mutations. Each rank unlocks one more variant and raises the total chance.
-- A relic has at most one mutation, rolled once at discovery after the relic itself.

local MutationConfig = {}

export type Mutation = {
	Id: string,
	Name: string,
	UnlockRank: number,
	Weight: number,
	IncomeMultiplier: number,
	Color: string,
	-- Set on exclusive variants only: where they come from (shown in menus).
	Exclusive: string?,
	-- Exclusive variants with one relic of their own: its name stands alone ("The One Piece").
	Unnamed: boolean?,
	-- Optional one-line effect for menus, replacing the default "xN income" wording (effectText).
	Effect: string?,
	-- Exclusive variants only: the relic never earns less than this share of its owner's best other
	-- relic (1 = always as much as it). Its own income stays the floor. See PedestalService.IncomeFor.
	MatchBest: number?,
	-- Exclusive variants only: the pedestal / floating aura (Effects/PedestalAuras), worn instead of
	-- the relic's own RelicVfxPicks effect so every relic in that variant has the same signature look.
	Aura: { AuraLayer }?,
}

-- One premade effect from assets/VFX/Auras with RelicAura options (Tint is a hex colour).
export type AuraLayer = {
	Effect: string,
	Tint: string?,
	TintStrength: number?,
	Boost: number?,
	Scale: number?,
	Density: number?,
	Lift: number?,
}

MutationConfig.MaxRank = 5

-- Total chance that a discovery is mutated, by Mutation Resonance rank.
-- Dec 9 (Denis: "basically every roll is a mutation"): was 10% per rank up to 50%, so half of all
-- finds were mutated at max rank. Now 4% per rank up to 20% (1 find in 5). Simulated over 90 days
-- (30 seeds, 1 h and 3 h a day): same Rebirth pace (23 / 26 at day 90), income within ~15%.
MutationConfig.ChanceByRank = { [0] = 0, [1] = 0.04, [2] = 0.08, [3] = 0.12, [4] = 0.16, [5] = 0.20 }

-- Weight = relative chance among UNLOCKED variants once a mutation happens.
-- Dec 9: was 30/22/18/15/15, so Abyssal (x4) came as often as Divine. Now each step up is rarer:
-- at max rank Golden 1 find in 12, Corrupted 1 in 18, Bloodmoon 1 in 28, Divine 1 in 50, Abyssal
-- 1 in 125.
MutationConfig.Mutations = {
	{ Id = "Golden", Name = "Golden", UnlockRank = 1, Weight = 40, IncomeMultiplier = 1.5, Color = "#FFD34D" },
	{ Id = "Corrupted", Name = "Corrupted", UnlockRank = 2, Weight = 28, IncomeMultiplier = 2, Color = "#A45CFF" },
	{ Id = "Bloodmoon", Name = "Bloodmoon", UnlockRank = 3, Weight = 18, IncomeMultiplier = 2.5, Color = "#FF4050" },
	{ Id = "Divine", Name = "Divine", UnlockRank = 4, Weight = 10, IncomeMultiplier = 3, Color = "#FFF2B8" },
	{ Id = "Abyssal", Name = "Abyssal", UnlockRank = 5, Weight = 4, IncomeMultiplier = 4, Color = "#6E7BFF" },
} :: { Mutation }

-- Exclusive variants (Dec 8): never rolled, only given by a shop pack or an event. They are kept
-- out of Mutations, so roll odds, Codex variant rows and Mutation Resonance never see them, but
-- they are in ById, so income, tints, names and menus treat them like any other variant.
-- stylua: ignore
MutationConfig.Exclusive = {
	{
		-- Dec 30: the Starter Pack's The One Piece (was a Moonlit Gojo's Blindfold): gold light, coins' glitter.
		Id = "Treasure", Name = "Treasure", UnlockRank = math.huge, Weight = 0, IncomeMultiplier = 3, Color = "#FFD24A", Exclusive = "Starter Pack", Unnamed = true,
		MatchBest = 1, Effect = "always earns as much as your best relic",
		Aura = {
			{ Effect = "A21_VortexFreeVFX", Tint = "#FFC83C", TintStrength = 0.6, Boost = 0.5, Density = 0.5 },
			{ Effect = "Aura_Sparkle", Tint = "#FFE27A", TintStrength = 0.6, Boost = 0.6, Density = 0.6 },
		},
	},
	{
		-- The Starter Pack's until Dec 30: nobody gets it any more, whoever has it keeps it.
		Id = "Moonlit", Name = "Moonlit", UnlockRank = math.huge, Weight = 0, IncomeMultiplier = 3, Color = "#BE96F0", Exclusive = "Starter Pack",
		-- Dec 29 (Denis approved): x3 on a Common was outgrown in about 15 minutes, so nobody had a
		-- reason to buy the pack. Now its relic keeps up with the best relic the player owns.
		MatchBest = 1, Effect = "always earns as much as your best relic",
		-- Dec 9 (Denis: "put a better aura on him"): a violet vortex under the relic with its floating
		-- orb and rising streaks, and a small swirl of crescents around the relic, both pulled to the
		-- Moonlit violet. The swirl stays small and thin (Boost / Density) so the relic still shows.
		-- Same day, Denis: "reduce gojo effect by like 50%": both layers at half size and half rate
		-- (the swirl's size stops at RelicAura's MIN_SCALE, about half of what it was).
		Aura = {
			{ Effect = "A21_VortexFreeVFX", Tint = "#BE96F0", TintStrength = 0.5, Boost = 0.5, Density = 0.5 },
			{ Effect = "A26_Aura", Tint = "#BE96F0", TintStrength = 0.9, Boost = 0.3, Density = 0.25 },
		},
	},
	{
		Id = "Sunlit", Name = "Sunlit", UnlockRank = math.huge, Weight = 0, IncomeMultiplier = 2.5, Color = "#FFB43C", Exclusive = "7-day login",
		-- Dec 9: the free week-one login relic (Config.LoginRelic). Moonlit's sun-gold twin: the same
		-- vortex pulled to amber, with a low crown of flame for Rengoku's blade.
		Aura = {
			{ Effect = "A21_VortexFreeVFX", Tint = "#FFB43C", TintStrength = 0.6, Boost = 0.5, Density = 0.5 },
			{ Effect = "P017_AuraFlameCrown", Tint = "#FFB43C", TintStrength = 0.5, Boost = 0.45, Density = 0.5 },
		},
	},
} :: { Mutation }

-- The exclusive aura layers for a variant, or nil (rolled variants and plain relics have none).
function MutationConfig.auraFor(mutationId: string?): { AuraLayer }?
	local mutation = mutationId and MutationConfig.ById[mutationId]
	return if mutation and mutation.Exclusive then mutation.Aura else nil
end

MutationConfig.ById = {} :: { [string]: Mutation }
for _, mutation in MutationConfig.Mutations do
	MutationConfig.ById[mutation.Id] = mutation
end
for _, mutation in MutationConfig.Exclusive do
	MutationConfig.ById[mutation.Id] = mutation
end

-- The word in front of a relic's name for its variant ("Golden "), or "" when there is none to say.
function MutationConfig.prefix(mutationId: string?): string
	if not mutationId then
		return ""
	end
	local mutation = MutationConfig.ById[mutationId]
	return if mutation and mutation.Unnamed then "" else `{mutationId} `
end

function MutationConfig.isExclusive(mutationId: string?): boolean
	local mutation = mutationId and MutationConfig.ById[mutationId]
	return mutation ~= nil and mutation.Exclusive ~= nil
end

-- What a variant does, as one line for menus (backpack detail): "Corrupted: x2 income from this
-- relic". Today every variant only multiplies its relic's income; a variant with its own Effect
-- text shows that instead, so the wording follows the config.
function MutationConfig.effectText(mutationId: string?): string?
	local mutation = mutationId and MutationConfig.ById[mutationId]
	if not mutation then
		return nil
	end
	if mutation.Effect then
		return `{mutation.Name}: {mutation.Effect}`
	end
	return `{mutation.Name}: x{string.format("%g", mutation.IncomeMultiplier)} income from this relic`
end

-- The share of the owner's best other relic this variant keeps up with, or nil (every rolled one).
function MutationConfig.matchShare(mutationId: string?): number?
	local mutation = mutationId and MutationConfig.ById[mutationId]
	return if mutation then mutation.MatchBest else nil
end

-- A variant's income as a tag for small labels: "x1.5", or "= BEST" for one that keeps up with the
-- best relic (its own multiplier would undersell it).
function MutationConfig.incomeTag(mutationId: string?): string
	local mutation = mutationId and MutationConfig.ById[mutationId]
	if not mutation then
		return ""
	end
	return if mutation.MatchBest then "= BEST" else `x{string.format("%g", mutation.IncomeMultiplier)}`
end

function MutationConfig.ChanceAt(rank: number): number
	return MutationConfig.ChanceByRank[math.clamp(math.floor(rank), 0, MutationConfig.MaxRank)] or 0
end

-- Rarer finds mutate more often: the mutation chance x this for the find's rarity, capped at 100%.
-- Dec 9 (Denis: "926 hours is disgusting for a cosmic abyssal"): with 20% for everything, a Cosmic
-- Abyssal took ~926 h AFK at max luck. Now at max rank Mythic 30%, Celestial 50%, Cosmic 80%, so a
-- Cosmic Abyssal is about 1 Cosmic in 31 (~230 h) and Abyssal stays the rarest variant everywhere.
MutationConfig.TierChanceMult = {
	Mythic = 1.5,
	Ethereal = 2,
	Celestial = 2.5,
	Cosmic = 4,
} :: { [string]: number }

-- Mutation chance for a find of `tier`, from the chance before rarity (rank, events).
function MutationConfig.chanceFor(chance: number, tier: string?): number
	local mult = if tier then MutationConfig.TierChanceMult[tier] or 1 else 1
	return math.min(1, chance * mult)
end

return MutationConfig
