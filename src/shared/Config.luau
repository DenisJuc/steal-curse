-- Shared tunable settings for core systems. Balancing = editing numbers here.
-- Kept free of Roblox types so headless Lune tests can require it.

local Config = {}

Config.GameName = "Seal a Curse"

-- LAUNCH SWITCH (Dec 13). false while the testers play; set Live = true for the public launch. That one
-- flip turns off every tester-only system: the session recorder
-- (Config.PlaytestLog) and the Q7R tester grant codes (Config.TesterGrants, whose saved passes also
-- stop counting). With WipeSaves it also opens a fresh save store and empty hub leaderboards, so
-- passes, potions and relics from tester codes don't carry into the public game (testers keep the
-- EARLYSPIRIT thank-you code). tests/specs/launch_spec.luau checks both sides of the switch.
Config.Launch = {
	Live = true,
	WipeSaves = true,
	-- Dec 15 (Denis: "my friends don't want me to reset them"): the testers listed in
	-- src/server/Data/CarriedSaves.luau keep their playtest save (PlayerData_v4) through the wipe,
	-- everyone else starts on the fresh store. They play together in a free private server.
	CarryTesters = true,
	-- Their tester-code passes keep counting for them (only theirs: the codes still close).
	CarriedKeepPasses = true,
	-- Their scores stay off the public boards (Best Find, hub boards), which start empty for new players.
	CarriedOnBoards = false,
}

-- What the switch decides, as a pure function so the spec can check both settings.
-- CarryStoreName: the playtest store the carried testers keep, only when the wipe opens a new one.
function Config.launchProfile(live: boolean, wipeSaves: boolean, carryTesters: boolean?)
	local wipe = live and wipeSaves
	return {
		TesterSystems = not live,
		StoreName = if wipe then "PlayerData_v5" else "PlayerData_v4",
		LeaderboardVersion = if wipe then 4 else 3,
		CarryStoreName = if wipe and carryTesters then "PlayerData_v4" else nil,
	}
end

local LAUNCH = Config.launchProfile(Config.Launch.Live, Config.Launch.WipeSaves, Config.Launch.CarryTesters)

-- Relic auras on pedestals and the floating relic (Effects/PedestalAuras). Off Nov 11 - Dec 3 while
-- every relic got a hand-reviewed effect from the purchased VFX packs (RelicVfxPicks, approved Dec 3).
Config.RelicAuras = true

Config.Scan = {
	BaseIntervalSeconds = 4.0,
	DebugMinIntervalSeconds = 0.1,
	-- How often the single scheduler loop checks every player.
	TickSeconds = 0.1,
	-- After a server hitch, grant at most this many overdue scans at once.
	MaxCatchUpScans = 3,
}

-- The ROLL button (Slice 9). Each scan still charges on the same timer. With Auto Roll on (the
-- default, and always while AFK) a full charge fires by itself; with it off the charge waits
-- (never stacks) until the player presses ROLL. The roll animation (RollReel, in the style the
-- player picks) is cosmetic: the server has already decided the result and it always lands on it.
Config.Roll = {
	-- Roll length = this fraction of the scan interval, clamped to Min..Max seconds.
	ReelFraction = 0.6,
	ReelMinSeconds = 0.35,
	ReelMaxSeconds = 1.6,
	-- "Fast" roll animation setting.
	FastSeconds = 0.35,
	-- Relics the Flicker style cycles through; the result is the one at LandIndex (the last).
	StripLength = 16,
	LandIndex = 16,
	-- Teasers over-sample rare tiers so near-misses happen. Cosmetic only, never shown as odds.
	TeaserTierWeights = {
		Common = 30,
		Uncommon = 22,
		Rare = 16,
		Epic = 12,
		Legendary = 9,
		Mythic = 6,
		Ethereal = 4.5,
		Celestial = 3.5,
		Cosmic = 1.5,
	},
}

Config.Feed = {
	MaxLines = 4,
	-- Fewer lines on small (phone) screens.
	CompactMaxLines = 2,
	LineLifetimeSeconds = 8,
	-- Feed lines at or above this tier get a highlighted border.
	HighlightTier = "Epic",
}

-- Reveal presentation (GDD 3.2). Tiers below MediumTier get a small projection + feed line;
-- MediumTier.. get an enlarged model, flash and sound; LargeTier.. get the dramatic skippable
-- reveal. A mutation adds a second stage after the base relic. Reveals never block scanning.
Config.Reveal = {
	MediumTier = "Epic",
	-- Dec 14: Ethereal finds get the big reveal too (new tier, about one every 1-4 h at Rebirth 6-10).
	LargeTier = "Ethereal",
	SmallSeconds = 0.5,
	MediumSeconds = 1.3,
	MediumMutationSeconds = 0.6,
	LargeSeconds = 3,
	LargeMutationSeconds = 1.5,
	-- Waiting overlays beyond this are coalesced (still in the feed and the Journal).
	MaxQueued = 3,
	-- Small projections above the player at once.
	MaxProjections = 3,
}

-- Server-wide chat message for very rare finds (GDD 3.1 "optional server message", 12.2).
Config.Announce = {
	Enabled = true,
	-- Dec 14: from Ethereal (the new tier between Mythic and Celestial) up.
	MinTier = "Ethereal",
	-- Mutated finds at or above this tier are announced too.
	MutatedMinTier = "Mythic",
}

-- Rare Finds chat tab (RareFeedService, Dec 8: Denis asked for "a chat only for rare things people
-- roll"). Game lines only, from every server (MessagingService); nobody can type in it. A find is
-- posted when it is MinTier or rarer, a Huge of HugeMinTier or rarer, or any Titanic. Each server
-- publishes at most one line every PublishGap seconds (the rest still show in its own server).
Config.RareFeed = {
	Enabled = true,
	MinTier = "Mythic",
	HugeMinTier = "Epic",
	PublishGap = 2,
}

-- AFK (GDD 2.2, 9.4). AFKing in game just keeps scanning; nothing pops up. The AFK stretch is
-- logged and summarized on the Welcome Back screen the next time the player opens the game, or
-- when they return after an anti-AFK server hop.
Config.Afk = {
	-- No input for this long marks the player AFK (the logged stretch starts here).
	MarkAfterSeconds = 60,
	-- Anti-AFK: Roblox disconnects players idle for 20 minutes, so idle players are moved to a
	-- fresh server before that and keep AFKing. A banner warns HopWarningSeconds before the hop.
	HopAfterSeconds = 17 * 60,
	HopWarningSeconds = 15,
	-- The AFK part of Welcome Back shows only after at least this much AFK time with a find.
	MinReportSeconds = 60,
	-- Most entries in the "Unlocked" list (the rest are counted as "and N more").
	MaxUnlocks = 80,
	-- /afksim: most scans simulated in one go.
	SimMaxScans = 600,
}

-- Client sounds: Id, Volume (0..1 before the player's volume setting), Speed (pitch).
-- Range: 3D sounds (played at a signal) fade out over this many studs.
-- Gap: replay limit in seconds (default 0.15); coin ticks need a shorter one.
-- Mutation is still a Roblox built-in placeholder.
Config.Sounds = {
	RevealSmall = { Id = "rbxassetid://79130903404606", Volume = 0.15 },
	RevealMedium = { Id = "rbxassetid://114349697462397", Volume = 0.04 },
	RevealLarge = { Id = "rbxassetid://95039614319250", Volume = 0.20 },
	Mutation = { Id = "rbxasset://sounds/volume_slider.ogg", Volume = 0.36, Speed = 1.9 },
	-- Interface
	Hover = { Id = "rbxassetid://139800881181209", Volume = 0.07, Gap = 0.06 },
	-- Town: wind chimes now and then near you (Config.Ambience.Town.Distant).
	WindChimes = { Id = "rbxassetid://9120749869", Volume = 0.18 },
	-- Running through a spirit speed pad on Shrine Street (SpiritPads; Pro Sound Effects, 0.72 s).
	PadWhoosh = { Id = "rbxassetid://9125648149", Volume = 0.22, Gap = 0.25 },
	Click = { Id = "rbxassetid://6895079853", Volume = 0.10, Gap = 0.08 },
	MenuOpen = { Id = "rbxassetid://74947743572579", Volume = 0.10 },
	MenuClose = { Id = "rbxassetid://88861317075079", Volume = 0.10 },
	Upgrade = { Id = "rbxassetid://14810387808", Volume = 0.08 },
	Error = { Id = "rbxassetid://9120885640", Volume = 0.16 },
	Coin = { Id = "rbxassetid://307631257", Volume = 0.09, Gap = 0.035 },
	Shine = { Id = "rbxassetid://132381858621446", Volume = 0.10 },
	Seal = { Id = "rbxassetid://127907930462931", Volume = 0.07 },
	Collect = { Id = "rbxassetid://96524940709824", Volume = 0.03 },
	-- Drinking a potion in the Backpack ("Cartoon Cork Pop", "Cartoon Gulp Drink", SillyString940; 0.2 s,
	-- they start at once, which the recorded ones don't).
	Cork = { Id = "rbxassetid://103749435648605", Volume = 0.14 },
	Gulp = { Id = "rbxassetid://122551265076676", Volume = 0.15 },
	ReelTick = { Id = "rbxassetid://75458150587771", Volume = 0.04, Gap = 0.03 },
	ReelLand = { Id = "rbxassetid://115778296381875", Volume = 0.04 },
	-- Hunt (Spirit Sight, pulse, signals, bind)
	SightOn = { Id = "rbxassetid://126941244422484", Volume = 0.08 },
	SightOff = { Id = "rbxassetid://9118158252", Volume = 0.20 },
	SightAmbience = { Id = "rbxassetid://82923387179908", Volume = 0.25 },
	Pulse = { Id = "rbxassetid://9116394525", Volume = 0.30 },
	SignalPing = { Id = "rbxassetid://119114391168229", Volume = 0.60, Range = 120 },
	SignalHum = { Id = "rbxassetid://9125898973", Volume = 0.30, Range = 70 },
	SignalWhisper = { Id = "rbxassetid://79028898635420", Volume = 0.26, Range = 25 },
	Lock = { Id = "rbxassetid://108682776074559", Volume = 0.37 },
	ChainRattle = { Id = "rbxassetid://9116539362", Volume = 0.28 },
	ChainTighten = { Id = "rbxassetid://92066478647048", Volume = 0.35 },
	BindRiser = { Id = "rbxassetid://9043356042", Volume = 0.26 },
	SealSuck = { Id = "rbxassetid://676242549", Volume = 0.40 },
	Cancel = { Id = "rbxassetid://119398240584172", Volume = 0.10 },
	-- Hunt Streak going up (pitch rises with the streak).
	StreakUp = { Id = "rbxassetid://132381858621446", Volume = 0.20 },
	-- A zone event begins.
	EventStart = { Id = "rbxassetid://1846987019", Volume = 0.30 },
	-- A hidden offering box chimes every couple of seconds; players find it by ear, so it carries far.
	OfferingChime = { Id = "rbxassetid://103648463150595", Volume = 0.20, Range = 150 },
	-- Wooden latch and lid (Pro Sound Effects "Wooden Chest Open Close Cedar Box 9", 1.3 s; art
	-- pass Dec 4).
	OfferingOpen = { Id = "rbxassetid://9120873789", Volume = 0.40 },
	-- The Lost One kneels and leaves its gift / turns out to be the False Watcher.
	SpiritGift = { Id = "rbxassetid://9046882224", Volume = 0.16 },
	FalseWatcher = { Id = "rbxassetid://96061686619018", Volume = 0.50 },
	-- The False Watcher's face in yours (a horror stinger) and its slow breathing before it lunges.
	-- Dec 4: Daily Sounds "Horror Stinger" (3.7 s, synthesized, free) and Pro Sound Effects "Breath
	-- Exhale 17" (3.3 s). Empty = silent (FalseWatcher plays instead of the stinger).
	WatcherStinger = { Id = "rbxassetid://130018094603454", Volume = 0.55 },
	WatcherBreath = { Id = "rbxassetid://9113586144", Volume = 0.50 },
	-- Wild life and weather.
	CrowCaw = { Id = "rbxassetid://5829815715", Volume = 0.60, Range = 90, Gap = 0.4 },
	CrowFlap = { Id = "rbxassetid://9113444792", Volume = 0.40, Range = 50 },
	FigureVanish = { Id = "rbxassetid://79028898635420", Volume = 0.60, Range = 120, Speed = 0.7 },
	Thunder = { Id = "rbxassetid://140089926923698", Volume = 0.12, Gap = 2 },
	-- Random distant sounds per area (WildSounds), played somewhere out in the fog.
	BellToll = { Id = "rbxassetid://18197817277", Volume = 0.45, Range = 250 },
	DistantWhisper = { Id = "rbxassetid://9126213995", Volume = 0.40, Range = 120 },
	BranchSnap = { Id = "rbxassetid://9113593581", Volume = 0.50, Range = 120 },
	StoneGrind = { Id = "rbxassetid://103179450736739", Volume = 0.45, Range = 160 },
	DistantHowl = { Id = "rbxassetid://9113956884", Volume = 1.00, Range = 300 },
}

-- Footstep sound per floor material (Enum.Material name; WildSounds swaps the character's running
-- sound). Missing = Roblox's default step. 2026-11-09: the original soft step (Rosselle's pick)
-- sounds like grass, so only soft ground uses it; stone, tiles, wood, glass and the rest keep
-- Roblox's own harder step. FootstepVolumeScale multiplies the Running sound: 0.25 = a quarter of
-- Roblox's default.
local STEP_SOFT = "rbxassetid://92061301674605"
Config.FootstepVolumeScale = 0.25
Config.Footsteps = {
	Grass = STEP_SOFT,
	LeafyGrass = STEP_SOFT,
	Mud = STEP_SOFT,
	Ground = STEP_SOFT,
	Sand = STEP_SOFT,
	Snow = STEP_SOFT,
} :: { [string]: string }
-- How much quicker the steps get with speed: PlaybackSpeed follows (speed / walk speed) ^ this,
-- up to MaxRate, so sprinting and the Spirit Lane boost both sound faster without a chipmunk pitch.
Config.FootstepPace = { Exponent = 0.75, MaxRate = 2.4 }

-- Soundtrack (2026-11-09): a calm koto playlist in town and a darker ambient one in the wild,
-- crossfading as you walk out (Ambience.WildWeight). Free Creator Store music, each checked to load
-- in Studio (measured length in seconds after the name). Volume is the full-volume level before
-- the player's Music setting. The ambience loops (crickets, rain, drones) keep playing under it at
-- Config.Ambience.SoundVolume. Loading: the track over the loading screen.
Config.Music = {
	Volume = 0.3,
	Loading = "rbxassetid://100971756298760",
	FadeSeconds = 2.5,
	-- Seconds of silence between two tracks of a playlist.
	Gap = 4,
	Town = {
		"rbxassetid://100971756298760", -- Twilight Temple Koto Ambient (158)
		"rbxassetid://137172521077350", -- Biwa Lake Fog (290)
		"rbxassetid://133364143276489", -- Autumn Moon Koto Ambient (158)
	},
	Wild = {
		"rbxassetid://139743346356072", -- Forgotten Crypt Ambient (218)
		"rbxassetid://128237371023483", -- Slow Ritual Rain (205)
		"rbxassetid://138001651207846", -- Dark Ambient Scary Horror Suspense (223)
	},
}

-- First-minute intro hunt (IntroService, IntroController, IntroLayout): a new player wakes in a
-- cut-off glade far out in the Haunted Forest's direction, tracks a fleeing spirit with pulses and
-- seals it. Played once (data.IntroDone), skippable, and only for brand new saves.
Config.Intro = {
	Enabled = true,
	-- The relic the first seal gives (a fox spirit sealed into the fox mask).
	FirstSeal = "FoxxMask",
	-- Studs: getting this close makes the spirit flee to its next hiding spot; Bind range at the end.
	FleeDistance = 18,
	BindDistance = 22,
	PulseCooldown = 1.6,
	-- Seconds the spirit glows after a pulse, and the hold time for the final bind.
	RevealSeconds = 4.5,
	BindSeconds = 1.8,
}

Config.RemoteLimits = {
	Default = { Rate = 10, Burst = 20 },
	Bind = { Rate = 8, Burst = 12 },
	Settings = { Rate = 4, Burst = 8 },
	-- Pedestal actions: upgrades are meant to be spam-clicked (Dec 5: 8/s dropped fast clicks).
	Shrine = { Rate = 16, Burst = 32 },
	Inventory = { Rate = 8, Burst = 16 },
	Afk = { Rate = 1, Burst = 4 },
	WildFind = { Rate = 4, Burst = 8 },
	Cleanse = { Rate = 4, Burst = 8 },
	Feedback = { Rate = 0.2, Burst = 3 },
	-- Only counted (LiveAnalytics), so a stream of them is worth nothing.
	ShopOpened = { Rate = 0.2, Burst = 4 },
}

-- Player feedback (Dec 5 for the friends playtest, off at launch; back for everyone Dec 31, Denis: "add
-- the send notes button back for the public"): a Feedback pill next to the Settings gear, from 40
-- rolls on, opens a box where players write a note. Each one goes through Roblox's text filter and is
-- saved with where the player is and their progress; tools/fetch_feedback.py pulls them into
-- work/feedback/. No other player ever sees them.
-- Denis: set Enabled = false when the game has its 100 players and opens for kids.
Config.Feedback = {
	Enabled = true,
	StoreName = "PlayerNotes_v1",
	MaxChars = 500,
	CooldownSeconds = 60,
	MaxPerSession = 10,
	Categories = { "Bug", "Confusing", "Idea", "Fun" },
}

-- Playtest log (Dec 12, Denis: "i want to track how they play ... 3-4 different ppl's playstyles"):
-- in the published game every session is recorded as Studio playtests are (PlaytestAnalyticsService:
-- finds, purchases, minute snapshots, AFK, gifts, Rebirths) and saved to this data store every
-- SaveEverySeconds and on leave, one entry per session keyed "<userId>_<session>".
-- tools/fetch_playtests.py downloads them and compares the testers. Nothing is shown to players.
-- Off at launch, through the launch switch (Config.Launch.Live).
Config.PlaytestLog = {
	Enabled = LAUNCH.TesterSystems,
	StoreName = "PlaytestSessions_v1",
	SaveEverySeconds = 300,
	-- A data store entry holds 4 MB (4194304 bytes, measured as stored); past this the saved copy
	-- drops the event list (snapshots and the summary stay).
	MaxSaveChars = 3500000,
	-- Events kept per live session (about 30 a minute, so 5+ hours).
	MaxEvents = 10000,
}

-- Inventory (GDD 9.2, 9.3). The capacity is the backpack: relics on pedestals don't count.
-- When full, a new find that the rules would keep is sold instead, unless it is protected
-- below; protected finds go over the limit ("protected overflow") and are never discarded.
Config.Inventory = {
	-- Held relic limit (GDD 9.2). No skill raises it; selling and auto-sell keep room free.
	Capacity = 250,
	-- Always kept when full: first discoveries, finds at or above this tier...
	OverflowKeepTier = "Legendary",
	-- ...and mutated finds at or above this tier.
	OverflowKeepMutatedTier = "Epic",
}

Config.Debug = {
	MaxRollsPerCommand = 1000,
	MaxSimulatedRolls = 1000000,
	-- Studio only (Dec 19 video): every Play starts on a showcase save (no intro, tutorials, tips,
	-- SFX mixer or analytics panel; /showcase runs by itself). Set false when the video is done.
	ShowcaseStart = false,
}

-- Persistence (ProfileStore). Never one DataStore write per scan: ProfileStore autosaves every 5 min and
-- on leave/shutdown; rare finds additionally request the next allowed save slot.
Config.Save = {
	-- Changing this name starts everyone with fresh data (v2: the per-second economy and Rebirth;
	-- v3: the Dec 7 economy rebalance launch, wiping the tester saves; v4: Dec 11, a clean start for
	-- the 2nd playtest). Bump LeaderboardVersion with
	-- it so the hub boards start empty too. Game passes are checked with Roblox on every join, so
	-- they survive a wipe; unused potions bought with Robux do not.
	-- Set by the launch switch (Config.Launch): v5 / boards v4 once Live with WipeSaves.
	StoreName = LAUNCH.StoreName,
	LeaderboardVersion = LAUNCH.LeaderboardVersion,
	-- The store the carried testers keep loading after a launch wipe (nil = none: everyone on StoreName).
	CarryStoreName = LAUNCH.CarryStoreName,
	MinSecondsBetweenSaves = 7,
	-- A find at or above this tier requests an immediate (throttled) save.
	PriorityTier = "Mythic",
	-- A mutated find at or above this tier also requests one.
	PriorityMutatedTier = "Legendary",
	-- Finds at or above this tier (or priority mutated finds) go into the rare-find history.
	RareHistoryTier = "Epic",
	RareHistoryMax = 50,
}

-- Rarity Focus (GDD 5.2): choosing a tier caps luck so that tier realistically appears again.
-- At the cap, the chance of rolling the focused tier OR HIGHER equals TierOrHigherChance.
Config.Focus = {
	Default = "MaxLuck",
	TierOrHigherChance = 0.5,
}

-- Signal Frequency (GDD 3.3): weights the chosen family inside whichever tier was rolled.
-- MultiplierByRank is indexed by Frequency Focus skill rank 0..5 (GDD 6.6: up to ~3x).
Config.Frequency = {
	Default = "All",
	MultiplierByRank = { [0] = 1.5, [1] = 1.8, [2] = 2.1, [3] = 2.4, [4] = 2.7, [5] = 3.0 },
}

-- Shrine economy (GDD 6). Cursed Energy (CE) is the only currency; displayed relics are the main income.
--   CE/sec = IncomeMultiplier x Rebirth x sum(RelicIncome x MutationIncomeMultiplier x PedestalMultiplier)
--   IncomeMultiplier = 1 + (sum of global income bonuses: Codex, Showcase, Energy Conduction...)
-- Every relic has its own income, from its base odds: IncomeScale x (1-in-X) ^ IncomeExponent,
-- so rarer relics earn more inside a tier too and the tiers stay far apart (Economy.relicBaseIncome).
-- Balance check: lune run tests/economyReport (progression sim, tests/lib/economySim).
Config.Economy = {
	TickSeconds = 1,
	-- A server hitch longer than this pays at most this much time in one tick.
	MaxTickSeconds = 5,
	IncomeScale = 1,
	IncomeExponent = 0.6,
	-- Price of pedestal slots 4, 5 and 6 (slots 1..Plots.StartingPedestals are free), and the
	-- Rebirths each needs first (Dec 7 economy step 3; was 2.5K / 150K / 25M, no gate).
	SlotPrices = { [4] = 5000, [5] = 500000, [6] = 25000000 },
	SlotRebirths = { [5] = 1, [6] = 3 },
	-- Hard level cap. The cap you can reach is LevelCapBase plus LevelCapSteps per Rebirth
	-- (Dec 8 economy step 7: +6 a Rebirth to Rebirth 4, +3 to Rebirth 15, then +2; was +6 to 126 at
	-- Rebirth 16, so the middle ran out of levels in minutes). LevelCapPerRebirth is the old rule.
	PedestalMaxLevel = 126,
	LevelCapBase = 30,
	LevelCapPerRebirth = 6,
	LevelCapSteps = {
		{ UpTo = 4, Step = 6 },
		{ UpTo = 15, Step = 3 },
		{ UpTo = math.huge, Step = 2 },
	},
	-- Level curve (step 7, replaces SoftLevel / LevelGrowth / UpgradeCost* below): from level From,
	-- each level costs Cost x the one before and multiplies income by Income.
	-- Dec 11 (Denis's playtest: "after rebirthing, the pedestal costs are basically nothing"):
	-- the levels each Rebirth opens up to 55 cost a real part of the stage (x7.7 at level 31, then
	-- x1.6 a level; was x1.28 to 42 then x2.0), landing back on the step-7 prices by level 56.
	LevelSegments = {
		{ From = 1, Cost = 1.28, Income = 1.10 },
		{ From = 31, Cost = 7.68, Income = 1.10 },
		{ From = 32, Cost = 1.6, Income = 1.10 },
		{ From = 43, Cost = 1.25, Income = 1.10 },
		{ From = 49, Cost = 1.631, Income = 1.10 },
		{ From = 50, Cost = 1.631, Income = 1.06 },
		{ From = 56, Cost = 1.23, Income = 1.06 },
		{ From = 87, Cost = 1.22, Income = 1.035 },
	},
	-- Pedestal k's levels cost SlotCostGrowth^(k-1) x pedestal 1's (Denis: "4th pedestal
	-- upgrades cost more, 5th more than 4th").
	SlotCostGrowth = 1.5,
	-- Past SoftLevel each level adds less income (x1.04) and costs more (x1.22 a level).
	SoftLevel = 50,
	LateLevelGrowth = 1.04,
	UpgradeCostLateGrowth = 1.22,
	-- Copy stacking (Dec 5): a relic + mutation shows on one pedestal; extra copies stack onto it
	-- up to PedestalStackMax in all, each extra earning PedestalStackShare of its own income
	-- (research_shots/review_dec5/DUPLICATES_RESEARCH.md, option S: about income-neutral).
	PedestalStackMax = 3,
	PedestalStackShare = 0.2,
	-- Each level multiplies the pedestal's income by LevelGrowth (level 50 = about x100).
	LevelGrowth = 1.1,
	-- Level 1 -> 2 costs this; every next level costs UpgradeCostGrowth times more.
	FirstUpgradeCost = 60,
	UpgradeCostGrowth = 1.28,
	-- Selling pays this many seconds of the relic's base income (mutation included).
	SellSeconds = 30,
	-- "N minutes of CE" rewards (bounties, gifts, codes, offering boxes) pay from the average
	-- reward income of the last this-many seconds (IncomeWindow), never above the rate now.
	RewardAverageSeconds = 300,
}

-- Offline earnings (GDD 2.2): no scans offline; displayed relics pay a reduced, capped amount.
Config.Offline = {
	-- Dec 8 economy step 7: was 0.25. With one payout per rejoin, short-session players earned
	-- ~77% of their CE offline (docs/economy/PLAYERS_DEC7_RESULTS.md).
	Rate = 0.15,
	CapSeconds = 2 * 3600,
	-- Shorter absences pay nothing (avoids a payout on every quick rejoin).
	MinSeconds = 60,
}

-- Rebirth (Shared/Rebirth, RebirthService): pay Rebirth.cost(n) CE to reset CE, pedestal levels and
-- skill ranks; relics, pedestal slots, Codex, titles, Showcases, lanterns, mastery and potions stay.
-- Each Rebirth adds IncomeStep to the income multiplier and LuckStep to the luck multiplier, for
-- good (x1.5 / x1.1 after one, x2 / x1.2 after two...), and the next one costs CostGrowth x more.
-- 2026-11-09 (Rosselle approved "curve G"): cheap first Rebirths (~17 min, then 25, 35, 41, 54 min)
-- that space out later (~1.8 h, ~4.4 h); see tests/rebirthPacing. Was 400M x4, income x2, luck
-- x1.5 per Rebirth (first Rebirth about an hour in).
-- Game pass ids from the Creator Dashboard (Monetization > Passes). 0 = not on sale yet: nobody
-- owns it except through the Studio /gamepass command.
-- Badges (BadgeService, shared/Badges): key -> badge id from the Creator Dashboard
-- (Engagement > Badges). 0 = not made yet: that badge is never awarded. Keys must match
-- Badges.Rules (checked by a Lune test).
Config.Badges = {
	FirstSeal = 4265132551632805, -- find your first relic
	Codex25 = 445987151808080, -- 25 relics in the Codex
	FirstShowcase = 2828330325119257, -- own a Showcase
	HuntStreak2 = 3140029763737873, -- reach a x2 hunt streak
	FirstLegendary = 794644797383624, -- find a Legendary (or rarer)
	Codex50 = 4432294760483315,
	FirstRebirth = 4114731774597939,
	FirstMythic = 3290500738680918, -- find a Mythic (or rarer)
	Codex100 = 1492960612544819, -- the whole Normal Codex
	FirstCosmic = 3155906820346128, -- find a Cosmic
}

-- Game passes: name -> pass id (0 = not on sale yet; ids come from the Creator Dashboard).
Config.GamePasses = {
	-- Auto-equip best after every find, purchase and upgrade (the Equip Best button stays free).
	AutoEquip = 2107670983,
	-- x2 Luck, always (ShopService).
	DoubleLuck = 2110538890,
	-- Scans 25% faster (ShopService).
	FasterSeal = 2111396743,
	-- +50% CE income (ShopService).
	MoreIncome = 2111152775,
	-- Starter Pack (Config.Shop.Starter), bought once: potions, the Moonlit lantern and the Shrine
	-- Keeper title (ShopService). 0 until the pass is created on the Creator Dashboard.
	StarterPack = 2113253397,
	-- Golden Pedestal (Dec 9, Denis: "selling a 7th slot is fine for this genre"): a 7th pedestal
	-- at the level of your best pedestal, no upgrades of its own (PedestalService). Pass created Dec 10.
	GoldenPedestal = 2116609060,
}

-- Developer products (ShopService.ProcessReceipt): name -> product id (0 = not on sale yet).
Config.DevProducts = {
	LuckPotion = 3740484624,
	PotionBundle = 3740484734,
	ServerLuck = 3740484831,
	-- Start a zone event for the whole server right now (Config.ZoneEvents ids).
	EventBloodMoon = 3740484923,
	EventSpiritStorm = 3740485209,
	EventStarFall = 3740485293,
}

-- Upgrades menu: the cards (UpgradesPanel); false = the old list (SkillListPanel).
Config.SkillTreeUI = true

-- Playtime gifts (PlaytimeService): one gift per step of today's play time (AFK counts, saved, so
-- rejoining doesn't restart it), claimed from the Gifts menu. Resets each UTC day. The first gift is
-- ready at once (Dec 5, Denis: the tutorial points at the gift button around minute 3).
-- 7-day login calendar (Dec 8, Denis: "add a weekly gift not just by 2h playtime"): one gift each
-- UTC day you claim, day 7 the big one, then it starts over. Missing a day doesn't reset it; the
-- next gift just waits.
-- Gift parts (GiftRewards): Potions, CEMinutes (minutes of current income), Slip (a Fortune Slip: a
-- free roll that can't land below that tier; an item in the Backpack since Dec 30), Mystery (one outcome of a
-- Config.MysteryGifts pool, odds shown on the tile), Lantern and Title (cosmetics, kept for good).
-- Dec 9 (Denis approved "all four"): Fortune Slips and Mystery gifts replace most CE gifts, the
-- 120-minute gift adds the Starlight lantern and the Night Owl title, and the first week's day 7
-- adds a Sunlit relic (Config.LoginRelic). CE gifts were halved Dec 6 (economy step 2).
Config.LoginCalendar = {
	{ Potions = { LuckPotion = 1 } },
	-- The reason to come back tomorrow (Dec 31, Denis approved): the Gifts menu shows it locked in chains
	-- with a clock from the first evening on. It changed places with day 4's mystery gift, whose Rare Slip
	-- it replaces: with 120 simulated players per type, Rebirth times stay within the noise.
	{ Slip = "Legendary" },
	{ Potions = { HastePotion = 1 } },
	{ Mystery = "Gift" },
	{ Potions = { FortunePotion = 1 } },
	{ Mystery = "Gift" },
	-- Day 7 also gives the Sevenfold Seal title the first time (Dec 15, Denis: "add a title or something
	-- in the 7-day calendar"; prestige look, no perk).
	{ CEMinutes = 12, Potions = { LuckPotion = 2, FortunePotion = 1 }, Slip = "Legendary", Title = "Sevenfold Seal" },
}

-- Given once, the first time day 7 is claimed (saved as data.ItemRewards.LoginRelic), with that
-- day's gift: Rengoku's Nichirin Blade in the Sunlit variant (MutationConfig.Exclusive), which
-- nothing else gives. Favourited so selling never takes it.
Config.LoginRelic = { Id = "FlameNichirenBlade", Mutation = "Sunlit" }

-- Dec 11 (Denis's playtest: "by the time i unlocked the rare slip ... i was already on
-- legendaries"): a Fortune Slip never lands below these tiers once you have Rebirthed this often
-- (GiftRewards.slipTier). The gift's own tier wins when it is higher. Slips you hold are lifted too,
-- unless the floor is NewOnly.
-- Mythic from Rebirth 10 (Dec 30, Denis: "high rebirths yes"): a player rolls 4-10 Mythics an hour
-- there and about 30 an hour from Rebirth 13 on, so later it would be worth nothing. Only for slips
-- given from then on: with 60 simulated players per rule, saving slips up for Rebirth 10 reached
-- Rebirth 14 about an hour sooner when they all turned Mythic; without that, Rebirth times stay
-- within the noise of having no Mythic slips.
Config.SlipFloors = {
	{ Rebirths = 1, Tier = "Epic" },
	{ Rebirths = 3, Tier = "Legendary" },
	{ Rebirths = 10, Tier = "Mythic", NewOnly = true },
} :: { { Rebirths: number, Tier: string, NewOnly: boolean? } }

-- Low-key tips in the chat now and then (ChatTips; Dec 14, Denis: "put certain tips in chat from
-- time to time, some that are more lowkey and not really explained"). A quiet line, no "TIP:", in a
-- shuffled order with no repeats until all were said. First one FirstAfter seconds in, then every
-- Every[1]..Every[2] seconds. Off with Beginner hints off. Every line must stay true.
Config.ChatTips = {
	FirstAfter = 240,
	Every = { 420, 720 },
	Lines = {
		"The further from the hub, the angrier the spirits.",
		"The Deep gives more than the Edge.",
		"A purified zone is a little kinder.",
		"Copies on one pedestal earn together.",
		"Titanic relics are never Common.",
		"The rarer the relic, the likelier it comes twisted.",
		"After enough repeats, the next find is one you've never seen.",
		"A cleansed shrine is never far away.",
		"Lanterns follow those reborn five times.",
		"Friends nearby bring a little luck.",
		"A Blood Moon is a good night to roll.",
		"A Spirit Storm doubles what a bound spirit gives.",
		"Hold a price to keep buying.",
		"Any family, finished, makes an Archivist.",
	},
}

Config.PlaytimeGifts = {
	{ Minutes = 0, Potions = { LuckPotion = 1 } },
	{ Minutes = 10, Mystery = "Gift" },
	{ Minutes = 15, Potions = { HastePotion = 1 } },
	{ Minutes = 25, Slip = "Rare" },
	{ Minutes = 40, Potions = { FortunePotion = 1 } },
	{ Minutes = 60, CEMinutes = 10, Potions = { LuckPotion = 1, HastePotion = 1 } },
	{ Minutes = 90, Slip = "Epic" },
	{ Minutes = 120, Lantern = "Starlight", Title = "Night Owl", Potions = { LuckPotion = 1, FortunePotion = 1 } },
}

-- Mystery gift pools: one outcome by Weight. The tile shows the odds grouped (GiftRewards.odds):
-- each potion 20%, CE 30%, a Rare+ Fortune Slip 9%, a Legendary+ one 1%.
Config.MysteryGifts = {
	Gift = {
		{ Weight = 20, Potions = { LuckPotion = 1 } },
		{ Weight = 20, Potions = { HastePotion = 1 } },
		{ Weight = 20, Potions = { FortunePotion = 1 } },
		{ Weight = 30, CEMinutes = 5 },
		{ Weight = 9, Slip = "Rare" },
		{ Weight = 1, Slip = "Legendary" },
	},
}

-- Friend bonus (FriendService): extra Luck for each Roblox friend in the same server, capped.
-- Economy plan decision 2 (Dec 6): +1% luck per friend, Kindred Spirits adds +1% a rank (4 ranks),
-- so at most +5% per friend and +15% with three.
Config.Friends = {
	LuckPerFriend = 0.01,
	MaxFriends = 3,
}

Config.Shop = {
	DoubleLuckFactor = 2,
	FasterSealFactor = 0.75,
	MoreIncomeBonus = 0.5,
	-- What the Golden Pedestal shows earns this many times as much, on top of its best level (Dec 29,
	-- Denis approved: a 7th slot alone was worth half of what the cheaper Starter Pack is).
	GoldenIncomeFactor = 1.5,
	-- Dec 29: three of each (was one), 99 Robux. The single Luck Potion left the shop.
	PotionBundle = { LuckPotion = 3, HastePotion = 3, FortunePotion = 3 },
	-- Server Luck: x2 luck for everyone in the server; buying again while active adds time.
	ServerLuckFactor = 2,
	ServerLuckSeconds = 900,
	-- Starter Pack (the StarterPack game pass, so Roblox only sells it once): given the first time
	-- the pass is seen (bought now, bought on the website, or after a data wipe). The lantern is
	-- put on straight away and the title shown, unless the player had picked a title (Dec 8, Denis).
	-- The chest is the card's picture; the other contents are the icons under the text.
	-- Contents = the icons drawn on its shop card.
	Starter = {
		Name = "StarterPack",
		Title = "STARTER PACK",
		Text = "The One Piece! Always earns as much as your best relic.",
		Icon = "Gift",
		Color = { 255, 196, 70 },
		Tag = "ONCE ONLY",
		-- The exclusive relic (RelicConfig.Exclusive), never rolled, in its own gold variant. It earns as
		-- much as the best relic its owner has (MatchBest, Dec 29), and at least x3 of its own.
		-- Given once, favourited so selling never takes it. Picture = the card's big picture.
		Relic = { Id = "TheOnePiece", Mutation = "Treasure" },
		Picture = "ChestOpen",
		PictureBack = { 74, 158, 238 },
		Potions = { LuckPotion = 3, HastePotion = 3, FortunePotion = 3 },
		Lantern = "Moonlit",
		RewardTitle = "Shrine Keeper",
		Contents = {
			{ Icon = "PotionLuck", Text = "x3" },
			{ Icon = "PotionHaste", Text = "x3" },
			{ Icon = "PotionFortune", Text = "x3" },
			-- The Starter Set (Config.CosmeticSets): the Moonlit lantern and the Shrine Keeper title.
			{ Icon = "AuraPurple", Text = "Lantern" },
			{ Icon = "Crown", Text = "Title" },
		},
	},
	-- Menu (Dec 8 review): Starter Pack (until owned), Passes (2x Luck first), Potions, then the
	-- server-wide buys (Server Luck and the events). Text, icon (IconAssets key), card colour and an
	-- optional ribbon. Price comes from Roblox (GetProductInfo). Event = the zone event it starts.
	ServerLuck = { Name = "ServerLuck", Title = "SERVER LUCK x2", Text = "Everyone in the server, 15 minutes", Icon = "Luck", Color = { 90, 190, 255 }, Tag = "SERVER-WIDE" },
	Events = {
		{ Name = "EventBloodMoon", Event = "BloodMoon", Icon = "Shrine" },
		{ Name = "EventSpiritStorm", Event = "SpiritStorm", Icon = "Lightning" },
		{ Name = "EventStarFall", Event = "StarFall", Icon = "SpiritSight" },
	},
	Passes = {
		{ Name = "DoubleLuck", Title = "2x Luck", Text = "x2 luck forever, opens zones sooner", Icon = "Luck", Color = { 120, 235, 140 }, Tag = "BEST VALUE" },
		{ Name = "FasterSeal", Title = "Faster Rolls", Text = "33% more rolls, forever", Icon = "PotionHaste", Color = { 120, 200, 255 } },
		{ Name = "MoreIncome", Title = "+50% Income", Text = "More CE from every pedestal", Icon = "CursedEnergy", Color = { 200, 120, 255 } },
		{ Name = "AutoEquip", Title = "Auto Equip", Text = "Your best relics placed for you", Icon = "Pedestals", Color = { 255, 170, 90 } },
		{ Name = "GoldenPedestal", Title = "Golden Pedestal", Text = "A 7th pedestal, its relic earns +50%", Icon = "Pedestals", Color = { 255, 206, 90 }, Tag = "7TH SLOT" },
	},
	-- NeedsPass: on the shelf only once that pass is owned. The Starter Pack has the same nine potions
	-- and its relic for less, so the bundle waits until the pack is bought (Dec 29, Denis approved).
	Products = {
		{
			Name = "PotionBundle",
			Title = "Potion Bundle",
			Text = "3 Luck, 3 Haste and 3 Fortune Potions",
			Icon = "PotionFortune",
			Color = { 255, 196, 80 },
			Tag = "9 POTIONS",
			NeedsPass = "StarterPack",
			Contents = {
				{ Icon = "PotionLuck", Text = "x3" },
				{ Icon = "PotionHaste", Text = "x3" },
				{ Icon = "PotionFortune", Text = "x3" },
			},
		},
	},
}

-- Codes (CodeService): typed in Settings, each one works once per player. Upper-case keys.
-- A code pays like a gift (GiftRewards parts, PlaytimeService.PayGift): Potions, CEMinutes (minutes
-- of the player's current income, at least Bounties MinCE), Slip (a Fortune Slip, kept in the
-- Backpack until used), Mystery, Lantern and Title (kept for good, listed in
-- the Wardrobe once earned). Retire a code with Retired = true, never by deleting it: a deleted code's
-- title and lantern would drop out of the Wardrobe for everyone who earned them.
-- Dec 13 (Denis: "codes that only have potions are wack, give better engaging rewards"): each code
-- now rolls a Fortune Slip, and LAUNCH gives a code-only title and lantern colour (Hanabi), so day-one
-- players carry something nobody can get later. Retire LAUNCH (Retired = true) after launch week.
Config.Codes = {
	LAUNCH = { Slip = "Epic", Title = "Day One", Lantern = "Hanabi", Potions = { LuckPotion = 1 } },
	SEALED = { Slip = "Rare", Mystery = "Gift" },
	-- Thank-you for the early testers (Dec 7). Off for now (Dec 15, Denis: "dont add the earlyspirit
	-- code yet, we'll put that later on"): Retired answers "Unknown code". Set Retired = false to open it.
	EARLYSPIRIT = { Retired = true, Slip = "Legendary", Title = "Early Spirit", Potions = { LuckPotion = 3, HastePotion = 2, FortunePotion = 2 } },
	-- The testers' code is server-only: src/server/Data/SecretCodes.luau.
}

-- Tester grant codes (Dec 11, Denis: "codes to give gamepasses just for testing for my friends, and
-- all the purchasables"). Server-only codes in src/server/Data/SecretCodes.luau give game passes
-- (saved, once per player) and developer products (free, can be used again). Off at launch through
-- the launch switch (Config.Launch.Live): the codes then answer "Unknown code" and passes saved from
-- them stop counting; its WipeSaves opens the fresh save store so their potions, Starter Pack gifts
-- and relics don't carry into the public game.
Config.TesterGrants = {
	Enabled = LAUNCH.TesterSystems,
	-- Seconds between two product codes from one player.
	ProductCooldown = 3,
}

-- Social features (SocialService, Shared/SocialRules), Dec 13 launch prep (Denis: "invite friends,
-- favourite game, return notifs, party support, a like-goal code step").
Config.Social = {
	-- Friend invites: the Invite button beside the luck pill opens Roblox's invite prompt. A friend who
	-- joins through an invite (GetJoinData().ReferredByPlayerId) on a brand-new save gets a welcome
	-- gift once; the inviter, if in the same server, gets a gift per friend, up to MaxInviterRewards.
	-- Sizes need Denis's OK.
	Invite = {
		Enabled = true,
		PromptMessage = "Invite friends: every friend here adds luck!",
		InviterReward = { Slip = "Rare" },
		InviteeReward = { Slip = "Rare", Potions = { LuckPotion = 1 } },
		MaxInviterRewards = 10,
		-- Notification asset id from the dashboard (Engagement > Notifications) for a custom invite
		-- text; "" = Roblox's default text.
		InviteMessageId = "",
	},
	-- "Favorite the game?" once, a few seconds after the player's first own find of this tier or
	-- better (Roblox's own prompt; skipped if already a favorite).
	Favorite = {
		Enabled = true,
		MinTier = "Legendary",
		DelaySeconds = 6,
	},
	-- Return notifications (Roblox experience notifications, players 13+ who opt in). The opt-in
	-- prompt shows after a login-calendar claim ("come back tomorrow"). Sending needs Denis's setup:
	-- two notification strings (MessageIds) and an Open Cloud API key with notification write access
	-- stored as the experience Secret named SecretName. Until both exist nothing is sent.
	Notifications = {
		PromptOptIn = true,
		-- Dec 15: Denis created both strings; sending is on (needs the NotifyKey Secret to really send).
		Send = true,
		SecretName = "NotifyKey",
		UniverseId = 10781656581,
		MessageIds = {
			-- "Your shrine is full: {amount} Cursed Energy is waiting for you!"
			ShrineFull = "7092400d-1ca0-1345-a1c6-91d2d5585102",
			-- "Your day {day} gift is ready! Come back and claim it."
			DailyGift = "b57bee79-7755-3048-9594-933970bb77e9",
		},
		ShrineFullMinCE = 100,
		-- After the UTC day turns (00:00 UTC is 7 pm in New York), and for a gift left unclaimed.
		GiftDelaySeconds = 60 * 60,
		UnclaimedGiftSeconds = 3 * 3600,
		-- How often each server looks for due notifications.
		CheckSeconds = 60,
	},
	-- Party members (Roblox Party) count as friends for the friend luck bonus.
	PartyCountsAsFriends = true,
	-- Like goal shown under the code box in Settings ("1,000 likes = new code!"). 0 hides it. Raise it
	-- and add the new code to Config.Codes when the goal is reached.
	LikeGoal = 1000,
}

-- One-time reward for being in the Roblox group (GroupId 0 = off). Cursed Shrine Studios:
-- roblox.com/communities/699486731.
Config.Group = {
	GroupId = 699486731,
	Reward = { LuckPotion = 3 },
}

-- Dec 7 economy step 3: fixed prices per Rebirth (Costs[n] = Rebirth n), tuned in the simulator
-- (tests/economyTune) to a Rebirth every 30-60 min through R5 and every 1.5-3 h after; past the
-- table each costs CostGrowth x the last. Each Rebirth also raises the Core Luck cap
-- (SkillConfig.CoreLuckCaps) and the pedestal level cap. Income step was 0.5.
Config.Rebirth = {
	BaseCost = 5e5,
	-- Dec 8 economy step 7: Costs run to Rebirth 30 and later Rebirths are a gentler x1.32 each
	-- (was x3 past 16), so the late game can loop Rebirths while the Huge/Titanic chase goes on.
	-- Rebirth 2 is pinned at 150M (fitted 410M left 28% of all quits between Rebirths 1 and 2).
	CostGrowth = 1.32,
	IncomeStep = 0.25,
	LuckStep = 0.1,
	Costs = {
		5e5, 1.5e8, 5.3e9, 1.2e10, 4.2e10, 2.2e11, 4.2e11, 7.3e11,
		1.4e12, 3.1e12, 5e12, 1.35e13, 1.7e13, 4.7e13, 2.9e14, 2.3e15,
		1.7e16, 2.2e16, 2.7e16, 3.4e16, 1.3e17, 2.7e17, 4.9e17, 1.4e18,
		2.4e18, 3.1e18, 4.2e18, 5.5e18, 7.2e18, 9.6e18,
	},
}

-- "Within reach" on the Rebirth menu (Dec 15, Denis approved): the next big chase for the Rebirth
-- you are about to reach, so there is something to aim for every 2-3 Rebirths. From = the first
-- Rebirth the line shows for (the last row at or under the next Rebirth wins); Tier colours the
-- words. Fitted to tests/progressionMap (median Rebirth of each first find across the four player
-- types, Dec 15 build). Text only, no reward: the find itself is the reward.
Config.RebirthChase = {
	{ From = 3, Tier = "Mythic", Text = "Mythic relics" },
	{ From = 5, Tier = "Ethereal", Text = "Ethereal relics" },
	{ From = 7, Tier = "Mythic", Text = "Huge Mythics" },
	{ From = 10, Tier = "Ethereal", Text = "Huge Ethereals" },
	{ From = 12, Tier = "Celestial", Text = "Celestial relics" },
	{ From = 14, Tier = "Ethereal", Text = "Titanic Ethereals" },
	{ From = 16, Tier = "Celestial", Text = "Huge Celestials" },
	{ From = 18, Tier = "Celestial", Text = "Titanic Celestials" },
	{ From = 20, Tier = "Cosmic", Text = "Cosmic relics" },
	{ From = 23, Tier = "Celestial", Text = "every Celestial" },
	{ From = 27, Tier = "Cosmic", Text = "Huge Cosmics" },
}

-- Endgame luck stack reference values (GDD 5.2 / 5.3), used by balance reports and tests.
Config.Luck = {
	CoreLuckMaxRank = 100,
	CodexMaxBonus = 0.5,
	-- The best Showcase at max level (Level 4 luck x the strongest Power, ShowcaseConfig).
	ShowcaseMaxBonus = 0.20,
	MaxConsumable = 2,
	MaxEvent = 1.5,
	FastestScanSeconds = 1,
}

-- Personal hunt signals (GDD 4.2). Only the owner ever receives their positions.
Config.Signals = {
	StartCount = 3,
	MaxCount = 5,
	-- One new signal per this many seconds while below MaxCount. Also the hunt
	-- "opportunity window" used by the bonus-roll formula.
	RegenSeconds = 120,
	-- New signals avoid spawning closer than this to the owner's existing signals.
	MinSpacing = 18,
	-- Signal orbs float this high above their spawn point.
	HoverHeight = 3,
	-- New signals appear this far from the player (anywhere in the wild ring).
	NearMin = 25,
	NearMax = 90,
	-- Walking this far from every one of your signals moves them near you again.
	RelocateDistance = 130,
	CheckSeconds = 1,
}

-- Hold to Bind (GDD 4.3). Hold time is measured by the server.
Config.Bind = {
	HoldSeconds = 6,
	LockRange = 12,
	-- Extra distance the server tolerates on Begin for network lag.
	RangeSlack = 4,
	-- While binding, moving farther than this cancels.
	BreakRange = 20,
	-- Clock-sync tolerance when checking the hold duration on Complete.
	CompleteTolerance = 0.15,
	CancelCooldownSeconds = 1.5,
	-- A bind that never completes is cancelled after HoldSeconds + this.
	TimeoutGraceSeconds = 4,
	DebugMinHoldSeconds = 0.5,
	-- Presentation beats (fractions of the hold): a chain clink and a talisman ignites at each
	-- TightenAt; from PullAt the spirit is dragged toward the hand.
	TightenAt = { 1 / 3, 2 / 3 },
	PullAt = 0.9,
}

-- Bonus discoveries per successful capture (GDD 4.4):
-- B = max(BonusFloor, ceil(BonusFactor * RegenSeconds / scanIntervalSeconds))
Config.Hunt = {
	BonusFloor = 10,
	BonusFactor = 0.35,
	-- Capture summary card (GDD 4.3 step 6): how many notable bonus finds it lists, and how long
	-- it stays up unless tapped.
	SummaryNotable = 3,
	SummarySeconds = 6,
	-- Other players' binds and captures are drawn (cosmetic only) within this distance.
	OthersVisibleRange = 200,
	-- Every bonus-roll multiplier (streak, struck signals, zone events, purified zones) multiplies
	-- together, then is capped here so hunting stays within the GDD active-vs-AFK target.
	MaxBonusMultiplier = 3,
	-- Captures and their bonus rolls favour relics you have not discovered yet, inside the tier
	-- already rolled (tier odds never change): weight x this for an undiscovered relic.
	-- Dec 9 (Denis, Codex never fills): was 1.25. Hunting is the fast way to fill the Codex.
	UndiscoveredWeight = 10,
}

-- Codex fill (Dec 9, Denis: "you always find the ones you were missing and in the end it evens out
-- in the Codex"). See CodexFill. Rarity odds never change; both rules act inside the rolled rarity.
-- Beginner's luck (BeginnerLuck module, Dec 19): a new player's first Rare+ comes by roll ByRoll at
-- the latest, once per account. Dec 21: 10 -> 3 (funnel: 45% still left between First Roll and
-- First Rare+, before roll 10), so the first big card lands ~12 s into rolling. Only the player's own rolls count (not bounty or offering rewards).
Config.BeginnerLuck = {
	Enabled = true,
	FloorTier = "Rare",
	ByRoll = 3,
}

Config.CodexFill = {
	-- Every roll (AFK scans, Wild finds, bounties): an undiscovered relic weighs x this inside its
	-- rarity. At luck 1e6 the rarest Common goes from 1 Common find in 71 to about 1 in 15 when it
	-- is the last one missing. Hunts use Config.Hunt.UndiscoveredWeight instead.
	UndiscoveredWeight = 5,
	-- After this many repeats in a row in a rarity whose set has gaps, the next find in that rarity
	-- is a missing relic (by its usual relative odds). Saved per rarity, kept through Rebirths.
	RepeatsBeforeMissing = 11,
}

-- Hunt Streak: every capture on one trip into the wild raises a bonus-roll multiplier, more the
-- deeper you are (bands by distance from the hub center). It resets in town or after IdleSeconds
-- without a capture (the timer pauses while you have no signals left).
Config.HuntStreak = {
	EdgeUntil = 390,
	DeepUntil = 560,
	Gains = { Edge = 0.1, Deep = 0.2, Heart = 0.3 },
	Max = 2,
	IdleSeconds = 90,
	-- How each band is shown: the zone label on the HUD, the banner when you go deeper, and the
	-- rope gates and boundary stones in the wild (WildDressing).
	Bands = {
		Edge = { Name = "The Edge", Color = { 190, 225, 200 } },
		Deep = { Name = "The Deep", Color = { 130, 160, 255 } },
		Heart = { Name = "Heart of the Wild", Color = { 255, 90, 100 } },
	},
}

-- Spirit types (SpiritTypes, SignalService, BindService). Approved 2026-10-31 to replace the
-- Edge/Deep/Heart rings. Enabled = false restores the old ring rewards (formula bonus, ring streak).
--   Bonus = bonus rolls per capture (before streak/zone multipliers, inside MaxBonusRolls),
--   Hold = bind seconds before skills/mastery, Band = reward band for mastery XP and bounties.
Config.Spirits = {
	Enabled = true,
	Order = { "Wisp", "Restless", "Vengeful" },
	Types = {
		Wisp = { Name = "Wisp", Bonus = 2, Hold = 4, Band = "Edge", Color = { 215, 230, 240 }, Scale = 0.75 },
		Restless = { Name = "Restless Spirit", Bonus = 4, Hold = 6, Band = "Deep", Color = { 110, 160, 255 }, Scale = 1 },
		Vengeful = { Name = "Vengeful Spirit", Bonus = 7, Hold = 8, Band = "Heart", Color = { 255, 70, 85 }, Scale = 1.45 },
	},
	-- By distance from the hub center (wild ring is 240..620).
	SpawnWeights = {
		{ UpTo = 330, Weights = { Wisp = 70, Restless = 30, Vengeful = 0 } },
		{ UpTo = 500, Weights = { Wisp = 30, Restless = 60, Vengeful = 10 } },
		{ Weights = { Wisp = 15, Restless = 65, Vengeful = 20 } },
	},
	-- Every capture adds this to the Hunt Streak, whatever the type.
	StreakGain = 0.1,
	-- Bonus-roll cap per capture while spirit types are on (the trial's MaxBonusRolls otherwise).
	MaxBonusRolls = 12,
}

-- Skittish spirits (SpiritFlee, SignalService, HuntController), the intro's chase in real hunts.
-- Come within Distance and a spirit may bolt Hop studs to a new spot, away from you:
--   Chase = bolts that many times whatever you do; Spook = bolts that many times if you rush in
--   with no pulse in the last CalmSeconds. Wisps never flee; lightning-struck spirits are stunned.
-- Nothing flees before FromCaptures real captures (the hunt tutorial's spirit holds still).
-- Rewards are unchanged; this only adds a few seconds of chase to the stronger spirits.
Config.Skittish = {
	Enabled = true,
	FromCaptures = 1,
	-- More than Bind.LockRange + RangeSlack (16), so it bolts before a bind can start.
	Distance = 20,
	CalmSeconds = 10,
	Hop = { 28, 45 },
	-- How often the server checks distances, and how long the client's flight takes.
	CheckSeconds = 0.2,
	FlightSeconds = 1.1,
	Types = {
		Wisp = { Chase = 0, Spook = 0 },
		Restless = { Chase = 0, Spook = 1 },
		Vengeful = { Chase = 1, Spook = 1 },
	},
}

Config.SpiritSight = {
	-- Signal orbs are only drawn within this distance; pulses point to all of them.
	RevealRange = 90,
	PulseSeconds = 4,
	-- Longer than Ambience.Reveal, so the wild fog always rolls back in between pulses.
	PulseCooldownSeconds = 6,
	-- A pulse outlines this many of the nearest landmarks within LandmarkRange (seen through fog).
	LandmarkCount = 10,
	LandmarkRange = 150,
}

-- Personal finds in the wild (WildFindsService), timed per player while in the wild:
--   Strike: lightning lands Distance studs away every Every seconds; your signals within Radius
--     are struck for Seconds (no signal there: one moves there). Binding one gives Lightning Luck.
--   Offering: a lost offering box hidden Distance studs away, found by its chime (pulses don't
--     show it), gone after Seconds; open it within ClaimRange. Rewards: Offerings module.
--   LostOne: the Watcher appears StartDistance away; come within Trigger and it blinks HopDistance
--     farther, Hops times, then leaves a Spirit Gift (or, FalseChance, it is the False Watcher: it
--     lunges at you, puts the lights out and drains your Hunt Streak). A pulse scares it off; it
--     also leaves after Seconds without being reached.
Config.WildFinds = {
	-- Lightning Luck: Luck x`Luck` for LuckSeconds per struck capture, up to LuckMaxSeconds.
	Strike = { Every = { 60, 120 }, Distance = { 60, 150 }, Radius = 25, Seconds = 45, Luck = 1.5, LuckSeconds = 60, LuckMaxSeconds = 180 },
	Offering = { FirstAfter = 150, Every = { 480, 720 }, Distance = { 60, 150 }, Seconds = 180, ClaimRange = 10 },
	LostOne = {
		FirstAfter = 90,
		Every = { 180, 300 },
		StartDistance = { 45, 65 },
		HopDistance = { 35, 55 },
		Hops = 4,
		Trigger = 20,
		FalseChance = 0.125,
		-- Share of your Hunt Streak gain the False Watcher drains (0 = harmless). From hop
		-- FalseTellsFrom on its eyes flicker red now and then: pulse it away in time.
		FalseDrain = 0.5,
		FalseTellsFrom = 2,
		Seconds = 60,
	},
}

-- Offering box rewards (Offerings module). Tier by Weight; after PityAt - 1 boxes in a row below
-- Uncommon the next one is at least Uncommon. Each tier picks one of its Rewards (by Weight):
--   CE = minutes of the player's current income (at least MinCE), Rolls = extra discoveries,
--   Potion = one random potion from Potions, Bundle = Items, LanternChance = a chance at one of
--   the Lanterns not owned yet, Slip = a Fortune Slip of at least that tier (Dec 31, SlipFloors).
Config.Offerings = {
	PityAt = 10,
	MinCE = 1000,
	Tiers = {
		{ Id = "Common", Name = "Small Offering", Weight = 70, Color = { 210, 210, 220 } },
		{ Id = "Uncommon", Name = "Fine Offering", Weight = 25, Color = { 120, 220, 255 } },
		{ Id = "Rare", Name = "Sacred Offering", Weight = 5, Color = { 255, 205, 90 } },
	},
	Rewards = {
		Common = {
			{ Weight = 50, CE = { 2, 4 } },
			{ Weight = 50, Rolls = { 5, 10 } },
		},
		Uncommon = {
			{ Weight = 47, Potion = { "LuckPotion", "HastePotion", "FortunePotion" } },
			{ Weight = 5, Slip = "Rare" },
			{ Weight = 28, CE = { 10, 15 } },
			{ Weight = 20, Rolls = { 20, 30 } },
		},
		-- The bundle, and either a lantern you don't own yet or a slip (a lantern half the time, as before).
		Rare = {
			{
				Weight = 50,
				CE = { 30, 45 },
				Bundle = { LuckPotion = 1, HastePotion = 1, FortunePotion = 1 },
				LanternChance = 1,
			},
			{
				Weight = 50,
				CE = { 30, 45 },
				Bundle = { LuckPotion = 1, HastePotion = 1, FortunePotion = 1 },
				Slip = "Epic",
			},
		},
	},
	Lanterns = { "Sakura", "GoldLeaf", "Void" },
}

-- Zone mastery (ZoneMastery, MasteryService): each capture gives XP in its zone by depth band.
-- Levels = total XP needed for levels 1..10. Perks work only inside that zone: Hold = share of
-- the bind time removed, Pulse = extra Spirit Sight / landmark range, Idle = extra Hunt Streak
-- seconds. Per zone: lantern colours at levels, a title at TitleAt, its Showcase at ShowcaseAt
-- (ShowcaseConfig, Kind "Mastery").
Config.Mastery = {
	Xp = { Edge = 1, Deep = 2, Heart = 3 },
	Levels = { 10, 25, 50, 85, 130, 190, 270, 370, 500, 660 },
	Perks = {
		{ Level = 2, Hold = 0.05 },
		{ Level = 4, Pulse = 0.15 },
		{ Level = 6, Hold = 0.05 },
		{ Level = 8, Idle = 15 },
	},
	TitleAt = 9,
	ShowcaseAt = 10,
	Zones = {
		HauntedForest = {
			Lanterns = { { Level = 3, Id = "Moss" }, { Level = 5, Id = "Firefly" }, { Level = 7, Id = "Willow" } },
			Title = "Forest Warden",
			Showcase = "ForestGrove",
		},
		AbandonedVillage = {
			Lanterns = { { Level = 3, Id = "Ember" }, { Level = 5, Id = "Chochin" }, { Level = 7, Id = "Bronze" } },
			Title = "Village Keeper",
			Showcase = "BellWatch",
		},
		AncientRuins = {
			Lanterns = { { Level = 3, Id = "Glyph" }, { Level = 5, Id = "Moonstone" }, { Level = 7, Id = "Arcane" } },
			Title = "Ruins Seer",
			Showcase = "StarCircle",
		},
	},
}

-- Lift the Curse (CurseService, shrines in WildLayout.CursedShrines): hold HoldSeconds within Range
-- of a Cursed Shrine to cleanse it, once per player. Each pays CEMinutes of income (at least
-- MinCE), one random potion and its Lore page. Every cleansed shrine thins its zone's fog (up to
-- FogLift) and warms it toward WarmTint; all of a zone's shrines purify it: a title, a lantern and
-- PurifiedBonus x bonus rolls there (inside Hunt.MaxBonusMultiplier). Cleansed shrines are fast
-- travel spots.
Config.Curse = {
	HoldSeconds = 10,
	Range = 12,
	-- Dec 14 (Denis): 8 -> 4 after a 130M shrine in a playtest, then back to 8 the same day: "they're
	-- only 15 in the game they aren't that broken enough".
	CEMinutes = 8,
	MinCE = 5000,
	Potions = { "LuckPotion", "HastePotion", "FortunePotion" },
	FogLift = 0.15,
	WarmTint = { 255, 232, 205 },
	PurifiedBonus = 1.1,
	Zones = {
		HauntedForest = { Title = "Forest Purifier", Lantern = "ForestHeart" },
		AbandonedVillage = { Title = "Village Purifier", Lantern = "VillageHeart" },
		AncientRuins = { Title = "Ruins Purifier", Lantern = "RuinsHeart" },
	},
	Lore = {
		Forest1 = "The first charm was tied by a woodcutter who heard his name called from the trees. He never cut wood again.",
		Forest2 = "Moss grows over the old seal in a perfect circle. Something underneath does not like the light.",
		Forest3 = "The monks counted the trees each spring. Every year there was one more than they had planted.",
		Forest4 = "A child's straw sandal hangs inside this shrine. No one remembers whose it was.",
		Forest5 = "At the heart of the forest the spirits were bound in chains of prayer. You have loosened the last of them.",
		Village1 = "The village bell rang on its own the night the well was sealed. It still rings in the villagers' dreams.",
		Village2 = "Doors were painted red to keep the hungry ones out. The paint is still wet.",
		Village3 = "The headman's ledger lists every family. The last page lists them again, in a different hand.",
		Village4 = "Lanterns were left burning for the ones who never came home. Some of them did.",
		Village5 = "The curse began at the autumn festival. The masks were never taken off.",
		Ruins1 = "These stones were old before the first temple was built on them.",
		Ruins2 = "The glyphs repeat one word over and over. Scholars disagree whether it is a name or a warning.",
		Ruins3 = "Star charts carved here show a sky with one more moon.",
		Ruins4 = "The guardians were not built to keep people out.",
		Ruins5 = "Beneath the last seal the oldest relic waits. It has been listening the whole time.",
	} :: { [string]: string },
}

-- Daily bounties (Bounties module, BountyService). Every UTC day each player gets one Easy, one
-- Medium and one Hard bounty from Pool, and every week (from Monday) one Weekly; the pick is fixed
-- by (UserId, day). One free reroll a day. Rewards by difficulty: CEMinutes of income (at least
-- MinCE), Potion = one random potion, Potions = these items, Rolls = extra discoveries. Claiming
-- all three dailies on consecutive days builds a streak; Chests pay out on those streak days and
-- the streak starts over after the last one.
-- Pool entries count Event ("Captured", "ShrineCleansed", "OfferingOpened", "LostOneCaught") up
-- to Goal when Filter matches: Area, MinBand ("Edge" < "Deep" < "Heart"), MinStreak, Struck,
-- Event (a zone event id, or "Any").
Config.Bounties = {
	MinCE = 2000,
	Potions = { "LuckPotion", "HastePotion", "FortunePotion" },
	-- Dec 5 (Denis: "40M from one bounty, upgraded everything"): CE cut to about a third (was 3 /
	-- 6 / 12 / 40 minutes of income, chests 15 / 25 / 45); potions and rolls stay the exciting part.
	-- Dec 6 economy step 2: halved again (was 1 / 2 / 4 / 12, chests 5 / 8 / 15).
	Rewards = {
		Easy = { CEMinutes = 0.5 },
		Medium = { CEMinutes = 1, Potion = true },
		Hard = { CEMinutes = 2, Rolls = 15 },
		-- Dec 31 (Denis: "add some slips"): the weekly one and the day-7 chest give a Fortune Slip. Rare
		-- here is Epic / Legendary / Mythic once you have Rebirthed (SlipFloors); a Legendary one before
		-- that took hunters to Rebirth 6 about 25 minutes sooner in the simulation.
		Weekly = { CEMinutes = 6, Potions = { LuckPotion = 1, HastePotion = 1, FortunePotion = 1 }, Slip = "Rare" },
	},
	Chests = {
		{ Day = 3, CEMinutes = 2.5, Potions = { LuckPotion = 1 } },
		{ Day = 5, CEMinutes = 4, Potions = { LuckPotion = 1, FortunePotion = 1 } },
		{ Day = 7, CEMinutes = 7.5, Potions = { LuckPotion = 2, HastePotion = 1, FortunePotion = 1 }, Slip = "Epic" },
	},
	-- stylua: ignore
	Pool = {
		{ Id = "Capture5", Difficulty = "Easy", Text = "Capture 5 spirits", Event = "Captured", Goal = 5 },
		-- Sealing bounties (every discovery counts, AFK included).
		{ Id = "Seal100", Difficulty = "Easy", Text = "Seal 100 relics", Event = "Sealed", Goal = 100 },
		{ Id = "SealRare5", Difficulty = "Easy", Text = "Seal 5 Rare or rarer relics", Event = "Sealed", Goal = 5, Filter = { MinTier = "Rare" } },
		{ Id = "Seal400", Difficulty = "Medium", Text = "Seal 400 relics", Event = "Sealed", Goal = 400 },
		{ Id = "SealEpic1", Difficulty = "Medium", Text = "Seal an Epic or rarer relic", Event = "Sealed", Goal = 1, Filter = { MinTier = "Epic" } },
		{ Id = "SealHuge1", Difficulty = "Hard", Text = "Seal a Huge relic", Event = "Sealed", Goal = 1, Filter = { MinSize = "Huge" } },
		{ Id = "SealEpic3", Difficulty = "Hard", Text = "Seal 3 Epic or rarer relics", Event = "Sealed", Goal = 3, Filter = { MinTier = "Epic" } },
		{ Id = "Seal10000", Difficulty = "Weekly", Text = "Seal 10,000 relics", Event = "Sealed", Goal = 10000 },
		{ Id = "SealHuge5", Difficulty = "Weekly", Text = "Seal 5 Huge relics", Event = "Sealed", Goal = 5, Filter = { MinSize = "Huge" } },
		{ Id = "Forest4", Difficulty = "Easy", Text = "Capture 4 spirits in the Haunted Forest", Event = "Captured", Goal = 4, Filter = { Area = "HauntedForest" } },
		{ Id = "Village4", Difficulty = "Easy", Text = "Capture 4 spirits in the Abandoned Village", Event = "Captured", Goal = 4, Filter = { Area = "AbandonedVillage" } },
		{ Id = "Ruins4", Difficulty = "Easy", Text = "Capture 4 spirits in the Ancient Ruins", Event = "Captured", Goal = 4, Filter = { Area = "AncientRuins" } },
		{ Id = "Streak13", Difficulty = "Medium", Text = "Reach a x1.3 Hunt Streak", Event = "Captured", Goal = 1, Filter = { MinStreak = 1.3 } },
		{ Id = "Deep6", Difficulty = "Medium", Text = "Capture 6 blue or red spirits", Event = "Captured", Goal = 6, Filter = { MinBand = "Deep" } },
		{ Id = "Struck1", Difficulty = "Medium", Text = "Capture a lightning-struck spirit", Event = "Captured", Goal = 1, Filter = { Struck = true } },
		{ Id = "Offering1", Difficulty = "Medium", Text = "Find and open a lost offering box", Event = "OfferingOpened", Goal = 1 },
		{ Id = "Streak15", Difficulty = "Medium", Text = "Reach a x1.5 Hunt Streak", Event = "Captured", Goal = 1, Filter = { MinStreak = 1.5 } },
		{ Id = "Capture15", Difficulty = "Medium", Text = "Capture 15 spirits", Event = "Captured", Goal = 15 },
		{ Id = "Heart8", Difficulty = "Hard", Text = "Capture 3 red Vengeful spirits", Event = "Captured", Goal = 3, Filter = { MinBand = "Heart" } },
		{ Id = "LostOne1", Difficulty = "Hard", Text = "Follow the Lost One to its Spirit Gift", Event = "LostOneCaught", Goal = 1 },
		{ Id = "Shrine1", Difficulty = "Hard", Text = "Cleanse a Cursed Shrine", Event = "ShrineCleansed", Goal = 1 },
		{ Id = "Event3", Difficulty = "Hard", Text = "Capture 3 spirits during a zone event", Event = "Captured", Goal = 3, Filter = { Event = "Any" } },
		{ Id = "Streak2", Difficulty = "Hard", Text = "Reach the x2 Hunt Streak", Event = "Captured", Goal = 1, Filter = { MinStreak = 2 } },
		{ Id = "Capture100", Difficulty = "Weekly", Text = "Capture 100 spirits", Event = "Captured", Goal = 100 },
		{ Id = "Struck5", Difficulty = "Weekly", Text = "Capture 5 lightning-struck spirits", Event = "Captured", Goal = 5, Filter = { Struck = true } },
		{ Id = "Offering3", Difficulty = "Weekly", Text = "Open 3 lost offering boxes", Event = "OfferingOpened", Goal = 3 },
		{ Id = "BloodMoon10", Difficulty = "Weekly", Text = "Capture 10 spirits during a Blood Moon", Event = "Captured", Goal = 10, Filter = { Event = "BloodMoon" } },
		{ Id = "LostOne3", Difficulty = "Weekly", Text = "Follow the Lost One to its gift 3 times", Event = "LostOneCaught", Goal = 3 },
	},
	-- One short "how" line under a bounty in the menu (BountyPanel), for goals the game has not
	-- explained by the time they show up. Keyed by Event, or by a Filter key (checked first).
	Hints = {
		OfferingOpened = "Boxes hide in the wild: follow the chime, then walk up and open it.",
		LostOneCaught = "A pale Watcher appears in the wild: walk after it until it leaves a gift. Don't pulse at it!",
		ShrineCleansed = "Cursed Shrines sit in the wild under dark chains: hold the prompt to cleanse one.",
		MinStreak = "Each capture raises your Hunt Streak. Keep capturing: 90 s without one resets it.",
		Struck = "Lightning strikes in the wild: capture a spirit near the strike before it fades.",
		MinBand = "Spirits turn blue in The Deep and red in the Heart of the Wild, farther from town.",
		Event = "Zone events show at the bottom right of the screen while they run.",
		MinSize = "Huge relics are rare rolls: more Luck helps.",
	},
}

-- Spirit lantern colours (SpiritLantern; chosen at the hub's Spirit Wardrobe). Unlocked by zone mastery, purifying
-- a zone or Sacred Offerings; Default is everyone's.
Config.Lanterns = {
	Default = "Spirit",
	List = {
		{ Id = "Spirit", Name = "Spirit Blue", Color = { 170, 225, 255 } },
		{ Id = "Moss", Name = "Moss", Color = { 150, 255, 170 } },
		{ Id = "Firefly", Name = "Firefly", Color = { 205, 255, 120 } },
		{ Id = "Willow", Name = "Willow", Color = { 120, 255, 210 } },
		{ Id = "ForestHeart", Name = "Forest Heart", Color = { 80, 255, 140 } },
		{ Id = "Ember", Name = "Ember", Color = { 255, 150, 70 } },
		{ Id = "Chochin", Name = "Chochin Red", Color = { 255, 110, 80 } },
		{ Id = "Bronze", Name = "Bell Bronze", Color = { 230, 180, 110 } },
		{ Id = "VillageHeart", Name = "Village Heart", Color = { 255, 70, 60 } },
		{ Id = "Glyph", Name = "Glyph", Color = { 140, 200, 255 } },
		{ Id = "Moonstone", Name = "Moonstone", Color = { 205, 215, 255 } },
		{ Id = "Arcane", Name = "Arcane", Color = { 170, 130, 255 } },
		{ Id = "RuinsHeart", Name = "Ruins Heart", Color = { 120, 90, 255 } },
		{ Id = "Sakura", Name = "Sakura", Color = { 255, 170, 210 } },
		{ Id = "GoldLeaf", Name = "Gold Leaf", Color = { 255, 215, 110 } },
		{ Id = "Void", Name = "Void", Color = { 130, 90, 170 } },
		-- Starter Pack only (Config.Shop.Starter), the palette's spirit violet #BE96F0.
		{ Id = "Moonlit", Name = "Moonlit", Color = { 190, 150, 240 } },
		-- The 120-minute playtime gift (Config.PlaytimeGifts): a pale starlight gold.
		{ Id = "Starlight", Name = "Starlight", Color = { 255, 236, 180 } },
		-- The LAUNCH code only (Config.Codes, Dec 13): festival-firework pink.
		{ Id = "Hanabi", Name = "Hanabi", Color = { 255, 120, 200 } },
		-- Feats (Config.Feats, Dec 10).
		{ Id = "Ofuda", Name = "Ofuda Paper", Color = { 255, 244, 225 } },
		{ Id = "Soulfire", Name = "Soulfire", Color = { 120, 240, 255 } },
		{ Id = "Phoenix", Name = "Phoenix", Color = { 255, 120, 90 } },
		{ Id = "GiantGold", Name = "Giant's Gold", Color = { 255, 190, 60 } },
		{ Id = "Colossus", Name = "Colossus", Color = { 255, 80, 150 } },
		{ Id = "Abyss", Name = "Abyss", Color = { 90, 110, 255 } },
		-- Collection goal tracks (Config.CollectionGoals Final, Dec 15): finish the Ethereals or the
		-- Celestials track.
		{ Id = "Ether", Name = "Ether", Color = { 150, 255, 235 } },
		{ Id = "Starfall", Name = "Starfall", Color = { 120, 190, 255 } },
	},
}

-- Feats (Dec 10): titles and lantern colours for things players do anyway, on top of mastery,
-- purifying, the Codex and gifts. Cosmetic only. Stat is one of Feats.stats (shared/Feats):
--   Scans      charms rolled (TotalScans)       Captures   spirits bound (TotalCaptures)
--   Rebirths   Rebirths done                     LifetimeCE Cursed Energy ever earned
--   Huge       different relics found Huge       Titanic    different relics found Titanic
--   Mutations  different mutations found (the five that roll)   Abyssal  relics found Abyssal
-- Text is the "how to earn" line ({Need} becomes the number); each feat gives a Title and/or a
-- Lantern. Order is the Wardrobe order.
-- Dec 14 (Denis: "all titles are the same, maybe reduce quantity"): the easy title feats (1K and
-- 10K rolls, 50 binds, Rebirth 1 and 5, a first Huge, 1B CE) were cut; what is left is a real chase
-- and each title has its own look (TitleStyle).
Config.Feats = {
	{ Id = "Scans50k", Stat = "Scans", Need = 50000, Text = "Roll {Need} charms", Title = "Endless Ofuda", Lantern = "Ofuda" },
	{ Id = "Captures250", Stat = "Captures", Need = 250, Text = "Bind {Need} wild spirits", Lantern = "Soulfire" },
	{ Id = "Captures1k", Stat = "Captures", Need = 1000, Text = "Bind {Need} wild spirits", Title = "Exorcist" },
	{ Id = "Rebirth3", Stat = "Rebirths", Need = 3, Text = "Reach Rebirth {Need}", Lantern = "Phoenix" },
	{ Id = "Rebirth10", Stat = "Rebirths", Need = 10, Text = "Reach Rebirth {Need}", Title = "Eternal Pilgrim" },
	{ Id = "Huge10", Stat = "Huge", Need = 10, Text = "Find {Need} different relics Huge", Lantern = "GiantGold" },
	{ Id = "Titanic1", Stat = "Titanic", Need = 1, Text = "Find a Titanic relic", Title = "Titan Slayer", Lantern = "Colossus" },
	{ Id = "Abyssal1", Stat = "Abyssal", Need = 1, Text = "Find an Abyssal relic", Title = "Abyss Walker", Lantern = "Abyss" },
	{ Id = "Mutations5", Stat = "Mutations", Need = 5, Text = "Find all {Need} mutations", Title = "Mutation Sage" },
	{ Id = "CE1T", Stat = "LifetimeCE", Need = 1e12, Text = "Earn {Need} Cursed Energy", Title = "Spirit Magnate" },
}

-- Lantern and title perks (Dec 15, Denis approved docs/COSMETIC_PERKS_PROPOSAL.md: "add the lantern
-- and title perks"). Each lantern and title gives one small perk; you wear one of each. Kinds:
--   Luck    +Percent luck on every roll           Income  +Percent CE from pedestals
--   Haste   +Percent roll speed                   Spawns  wild spirits come back Percent faster
--   Bind    Percent shorter bind hold
-- Sizes follow how hard the item is: 3 easy, 5 mid, 8 hard, 10-12 hardest. Paid items get 5 at
-- most (tests/specs/cosmetic_perks_spec). The lantern and title of one kind add together and apply
-- once (shared/CosmeticPerks). Not listed = no perk (the default lantern, Codex titles, Tester: Denis
-- Dec 15 "not yet").
Config.CosmeticPerks = {
	MaxPercent = 12,
	PaidMaxPercent = 5,
	Lanterns = {
		Moss = { Kind = "Spawns", Percent = 3 },
		Firefly = { Kind = "Bind", Percent = 5 },
		Willow = { Kind = "Spawns", Percent = 8 },
		ForestHeart = { Kind = "Spawns", Percent = 12 },
		Ember = { Kind = "Bind", Percent = 3 },
		Chochin = { Kind = "Spawns", Percent = 5 },
		Bronze = { Kind = "Bind", Percent = 8 },
		VillageHeart = { Kind = "Bind", Percent = 12 },
		Glyph = { Kind = "Luck", Percent = 3 },
		Moonstone = { Kind = "Luck", Percent = 5 },
		Arcane = { Kind = "Luck", Percent = 8 },
		RuinsHeart = { Kind = "Luck", Percent = 12 },
		Sakura = { Kind = "Haste", Percent = 5 },
		GoldLeaf = { Kind = "Income", Percent = 8 },
		Void = { Kind = "Luck", Percent = 8 },
		Moonlit = { Kind = "Haste", Percent = 5, Paid = true },
		Starlight = { Kind = "Income", Percent = 3 },
		Hanabi = { Kind = "Luck", Percent = 3 },
		Ofuda = { Kind = "Haste", Percent = 8 },
		Soulfire = { Kind = "Spawns", Percent = 5 },
		Phoenix = { Kind = "Income", Percent = 5 },
		GiantGold = { Kind = "Income", Percent = 8 },
		Colossus = { Kind = "Luck", Percent = 8 },
		Abyss = { Kind = "Luck", Percent = 12 },
		-- Dec 15 collection goal track ends (GPT 6.3: hunting perks only, no luck/income/haste).
		Ether = { Kind = "Bind", Percent = 8 },
		Starfall = { Kind = "Spawns", Percent = 8 },
	},
	Titles = {
		["Night Owl"] = { Kind = "Income", Percent = 3 },
		["Day One"] = { Kind = "Luck", Percent = 3 },
		["Early Spirit"] = { Kind = "Luck", Percent = 3 },
		["Shrine Keeper"] = { Kind = "Income", Percent = 5, Paid = true },
		["Forest Warden"] = { Kind = "Spawns", Percent = 8 },
		["Village Keeper"] = { Kind = "Bind", Percent = 8 },
		["Ruins Seer"] = { Kind = "Luck", Percent = 8 },
		["Forest Purifier"] = { Kind = "Spawns", Percent = 10 },
		["Village Purifier"] = { Kind = "Bind", Percent = 10 },
		["Ruins Purifier"] = { Kind = "Luck", Percent = 10 },
		["Endless Ofuda"] = { Kind = "Haste", Percent = 10 },
		["Exorcist"] = { Kind = "Bind", Percent = 10 },
		["Eternal Pilgrim"] = { Kind = "Luck", Percent = 10 },
		["Titan Slayer"] = { Kind = "Income", Percent = 10 },
		["Mutation Sage"] = { Kind = "Luck", Percent = 10 },
		["Abyss Walker"] = { Kind = "Luck", Percent = 12 },
		["Spirit Magnate"] = { Kind = "Income", Percent = 12 },
		-- Dec 15 collection goal track ends. The other four (Titan Keeper, Mythbound, Colossal Seer,
		-- Star Twister) and Sevenfold Seal are prestige titles: no perk, their own look (TitleStyle).
		["Giant Collector"] = { Kind = "Spawns", Percent = 8 },
		["Mutation Collector"] = { Kind = "Bind", Percent = 8 },
	},
}

-- Wardrobe sets (Dec 15, Denis: "filter them by sets so it's easy to re-equip sets, but you'd have to
-- unlock the full set to be able to equip it as a set"): a lantern and a title that belong
-- together. The Sets tab wears both with one tap once both are yours. No extra bonus: a set is the
-- two perks it is made of. Order is the Wardrobe order (hunting, then luck, money, speed, gifts).
Config.CosmeticSets = {
	{ Id = "ForestPurifier", Name = "Forest Purifier", Lantern = "ForestHeart", Title = "Forest Purifier" },
	{ Id = "VillagePurifier", Name = "Village Purifier", Lantern = "VillageHeart", Title = "Village Purifier" },
	{ Id = "ForestWarden", Name = "Forest Warden", Lantern = "Willow", Title = "Forest Warden" },
	{ Id = "VillageKeeper", Name = "Village Keeper", Lantern = "Bronze", Title = "Village Keeper" },
	{ Id = "Exorcist", Name = "Exorcist", Lantern = "Soulfire", Title = "Exorcist" },
	{ Id = "Abyss", Name = "Abyss", Lantern = "Abyss", Title = "Abyss Walker" },
	{ Id = "RuinsPurifier", Name = "Ruins Purifier", Lantern = "RuinsHeart", Title = "Ruins Purifier" },
	{ Id = "RuinsSeer", Name = "Ruins Seer", Lantern = "Arcane", Title = "Ruins Seer" },
	{ Id = "VoidSage", Name = "Void Sage", Lantern = "Void", Title = "Mutation Sage" },
	{ Id = "Pilgrim", Name = "Pilgrim", Lantern = "Phoenix", Title = "Eternal Pilgrim" },
	{ Id = "Titan", Name = "Titan", Lantern = "Colossus", Title = "Titan Slayer" },
	{ Id = "Magnate", Name = "Magnate", Lantern = "GoldLeaf", Title = "Spirit Magnate" },
	{ Id = "EndlessOfuda", Name = "Endless Ofuda", Lantern = "Ofuda", Title = "Endless Ofuda" },
	-- The Starter Pack's lantern and title (Dec 15, Denis: "just a set call it starter set").
	{ Id = "ShrineKeeper", Name = "Starter Set", Lantern = "Moonlit", Title = "Shrine Keeper" },
	{ Id = "NightOwl", Name = "Night Owl", Lantern = "Starlight", Title = "Night Owl" },
	{ Id = "DayOne", Name = "Day One", Lantern = "Hanabi", Title = "Day One" },
}

-- Zone events (ZoneEventService): every Every[1]..Every[2] seconds one area gets an event for
-- Duration seconds (Warning is kept internally, never shown). The area is only where it shows (beam,
-- Overlay, Particles); since Dec 8 the buff counts for every player anywhere: Luck multiplies
-- everyone's luck (all running events together, capped by Config.Luck.MaxEvent), Bonus multiplies
-- bonus rolls (inside Config.Hunt.MaxBonusMultiplier), Mutation multiplies the mutation chance (once
-- unlocked). Overlay recolours that area's ambience; Particles use the Config.Ambience particle
-- format; StrikeEvery replaces the lightning interval in the whole wild (Config.WildFinds.Strike).
Config.ZoneEvents = {
	FirstAfter = 240,
	Every = { 900, 1200 },
	Duration = 300,
	Warning = 60,
	Events = {
		{
			Id = "BloodMoon",
			Name = "Blood Moon",
			Area = "AbandonedVillage",
			Effect = "Luck x1.5",
			Luck = 1.5,
			Bonus = 1,
			Mutation = 1,
			Color = { 255, 50, 60 },
			Overlay = { Color = { 90, 20, 24 }, Decay = { 60, 8, 10 }, Tint = { 255, 200, 200 }, Density = 0.72 },
			Particles = {
				{ Name = "BloodAsh", Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = { 255, 70, 60 }, Rate = 18, Size = 0.3, Lifetime = 6, Speed = 0.8, LightEmission = 1, Drift = { 0, 0.4, 0 } },
			},
		},
		{
			Id = "SpiritStorm",
			Name = "Spirit Storm",
			Area = "HauntedForest",
			-- Dec 15 (Denis): say it is the hunt that pays double, not the AFK rolls.
			-- "up to 20": BonusCap (GPT rev22: late hunters on 12 do not get 24).
			Effect = "x2 rolls per capture (up to 20)",
			Luck = 1,
			Bonus = 2,
			-- Dec 14 (Denis: raise the cap, sized with GPT 6.2): captures may give up to this many bonus
			-- rolls while it runs (Config.Spirits.MaxBonusRolls otherwise), so the storm still
			-- helps late hunters who already hit 12 (late average ~11.5 -> ~17 per capture).
			BonusCap = 20,
			Mutation = 1,
			-- Violet (#BE96F0, the palette's glow colour); it was sky blue, off-palette (Dec 5).
			Color = { 190, 150, 240 },
			Overlay = { Color = { 40, 32, 60 }, Decay = { 22, 16, 40 }, Tint = { 228, 216, 250 }, Density = 0.82 },
			StrikeEvery = { 15, 30 },
			Particles = {
				{ Name = "StormRain", Texture = "rbxasset://textures/particles/smoke_main.dds", Color = { 200, 190, 232 }, Rate = 700, Size = 0.1, Lifetime = 0.45, Speed = 70, LightEmission = 0.5, Transparency = 0.4, Fall = true, Squash = 3 },
			},
		},
		{
			Id = "StarFall",
			Name = "Star Fall",
			Area = "AncientRuins",
			Effect = "Mutation chance x2",
			Luck = 1,
			Bonus = 1,
			Mutation = 2,
			Color = { 190, 160, 255 },
			Overlay = { Color = { 52, 44, 92 }, Decay = { 40, 30, 90 }, Tint = { 225, 215, 255 }, Density = 0.66 },
			Particles = {
				{ Name = "Stars", Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = { 220, 200, 255 }, Rate = 40, Size = 0.5, Lifetime = 1.6, Speed = 30, LightEmission = 1, Transparency = 0.1, Fall = true, Squash = 2 },
			},
		},
	},
}

-- Paid random items policy (Dec 15, Denis: "grey out for restricted and add details too"). Roblox
-- counts luck boosts sold for Robux as paid random items, so every shop item below that changes what
-- a roll gives: its card has a Details button (the odds of each rarity as percentages, now and with
-- it; LuckOdds + OddsPopup), and players whose region restricts paid random items
-- (PolicyService ArePaidRandomItemsRestricted, the PaidRandomRestricted attribute) see it greyed out
-- and the server refuses the prompt (ShopService RequestPurchase). Kind: Luck (Source = the
-- MultiplierService luck source it raises, Factor = by how much), Mutation (Factor on the mutation
-- chance), Rolls (more rolls, the odds of each roll unchanged). Potions = Luck Potions inside (the
-- boost starts when one is drunk, not on purchase).
local function eventField(id: string, field: string): number
	for _, event in Config.ZoneEvents.Events do
		if event.Id == id then
			return (event :: any)[field]
		end
	end
	error(`Config.PaidRandom: no zone event {id}`)
end
Config.PaidRandom = {
	RestrictedText = "Not in your region",
	Items = {
		DoubleLuck = { Kind = "Luck", Source = "Pass", Factor = Config.Shop.DoubleLuckFactor, Text = "x2 Luck on every roll, forever." },
		StarterPack = { Kind = "Luck", Source = "Potion", Factor = 2, Potions = 3, Text = "Has 3 Luck Potions: each is x2 Luck for 10 minutes once you drink it." },
		PotionBundle = { Kind = "Luck", Source = "Potion", Factor = 2, Potions = 3, Text = "Has 3 Luck Potions: each is x2 Luck for 10 minutes once you drink it." },
		-- Not on the shelf since Dec 29; still granted (late receipts, the testers' code).
		LuckPotion = { Kind = "Luck", Source = "Potion", Factor = 2, Potions = 1, Text = "x2 Luck for 10 minutes once you drink it." },
		ServerLuck = { Kind = "Luck", Source = "ServerLuck", Factor = Config.Shop.ServerLuckFactor, Text = "x2 Luck for everyone in this server for 15 minutes." },
		EventBloodMoon = { Kind = "Luck", Source = "Event", Event = "BloodMoon", Factor = eventField("BloodMoon", "Luck"), Text = "Blood Moon: Luck x1.5 for everyone for 5 minutes." },
		EventStarFall = { Kind = "Mutation", Event = "StarFall", Factor = eventField("StarFall", "Mutation"), Text = "Star Fall: mutation chance x2 for everyone for 5 minutes." },
		EventSpiritStorm = { Kind = "Rolls", Event = "SpiritStorm", Text = "Spirit Storm: x2 rolls per capture (up to 20) for 5 minutes. Each roll keeps the odds below." },
		FasterSeal = { Kind = "Rolls", Text = "33% more rolls, forever. Each roll keeps the odds below." },
	},
}

-- World layout (GDD 4.1, Slice 11): a shrine town in the center (hub plaza + plot ring) inside one
-- continuous wild ring. The ring is split by angle into the Areas below; within BlendDegrees of a
-- border the two neighbours mix (props, terrain and ambience). No walls between areas.
-- Landmarks live in WildLayout; signal spawn points are a generated grid (WorldLayout, Lune-tested).
Config.World = {
	-- Wild ring, in studs from the map center (the middle of Shrine Street, not the hub).
	-- Past the street's far plot corners. Keep a small gap before the wild / signposts.
	-- 2026-11-08 Shrine Street: the whole ring moved out 60 studs (bands, stream, landmarks too).
	WildInner = 300,
	WildOuter = 680,
	-- Terrain relief is sampled this many studs further in (WildTerrain), so the moved ring keeps
	-- the ground it was tuned with.
	ReliefShift = 60,
	BlendDegrees = 25,
	-- Signal spawn grid: spacing, distance kept from the ring edges and from landmark footprints.
	SpawnSpacing = 20,
	SpawnEdgeMargin = 12,
	SpawnClearance = 5,
	-- A water stream circles through all three areas (bridges in WildLayout).
	StreamRadius = 465,
	StreamWidth = 12,
	-- The server warns at startup when the built map has more parts than this.
	PartBudget = 12000,
	-- Default Roblox walk speed (studs/s), used by the travel-time tests.
	WalkSpeed = 16,
	-- Every plot must reach the street's wild gate within this many seconds of walking (out of
	-- the plot at WalkSpeed, then down the street at the Spirit Lane speed).
	MaxTravelSeconds = 20,
	-- From the hub plaza's front edge to the street's wild gate, on the Spirit Lane.
	MaxHubTravelSeconds = 20,
}

-- AngleDegrees: the middle of each area's slice of the ring, and where its path runs out of town.
-- Shrine Street runs out of town along the Haunted Forest angle; the other two areas are reached
-- by paths from the hub plaza (Config.Plots.Street).
Config.Areas = {
	{ Id = "HauntedForest", Name = "Haunted Forest", AngleDegrees = 22.5, Seed = 7 },
	{ Id = "AbandonedVillage", Name = "Abandoned Village", AngleDegrees = 157.5, Seed = 11 },
	{ Id = "AncientRuins", Name = "Ancient Ruins", AngleDegrees = 292.5, Seed = 13 },
}

-- Client ambience per area (Slice 11), blended by WorldLayout.areaAt weights and faded in over
-- TownFadeStuds when leaving the town. Atmosphere/Tint apply on top of the server's Lighting.
-- Particles follow the camera (Rate per second at full weight; Low effects turns them off).
-- SoundId: a looping ambient track ("rbxassetid://..."); empty = no sound for that area yet.
-- Distant: Config.Sounds names played now and then somewhere out in the fog (WildSounds).
-- Fall particles (rain) drop straight down as streaks (Squash stretches them).
-- Colors are {r, g, b} 0-255 and Drift is {x, y, z} studs/s^2 (plain numbers so Lune can load Config).
-- Low particles (mist, ash, dust) hug the ground instead of filling the camera box.
-- Lighting: the wild is a moonlit night in coloured fog; the town keeps MapBuilder's dusk. Exposure
-- is Lighting.ExposureCompensation.
-- Readable-world pass (2026-11-09, review priority 3): the wild used to be Brightness 0.15, a
-- near-black ambient, exposure -0.6 and thick dark fog (92% of a wild screenshot near black, a black
-- screen on a phone). Now it is moonlight bright enough to see the ground, trees and paths, with the
-- spookiness carried by coloured fog, the tint and the sounds instead of darkness. ClockTime matches
-- the town (0): with 21 the town-to-wild blend swept through noon.
local FIREFLY = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local EMBER = "rbxasset://textures/particles/fire_main.dds"
-- Dec 10 (Denis picked the middle way): a small lift so leaves and far trees show their shape,
-- the darkness kept; local lights (landmarks, bridges) still carry the focus.
local WILD_LIGHT = {
	ClockTime = 0,
	Brightness = 1.25,
	Ambient = { 78, 84, 118 },
	OutdoorAmbient = { 104, 110, 146 },
	Exposure = 0.15,
}
Config.Ambience = {
	TownFadeStuds = 20,
	-- Fraction of the gap to the target closed per second (higher = snappier transitions).
	BlendSpeed = 1.5,
	ParticleBox = { 90, 24, 90 },
	-- Ambience loops sit under the music (Config.Music.Volume): both lowered so they blend.
	SoundVolume = 0.22,
	-- Lightning flashes (timing: Config.WildFinds.Strike): brightness, the sky/ambient colour of
	-- the flash and how far it thins the fog.
	Lightning = { Brightness = 2.6, Ambient = { 140, 150, 200 }, Density = 0.45 },
	-- Ground mist pooling in pits and ravines near you (LowMist): spots lower than Depth.
	LowMist = { Depth = -2.5, Range = 90, Step = 12, Max = 14 },
	-- Random distant sounds in the wild (WildSounds): one every Every[1]..Every[2] seconds,
	-- Distance studs away, picked from the area's Distant list.
	DistantSounds = { Every = { 18, 40 }, Distance = { 40, 90 } },
	-- A spirit pulse lifts the wild fog toward these values, then it rolls back in (kept clearly
	-- brighter than the wild's own light so a pulse still visibly opens the view).
	Reveal = { Density = 0.22, Brightness = 1.9, Exposure = 0.45, RiseSeconds = 0.2, Seconds = 2.6 },
	-- The spirit lantern every character carries in the wild (SpiritLantern). No shadows: the light
	-- sits inside the character, so its own body threw a dark blob on the ground around the feet.
	Lantern = { Range = 26, Brightness = 1.8, Color = { 170, 225, 255 }, Shadows = false },
	-- Phones and tablets (Settings.IsTouchDevice) get this much extra exposure everywhere: a small
	-- screen at low brightness in daylight loses the dark half of the picture first.
	TouchExposure = 0.25,
	-- The veil (WildVeil): rings of darkness just past the town edge, seen only from the town side,
	-- so the wild is a wall of dark mist from outside. Each layer sits Offset studs past WildInner; SolidUntil is
	-- the share of Height that is fully dark before it fades up into the sky. Mist: dark smoke
	-- rolling along the edge. Everything fades away as you step into the wild.
	Veil = {
		Segments = 72,
		Height = 150,
		SolidUntil = 0.6,
		-- A deep violet like the fog rather than black, so the town's edge reads as mist, not a hole.
		Color = { 30, 24, 50 },
		Layers = {
			{ Offset = 3, Opacity = 0.5 },
			{ Offset = 12, Opacity = 0.8 },
			{ Offset = 24, Opacity = 1 },
		},
		Mist = { Offset = 8, Emitters = 48, Rate = 1.5, Size = 28, Color = { 44, 36, 70 } },
		-- The dark lid over the wild (seen when zoomed out above the rings) reaches this far past
		-- the wild's outer edge.
		LidBeyond = 80,
	},
	-- The town shares the wild's night so the shrines read as the same cursed world, but it is the
	-- lit part of it: thinner violet fog and a brighter moonlit ambient so floors and relics read on
	-- a phone at low brightness (lighting pass 2026-11-08). Relics also get their pedestal key/rim
	-- lights and a small uplight (PedestalVisuals). The fill comes from this ambient, not from big
	-- lights: overlapping large PointLights make Roblox drop lights in blocky patches.
	Town = {
		-- Lighter violet sky/fog colours (2026-11-09) so the sky over the street is a night sky, not black.
		Atmosphere = { Density = 0.3, Offset = 0.15, Haze = 1.4, Color = { 100, 80, 140 }, Decay = { 60, 42, 92 } },
		Lighting = {
			ClockTime = 0,
			Brightness = 1.8,
			Ambient = { 118, 102, 160 },
			OutdoorAmbient = { 132, 114, 178 },
			Exposure = 0.2,
		},
		Tint = { 242, 234, 255 },
		Saturation = 0.05,
		Particles = {
			{ Name = "Motes", Texture = FIREFLY, Color = { 190, 150, 255 }, Rate = 6, Size = 0.3, Lifetime = 6, Speed = 0.5, LightEmission = 1, Drift = { 0, 0.3, 0 } },
			{ Name = "Mist", Texture = SMOKE, Color = { 150, 140, 185 }, Rate = 2, Size = 9, Lifetime = 10, Speed = 0.4, LightEmission = 0, Transparency = 0.88, Low = true },
		},
		-- Crickets at night under the town music (both turned down so they blend), and wind chimes
		-- now and then (WildSounds).
		SoundId = "rbxassetid://9112764573",
		Distant = { "WindChimes" },
	},
	-- Dec 11 (Denis: "make it so we cant see the end of the map"): the wild areas' fog is thicker
	-- (Density ~0.5 -> 0.6, Haze 1.6 -> 2.6) and Offset 0 so the horizon melts into it.
	Areas = {
		HauntedForest = {
			Atmosphere = { Density = 0.62, Offset = 0, Haze = 2.6, Color = { 78, 112, 118 }, Decay = { 44, 70, 80 } },
			Lighting = WILD_LIGHT,
			Tint = { 225, 255, 238 },
			Saturation = -0.05,
			Particles = {
				{ Name = "Fireflies", Texture = FIREFLY, Color = { 205, 255, 140 }, Rate = 14, Size = 0.35, Lifetime = 6, Speed = 0.6, LightEmission = 1, Drift = { 0, 0.2, 0 } },
				{ Name = "Mist", Texture = SMOKE, Color = { 190, 215, 205 }, Rate = 3, Size = 9, Lifetime = 10, Speed = 0.4, LightEmission = 0, Transparency = 0.85, Low = true },
				{ Name = "Rain", Texture = SMOKE, Color = { 170, 185, 200 }, Rate = 450, Size = 0.09, Lifetime = 0.5, Speed = 55, LightEmission = 0.4, Transparency = 0.45, Fall = true, Squash = 3 },
			},
			SoundId = "rbxassetid://82469083481448",
			Distant = { "DistantWhisper", "BranchSnap", "DistantHowl" },
		},
		AbandonedVillage = {
			Atmosphere = { Density = 0.62, Offset = 0, Haze = 2.6, Color = { 120, 92, 84 }, Decay = { 70, 46, 44 } },
			Lighting = WILD_LIGHT,
			Tint = { 255, 236, 220 },
			Saturation = -0.1,
			Particles = {
				{ Name = "Embers", Texture = EMBER, Color = { 255, 150, 70 }, Rate = 10, Size = 0.25, Lifetime = 5, Speed = 1.5, LightEmission = 1, Drift = { 0, 1.2, 0 } },
				{ Name = "Ash", Texture = SMOKE, Color = { 160, 145, 140 }, Rate = 2, Size = 7, Lifetime = 9, Speed = 0.5, LightEmission = 0, Transparency = 0.88, Low = true },
			},
			SoundId = "rbxassetid://9114574159",
			Distant = { "BellToll", "DistantWhisper", "BranchSnap" },
		},
		AncientRuins = {
			Atmosphere = { Density = 0.6, Offset = 0, Haze = 2.5, Color = { 86, 96, 140 }, Decay = { 48, 52, 92 } },
			Lighting = WILD_LIGHT,
			Tint = { 230, 236, 255 },
			Saturation = 0.05,
			Particles = {
				{ Name = "Glyphs", Texture = FIREFLY, Color = { 140, 200, 255 }, Rate = 10, Size = 0.45, Lifetime = 5, Speed = 0.8, LightEmission = 1, Drift = { 0, 0.6, 0 } },
				{ Name = "Dust", Texture = SMOKE, Color = { 200, 195, 220 }, Rate = 2, Size = 6, Lifetime = 8, Speed = 0.6, LightEmission = 0, Transparency = 0.9, Low = true },
			},
			SoundId = "rbxassetid://273398061",
			Distant = { "StoneGrind", "DistantWhisper", "DistantHowl" },
		},
	},
	-- Map lights (lanterns, fungus, runes) farther than this from the camera are switched off.
	LightRange = 120,
}

-- Sprint (client): hold Shift / press L3 / the touch button to run at Multiplier x your walk
-- speed (Swift Step included, capped at MaxSpeed). Stamina (0..1) drains over StaminaSeconds of
-- running, refills over RefillSeconds after RefillDelay; once empty you need ResumeAt to run again.
Config.Sprint = {
	Multiplier = 1.6,
	MaxSpeed = 72,
	StaminaSeconds = 6.5,
	RefillSeconds = 3.5,
	RefillDelay = 0.75,
	ResumeAt = 0.2,
}

-- Home / Hub / Wild buttons (server picks every destination).
Config.Travel = {
	CooldownSeconds = 4,
	-- "Wild" lands this far inside the ring, straight out from where you stand.
	WildDepth = 16,
	-- "Hub" lands here {x, z} in hub space (-Z points down the street), facing the obelisk (the hub
	-- spawn, on the side with no kiosk).
	HubSpot = { 0, -22 },
}

-- Plot local space: -Z faces the street (entrance side). Offsets are {x, z} in studs.
-- Shrine Street (2026-11-08, base overhaul option A): two rows of 4 plots face a lantern avenue,
-- the hub plaza at one end and the wild gate (Haunted Forest) at the other, so every trip from
-- home to the wild walks past every base. Street distances are studs along the street axis from
-- the map center (toward the gate is positive); across is positive on the odd plots' side (the
-- Abandoned Village side), even plots face them, plots 1 and 2 sit next to the hub.
Config.Plots = {
	Count = 8,
	Size = 100,
	Street = {
		AngleDegrees = 22.5,
		HalfWidth = 20,
		HubAt = -228,
		FirstPlotAt = -124,
		PlotSpacing = 108,
		-- Plot center distance from the street's center line (HalfWidth + Size / 2).
		RowOffset = 70,
		-- Stone lanterns along both curbs, this far apart, and their light.
		LanternSpacing = 27,
		LanternLight = { Range = 26, Brightness = 2.4 },
		-- Spirit Lane: on the paved street you walk Multiplier x faster and sprint costs no stamina.
		Lane = { Multiplier = 3.5 },
		-- Spirit speed pads down the middle of the street (Dec 10, Denis): run through one for a
		-- short burst of speed (Boost x your lane speed, allowed past Sprint.MaxSpeed by the same
		-- factor) with a small camera kick. Radius: the glowing ring you run through.
		Pads = { Spacing = 56, Radius = 3.4, Boost = 1.35, Seconds = 1.6, FovKick = 8 },
		-- Town paths from the hub plaza to the other wild areas: optional bends, as
		-- {along, across} street coordinates (across is positive on the odd-plot side).
		Bends = { AncientRuins = { { -200, -190 } } },
	},
	StartingPedestals = 3,
	MaxPedestals = 6,
	-- The Golden Pedestal pass slot: at the head of the reflecting pool, its collect pad on the back
	-- cross lane (PlotBuilder shortens the pool to make room).
	GoldenSlot = 7,
	GoldenOffset = { 0, 7 },
	-- Base interior (reworked 2026-11-08 evening): two lanes. A pedestal row on each side, each with
	-- its own paved lane on the inside and a reflecting pool between the lanes, joined at the front
	-- (by the gate) and the back (by the resonator steps): walk up the left lane collecting 1-3-5,
	-- cross at the back, come down the right collecting 6-4-2. Slots: 1 L-front, 2 R-front, ...
	PedestalOffsets = {
		{ -19, -26 },
		{ 19, -26 },
		{ -19, -10 },
		{ 19, -10 },
		{ -19, 6 },
		{ 19, 6 },
	},
	-- Lane center line (studs from the plot's middle); the collect pads sit on it, level with
	-- their pedestal. Lanes are LaneWidth wide; the pool fills PoolHalfWidth either side of 0.
	PadX = 11,
	PadSize = 6.4,
	LaneWidth = 8,
	PoolHalfWidth = 6,
	-- Lane z range: front connector (by the gate) to back connector (by the resonator steps).
	LaneFrontZ = -40,
	LaneBackZ = 16,
	ResonatorOffset = { 0, 28 },
	-- Front corners face the street: the Showcase (right) and the Seal Shrine with the owner's
	-- name, seal rank and the pedestal upgrades (left). Back corners: the Great Altar for Huge and
	-- Titanic relics (right) and the owner's garden (left, BaseDecor).
	ShowcaseOffset = { 32, -34 },
	SealShrineOffset = { -32, -40 },
	AltarOffset = { 31, 30 },
	GardenOffset = { -30, 30 },
	-- On the front cross lane just before the pool, so spawning never claims a pad and the camera
	-- behind you is clear of the gate's torii (2026-11-09: at -40 it started inside the beam).
	SpawnOffset = { 0, -36.5 },
}

-- Hub plaza at the near end of Shrine Street. Hub space: X across the street, -Z toward the
-- street (the temple stands at the origin). 2026-11-08: a wide rectangle instead of the old
-- 46-stud circle, kiosks in two rows facing each other across an open middle.
Config.Hub = {
	-- Width (X) and depth (Z) of the paved plaza.
	PlazaSize = { 190, 84 },
	-- Stone lanterns around the plaza edge, about this far apart.
	-- Dec 11 Shrine Court: 26 (was 22), and none in a side path's mouth; the court's new beds
	-- needed the parts.
	LanternSpacing = 26,
	-- Hub kiosks open a menu through a proximity prompt. At = {x, z} in hub space; each counter
	-- faces the plaza's middle line, or the point Face = {x, z}. Prop: optional map prop beside the
	-- counter (MapPropConfig).
	-- Dec 11 Shrine Court (Denis picked it, with GPT 6.2): two kiosks face the arrival court by the
	-- street mouth, the other three stand in paved bays in the back garden, facing the side walks.
	Kiosks = {
		{ Menu = "Wardrobe", Label = "Spirit Wardrobe", At = { -66, -30 } },
		{ Menu = "Relics", Label = "Relic Keeper", At = { 66, -30 } },
		{ Menu = "Codex", Label = "Codex Archive", At = { -84, 10 }, Face = { -84, -20 }, Prop = "CodexLectern" },
		{ Menu = "Skills", Label = "Rune Monolith", At = { -66, 10 }, Face = { -66, -20 }, Prop = "RuneMonolith" },
		{ Menu = "Bounties", Label = "Bounty Board", At = { 75, 10 }, Face = { 75, -20 } },
	},
	-- Leaderboard tablets beside the street mouth, facing down the street (hub space {x, z}).
	Leaderboards = { Seals = { -40, -34 }, Rarest = { 40, -34 } },
	-- Champion monuments on the two gravel beds by the temple (Dec 11, Denis), hub space {x, z}:
	-- the rarest relic ever found floats over one, the top Seals player's statue stands on the
	-- other (ChampionMonuments). Same sides as their tablets.
	Monuments = { Rarest = { 38, 19 }, Seals = { -38, 19 } },
	-- The Most Seals statue's pose (ChampionMonuments.Poses: Hero, Seal, Challenge, Crossed, Cool).
	StatuePose = "Seal",
}

-- Lasting Luck: the luck multiplier from permanent sources only (MultiplierService source names).
-- Potions, zone events, Server Luck, Lightning Luck, friends and debug luck are left out. It is
-- derived (never saved) and mirrored as the "LastingLuck" attribute. It drives the Seal ladder and
-- the zone luck gates. Approved for playtest 2026-11-07; tune after playtest.
Config.LastingLuck = {
	Sources = { CoreLuck = true, Rebirth = true, Pass = true, Codex = true, Showcase = true },
}

-- Seal ladder (cosmetic only): a rank by Lasting Luck, shown in the luck tag and as a seal disc on
-- the character's back. Color {r,g,b}; Glow 0..1 (Neon + light); Particle = one subtle emitter.
Config.SealLadder = {
	-- Dec 8 rescale (economy step 7 luck reaches x500,000): a regular player (3 x 20 min a day)
	-- gets about 5 seals on day 1, Gold around day 7, Blood around day 14, Eternal around day 50.
	{ Name = "Paper Charm", Luck = 1, Color = { 235, 228, 210 }, Glow = 0 },
	{ Name = "Ink Seal", Luck = 3, Color = { 30, 28, 34 }, Glow = 0 },
	{ Name = "Rope Seal", Luck = 10, Color = { 196, 160, 110 }, Glow = 0 },
	{ Name = "Iron Seal", Luck = 40, Color = { 120, 124, 132 }, Glow = 0.1 },
	{ Name = "Bronze Seal", Luck = 150, Color = { 205, 127, 50 }, Glow = 0.2 },
	{ Name = "Jade Seal", Luck = 500, Color = { 80, 200, 130 }, Glow = 0.35 },
	{ Name = "Silver Seal", Luck = 1500, Color = { 215, 225, 240 }, Glow = 0.45 },
	{ Name = "Gold Seal", Luck = 5000, Color = { 255, 205, 70 }, Glow = 0.6 },
	{ Name = "Spirit Seal", Luck = 15000, Color = { 110, 190, 255 }, Glow = 0.75, Particle = true },
	{ Name = "Blood Seal", Luck = 50000, Color = { 220, 40, 50 }, Glow = 0.85, Particle = true },
	{ Name = "Void Seal", Luck = 150000, Color = { 120, 50, 200 }, Glow = 0.9, Particle = true },
	{ Name = "Eternal Seal", Luck = 500000, Color = { 255, 245, 200 }, Glow = 1, Particle = true },
}

-- Zone luck gates: Lasting Luck needed for each (area, depth band). Bands use
-- Config.HuntStreak.EdgeUntil/DeepUntil; the town is always open. The server pushes a player out
-- of a locked cell to the nearest open spot; the client draws a seal line and sign on locked
-- borders. Approved for playtest 2026-11-07. Dec 8 rescale (Denis approved): the Nov 7 values
-- (x1 to x200) all opened within the first hour once economy step 7 let luck reach x500,000, so the
-- gates now follow the simulated luck curve (work/diag/luckCurve.luau). A regular player
-- (3 x 20 min a day) opens: Forest all day 1 (Heart around Rebirth 1), Village Edge at Rebirth 2,
-- Deep day 2-3, Heart day 5; Ruins Edge day 8-9, Deep about day 13, Heart about day 21. A grinder
-- (3 x 60 min) has everything by about day 11. The 2x Luck pass counts, so it opens each cell about
-- one Rebirth sooner.
Config.ZoneGates = {
	Enabled = true,
	Required = {
		HauntedForest = { Edge = 1, Deep = 3, Heart = 20 },
		AbandonedVillage = { Edge = 150, Deep = 700, Heart = 2500 },
		AncientRuins = { Edge = 8000, Deep = 40000, Heart = 250000 },
	},
	-- How far inside the open cell a pushed player lands, and how often the server checks.
	PushInside = 4,
	CheckSeconds = 0.25,
	-- Pushed farther than this (spawned/teleported inside a locked cell): sent to the Forest Edge
	-- entrance instead of the nearest spot.
	StuckDistance = 120,
	-- Seconds between "Needs xN LUCK" messages for one player.
	MessageGap = 2.5,
	-- Deep vermilion, torii red (Dec 5: 220/100/90 still bloomed salmon-pink as Neon).
	LineColor = { 190, 55, 25 },
}

-- Collection goals on the HUD (Dec 14, Denis approved "visible collection goals"; CollectionGoals).
-- From MinRebirths on, the Shown closest goals of these tracks sit under the luck pill. A step is
-- done the moment the Codex has it; rewards are potions only (temporary luck, never lasting power),
-- the last step of a track gives three.
Config.CollectionGoals = {
	Enabled = true,
	MinRebirths = 4,
	Shown = 3,
	Rewards = {
		Step = { Potion = true },
		Final = { Potions = { LuckPotion = 1, HastePotion = 1, FortunePotion = 1 } },
	},
	-- Dec 15 (Denis: the Codex rewards "needs a rework maybe we put the new goals in there so that
	-- the goals on the left are abreviated but when you click on it it opens codex -> rewards"):
	-- every track is a row on the Codex Goals tab. Name heads the row, Short is the HUD's short line
	-- ({goal}, {tier}), and Final is what finishing the whole track gives on top of the potions: a
	-- title or a lantern colour (cosmetic, no perk until Denis sizes one).
	Tracks = {
		{
			Id = "Huges", Kind = "SizeUnique", Size = "Huge", Steps = { 5, 10, 15, 20, 30, 40, 55, 70, 90 },
			Text = "Find {goal} different Huge relics", Name = "Huge relics", Short = "{goal} Huges",
			Final = { Title = "Giant Collector" },
		},
		{
			Id = "Titanics", Kind = "SizeUnique", Size = "Titanic", Steps = { 1, 3, 5, 8, 12, 18, 25 },
			Text = "Find {goal} different Titanic relics", TextOne = "Find a Titanic relic",
			Name = "Titanic relics", Short = "{goal} Titanics", ShortOne = "A Titanic",
			Final = { Title = "Titan Keeper" },
		},
		{
			Id = "Mutated", Kind = "MutatedUnique", Steps = { 5, 10, 15, 25, 35, 50, 70 },
			Text = "Find {goal} different mutated relics", Name = "Mutated relics", Short = "{goal} mutated",
			Final = { Title = "Mutation Collector" },
		},
		{
			Id = "Mythics", Kind = "TierUnique", Tier = "Mythic", Steps = { 2, 4, 6, 8, 10, 12 },
			Text = "Find {goal} of the {total} Mythics", Name = "Mythics", Short = "{goal} Mythics",
			Final = { Title = "Mythbound" },
		},
		{
			Id = "Ethereals", Kind = "TierUnique", Tier = "Ethereal", Steps = { 1, 2, 3, 4, 6, 9 },
			Text = "Find {goal} of the {total} Ethereals", TextOne = "Find an Ethereal relic",
			Name = "Ethereals", Short = "{goal} Ethereals", ShortOne = "An Ethereal",
			Final = { Lantern = "Ether" },
		},
		{
			Id = "Celestials", Kind = "TierUnique", Tier = "Celestial", Steps = { 1, 2, 4, 6, 8, 11 },
			Text = "Find {goal} of the {total} Celestials", TextOne = "Find a Celestial relic",
			Name = "Celestials", Short = "{goal} Celestials", ShortOne = "A Celestial",
			Final = { Lantern = "Starfall" },
		},
		{
			Id = "HugeTiers", Kind = "SizeTier", Size = "Huge", Tiers = { "Legendary", "Mythic", "Ethereal", "Celestial" },
			Text = "Find a Huge {tier}", Name = "Huge rarities", Short = "Huge {tier}",
			Final = { Title = "Colossal Seer" },
		},
		{
			Id = "MutatedTiers", Kind = "MutatedTier", Tiers = { "Legendary", "Mythic", "Ethereal", "Celestial" },
			Text = "Find a mutated {tier}", Name = "Mutated rarities", Short = "Mutated {tier}",
			Final = { Title = "Star Twister" },
		},
	},
}

return Config
