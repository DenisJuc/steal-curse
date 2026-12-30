-- The Upgrades cards (UI/UpgradesPanel): how a rank reads as lit bars and stars (pure, so Lune can
-- check it). Dec 30: Denis found the tile tower too tall and three drawn trees "too weird", and approved
-- cards in the Shop's own look. Every rank bought lights the next bar on its card; a full row of bars
-- earns a star and the row starts again. Five stars, then the same five fill again in the next colour,
-- so 68 ranks of Luck still fit on one card.

local SkillConfig = if script ~= nil then require(script.Parent.SkillConfig) else require("./SkillConfig")

local SkillCards = {}

-- Bars in a full row. Shorter upgrades fit in one; the ones that split evenly by five use five.
SkillCards.BARS = 6
SkillCards.STARS = 5

-- The tabs, left to right, and the cards on each: the first is the big one.
SkillCards.Tabs = {
	{ Id = "Resonance", Icon = "Luck", Cards = { "CoreLuck", "ScanSpeed", "MutationResonance", "HugeAttunement", "TitanicAttunement" } },
	{ Id = "Sanctuary", Icon = "Coil", Cards = { "EnergyConduction", "SpiritMerchant", "PedestalMastery", "Kindred", "SpiritReservoir" } },
	{ Id = "BindingArts", Icon = "Bind", Cards = { "SwiftStep", "SpiritSight", "BindingEfficiency", "ResonantHarvest", "SpiritHaven", "SpiritLure" } },
}

-- Card colours: top and bottom of the card, like the Shop's.
local GREEN = { "#7FE58D", "#2F8F63" }
local BLUE = { "#7CC8FF", "#3F7FC4" }
local PURPLE = { "#C97DFF", "#8145C4" }
local ORANGE = { "#FFB066", "#D9703A" }
local GOLD = { "#FFD766", "#D9962C" }
local PINK = { "#FF9AB8", "#CF4F7C" }
SkillCards.Colors = {
	CoreLuck = GREEN,
	ScanSpeed = BLUE,
	MutationResonance = PURPLE,
	HugeAttunement = ORANGE,
	TitanicAttunement = GOLD,
	EnergyConduction = { "#FFC95C", "#D07F2C" },
	SpiritMerchant = GREEN,
	PedestalMastery = ORANGE,
	Kindred = PINK,
	SpiritReservoir = BLUE,
	SwiftStep = BLUE,
	SpiritSight = PURPLE,
	BindingEfficiency = ORANGE,
	ResonantHarvest = GOLD,
	SpiritHaven = GREEN,
	SpiritLure = PINK,
} :: { [string]: { string } }

-- Bars in one full row for an upgrade of `last` ranks.
function SkillCards.rowOf(last: number): number
	if last <= SkillCards.BARS then
		return math.max(last, 1)
	elseif last % SkillCards.BARS ~= 0 and last <= 4 * SkillCards.BARS and last % 5 == 0 then
		return 5
	end
	return SkillCards.BARS
end

export type Progress = {
	-- Bars on show and how many are lit.
	Bars: number,
	Lit: number,
	-- Stars earned in all, and the most there are.
	Stars: number,
	MaxStars: number,
}

-- `last`: the last rank any number of Rebirths opens. The last row is as long as the ranks left for it.
function SkillCards.progress(rank: number, last: number): Progress
	local row = SkillCards.rowOf(last)
	local maxStars = math.ceil(last / row)
	if rank >= last then
		local bars = last - (maxStars - 1) * row
		return { Bars = bars, Lit = bars, Stars = maxStars, MaxStars = maxStars }
	end
	local stars = rank // row
	return { Bars = math.min(row, last - stars * row), Lit = rank - stars * row, Stars = stars, MaxStars = maxStars }
end

-- Star places on the card (five at most) and the colour step of place `index`: 0 empty, 1 the first
-- colour, 2 the second...
function SkillCards.starPlaces(maxStars: number): number
	return math.min(maxStars, SkillCards.STARS)
end

function SkillCards.starStep(stars: number, index: number): number
	return math.max(0, math.ceil((stars - index + 1) / SkillCards.STARS))
end

-- The place the star just earned lands on.
function SkillCards.newestStar(stars: number): number
	return (stars - 1) % SkillCards.STARS + 1
end

-- The upgrades of a tab that this build has, big card first.
function SkillCards.cards(tabId: string, enabled: (string) -> boolean): { SkillConfig.Node }
	local list = {}
	for _, tab in SkillCards.Tabs do
		if tab.Id == tabId then
			for _, nodeId in tab.Cards do
				if enabled(nodeId) then
					table.insert(list, SkillConfig.ById[nodeId])
				end
			end
		end
	end
	return list
end

return SkillCards
