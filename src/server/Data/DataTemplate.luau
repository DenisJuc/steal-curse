-- Saved player data shape. Pure (no Roblox APIs) so Lune tests can load it.
-- Adding a field: add it here (Reconcile fills it for old profiles).
-- Renaming/reshaping a field: bump Version and add a step in Migrations.

local DataTemplate = {}

DataTemplate.Version = 9

export type Item = {
	Uid: number,
	Id: string,
	Mutation: string?,
	-- SoftCap Studio size stamp; nil / missing = Normal (save-compatible).
	Size: string?,
	At: number,
	Source: string,
	-- Locked copies can't be sold by any path.
	Locked: boolean?,
}

export type RareFind = {
	Id: string,
	Mutation: string?,
	Size: string?,
	At: number,
	Source: string,
}

-- An owned pedestal. Uid = the displayed inventory item (nil = empty); the item stays in Inventory.
export type Pedestal = {
	Uid: number?,
	Level: number,
	Locked: boolean,
	-- CE waiting on the pedestal's collect pad (PedestalService).
	Stored: number?,
	-- Extra copies of the displayed relic + mutation stacked on it (Dec 5; up to
	-- Config.Economy.PedestalStackMax - 1 Uids). They stay in Inventory too.
	Stack: { number }?,
}

export type Data = {
	DataVersion: number,
	-- The first-minute intro hunt has been played or skipped (IntroService).
	IntroDone: boolean,
	-- New-player analytics funnel progress (LiveAnalytics, Shared/OnboardingFunnel): Started once a
	-- brand-new save logs its first step; Reached = step keys reached; Sent = steps logged in order.
	-- Saved so a first session and the days after it are one funnel.
	Funnel: { Started: boolean, Reached: { [string]: boolean }, Sent: number },
	TotalScans: number,
	TotalCaptures: number,
	NextUid: number,
	-- Cursed Energy, fractional internally (the UI rounds down).
	CE: number,
	LifetimeCE: number,
	Inventory: { Item },
	-- One entry per OWNED pedestal, in slot order.
	Pedestals: { Pedestal },
	-- The Golden Pedestal pass slot (Config.Plots.GoldenSlot), kept apart so slots 4-6 still unlock
	-- in order. Its Level copies the best pedestal's (PedestalService); only used with the pass.
	GoldenPedestal: Pedestal,
	-- Income snapshot refreshed every economy tick; pays offline earnings on the next join.
	Offline: {
		IncomePerSec: number,
		At: number,
	},
	-- Rebirths done (Shared/Rebirth): permanent income and luck multipliers.
	Rebirths: number,
	-- Highest Lasting Luck reached (zone gates use max(current, this) so a Rebirth never locks a
	-- zone again). 0 = not set yet; filled with the current Lasting Luck on load. Never decreases.
	PeakLastingLuck: number,
	-- Codex discovery keyed by BASE relic id (mutations never create separate entries).
	Discovered: { [string]: number },
	-- Mutations seen per base relic id (item-detail flags, prestige titles): [id][mutation] = time.
	CodexMutations: { [string]: { [string]: number } },
	-- Exclusive variants found (Moonlit, Sunlit): relic id -> variant -> time. Kept apart from
	-- CodexMutations so they never count toward the mutated milestones everyone else rolls for.
	CodexExclusive: { [string]: { [string]: number } },
	-- SoftCap Studio size stamps: [relicId]["Huge"|"Titanic"] = unix time first seen.
	CodexSizes: { [string]: { [string]: number } },
	-- Size + mutation found together (Dec 11, the Codex's size x variant filter, e.g. Huge
	-- Corrupted): [relicId]["Normal"|"Huge"|"Titanic"][mutation] = time. Display only.
	CodexVariants: { [string]: { [string]: { [string]: number } } },
	-- Milestones reached but not yet claimed (kept even if a bigger roster raises the threshold).
	CodexReady: { [string]: number },
	-- Claimed Codex milestones; only these give rewards (never removed): [milestoneId] = time.
	CodexMilestones: { [string]: number },
	-- Repeats in a row per rarity since its last new relic (CodexFill guarantee).
	CodexPity: { [string]: number },
	-- Beginner's luck (BeginnerLuck): rolls counted until the first Rare+, Done once it came.
	BeginnerLuck: { Rolls: number, Done: boolean },
	-- Favorite relic + mutation keys (AutoSell.favoriteKey); protects future copies from auto-sell.
	Favorites: { [string]: boolean },
	RareHistory: { RareFind },
	-- The current AFK stretch (kept across anti-AFK server hops and leaving), summarized on the
	-- Welcome Back screen. Unlocks are read from the Codex/history timestamps >= StartedAt.
	AfkLog: {
		Active: boolean,
		StartedAt: number,
		ScansAtStart: number,
		-- AFK time spent in game (not offline time between sessions).
		Seconds: number,
		CE: number,
		Discoveries: number,
		Sold: number,
		SoldCE: number,
		Hops: number,
	},
	Settings: {
		RarityFocus: string,
		-- Fire each full ROLL charge automatically (AFK players always auto-roll).
		AutoRoll: boolean,
		-- Run Equip Best after new finds, slot purchases and upgrades (locked pedestals are kept).
		AutoEquip: boolean,
		AutoSell: {
			SellWeak: boolean,
			KeepFrom: string,
			KeepMutated: boolean,
			ProtectSized: boolean,
		},
		-- Presentation settings (ClientSettings schema): string or number values.
		Client: { [string]: string | number },
	},
	-- Skill tree ranks by SkillConfig node id (all bought with CE).
	Skills: { [string]: number },
	-- Showcases.State: Active = "" when none; Owned[id] = level 1-4.
	Showcases: {
		Active: string,
		Owned: { [string]: number },
		AccessoriesOff: { [string]: boolean },
	},
	-- The one relic floating beside the player (GDD 9.1): Uid of a backpack copy (0 = none).
	-- Display only. Taken from a pedestal with E, or floated from the Backpack; never sold or
	-- auto-equipped while floating, and placing it on a pedestal stops the float.
	Cosmetic: {
		Uid: number,
	},
	-- Potions owned by ItemConfig id.
	Items: { [string]: number },
	-- Active potion buffs: seconds left, counted down only while online.
	Buffs: { [string]: number },
	-- One-time item rewards already given (e.g. "FirstRare") = time.
	ItemRewards: { [string]: number },
	-- Last developer-product PurchaseIds granted (ShopService), so a receipt is never paid twice.
	PurchaseIdCache: { string },
	-- Playtime gifts (PlaytimeService): play time today (UTC day) and the gifts claimed today.
	Playtime: { Day: number, Seconds: number, Claimed: { [string]: boolean } },
	-- 7-day login calendar (PlaytimeService, LoginCalendar): days claimed this cycle and the UTC day
	-- of the last claim (-1 = never).
	LoginCalendar: { Streak: number, LastDay: number },
	-- Offering boxes opened in a row below the second reward tier (Offerings pity).
	OfferingPity: number,
	-- Title shown over the player's head: an earned title, "Auto" (best earned) or "Off".
	TitleChoice: string,
	-- Garden theme picked at the shrine's garden (BaseDecor.Gardens id; "" = not chosen yet).
	GardenChoice: string,
	-- Crest picked at the Showcase's crest tablet (BaseDecor.Crests id; "" = not chosen yet).
	CrestChoice: string,
	-- Relic picked for the Great Altar (BaseDecor.altarKey; "" = Display best).
	AltarChoice: string,
	-- Spirit lantern colours (Config.Lanterns): owned ids and the one shown ("" = default).
	Lanterns: {
		Owned: { [string]: number },
		Active: string,
	},
	-- Spirit Wardrobe items the player has looked at ("Title:<name>", "Lantern:<id>", "Look:<look>",
	-- "_opened"), so the Wardrobe button can count what is new.
	WardrobeSeen: { [string]: boolean },
	-- Zone mastery XP by area id (ZoneMastery).
	Mastery: { [string]: number },
	-- Cursed Shrines cleansed: [shrineId] = time.
	Cleansed: { [string]: number },
	-- Collection goals (CollectionGoals): steps done per track id.
	CollectionGoals: { [string]: number },
	-- Daily bounties (Bounties module).
	Bounties: {
		-- UTC day number the daily slots belong to.
		Day: number,
		Slots: { { Id: string, Progress: number, Claimed: boolean } },
		Rerolled: boolean,
		Weekly: { Week: number, Id: string, Progress: number, Claimed: boolean },
		-- Days in a row with every daily claimed.
		Streak: { Count: number, LastDay: number },
	},
	-- Phase 2 collection prototype (Essence / fusion / Charms / Resonance). Always present;
	-- gameplay only when BalanceTrials.collectionEnabled().
	Collection: {
		Essence: number,
		Fusion: { [string]: { Rank: number, Charm: string? } },
		FusionPins: { [string]: boolean },
		ResonanceStacks: { [string]: number },
		PendingResonance: boolean,
		MutationGoalsClaimed: { [string]: number },
		AttuneCharges: number,
		AttuneScansLeft: number,
		AttuneChargeCap: number,
		LastDailyAttuneDay: number,
		QuickBindReadyAt: number,
		FreeSignalAt: number,
		EpicCatalysts: { [string]: boolean },
		TargetedAttuneTier: string?,
		FamilyAttune: string?,
		MutationFocusScansLeft: number,
		ActivePursuit: string?,
		PursuitMutSeen: { [string]: boolean },
		HuntQuarryId: string?,
		HuntQuarrySetAt: number?,
	},
}

DataTemplate.Template = {
	DataVersion = DataTemplate.Version,
	IntroDone = false,
	Funnel = { Started = false, Reached = {}, Sent = 0 },
	TotalScans = 0,
	TotalCaptures = 0,
	NextUid = 1,
	CE = 0,
	LifetimeCE = 0,
	Inventory = {},
	Pedestals = {
		{ Level = 1, Locked = false },
		{ Level = 1, Locked = false },
		{ Level = 1, Locked = false },
	},
	GoldenPedestal = { Level = 1, Locked = false },
	Offline = {
		IncomePerSec = 0,
		At = 0,
	},
	Rebirths = 0,
	PeakLastingLuck = 0,
	Discovered = {},
	CodexMutations = {},
	CodexExclusive = {},
	CodexSizes = {},
	CodexVariants = {},
	CodexReady = {},
	CodexMilestones = {},
	CodexPity = {},
	BeginnerLuck = { Rolls = 0, Done = false },
	Favorites = {},
	RareHistory = {},
	AfkLog = {
		Active = false,
		StartedAt = 0,
		ScansAtStart = 0,
		Seconds = 0,
		CE = 0,
		Discoveries = 0,
		Sold = 0,
		SoldCE = 0,
		Hops = 0,
	},
	Settings = {
		RarityFocus = "MaxLuck",
		-- New players start rolling by hand (the tutorial teaches ROLL, then Auto Roll).
		AutoRoll = false,
		-- Only used with the AutoEquip game pass (switched on when it is bought).
		AutoEquip = false,
		-- Must equal AutoSell.defaults() (checked by a Lune test).
		AutoSell = {
			SellWeak = false,
			KeepFrom = "Legendary",
			KeepMutated = false,
			ProtectSized = true,
		},
		-- Must equal ClientSettings.defaults() (checked by a Lune test).
		Client = {
			Effects = "Auto",
			Reveals = "Full",
			RevealAnimation = "On",
			RevealSound = "On",
			RollAnimation = "Full",
			RollStyle = "Omikuji",
			RebirthLook = "Seals",
			Camera = "On",
			Sound = 100,
			Music = 70,
			Footsteps = 50,
			InterfaceSize = "Medium",
			AfkReports = "On",
			Hints = "On",
			PotionTip = "Due",
			EquipTip = "Due",
			SpendTip = "Due",
		},
	},
	-- Must list every SkillConfig node (checked by a Lune test).
	Skills = {
		CoreLuck = 0,
		ScanSpeed = 0,
		MutationResonance = 0,
		EnergyConduction = 0,
		PedestalMastery = 0,
		SpiritMerchant = 0,
		SpiritReservoir = 0,
		SpiritSight = 0,
		BindingEfficiency = 0,
		ResonantHarvest = 0,
		SwiftStep = 0,
		HugeAttunement = 0,
		TitanicAttunement = 0,
		Kindred = 0,
		SpiritHaven = 0,
		SpiritLure = 0,
	},
	Showcases = {
		Active = "",
		Owned = {},
		AccessoriesOff = {},
	},
	Cosmetic = {
		Uid = 0,
	},
	Items = {},
	Buffs = {},
	ItemRewards = {},
	PurchaseIdCache = {},
	Playtime = { Day = 0, Seconds = 0, Claimed = {} },
	LoginCalendar = { Streak = 0, LastDay = -1 },
	OfferingPity = 0,
	TitleChoice = "Auto",
	GardenChoice = "",
	CrestChoice = "",
	AltarChoice = "",
	Lanterns = {
		Owned = {},
		Active = "",
	},
	WardrobeSeen = {},
	Mastery = {},
	Cleansed = {},
	CollectionGoals = {},
	Bounties = {
		Day = 0,
		Slots = {},
		Rerolled = false,
		Weekly = { Week = 0, Id = "", Progress = 0, Claimed = false },
		Streak = { Count = 0, LastDay = 0 },
	},
	Collection = {
		Essence = 0,
		Fusion = {},
		FusionPins = {},
		ResonanceStacks = {
			Collector = 0,
			Binder = 0,
			Seeker = 0,
		},
		PendingResonance = false,
		MutationGoalsClaimed = {},
		AttuneCharges = 0,
		AttuneScansLeft = 0,
		AttuneChargeCap = 3,
		LastDailyAttuneDay = 0,
		QuickBindReadyAt = 0,
		FreeSignalAt = 0,
		EpicCatalysts = {},
		TargetedAttuneTier = nil,
		FamilyAttune = nil,
		MutationFocusScansLeft = 0,
		ActivePursuit = nil,
		PursuitMutSeen = {},
		HuntQuarryId = nil,
		HuntQuarrySetAt = nil,
	},
} :: Data

function DataTemplate.deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value :: any do
		copy[key] = DataTemplate.deepCopy(inner)
	end
	return copy :: any
end

function DataTemplate.fresh(): Data
	return DataTemplate.deepCopy(DataTemplate.Template)
end

return DataTemplate
