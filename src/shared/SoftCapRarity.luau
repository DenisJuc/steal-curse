-- SoftCap rarity (Rev 4 candidate). Studio trials only — live RollService stays on the tier ladder
-- unless BalanceTrials.raritySampler() == "SoftCap".
-- w_i = L / (R_i + L/M_i); p_i = w_i / Σw; Index N_eff = 1/p_i (never raw R/L).

local function shared(name: string)
	if script ~= nil then
		return require(script.Parent[name])
	end
	return require(`./{name}`)
end

local RelicConfig = shared("RelicConfig")

local SoftCapRarity = {}

export type RelicRow = {
	Id: string,
	Tier: string,
	Weight: number,
	Family: string,
	R: number,
	M: number,
}

local TIER_ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Ethereal", "Celestial", "Cosmic" }

-- Authored R bands (log-spaced by descending Weight within tier). Rev 4 / SoftCap_P4 baseline.
-- Ethereal (Dec 14): between Mythic and Celestial. R is its authored band before TOP_TIER_EASE (the
-- live drop odds divide it by the ease; income is priced from the band as written). M sits between
-- Mythic's and Celestial's caps.
local ETHEREAL_R_LO, ETHEREAL_R_HI = 6e7, 3e8
local ETHEREAL_M = 0.02

local BAND_R_DEFAULT = {
	Common = { 2.0, 18.0 },
	Uncommon = { 22.0, 90.0 },
	Rare = { 120.0, 900.0 },
	Epic = { 2500.0, 22000.0 },
	Legendary = { 8e4, 5e5 },
	Mythic = { 2e6, 1.2e7 },
	Ethereal = { ETHEREAL_R_LO, ETHEREAL_R_HI },
	Celestial = { 5e9, 8e10 },
	Cosmic = { 2e13, 1.2e14 },
}

local BAND_M_DEFAULT = {
	Common = 1.0,
	Uncommon = 1.0,
	Rare = 0.85,
	Epic = 0.35,
	Legendary = 0.1,
	Mythic = 0.035,
	Ethereal = ETHEREAL_M,
	Celestial = 0.012,
	Cosmic = 0.005,
}

export type BandProfile = {
	M: { [string]: number },
	R: { [string]: { number } },
}

-- SoftCap_P5_Bands (SoftenD): Luck-forward Common cut, Rare mid-tier chase, Epic+ ~1% @ L80.
-- Chosen after candidate eval vs SoftenA–E (see tests/softCapBandCandidates.luau).
local BAND_M_SOFTEN_D = {
	Common = 0.85,
	Uncommon = 1.05,
	Rare = 1.35,
	Epic = 0.58,
	Legendary = 0.18,
	Mythic = 0.035,
	Ethereal = ETHEREAL_M,
	Celestial = 0.012,
	Cosmic = 0.005,
}

local BAND_R_SOFTEN_D = {
	Common = { 2.2, 20.0 },
	Uncommon = { 22.0, 90.0 },
	Rare = { 80.0, 650.0 },
	Epic = { 1600.0, 16000.0 },
	Legendary = { 8e4, 5e5 },
	Mythic = { 2e6, 1.2e7 },
	Ethereal = { ETHEREAL_R_LO, ETHEREAL_R_HI },
	Celestial = { 5e9, 8e10 },
	Cosmic = { 2e13, 1.2e14 },
}

-- SoftenD_Top (Dec 6 economy plan, step 2): SoftenD with the top tiers easier to reach at high
-- luck. Authored R is divided by these; M (the cap at very high luck) is unchanged. Relic income
-- stays priced from SoftenD (BalanceTrials.incomeProfile), so easier drops don't cut income.
-- Ethereal 4 -> 3.57 (Dec 15, Denis): Frieren's Staff made the tier 9 relics, and a 9th relic in
-- the same band made Ethereals 12% likelier (sum of 1/R, 8 -> 9 relics: x1.121). 4 / 1.121 keeps
-- the tier exactly as likely as the 8 GPT 6.3 checked; each relic is a little rarer instead.
local TOP_TIER_EASE = { Mythic = 1.4, Ethereal = 3.57, Celestial = 25, Cosmic = 1000 }

local function easedBands(bands: { [string]: { number } }, ease: { [string]: number }): { [string]: { number } }
	local out = {}
	for tier, band in bands do
		local d = ease[tier] or 1
		out[tier] = { band[1] / d, band[2] / d }
	end
	return out
end

-- Named SoftCap band profiles. "Default" = SoftCap_P4 control. SoftenD = SoftCap_P5 experiment.
local PROFILES: { [string]: BandProfile } = {
	Default = { M = BAND_M_DEFAULT, R = BAND_R_DEFAULT },
	SoftenD = { M = BAND_M_SOFTEN_D, R = BAND_R_SOFTEN_D },
	SoftenD_Top = { M = BAND_M_SOFTEN_D, R = easedBands(BAND_R_SOFTEN_D, TOP_TIER_EASE) },
}
SoftCapRarity.TopTierEase = TOP_TIER_EASE

local activeProfileId = "Default"
local cachedRows: { RelicRow }? = nil
local cachedProfileId: string? = nil
local rowsByProfile: { [string]: { RelicRow } } = {}

-- Cached weight table for the current (Luck, family, familyMult). Rebuild only when inputs change.
export type WeightSampler = {
	Key: string,
	Weights: { number },
	Ids: { string },
	Tiers: { string },
	Total: number,
	P: { [string]: number },
	ByTier: { [string]: number },
}

local activeSampler: WeightSampler? = nil

function SoftCapRarity.invalidateSampler()
	activeSampler = nil
end

function SoftCapRarity.registerProfile(id: string, profile: BandProfile)
	PROFILES[id] = profile
end

function SoftCapRarity.setProfile(id: string)
	if not PROFILES[id] then
		id = "Default"
	end
	if activeProfileId ~= id then
		activeProfileId = id
		cachedRows = nil
		cachedProfileId = nil
		activeSampler = nil
	end
end

function SoftCapRarity.activeProfile(): string
	return activeProfileId
end

local trialsModule: any = nil
local lastTrialSyncKey = ""

-- Sync profile from BalanceTrials when available (SoftCap_P5_Bands → SoftenD, else Default).
function SoftCapRarity.syncFromTrials()
	if trialsModule == nil then
		local ok, mod = pcall(function()
			return shared("BalanceTrials")
		end)
		if ok then
			trialsModule = mod
		else
			trialsModule = false
		end
	end
	if trialsModule == false or type(trialsModule.softCapProfile) ~= "function" then
		return
	end
	local syncKey = `{tostring(trialsModule.Active)}|{tostring(trialsModule.AllowNonStudioActive)}|{tostring(trialsModule.StudioTrialId)}|{tostring(trialsModule.StudioAutoDisabled)}|{tostring(trialsModule.CollectionPrototype)}`
	if syncKey == lastTrialSyncKey then
		return
	end
	lastTrialSyncKey = syncKey
	local id = trialsModule.softCapProfile()
	if type(id) ~= "string" or id == "" then
		id = "Default"
	end
	SoftCapRarity.setProfile(id)
end

function SoftCapRarity.samplerFor(
	luck: number,
	family: string?,
	familyMult: number?,
	quarryId: string?,
	quarryMult: number?
): WeightSampler
	-- Refresh profile when trial changes; setProfile is a no-op if unchanged.
	SoftCapRarity.syncFromTrials()
	local fam = family or ""
	local mult = familyMult or 1
	local qId = quarryId or ""
	local qMult = quarryMult or 1
	local key = string.format("%s|%.12g|%s|%.12g|%s|%.12g", activeProfileId, luck, fam, mult, qId, qMult)
	if activeSampler and activeSampler.Key == key then
		return activeSampler
	end
	local rows = SoftCapRarity.rows()
	local n = #rows
	local weights = table.create(n)
	local ids = table.create(n)
	local tiers = table.create(n)
	local total = 0
	for i, row in rows do
		local w = SoftCapRarity.weight(row, luck, family, familyMult, quarryId, quarryMult)
		weights[i] = w
		ids[i] = row.Id
		tiers[i] = row.Tier
		total += w
	end
	local p: { [string]: number } = {}
	local byTier: { [string]: number } = {}
	for _, t in TIER_ORDER do
		byTier[t] = 0
	end
	if total > 0 then
		for i = 1, n do
			local pi = weights[i] / total
			p[ids[i]] = pi
			byTier[tiers[i]] += pi
		end
	end
	activeSampler = {
		Key = key,
		Weights = weights,
		Ids = ids,
		Tiers = tiers,
		Total = total,
		P = p,
		ByTier = byTier,
	}
	return activeSampler
end

function SoftCapRarity.bandM(): { [string]: number }
	local p = PROFILES[activeProfileId] or PROFILES.Default
	return p.M
end

function SoftCapRarity.bandR(): { [string]: { number } }
	local p = PROFILES[activeProfileId] or PROFILES.Default
	return p.R
end

-- Rows (R, M per relic) for any registered profile, without changing the active one.
local function buildRows(profile: BandProfile): { RelicRow }
	local BAND_R = profile.R
	local BAND_M = profile.M
	local byTier: { [string]: { any } } = {}
	for _, relic in RelicConfig.Relics do
		local list = byTier[relic.Tier]
		if not list then
			list = {}
			byTier[relic.Tier] = list
		end
		table.insert(list, relic)
	end
	local rows = {}
	for _, tierId in TIER_ORDER do
		local list = byTier[tierId] or {}
		table.sort(list, function(a, b)
			return a.Weight > b.Weight
		end)
		local band = BAND_R[tierId]
		local lo, hi = band[1], band[2]
		local m = BAND_M[tierId]
		for i, relic in list do
			local u = if #list <= 1 then 0 else (i - 1) / (#list - 1)
			local r = lo * ((hi / lo) ^ u)
			table.insert(rows, {
				Id = relic.Id,
				Tier = relic.Tier,
				Weight = relic.Weight,
				Family = relic.Family,
				R = r,
				M = m,
			})
		end
	end
	return rows
end

function SoftCapRarity.rowsFor(profileId: string): { RelicRow }
	local id = if PROFILES[profileId] then profileId else "Default"
	local rows = rowsByProfile[id]
	if not rows then
		rows = buildRows(PROFILES[id])
		rowsByProfile[id] = rows
	end
	return rows
end

function SoftCapRarity.rows(): { RelicRow }
	if cachedRows and cachedProfileId == activeProfileId then
		return cachedRows
	end
	cachedRows = SoftCapRarity.rowsFor(activeProfileId)
	cachedProfileId = activeProfileId
	return cachedRows :: { RelicRow }
end

-- p_i at `luck` for any profile (no family / quarry), without touching the active sampler.
function SoftCapRarity.probabilitiesFor(profileId: string, luck: number): { [string]: number }
	local rows = SoftCapRarity.rowsFor(profileId)
	local weights, total = {}, 0
	for i, row in rows do
		local w = SoftCapRarity.weight(row, luck)
		weights[i] = w
		total += w
	end
	local p = {}
	for i, row in rows do
		p[row.Id] = if total > 0 then weights[i] / total else 0
	end
	return p
end

function SoftCapRarity.rowById(relicId: string): RelicRow?
	for _, row in SoftCapRarity.rows() do
		if row.Id == relicId then
			return row
		end
	end
	return nil
end

function SoftCapRarity.weight(
	row: RelicRow,
	luck: number,
	family: string?,
	familyMult: number?,
	quarryId: string?,
	quarryMult: number?
): number
	local L = math.max(1e-12, luck)
	local r = row.R
	-- Frequency Focus / Hunt Charm: boost matching family by lowering effective R.
	if family and row.Family == family and (familyMult or 1) > 1 then
		r = r / (familyMult :: number)
	end
	local w = L / (r + L / row.M)
	-- Hunt Quarry (binds only): multiply weight so ×mult is a real share lift.
	-- (R-divisor barely moved Common SoftCap weights; weight×mult does.)
	if quarryId and row.Id == quarryId and (quarryMult or 1) > 1 then
		w = w * (quarryMult :: number)
	end
	return w
end

function SoftCapRarity.probabilities(
	luck: number,
	family: string?,
	familyMult: number?,
	quarryId: string?,
	quarryMult: number?
): ({ [string]: number }, { [string]: number }, number)
	local s = SoftCapRarity.samplerFor(luck, family, familyMult, quarryId, quarryMult)
	return s.P, s.ByTier, s.Total
end

function SoftCapRarity.effectiveOneIn(
	luck: number,
	relicId: string,
	family: string?,
	familyMult: number?,
	quarryId: string?,
	quarryMult: number?
): number
	local p = SoftCapRarity.probabilities(luck, family, familyMult, quarryId, quarryMult)
	local pi = p[relicId]
	if not pi or pi <= 0 then
		return math.huge
	end
	return 1 / pi
end

function SoftCapRarity.l1Distance(luckA: number, luckB: number): number
	local pa = SoftCapRarity.probabilities(luckA)
	local pb = SoftCapRarity.probabilities(luckB)
	local d = 0
	for id, a in pa do
		d += math.abs(a - (pb[id] or 0))
	end
	return d
end

function SoftCapRarity.roll(
	luck: number,
	nextNumber: () -> number,
	family: string?,
	familyMult: number?,
	quarryId: string?,
	quarryMult: number?,
	discovered: { [string]: any }?,
	undiscoveredWeight: number?
): (string, string)
	local s = SoftCapRarity.samplerFor(luck, family, familyMult, quarryId, quarryMult)
	local total = s.Total
	if total <= 0 then
		return s.Ids[1], s.Tiers[1]
	end
	local target = nextNumber() * total
	local weights = s.Weights
	local pickedId, pickedTier = s.Ids[#s.Ids], s.Tiers[#s.Ids]
	for i = 1, #weights do
		target -= weights[i]
		if target < 0 then
			pickedId, pickedTier = s.Ids[i], s.Tiers[i]
			break
		end
	end
	if discovered and undiscoveredWeight and undiscoveredWeight ~= 1 then
		return SoftCapRarity.favourUndiscovered(s, pickedId, pickedTier, discovered, undiscoveredWeight, nextNumber)
	end
	return pickedId, pickedTier
end

-- Hunt rolls (economy plan, Dec 6): the tier is already rolled, so tier odds stay the same; inside
-- that tier, re-pick with undiscovered relics weighted x`weight`. Nothing changes once the tier is
-- fully discovered (or fully undiscovered).
function SoftCapRarity.favourUndiscovered(
	s: WeightSampler,
	pickedId: string,
	pickedTier: string,
	discovered: { [string]: any },
	weight: number,
	nextNumber: () -> number
): (string, string)
	local sum, hasNew, hasOld = 0, false, false
	for i = 1, #s.Ids do
		if s.Tiers[i] == pickedTier then
			local isNew = discovered[s.Ids[i]] == nil
			hasNew = hasNew or isNew
			hasOld = hasOld or not isNew
			sum += s.Weights[i] * (if isNew then weight else 1)
		end
	end
	if not (hasNew and hasOld) or sum <= 0 then
		return pickedId, pickedTier
	end
	local target = nextNumber() * sum
	local lastId = pickedId
	for i = 1, #s.Ids do
		if s.Tiers[i] == pickedTier then
			target -= s.Weights[i] * (if discovered[s.Ids[i]] == nil then weight else 1)
			lastId = s.Ids[i]
			if target < 0 then
				return s.Ids[i], pickedTier
			end
		end
	end
	return lastId, pickedTier
end

function SoftCapRarity.softCapBandPercents(luck: number): { [string]: number }
	local s = SoftCapRarity.samplerFor(luck)
	local out = {}
	for t, p in s.ByTier do
		out[t] = p * 100
	end
	return out
end

-- Soft A+C ladder band % for comparison (lazy require — avoids cycles with RollMath).
function SoftCapRarity.ladderBandPercents(luck: number, epicDenom: number, legendaryDenom: number): { [string]: number }
	local RollMath = shared("RollMath")
	local RarityConfig = shared("RarityConfig")
	local tiers = {}
	for _, tier in RarityConfig.Tiers do
		local denom = tier.Denominator
		if tier.Id == "Epic" then
			denom = epicDenom
		elseif tier.Id == "Legendary" then
			denom = legendaryDenom
		end
		table.insert(tiers, { Id = tier.Id, Denominator = denom })
	end
	local masses = RollMath.tierMasses(tiers, luck)
	local out = {}
	for i, tier in tiers do
		out[tier.Id] = masses[i] * 100
	end
	return out
end

-- Lazy module handles (avoid require-per-roll in hot sim loops).
local MutationConfigRef: any = nil
local RollMathRef: any = nil
local unlockedByRank: { [number]: { any } } = {}

local function mutationModules()
	if not MutationConfigRef then
		MutationConfigRef = shared("MutationConfig")
		RollMathRef = shared("RollMath")
	end
	return MutationConfigRef, RollMathRef
end

local function unlockedMutations(rank: number): { any }
	local cached = unlockedByRank[rank]
	if cached then
		return cached
	end
	local MutationConfig = mutationModules()
	local unlocked = {}
	for _, mutation in MutationConfig.Mutations do
		if mutation.UnlockRank <= rank then
			table.insert(unlocked, mutation)
		end
	end
	unlockedByRank[rank] = unlocked
	return unlocked
end

-- Standalone mutation draw for sims (same ChanceByRank / rarity factor / unlocked weights as RollMath).
function SoftCapRarity.rollMutation(rank: number, nextNumber: () -> number, tier: string?): string?
	local MutationConfig = mutationModules()
	local chance = MutationConfig.chanceFor(MutationConfig.ChanceByRank[rank] or 0, tier)
	if chance <= 0 or nextNumber() >= chance then
		return nil
	end
	local unlocked = unlockedMutations(rank)
	if #unlocked == 0 then
		return nil
	end
	-- Inline weighted pick (avoid closure alloc per roll).
	local total = 0
	for _, m in unlocked do
		total += m.Weight
	end
	local target = nextNumber() * total
	for _, m in unlocked do
		target -= m.Weight
		if target < 0 then
			return m.Id
		end
	end
	return unlocked[#unlocked].Id
end

return SoftCapRarity
