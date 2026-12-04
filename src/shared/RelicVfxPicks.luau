-- The owner's VFX choice per relic, made in Studio with /vfxassign (walk up to an effect, press E to
-- take it, walk up to a relic, press E to put it on). `/vfxassign export` prints this table; paste it
-- here. The tool starts from these picks next time. Template names are the purchased-pack candidates
-- in ServerStorage.VfxCandidates (P### = +150VFX pack, A## = "Aura 1" pack).
-- Dec 3 first pass by Claude (docs/VFX_PICKS.md has the reasons and the per-effect notes): element and
-- anime match first, colours that fit the model, louder effects for rarer tiers. Relics in `None` are
-- deliberately bare (plain Commons); a relic listed in Picks wins over None.

local RelicVfxPicks = {}

-- stylua: ignore
RelicVfxPicks.Picks = {
	-- Common: quiet or nothing
	VivraCard = "P033_Aurapumpk", -- Vivre Card (Common): a tiny flame at the singed paper edge
	QuinsyBangle = "P020_AuraFrozenBloom", -- Quincy Bangle (Common): faint pale-blue glow, Quincy reishi light
	HoyPoyCapsule = "P037_AuraAnon", -- Ichiraku Ramen (Common): small white curls read as steam
	WistariaPoisonVial = "P035_AuraPurp", -- Wisteria Poison (Common): faint lilac-pink flecks match the liquid
	SlaughterDaemon = "A13_Electrocuted", -- Nobara's Hammer & Nails (Common): tiny blue sparks, Resonance

	-- Uncommon: quiet to small
	ExplodingTag = "P033_Aurapumpk", -- Explosive Tag (Uncommon): the ink smolders, tiny flame
	EternalPoze = "P037_AuraAnon", -- Eternal Pose (Uncommon): soft white curls, sea breeze
	YutosRing = "P022_AuraRedWings", -- Yuta's Ring (Uncommon): floating red hearts and a bat, Rika's cursed love
	StoneMasque = "P085_Kaioken", -- Stone Mask (Uncommon): tiny red flickers, blood wakes it
	Skouter = "P064_SuperNamekian", -- Scouter (Uncommon): small green-teal sparks, Dragon Ball, green lens
	DragunRadar = "A06_Unnamed6", -- Dragon Radar (Uncommon): little yellow stars, the Dragon Ball blips
	TriLeafGrimoire = "A06_Unnamed6", -- Three-Leaf Grimoire (Uncommon): little gold stars, match the gold clover
	GreedyIslandBook = "A13_Electrocuted", -- Killua's Yo-yos (Uncommon): tiny blue electricity, Killua's lightning
	BuraBuraFruit = "P094_Kaiokenx4", -- Bara Bara Fruit (Uncommon): small red flicker on the red fruit
	HannaHannaFruit = "P027_AuraRomanticBloom", -- Hana Hana Fruit (Uncommon): soft pink bloom glow
	SonaSonaFruit = "P087_SSJ3", -- Suna Suna Fruit (Uncommon): warm gold sparks, desert heat on a sandy fruit
	Zangetzu = "P066_SSJ2", -- Zangetsu (Uncommon): blue reiatsu flicker, Getsuga blue
	PowaPole = "P065_SSJ", -- Power Pole (Uncommon): pale gold Super Saiyan flicker, Goku's staff
	ThunderNichirenBlade = "A15_HeatLightning", -- Zenitsu's Nichirin Blade (Uncommon): small yellow zap, Thunder Breathing

	-- Rare: small
	HolloBait = "P020_AuraFrozenBloom", -- Substitute Soul Reaper Badge (Rare): pale spirit glow
	BlackenedRope = "A25_Unnamed25", -- Gojo's Blindfold (Rare): see-through dark bubble, Infinity
	DeosDiary = "P094_Kaiokenx4", -- DIO's Diary (Rare): faint red flicker, DIO's vampire red on a red-brown book
	LokakakaFruit = "A19_SasukeCurseAura", -- Rokakaka (Rare): small purple wisp, matches the purple gems
	HiiHiiFruit = "P021_AuraSnowFlakes", -- Hie Hie Fruit (Rare): frost wisps and snowflakes on a light-blue fruit
	MochyMochyFruit = "P037_AuraAnon", -- Mochi Mochi Fruit (Rare): white curls, fresh steamed mochi
	RiskieDice = "P067_PureMajin", -- Hisoka's Cards (Rare): pink nen flicker, Bungee Gum
	Samehadu = "P066_SSJ2", -- Samehada (Rare): blue chakra flicker on the blue blade
	Zabimara = "P094_Kaiokenx4", -- Zabimaru (Rare): red flicker, Renji's red
	Benihima = "P094_Kaiokenx4", -- Benihime (Rare): red flicker, the crimson princess
	FlameNichirenBlade = "A22_aura", -- Rengoku's Nichirin Blade (Rare): red-orange flame puffs and slashes, Flame Breathing
	InsectNichirenBlade = "A20_AuraVFX", -- Shinobu's Nichirin Blade (Rare): tiny green and pink puffs, butterfly and poison
	DemonDwellingSword = "A19_SasukeCurseAura", -- Demon-Dweller Sword (Rare): small purple wisp, its dark aura
	PlayfullCloud = "P085_Kaioken", -- Playful Cloud (Rare): tiny red zaps on red staffs, thunderclaps
	JotarosCap = "A06_Unnamed6", -- Jotaro's Cap (Rare): little stars, Star Platinum

	-- Epic: small to medium
	QuadLeafGrimoire = "A32_WindAwakening", -- Four-Leaf Grimoire (Epic): green wind arcs, wind off the pages
	MaraMaraFruit = "A22_aura", -- Mera Mera Fruit (Epic): red-orange flame puffs (Fire Fist P015 barely shows on small relics)
	GumoGumoFruit = "P026_AuraAtomic", -- Gomu Gomu Fruit (Epic): purple flames and ripple on the purple fruit
	Senbonsakura = "P027_AuraRomanticBloom", -- Senbonzakura (Epic): pink petal glow
	StendDisc = "P019_safeaura", -- Stand Disc (Epic): white halo and glints, a shiny disc
	JudgementChain = "A23_ChainAuraVFX", -- Judgment Chain (Epic): blue spectral chains, Kurapika's chains
	OniSpineNaginata = "P087_SSJ3", -- Gaara's Gourd (Epic): warm gold sparks, drifting sand
	MadorasGunbai = "P013_AuraSusanooArms", -- Madara's Gunbai (Epic): Susanoo arms (anime match; louder than other Epics)
	Hyorinmara = "A28_Unnamed28", -- Hyorinmaru (Epic): cyan frost swirl with snowflakes, the ice dragon coiling
	PotoraEarrings = "P065_SSJ", -- Potara Earrings (Epic): pale gold Super Saiyan flicker, fusion
	DemonSlayingSword = "P026_AuraAtomic", -- Demon-Slayer Sword (Epic): purple-black flames, anti-magic
	StaffOfJudgement = "P034_AuraRainbFlame", -- Nezuko's Box (Epic): pink flame flecks, Exploding Blood
	DemonSlashingKatana = "A25_Unnamed25", -- Demon-Slasher Katana (Epic): grey dark bubble, its grey aura

	-- Legendary: medium
	KubikiriCleaver = "P093_Kaiokenx20", -- Kubikiribocho (Legendary): big red ki, it drinks blood
	StendArrow = "P089_SSJCharge", -- Stand Arrow (Legendary): gold rays streaking off the gold arrowhead
	SoulSplitKatana = "P092_Mystic", -- Split Soul Katana (Legendary): pale white flames, a ghost copy
	FourStarDragunBall = "P087_SSJ3", -- Four-Star Dragon Ball (Legendary): gold sparks and glow, Super Saiyan
	GoraGoraFruit = "A24_Unnamed24", -- Goro Goro Fruit (Legendary): blue-white lightning ring, Enel
	PekaPekaFruit = "P019_safeaura", -- Pika Pika Fruit (Legendary): white halo and light beams
	Enmah = "A32_WindAwakening", -- Zoro's Three Swords (Legendary): green wind slashes, Tatsumaki
	BashosanFan = "P091_Omni", -- Bashosen (Legendary): white and red flames, match the red-white fan
	KohakoJar = "P087_SSJ3", -- Amber Purifying Jar (Legendary): warm amber glow
	QuinsyMedallion = "P019_safeaura", -- Quincy Medallion (Legendary): white halo with a star-cross
	DemonDestroyingSword = "A22_aura", -- Demon-Destroyer Sword (Legendary): red bursts and slashes, red runes
	ScarlettEyes = "A21_VortexFreeVFX", -- Tobi's Mask (Legendary): swirling vortex, Kamui (anime match; loud)
	HanafudaEarrings = "P089_SSJCharge", -- Tanjiro's Hanafuda Earrings (Legendary): gold rays, the sun of Hinokami Kagura

	-- Mythic: medium to loud
	HolloMask = "P093_Kaiokenx20", -- Hollow Mask (Mythic): big red ki, matches the red stripes
	SukanasFinger = "P031_AuraKurama", -- Sukuna's Finger (Mythic): purple smoke and red-black tendrils, cursed
	DeathPaintWomb = "P031_AuraKurama", -- Death Painting Womb (Mythic): purple smoke and red-black tendrils, match the purple figure on red
	InverseSpearOfHeaven = "P026_AuraAtomic", -- Inverted Spear of Heaven (Mythic): purple flames, techniques unravel
	OpiOpiFruit = "A28_Unnamed28", -- Ope Ope Fruit (Mythic): pale-blue swirling disc, ROOM
	YamuYamuFruit = "A16_Dummy", -- Yami Yami Fruit (Mythic): big black-purple smoke, darkness
	Yorru = "A16_Dummy", -- Yoru (Mythic): black-purple smoke around the black blade
	SaintsCorpsePiece = "P019_safeaura", -- Saint's Corpse Part (Mythic): holy white halo on the gilded reliquary
	ToryToryPhoenixFruit = "A12_POFREAURABlueHeat", -- Tori Tori Fruit (Phoenix) (Mythic): blue rising flames, Marco's fire
	BenihisagaGourd = "A26_Aura", -- Benihisago (Mythic): red swirling vortex, it sucks you in
	HokageHat = "P017_AuraFlameCrown", -- Hokage Hat (Mythic): a crown of fire, the Will of Fire
	TengensCleavers = "A24_Unnamed24", -- Tengen's Nichirin Cleavers (Mythic): crackling shockwave ring, Sound Breathing

	-- Celestial: loud
	Hogyuku = "A21_VortexFreeVFX", -- Hogyoku (Celestial): purple vortex and floating orb around the purple orb
	SuperDragunBall = "P093_Kaiokenx20", -- Super Dragon Ball (Celestial): big red ki, Super Saiyan God red
	BeetleStendArrow = "P025_AuraTimeKillingA", -- Requiem Arrow (Celestial): golden clock rings, the loop that never ends
	Kamutoki = "A24_Unnamed24", -- Kamutoke (Celestial): blue-white lightning ring
	PrizonRealm = "P031_AuraKurama", -- Prison Realm (Celestial): cursed purple smoke and red-black tendrils
	ShichiseiBlade = "P092_Mystic", -- Shichiseiken (Celestial): white light flames, a blade of light
	UwoUwoDragonFruit = "A28_Unnamed28", -- Uo Uo Fruit (Azure Dragon) (Celestial): cyan swirl, the dragon coiling
	BlueSpidderLily = "A12_POFREAURABlueHeat", -- Blue Spider Lily (Celestial): pale-blue rising glow
	FlyingNimbus = "P089_SSJCharge", -- Flying Nimbus (Celestial): gold speed streaks on the yellow cloud
	StrawHat = "P089_SSJCharge", -- Luffy's Straw Hat (Celestial): gold rays and a wind ring, Sun God Nika
	MahoragasWheel = "A21_VortexFreeVFX", -- Mahoraga's Wheel (Celestial): big spinning vortex, the wheel turns as it adapts

	-- Cosmic: the loudest
	RedStoneOfAia = "A26_Aura", -- Red Stone of Aja (Cosmic): red vortex with a sun flare, focused sunlight
	GurraGurraFruit = "A24_Unnamed24", -- Gura Gura Fruit (Cosmic): cracking shockwave ring, the quake
	PentaLeafGrimoire = "A16_Dummy", -- Five-Leaf Grimoire (Cosmic): huge black-purple smoke, the devil inside
	AncientSunriseBlade = "P017_AuraFlameCrown", -- Yoriichi's Nichirin Blade (Cosmic): crown of fire, Sun Breathing
} :: { [string]: string }

-- Deliberately no effect: plain Commons (and one Uncommon) where nothing fits.
-- stylua: ignore
RelicVfxPicks.None = {
	"PaladynsNecklace", -- Gon's Fishing Rod: plain wooden rod
	"Kunay", -- Kunai: plain steel
	"SealScroll", -- Sealing Scroll: plain paper and rods
	"StealBall", -- Steel Ball: plain metal ball
	"SenzoBean", -- Den Den Mushi: a snail phone
	"FoxxMask", -- Fox Mask: white wood mask
	"HuntarLicense", -- Hunter License: a card
	"AkatsukoRing", -- Akatsuki Ring: small ring
	"MagickStone", -- Leaf Village Headband: cloth and steel
	"DragonsBone", -- Inosuke's Boar Mask: grey fur
	"NezukosMuzzle", -- Nezuko's Bamboo Muzzle: bamboo (Nezuko's Box carries the pink flames)
	"BlackNichirenBlade", -- Tanjiro's Nichirin Blade: the only blue wisps read as lightning, not water
	"SerratedTwinBlades", -- Inosuke's Nichirin Blades (Uncommon): nothing fits Beast Breathing
} :: { string }

return RelicVfxPicks
