-- Player presentation settings (GDD 12.1 Settings screen). Saved in the profile, validated by the
-- server, mirrored to "Setting_<Key>" attributes. A setting is either a short list of Options the
-- Settings panel cycles through, or a numeric Range shown as a slider.
-- Pure, so Lune can test it.

local ClientSettings = {}

export type Value = string | number

export type Range = { Min: number, Max: number, Step: number }

export type Setting = {
	Key: string,
	Label: string,
	Help: string,
	Options: { Value }?,
	Range: Range?,
	Default: Value,
	-- Not shown in the Settings menu (2026-11-08 trim): still saved and read, so a player's
	-- earlier choice keeps working; everyone else stays on the default.
	Hidden: boolean?,
	-- Choosing this option also sets these other settings (the menu's one Animations row).
	Also: { [string]: { [string]: Value } }?,
	-- An option that needs this many Rebirths before it can be picked (the server checks too).
	RebirthsFor: { [string]: number }?,
}

-- Interface size option -> UI scale multiplier.
ClientSettings.InterfaceScale = {
	Small = 0.85,
	Medium = 1,
	Big = 1.15,
} :: { [string]: number }

ClientSettings.Schema = {
	{
		Key = "Effects",
		Label = "Visual effects",
		Help = "Low turns off particles, flashes and small projections. Auto: Low on phones and tablets, Full elsewhere.",
		Options = { "Auto", "Full", "Low" },
		Default = "Auto",
	},
	{
		Key = "Reveals",
		Label = "Animations",
		Help = "Full: every roll and rare find animates. Fast: quick versions. Off: results show at once.",
		Options = { "Full", "Short", "Off" },
		Default = "Full",
		Also = {
			Full = { RevealAnimation = "On", RollAnimation = "Full" },
			Short = { RevealAnimation = "On", RollAnimation = "Fast" },
			Off = { RevealAnimation = "Off", RollAnimation = "Off" },
		},
	},
	{
		Key = "RevealAnimation",
		Label = "Reveal animation",
		Help = "Off skips the build-up: Legendary and rarer show at once, the rest go to the feed.",
		Options = { "On", "Off" },
		Default = "On",
		Hidden = true,
	},
	{
		Key = "RevealSound",
		Label = "Reveal sound",
		Help = "Off mutes the roll landing and rare reveal sounds.",
		Options = { "On", "Off" },
		Default = "On",
		Hidden = true,
	},
	{
		Key = "RollAnimation",
		Label = "Roll animation",
		Help = "The roll above the bottom bar. Fast rolls briefly; Off shows results right away.",
		Options = { "Full", "Fast", "Off" },
		Default = "Full",
		Hidden = true,
	},
	{
		Key = "RollStyle",
		Label = "Roll style",
		Help = "Omikuji draws a fortune slip and flickers relics on it until one is stamped; Flicker cycles relics on a plate; Flame climbs through rarity colors.",
		Options = { "Omikuji", "Flicker", "Flame" },
		Default = "Omikuji",
		Hidden = true,
	},
	{
		-- Dec 10 (Denis: "both are hella good looking ... both but one becomes unlockable"): the
		-- rebirth companions (RebirthWisps). Seals from the first Rebirth; Lanterns unlock at
		-- Rebirth 5, when the first big companion arrives (about 3-4 hours in).
		Key = "RebirthLook",
		-- Picked in the Spirit Wardrobe's Companions tab (Dec 10), not in Settings.
		Hidden = true,
		Label = "Rebirth companions",
		Help = "What follows you once you've reborn. Paper seals from your first Rebirth; shrine lanterns unlock at Rebirth 5. Everyone sees your pick.",
		Options = { "Seals", "Lanterns" },
		Default = "Seals",
		RebirthsFor = { Lanterns = 5 },
	},
	{
		Key = "Camera",
		Label = "Camera effects",
		Help = "Reduced removes camera zoom and shake during big reveals.",
		Options = { "On", "Reduced" },
		Default = "On",
	},
	{
		Key = "Sound",
		Label = "Sound volume",
		Help = "Volume of reveal and menu sounds.",
		Range = { Min = 0, Max = 100, Step = 5 },
		Default = 100,
	},
	{
		Key = "Music",
		Label = "Music volume",
		Help = "Volume of the soundtrack (0 turns it off).",
		Range = { Min = 0, Max = 100, Step = 5 },
		Default = 70,
	},
	{
		Key = "Footsteps",
		Label = "Footsteps",
		Help = "Volume of your own footsteps (unused since 2026-11-09: fixed at 25%).",
		Range = { Min = 0, Max = 100, Step = 5 },
		Default = 50,
		Hidden = true,
	},
	{
		Key = "InterfaceSize",
		Label = "Interface size",
		Help = "Makes every menu and button bigger or smaller.",
		Options = { "Small", "Medium", "Big" },
		Default = "Medium",
		Hidden = true,
	},
	{
		Key = "AfkReports",
		Label = "Welcome Back summary",
		Help = "When you rejoin, shows the CE you earned and everything you unlocked while AFK.",
		Options = { "On", "Off" },
		Default = "On",
		Hidden = true,
	},
	{
		Key = "Hints",
		Label = "Beginner hints",
		-- On: the first-minute tutorial (replays when turned on). Unlocks ("Tips"): after it, one
		-- pointer when each feature unlocks (Skip in the first minute sets this too). Off: nothing
		-- (Skip on one of those pointers, or in a replay).
		Help = "On replays the first-minute tips. Tips points out each new feature as it unlocks.",
		Options = { "On", "Unlocks", "Off" },
		Default = "On",
	},
	{
		-- The one-time "you have potions" pointer (Onboarding, Dec 14 tester: "maybe indicate that
		-- potions exist and where they are"): Due until it has been shown once.
		Key = "PotionTip",
		Label = "Potion tip",
		Help = "Points to your potions the first time you have one.",
		Options = { "Due", "Seen" },
		Default = "Due",
		Hidden = true,
	},
	-- The two tips that took over from the long tutorial (Dec 29, Onboarding): Due until the player
	-- has pressed Equip Best / bought something.
	{
		Key = "EquipTip",
		Label = "Equip Best tip",
		Help = "Points to Equip Best the first time a better relic waits in the Backpack.",
		Options = { "Due", "Seen" },
		Default = "Due",
		Hidden = true,
	},
	{
		Key = "SpendTip",
		Label = "First purchase tip",
		Help = "Leads to the coins on your pads and the first upgrade you buy yourself.",
		Options = { "Due", "Seen" },
		Default = "Due",
		Hidden = true,
	},
} :: { Setting }

ClientSettings.ByKey = {} :: { [string]: Setting }
for _, setting in ClientSettings.Schema do
	ClientSettings.ByKey[setting.Key] = setting
end

function ClientSettings.defaults(): { [string]: Value }
	local result = {}
	for _, setting in ClientSettings.Schema do
		result[setting.Key] = setting.Default
	end
	return result
end

-- The value if it is one of the setting's options (a range value is clamped and snapped to its
-- step), else nil.
function ClientSettings.sanitize(key: any, value: any): Value?
	local setting = type(key) == "string" and ClientSettings.ByKey[key]
	if not setting then
		return nil
	end
	local range = setting.Range
	if range then
		if type(value) ~= "number" or value ~= value then
			return nil
		end
		local snapped = math.floor((value - range.Min) / range.Step + 0.5) * range.Step + range.Min
		return math.clamp(snapped, range.Min, range.Max)
	end
	for _, option in setting.Options or {} do
		if option == value then
			return option
		end
	end
	return nil
end

-- A range setting moved by `steps` steps (used by the slider's -/+ buttons).
function ClientSettings.nudge(key: string, current: any, steps: number): Value?
	local setting = ClientSettings.ByKey[key]
	local range = setting and setting.Range
	if not range then
		return nil
	end
	local base = if type(current) == "number" then current else setting.Default :: number
	return ClientSettings.sanitize(key, base + steps * range.Step)
end

-- A full, valid settings table: valid saved values kept, everything else reset to defaults.
function ClientSettings.sanitizeAll(raw: any): { [string]: Value }
	local result = ClientSettings.defaults()
	if type(raw) ~= "table" then
		return result
	end
	for key in result do
		local value = ClientSettings.sanitize(key, raw[key])
		if value ~= nil then
			result[key] = value
		end
	end
	return result
end

-- The option after `current` (wraps around); the default if `current` is not an option.
function ClientSettings.nextOption(key: string, current: any): Value?
	local setting = ClientSettings.ByKey[key]
	local options = setting and setting.Options
	if not options then
		return nil
	end
	for index, option in options do
		if option == current then
			return options[index % #options + 1]
		end
	end
	return setting.Default
end

-- Rebirths needed before this option can be picked (0 when it is always open).
function ClientSettings.rebirthsFor(key: string, value: Value): number
	local setting = ClientSettings.ByKey[key]
	local needs = setting and setting.RebirthsFor
	return if needs then needs[tostring(value)] or 0 else 0
end

-- True if a player with this many Rebirths may pick this option.
function ClientSettings.allowed(key: string, value: Value, rebirths: number?): boolean
	return (rebirths or 0) >= ClientSettings.rebirthsFor(key, value)
end

function ClientSettings.display(key: string, value: Value): string
	if key == "Sound" then
		return `{value}%`
	end
	if key == "Hints" and value == "Unlocks" then
		return "Tips"
	end
	if key == "Reveals" and value == "Short" then
		return "Fast"
	end
	return tostring(value)
end

return ClientSettings
