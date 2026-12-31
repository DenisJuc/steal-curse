-- Potions (Slice 12): earnable consumables, no Robux and no second currency. Each one starts a
-- timed buff; using another of the same kind adds its time, up to MaxBuffSeconds. Timers only count
-- down while the player is online. Pure (no Roblox APIs) so Lune tests cover stacking, caps and
-- timer math; ItemService applies the effects on the server.

local ItemConfig = {}

export type Effect = "Luck" | "Haste" | "Fortune"

export type Item = {
	Id: string,
	Name: string,
	Description: string,
	Effect: Effect,
	-- Luck: luck factor (capped by Config.Luck.MaxConsumable). Haste: scan interval factor.
	-- Fortune: income bonus added to the Income stack.
	Value: number,
	DurationSeconds: number,
	-- {r, g, b} for the UI.
	Color: { number },
}

ItemConfig.Items = {
	{
		Id = "LuckPotion",
		Name = "Luck Potion",
		Description = "x2 Luck for 10 minutes.",
		Effect = "Luck",
		Value = 2,
		DurationSeconds = 600,
		Color = { 120, 235, 140 },
	},
	{
		Id = "HastePotion",
		Name = "Haste Potion",
		Description = "You roll faster: 1 extra roll for every 3 (33% more rolls) for 10 minutes.",
		Effect = "Haste",
		Value = 0.75,
		DurationSeconds = 600,
		-- Periwinkle (Dec 5: was sky cyan, which docs/ART_STYLE.md rules out).
		Color = { 130, 160, 255 },
	},
	{
		Id = "FortunePotion",
		Name = "Fortune Potion",
		Description = "+50% Cursed Energy income for 10 minutes.",
		Effect = "Fortune",
		Value = 0.5,
		DurationSeconds = 600,
		Color = { 255, 196, 80 },
	},
} :: { Item }

-- Fortune Slips (Dec 30, Denis: "slips as items ... you can use them whenever you want"): kept in the
-- Backpack like potions (saved in the same Items table), each is one free roll that can't land below
-- its rarity. Gifts give them and hunts drop them (Drops.Slip); Rebirths lift the ones you hold (Config.SlipFloors). Icon = IconAssets key.
export type Slip = { Id: string, Tier: string, Name: string, Icon: string }

ItemConfig.Slips = {
	{ Id = "SlipRare", Tier = "Rare", Name = "Rare Slip", Icon = "SlipRare" },
	{ Id = "SlipEpic", Tier = "Epic", Name = "Epic Slip", Icon = "SlipEpic" },
	{ Id = "SlipLegendary", Tier = "Legendary", Name = "Legendary Slip", Icon = "SlipLegendary" },
	{ Id = "SlipMythic", Tier = "Mythic", Name = "Mythic Slip", Icon = "SlipMythic" },
} :: { Slip }

ItemConfig.SlipById = {} :: { [string]: Slip }
ItemConfig.SlipByTier = {} :: { [string]: Slip }
for _, slip in ItemConfig.Slips do
	ItemConfig.SlipById[slip.Id] = slip
	ItemConfig.SlipByTier[slip.Tier] = slip
end

-- "Epic or better": what a slip's roll can't land below.
function ItemConfig.slipPromise(slip: Slip): string
	return `{slip.Tier} or better`
end

-- Turns the slips held in `items` that are below `floorTier` into that tier's slips (none are lost to
-- the stack cap). Returns whether anything changed.
function ItemConfig.liftSlips(items: { [string]: number }, floorTier: string): boolean
	local floor = ItemConfig.SlipByTier[floorTier]
	local changed = false
	if not floor then
		return false
	end
	for _, slip in ItemConfig.Slips do
		if slip == floor then
			break
		end
		local held = items[slip.Id]
		if held and held > 0 then
			items[floor.Id] = (items[floor.Id] or 0) + held
			items[slip.Id] = nil
			changed = true
		end
	end
	return changed
end

ItemConfig.ById = {} :: { [string]: Item }
for _, item in ItemConfig.Items do
	ItemConfig.ById[item.Id] = item
end

-- A buff never holds more than this many seconds.
ItemConfig.MaxBuffSeconds = 3600
-- Owned potions of one kind are capped so drops can't pile up forever.
ItemConfig.MaxStack = 99

-- Drop sources.
ItemConfig.Drops = {
	-- Chance per successful hunt capture to find one potion, picked by Weights.
	CaptureChance = 0.12,
	Weights = { LuckPotion = 40, HastePotion = 30, FortunePotion = 30 },
	-- Its own chance per capture to find a Fortune Slip too (Dec 31, Denis: "look at the drop pool and
	-- add some slips"). The tier is the lowest it can be: Rebirths lift it like a gift's (Config.SlipFloors).
	-- Offering boxes (Config.Offerings) and Bounties (Config.Bounties) give slips as well. Sized with
	-- 60 simulated players per type: Rebirth times stay within the noise of having none of these.
	SlipChance = 0.01,
	Slip = "Rare",
	-- Fixed rewards when a Codex milestone is claimed.
	Milestones = {
		Essential20 = { LuckPotion = 1 },
		Essential40 = { HastePotion = 1, FortunePotion = 1 },
		Essential60 = { LuckPotion = 2 },
		Essential80 = { LuckPotion = 2, HastePotion = 2 },
		Essential100 = { LuckPotion = 3, HastePotion = 3, FortunePotion = 3 },
		Collection50 = { FortunePotion = 2 },
	} :: { [string]: { [string]: number } },
	-- One-time reward for the first Legendary-or-rarer relic ever found.
	FirstRareTier = "Legendary",
	FirstRare = { LuckPotion = 1, FortunePotion = 1 } :: { [string]: number },
}

-- Seconds left after using one more potion with `current` seconds left, and whether it can be used
-- (refused when the buff is already at the cap, so a potion is never wasted entirely).
function ItemConfig.addTime(current: number, duration: number, cap: number): (number, boolean)
	current = math.max(0, current)
	if current >= cap then
		return current, false
	end
	return math.min(cap, current + duration), true
end

-- Counts every buff down by `dt` seconds (online time only). Removes and returns expired ids.
function ItemConfig.tick(buffs: { [string]: number }, dt: number): { string }
	local expired = {}
	for id, left in buffs do
		local now = left - dt
		if now <= 0 then
			buffs[id] = nil
			table.insert(expired, id)
		else
			buffs[id] = now
		end
	end
	table.sort(expired)
	return expired
end

local function active(buffs: { [string]: number }, effect: Effect): Item?
	for id, left in buffs do
		local item = ItemConfig.ById[id]
		if item and item.Effect == effect and left > 0 then
			return item
		end
	end
	return nil
end

-- Luck factor from potions, never above the consumable cap (GDD 5.2).
function ItemConfig.luckFactor(buffs: { [string]: number }, maxConsumable: number): number
	local item = active(buffs, "Luck")
	return if item then math.min(maxConsumable, item.Value) else 1
end

function ItemConfig.intervalFactor(buffs: { [string]: number }): number
	local item = active(buffs, "Haste")
	return if item then item.Value else 1
end

function ItemConfig.incomeBonus(buffs: { [string]: number }): number
	local item = active(buffs, "Fortune")
	return if item then item.Value else 0
end

-- Picks one potion id from Drops.Weights with a uniform roll in [0, 1).
function ItemConfig.pickDrop(weights: { [string]: number }, roll: number): string
	local ids = {}
	local total = 0
	for id, weight in weights do
		table.insert(ids, id)
		total += weight
	end
	table.sort(ids)
	local target = roll * total
	for _, id in ids do
		target -= weights[id]
		if target < 0 then
			return id
		end
	end
	return ids[#ids]
end

-- "9:58" / "1:00:00"
function ItemConfig.formatTime(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	local hours = total // 3600
	local minutes = (total % 3600) // 60
	local secs = total % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, secs)
	end
	return string.format("%d:%02d", minutes, secs)
end

return ItemConfig
