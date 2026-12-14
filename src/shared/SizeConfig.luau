-- SoftCap Studio collectible sizes: Normal (default) / Huge / Titanic.
-- Production Ladder path never rolls sizes. Nil Size on items = Normal (save-compatible).
-- Visual scale reuses the same RelicModels mesh; no new assets.
--
-- Size probability profiles (Studio trials via BalanceTrials.SizeProfile):
--   Baseline         — original SoftCap_P4/P5 rates (Commons never size; no Unc Tit)
--   Balanced_Studio  — SoftCap_P5_Size experiment (Common Huge + Unc Tit; income unchanged)

local BalanceTrials = if script ~= nil then require(script.Parent.BalanceTrials) else require("./BalanceTrials")

local SizeConfig = {}

export type SizeId = "Huge" | "Titanic"

export type ChanceRow = { Huge: number, Titanic: number }

SizeConfig.Ids = { "Huge", "Titanic" } :: { SizeId }

-- World / viewport scale relative to Normal (1). Raised 2026-11-09 (was 1.4 / 1.9) so a Huge or
-- Titanic relic on a pedestal reads as clearly bigger at a glance.
SizeConfig.Scale = {
	Huge = 1.6,
	Titanic = 2.2,
}

-- Pedestal income multiplier for that instance. Power is shared across size profiles.
-- Dec 5 (Denis: "you never really equip them"): was x1.5 / x2.5, less than the income spread
-- inside one tier (rarer relics of the same tier earn ~4x more) and far under the next tier
-- (Epic -> Legendary is ~10x), and a Huge shows up long after the first finds of its tier, so a
-- normal relic always beat it. Now a Huge tops its own tier and a Titanic usually beats the
-- next tier's first finds: worth placing (Equip Best picks them by income).
-- Dec 9 (Denis: "I haven't really seen any Huge ones getting equipped"): Huge x5 -> x8, so a Huge
-- also beats the next tier's first finds more often. Simulated with the mutation cut: same Rebirth
-- pace, income within ~20%.
-- Since Dec 9 this is Legendary and up; Common..Epic use EarlyIncomeMult (incomeMult picks).
SizeConfig.IncomeMult = {
	Huge = 8,
	Titanic = 15,
}

-- Dec 9 (Denis: "say I'm rolling Legendaries and get an Epic Huge, it should be good enough to be
-- equipped ... a diversity of objects"): a rarity earns ~10x the one below, so on Common..Epic a
-- Huge is x30 (about 1.5 rarities up: a Huge Epic earns ~3x a normal Legendary) and a Titanic x100
-- (about 2 rarities up). Commons still never roll Titanic: a Titanic Common beating Legendaries
-- would need ~x10,000. To keep the average size bonus per find the same, those sizes are rarer
-- (EARLY_HUGE_THIN / EARLY_TITANIC_THIN below).
SizeConfig.EarlyIncomeMult = {
	Huge = 30,
	Titanic = 100,
}
SizeConfig.EarlyTiers = { Common = true, Uncommon = true, Rare = true, Epic = true } :: { [string]: boolean }

-- Odds 1-in-X for Common..Epic sizes are X times these, so (mult - 1) x chance stays as before:
-- Huge (30 - 1) / (8 - 1), Titanic (100 - 1) / (15 - 1).
local EARLY_HUGE_THIN = 29 / 7
local EARLY_TITANIC_THIN = 99 / 14

-- Original SoftCap Studio rates (size control).
local BASELINE_CHANCE: { [string]: ChanceRow } = {
	Common = { Huge = 0, Titanic = 0 },
	Uncommon = { Huge = 1 / (450 * EARLY_HUGE_THIN), Titanic = 0 },
	Rare = { Huge = 1 / (160 * EARLY_HUGE_THIN), Titanic = 1 / (2200 * EARLY_TITANIC_THIN) },
	Epic = { Huge = 1 / (90 * EARLY_HUGE_THIN), Titanic = 1 / (700 * EARLY_TITANIC_THIN) },
	Legendary = { Huge = 1 / 70, Titanic = 1 / 450 },
	Mythic = { Huge = 1 / 55, Titanic = 1 / 320 },
	Ethereal = { Huge = 1 / 50, Titanic = 1 / 270 },
	Celestial = { Huge = 1 / 45, Titanic = 1 / 220 },
	Cosmic = { Huge = 1 / 40, Titanic = 1 / 180 },
}

-- Balanced_Studio availability (eval recommendation). Mythic+ rates unchanged from Baseline.
-- IncomeMult stays ×1.5 / ×2.5.
local BALANCED_STUDIO_CHANCE: { [string]: ChanceRow } = {
	-- Dec 9: Common..Epic thinned for the x30 / x100 early sizes (was 1/1000; 1/420, 1/4000;
	-- 1/170, 1/2400; 1/95, 1/800).
	-- Dec 11 (Denis: "i was unlocking huges in a bad order"): luck makes Commons rarer, so a
	-- Common Huge was the hardest Huge to find (1 in ~230K a relic at luck 1000 vs ~33K for a
	-- Rare). Common and Uncommon Huges are ~4x / ~1.6x as likely and Rare ones a bit less, so
	-- every Common..Rare Huge is within ~2x of the others from mid luck on (was 1/1000, 1/420,
	-- 1/170 before the thinning). Epic is unchanged.
	Common = { Huge = 1 / (265 * EARLY_HUGE_THIN), Titanic = 0 },
	Uncommon = { Huge = 1 / (265 * EARLY_HUGE_THIN), Titanic = 1 / (4000 * EARLY_TITANIC_THIN) },
	Rare = { Huge = 1 / (240 * EARLY_HUGE_THIN), Titanic = 1 / (2400 * EARLY_TITANIC_THIN) },
	Epic = { Huge = 1 / (95 * EARLY_HUGE_THIN), Titanic = 1 / (800 * EARLY_TITANIC_THIN) },
	Legendary = { Huge = 1 / 75, Titanic = 1 / 520 },
	Mythic = { Huge = 1 / 55, Titanic = 1 / 320 },
	Ethereal = { Huge = 1 / 50, Titanic = 1 / 270 },
	Celestial = { Huge = 1 / 45, Titanic = 1 / 220 },
	Cosmic = { Huge = 1 / 40, Titanic = 1 / 180 },
}

SizeConfig.Profiles = {
	Baseline = BASELINE_CHANCE,
	Balanced_Studio = BALANCED_STUDIO_CHANCE,
}

local activeProfileId = "Baseline"
-- Public table always mirrors the active profile (callers read SizeConfig.ChanceByTier).
SizeConfig.ChanceByTier = BASELINE_CHANCE

SizeConfig.Label = {
	Huge = "Huge",
	Titanic = "Titanic",
}

function SizeConfig.activeProfile(): string
	return activeProfileId
end

function SizeConfig.setProfile(id: string)
	local profile = SizeConfig.Profiles[id]
	if not profile then
		id = "Baseline"
		profile = SizeConfig.Profiles.Baseline
	end
	activeProfileId = id
	SizeConfig.ChanceByTier = profile
end

function SizeConfig.syncFromTrials()
	local id = "Baseline"
	if type(BalanceTrials.sizeProfile) == "function" then
		local ok, resolved = pcall(BalanceTrials.sizeProfile)
		if ok and type(resolved) == "string" and resolved ~= "" then
			id = resolved
		end
	end
	if id ~= activeProfileId or SizeConfig.ChanceByTier ~= SizeConfig.Profiles[id] then
		SizeConfig.setProfile(id)
	end
end

function SizeConfig.enabled(): boolean
	SizeConfig.syncFromTrials()
	return BalanceTrials.raritySampler() == "SoftCap" and BalanceTrials.collectionEnabled()
end

function SizeConfig.normalize(raw: any): SizeId?
	if raw == "Huge" or raw == "Titanic" then
		return raw
	end
	return nil
end

function SizeConfig.scaleOf(size: string?): number
	local id = SizeConfig.normalize(size)
	if not id then
		return 1
	end
	return SizeConfig.Scale[id] or 1
end

-- Pedestal income multiplier for a size on a relic of `tier` (nil tier = Legendary-and-up values).
function SizeConfig.incomeMult(size: string?, tier: string?): number
	local id = SizeConfig.normalize(size)
	if not id then
		return 1
	end
	local row = if tier and SizeConfig.EarlyTiers[tier] then SizeConfig.EarlyIncomeMult else SizeConfig.IncomeMult
	return row[id] or 1
end

-- Prefer Titanic > Huge > Normal for "best stamp" comparisons.
function SizeConfig.rank(size: string?): number
	local id = SizeConfig.normalize(size)
	if id == "Titanic" then
		return 2
	elseif id == "Huge" then
		return 1
	end
	return 0
end

-- rng(): number in [0, 1). Returns nil for Normal. hugeMult / titanicMult scale the chances
-- (skill tree Huge / Titanic Attunement); nil = 1.
function SizeConfig.roll(tierId: string, rng: () -> number, hugeMult: number?, titanicMult: number?): SizeId?
	if not SizeConfig.enabled() then
		return nil
	end
	local row = SizeConfig.ChanceByTier[tierId]
	if not row then
		return nil
	end
	local r = rng()
	local pT = (row.Titanic or 0) * (titanicMult or 1)
	if pT > 0 and r < pT then
		return "Titanic"
	end
	r -= pT
	local pH = (row.Huge or 0) * (hugeMult or 1)
	if pH > 0 and r < pH then
		return "Huge"
	end
	return nil
end

-- Dec 8 (Denis: "how do I find a blue Huge before all the Commons"): Huges follow the normal order.
-- Common..Epic: a tier's Huge / Titanic only drops once that tier's whole normal set is found.
-- Legendary and rarer (whose sets take weeks): only for a relic already found normally. A Titanic
-- needs a Huge of that tier first (otherwise it comes out Huge). Simulated (work/diag/hugeLadder,
-- gate "hybrid"): each early tier's first Huge lands just after its set, late boards keep their
-- Huges. RollService also makes the find that completes the Commons a Huge (the first Huge).
SizeConfig.SetGateTiers = { Common = true, Uncommon = true, Rare = true, Epic = true }

-- discovered: relic id -> anything (found normally). tierIds: every relic id of that tier.
function SizeConfig.allowed(tierId: string, relicId: string, discovered: { [string]: any }, tierIds: { string }): boolean
	if SizeConfig.SetGateTiers[tierId] then
		for _, id in tierIds do
			if discovered[id] == nil then
				return false
			end
		end
		return true
	end
	return discovered[relicId] ~= nil
end

-- Applies the order rules to a rolled size. hugeInTier: a Huge (or Titanic) of this tier was found.
function SizeConfig.gate(
	size: SizeId?,
	tierId: string,
	relicId: string,
	discovered: { [string]: any },
	tierIds: { string },
	hugeInTier: boolean
): SizeId?
	if size == nil or not SizeConfig.allowed(tierId, relicId, discovered, tierIds) then
		return nil
	end
	if size == "Titanic" and not hugeInTier then
		return "Huge"
	end
	return size
end

return SizeConfig
