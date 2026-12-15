-- The owner's VFX choice per relic, made in Studio with /vfxassign (walk up to an effect, press E to
-- take it, walk up to a relic, press E to put it on). `/vfxassign export` prints this table; paste it
-- here. The tool starts from these picks next time. Template names are the purchased-pack candidates
-- in ServerStorage.VfxCandidates (P### = +150VFX pack, A## = "Aura 1" pack).
-- Dec 3: Claude picked all 100 (docs/VFX_PICKS.md has the reasons and the per-effect notes); Denis approved
-- them in two rounds, so every relic is in `Locked` (or `None`); the 9 Ethereals were approved Dec 15. /vfxassign only
-- shows relics still in `Picks` (none now). The game reads `RelicVfxPicks.effectFor(id)` + `styleFor` (Effects/PedestalAuras);
-- the picked templates live in assets/VFX/Auras under the same names.

local RelicVfxPicks = {}

-- stylua: ignore
RelicVfxPicks.Picks = {
	-- Empty: every relic is approved (Dec 3, Ethereals Dec 15). Put a relic back here to rework it in /vfxassign.
} :: { [string]: string }

-- Approved by Denis (Dec 3; the Ethereals Dec 15). Not shown in /vfxassign; to rework one, move its line to Picks.
-- stylua: ignore
RelicVfxPicks.Locked = {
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
	DemonSlashingKatana = "A25_Unnamed25", -- Demon-Slasher Katana (Epic): grey dark bubble, its grey aura

	-- Legendary: medium
	KubikiriCleaver = "P093_Kaiokenx20", -- Kubikiribocho (Legendary): big red ki, it drinks blood
	StendArrow = "P089_SSJCharge", -- Stand Arrow (Legendary): gold rays streaking off the gold arrowhead
	SoulSplitKatana = "P092_Mystic", -- Split Soul Katana (Legendary): pale white flames, a ghost copy
	Enmah = "A32_WindAwakening", -- Zoro's Three Swords (Legendary): green wind slashes, Tatsumaki
	BashosanFan = "P091_Omni", -- Bashosen (Legendary): white and red flames, match the red-white fan
	KohakoJar = "P087_SSJ3", -- Amber Purifying Jar (Legendary): warm amber glow
	QuinsyMedallion = "P019_safeaura", -- Quincy Medallion (Legendary): white halo with a star-cross
	DemonDestroyingSword = "A22_aura", -- Demon-Destroyer Sword (Legendary): red bursts and slashes, red runes

	-- Mythic: medium to loud
	HolloMask = "P093_Kaiokenx20", -- Hollow Mask (Mythic): big red ki, matches the red stripes
	SukanasFinger = "P031_AuraKurama", -- Sukuna's Finger (Mythic): purple smoke and red-black tendrils, cursed
	DeathPaintWomb = "P031_AuraKurama", -- Death Painting Womb (Mythic): purple smoke and red-black tendrils, match the purple figure on red
	YamuYamuFruit = "A16_Dummy", -- Yami Yami Fruit (Mythic): big black-purple smoke, darkness
	Yorru = "A16_Dummy", -- Yoru (Mythic): black-purple smoke around the black blade
	SaintsCorpsePiece = "P019_safeaura", -- Saint's Corpse Part (Mythic): holy white halo on the gilded reliquary
	ToryToryPhoenixFruit = "A12_POFREAURABlueHeat", -- Tori Tori Fruit (Phoenix) (Mythic): blue rising flames, Marco's fire
	BenihisagaGourd = "A26_Aura", -- Benihisago (Mythic): red swirling vortex, it sucks you in
	HokageHat = "P017_AuraFlameCrown", -- Hokage Hat (Mythic): a crown of fire, the Will of Fire

	-- Celestial: loud
	BeetleStendArrow = "P025_AuraTimeKillingA", -- Requiem Arrow (Celestial): golden clock rings, the loop that never ends
	ShichiseiBlade = "P092_Mystic", -- Shichiseiken (Celestial): white light flames, a blade of light
	UwoUwoDragonFruit = "A28_Unnamed28", -- Uo Uo Fruit (Azure Dragon) (Celestial): cyan swirl, the dragon coiling
	BlueSpidderLily = "A12_POFREAURABlueHeat", -- Blue Spider Lily (Celestial): pale-blue rising glow

	-- Cosmic: the loudest
	RedStoneOfAia = "A26_Aura", -- Red Stone of Aja (Cosmic): red vortex with a sun flare, focused sunlight
	PentaLeafGrimoire = "A16_Dummy", -- Five-Leaf Grimoire (Cosmic): huge black-purple smoke, the devil inside

	-- Round 2 (Claude), approved by Denis Dec 3 after two fixes (Prison Realm, Mahoraga's Wheel)
	BlackenedRope = "P010_End", -- Gojo's Blindfold (Rare): blue burst ring, Lapse Blue (shrunk so the blindfold shows)
	DeosDiary = "P106_Unnamed", -- DIO's Diary (Rare): big gold sparkle stars, The World's gold, the book stays in view
	DemonSlayingSword = "P082_MeteorSpawn", -- Demon-Slayer Sword (Epic): purple halo rings and grey smoke, anti-magic seal
	StaffOfJudgement = "P138_Model", -- Nezuko's Box (Epic): pink crackle, Nezuko's pink Blood Demon Art
	FourStarDragunBall = "P139_Meteor", -- Four-Star Dragon Ball (Legendary): orange flames and a glowing bowl, a burning ball
	GoraGoraFruit = "A24_Unnamed24", -- Goro Goro Fruit (Legendary): lightning ring tinted gold to match the yellow fruit
	PekaPekaFruit = "P062_Stuff", -- Pika Pika Fruit (Legendary): big flash of yellow-white light
	ScarlettEyes = "P140_Hiken", -- Tobi's Mask (Legendary): orange-red fire burst, Uchiha fire on the orange mask
	HanafudaEarrings = "P034_AuraRainbFlame", -- Tanjiro's Hanafuda Earrings (Legendary): dancing orange flames, Hinokami Kagura
	InverseSpearOfHeaven = "P098_Silvaorbs2", -- Inverted Spear of Heaven (Mythic): purple electric rings, techniques unravelling
	OpiOpiFruit = "A25_Unnamed25", -- Ope Ope Fruit (Mythic): see-through bubble tinted pale blue, ROOM
	TengensCleavers = "P095_Model", -- Tengen's Nichirin Cleavers (Mythic): flashy pink-white flare, Sound Breathing blasts
	Hogyuku = "A21_VortexFreeVFX", -- Hogyoku (Celestial): purple vortex and floating orb (now the only relic with it)
	SuperDragunBall = "P071_Purple", -- Super Dragon Ball (Celestial): big energy flares tinted gold
	Kamutoki = "P058_Model", -- Kamutoke (Celestial): red lightning web, Sukuna's lightning
	PrizonRealm = "P127_Model", -- Prison Realm (Celestial): cursed smoke tinted blood red, around and behind the cube so it stays visible
	FlyingNimbus = "A20_AuraVFX", -- Flying Nimbus (Celestial): golden cloud puffs
	StrawHat = "P070_Orange", -- Luffy's Straw Hat (Celestial): big orange-red energy flares, straw and the red band
	MahoragasWheel = "P121_TechSphere", -- Mahoraga's Wheel (Celestial): golden orbit rings spinning level under the wheel, the wheel turning
	GurraGurraFruit = "P141_Teal", -- Gura Gura Fruit (Cosmic): huge blue shock bursts on the blue cracked fruit
	AncientSunriseBlade = "P072_Red", -- Yoriichi's Nichirin Blade (Cosmic): huge red bursts, the red blade's sun

	-- Ethereal (Claude, Dec 15), approved by Denis Dec 15 (docs/VFX_PICKS.md has the reasons)
	DeathNote = "A19_SasukeCurseAura", -- Death Note: the curse flame tinted crimson, Kira's red
	KanekisMask = "P031_AuraKurama", -- Kaneki's Mask: red-black claw tendrils tinted red, his kagune
	PhilosophersStone = "P087_SSJ3", -- Pochita (id kept from the old Philosopher's Stone): orange sparks and a crackle, the chainsaw revving
	KyokaSuigetsu = "P098_Silvaorbs2", -- Kyoka Suigetsu: violet electric rings, Aizen's reiatsu
	TotsukaBlade = "P013_AuraSusanooArms", -- Totsuka Blade: Susanoo arms tinted orange-red, Itachi's Susanoo
	Behelit = "A21_VortexFreeVFX", -- Behelit: red sun over a ground vortex tinted blood red, the Eclipse
	Rinnegan = "P026_AuraAtomic", -- Rinnegan: purple flames and a ground ripple, the ripple eye
	DragonSlayer = "P094_Kaiokenx4", -- Dragon Slayer: red ki flicker, Guts' berserker rage
	FrierenStaff = "P106_Unnamed", -- Frieren's Staff: sparkle stars tinted pale blue, starlight magic
} :: { [string]: string }

-- Size and colour tweaks for a relic's pick, applied only while the relic still wears that Effect (swap
-- the effect in /vfxassign and the tweak is ignored). Scale = absolute size (1 = as authored on a 5-stud
-- dummy; used to shrink the giant packs), Boost = multiplier on the usual size-from-relic scale,
-- Tint = "#RRGGBB" blended in by TintStrength (0..1), Upright = keep the effect level with the world
-- instead of tilting it with the model (for relics modelled lying down), Lift = studs to move it up/down.
export type Style = {
	Effect: string,
	Scale: number?,
	Boost: number?,
	Tint: string?,
	TintStrength: number?,
	-- Multiplies the effect's emitter rates (Dec 8: thins out flashy effects).
	Density: number?,
	Upright: boolean?,
	Lift: number?,
}

-- stylua: ignore
RelicVfxPicks.Style = {
	BlackenedRope = { Effect = "P010_End", Boost = 0.25, Density = 0.5 }, -- Dec 9 (Denis: "reduce gojo effect by like 50%"): was Boost 0.5, full rate
	DeosDiary = { Effect = "P106_Unnamed", Boost = 2.5 },
	GoraGoraFruit = { Effect = "A24_Unnamed24", Tint = "#FFDC3C", TintStrength = 0.85 },
	PekaPekaFruit = { Effect = "P062_Stuff", Boost = 0.12, Density = 0.05, Tint = "#FFEB78", TintStrength = 0.85 }, -- Dec 8: Boost was 1.6, full rate (Denis: too strong; still a screen-filling flash at 0.7 on a Titanic). Dec 9: 0.25 / 0.12 was still too strong (Denis), so a few soft pulses a second
	HanafudaEarrings = { Effect = "P034_AuraRainbFlame", Boost = 2.4, Tint = "#FF781E", TintStrength = 0.7 },
	OpiOpiFruit = { Effect = "A25_Unnamed25", Boost = 1.6, Tint = "#5AC8FF", TintStrength = 1 },
	TengensCleavers = { Effect = "P095_Model", Boost = 2 },
	SuperDragunBall = { Effect = "P071_Purple", Scale = 0.5, Tint = "#FFC83C", TintStrength = 0.9 },
	Kamutoki = { Effect = "P058_Model", Boost = 1.3 },
	PrizonRealm = { Effect = "P127_Model", Boost = 0.9, Tint = "#A00A14", TintStrength = 0.6, Lift = 2 },
	FlyingNimbus = { Effect = "A20_AuraVFX", Boost = 1.6, Tint = "#FFD750", TintStrength = 0.9 },
	StrawHat = { Effect = "P070_Orange", Scale = 0.5 },
	MahoragasWheel = { Effect = "P121_TechSphere", Boost = 2.5, Tint = "#FFD25A", TintStrength = 0.8, Upright = true, Lift = -2.4 },
	GurraGurraFruit = { Effect = "P141_Teal", Scale = 0.6 },
	AncientSunriseBlade = { Effect = "P072_Red", Scale = 0.6 },
	-- Ethereal (Dec 15): sizes judged on the Tripo models; the long blades take a smaller Boost.
	DeathNote = { Effect = "A19_SasukeCurseAura", Boost = 1.6, Tint = "#E0102A", TintStrength = 1 },
	KanekisMask = { Effect = "P031_AuraKurama", Tint = "#E01428", TintStrength = 0.9 },
	PhilosophersStone = { Effect = "P087_SSJ3", Boost = 1.6, Tint = "#FF8C28", TintStrength = 0.5 },
	KyokaSuigetsu = { Effect = "P098_Silvaorbs2", Boost = 0.7 },
	TotsukaBlade = { Effect = "P013_AuraSusanooArms", Boost = 0.6, Tint = "#FF4A1E", TintStrength = 0.85 },
	Behelit = { Effect = "A21_VortexFreeVFX", Tint = "#C8001E", TintStrength = 1 },
	Rinnegan = { Effect = "P026_AuraAtomic", Boost = 1.3 },
	FrierenStaff = { Effect = "P106_Unnamed", Boost = 1.3, Tint = "#B4E6FF", TintStrength = 0.75 },
} :: { [string]: Style }

-- Deliberately no effect (approved): plain Commons (and one Uncommon) where nothing fits.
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

local noneSet: { [string]: true } = {}
for _, relicId in RelicVfxPicks.None do
	noneSet[relicId] = true
end

-- True when the relic is deliberately bare (approved None and not being reworked).
function RelicVfxPicks.isNone(relicId: string): boolean
	return RelicVfxPicks.Picks[relicId] == nil and noneSet[relicId] == true
end

-- True when the relic's effect (or its deliberate lack of one) is approved, so /vfxassign hides it.
function RelicVfxPicks.isLocked(relicId: string): boolean
	return RelicVfxPicks.Picks[relicId] == nil and (RelicVfxPicks.Locked[relicId] ~= nil or noneSet[relicId] == true)
end

-- RelicAura options ({ Scale, Boost, Tint, TintStrength }) for this relic wearing `effect`, or nil.
function RelicVfxPicks.styleFor(relicId: string, effect: string): { [string]: any }?
	local style = RelicVfxPicks.Style[relicId]
	if not style or style.Effect ~= effect then
		return nil
	end
	return {
		Scale = style.Scale,
		Boost = style.Boost,
		Tint = if style.Tint then Color3.fromHex(style.Tint) else nil,
		TintStrength = style.TintStrength,
		Density = style.Density,
		Upright = style.Upright,
		Lift = style.Lift,
	}
end

-- The effect template for a relic (in-review pick first, then the approved one), or nil for none.
function RelicVfxPicks.effectFor(relicId: string): string?
	return RelicVfxPicks.Picks[relicId] or RelicVfxPicks.Locked[relicId]
end

return RelicVfxPicks
