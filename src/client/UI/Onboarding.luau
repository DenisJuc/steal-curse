-- First-run tutorial (GDD 15.1 onboarding), in the style of the big RNG games: each step points
-- an arrow at one thing and waits until the player has actually done it. Three steps since Dec 29
-- (39% of the ad players never bought an upgrade, 58% pressed Skip): roll three times, take the free
-- first upgrade (UI/FirstUpgradeButton), turn on Auto Roll. The rest of the old tutorial comes later,
-- one tip at a time and only when it is useful (Trigger "Equip" and "Spend"): Equip Best once a
-- better relic waits in the Backpack, then collecting and the first upgrade with the player's own CE.
-- Shown while the "Hints" setting is On. Tips for a feature still locked by the roll-only start
-- (Gate = a HudUnlocks gate) wait until that feature unlocks at its milestone, then show once
-- right after its unlock banner. Finishing the three steps, or skipping them, sets Hints to
-- "Unlocks" (the later tips still come); Skip on an unlock tip sets it Off (only the banners).
-- Turning it back On in Settings replays the whole loop (Replay steps included). New players start
-- with Auto Roll off (DataTemplate), so the first rolls are theirs.
--
-- Layout: the bubble grows to fit its text (never cut off). The first roll steps sit right above
-- ROLL and lift the roll reel above the bubble (screen attribute "ReelLift"), so each roll's result
-- stays visible. World steps (collect coins, go to the wild, find a spirit) put the bubble at the
-- top and lay glowing arrows on the ground (Effects/GroundGuide). Before Spirit Sight, a player's
-- first walk into the wild gets one tip: no hunting yet, look for Lost Ones and offering boxes.
--
-- Spirit hunt tutorial: when Spirit Sight unlocks (once the base loop has been played at home, see
-- HudUnlocks, or at 50 rolls when the intro is off; never on join) everything stops
-- for it: menus close, the HUD except travel and the hunt buttons is hidden (rolling carries on in
-- the background) and it walks through: go to the wild (ground arrows), fast travel exists, F for
-- Spirit Sight, Q to pulse, arrows to the nearest spirit, hold to bind. It plays even with Hints
-- off; Skip ends just this tutorial. Whatever tutorial was showing comes back afterwards.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Config = require(ReplicatedStorage.Shared.Config)
local FirstUpgrade = require(ReplicatedStorage.Shared.FirstUpgrade)
local Format = require(ReplicatedStorage.Shared.Format)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local WorldLayout = require(ReplicatedStorage.Shared.WorldLayout)
local ZoneGates = require(ReplicatedStorage.Shared.ZoneGates)
local Ambience = require(script.Parent.Parent.Effects.Ambience)
local GroundGuide = require(script.Parent.Parent.Effects.GroundGuide)
local SpiritSight = require(script.Parent.Parent.Effects.SpiritSight)
local HuntController = require(script.Parent.Parent.Hunt.HuntController)
local Settings = require(script.Parent.Parent.Settings)

-- Keyboard wording on a computer, button wording on a phone or tablet.
local function pick(keyboard: string, touch: string): string
	return if Settings.IsTouchDevice() then touch else keyboard
end
local HudUnlocks = require(script.Parent.HudUnlocks)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local RollReel = require(script.Parent.RollReel)
local UIKit = require(script.Parent.UIKit)

local Onboarding = {}

type Side = "Right" | "Below" | "Above" | "Left"
-- Target: a descendant name under the screen, or "Menu/Name" for a name inside that menu.
-- Done: polled while the step shows; nil means the step waits for Next (or STEP_SECONDS).
-- Fallback: shown instead while Target is hidden (e.g. its menu is closed).
-- After: runs once when Done passes (not on Skip), with the step that comes next (nil at the end).
-- Where: picks target, side and text every frame instead of Target / Fallback, for a step that
-- follows the player through several screens (nil hides the bubble).
type Prompt = { Target: string, Side: Side, Text: string }
type Step = {
	Target: string,
	Side: Side,
	-- A function is re-read every frame (e.g. a live countdown).
	Text: string | (Player) -> string,
	Done: ((Player) -> boolean)?,
	Fallback: { Target: string, Side: Side, Text: string | (Player) -> string }?,
	After: ((next: any) -> ())?,
	Where: ((Player) -> Prompt?)?,
	Skip: boolean?,
	-- Only in a replay from Settings: the first run has the free upgrade and later tips instead.
	Replay: boolean?,
	-- HudUnlocks gate: shown only once this feature is unlocked (at its unlock, or in a replay).
	Gate: string?,
	-- A descendant name the bubble must stay clear of: placed above it for Side Above (e.g. the
	-- roll reel), left of it for Side Left (e.g. the Backpack button beside Auto Roll).
	Clear: string?,
	-- Shown only when Trigger fires (never in the main run), e.g. "WildEntry".
	Trigger: string?,
	-- Bubble right above its target, with the roll reel lifted above the bubble.
	LiftReel: boolean?,
	-- Done when the target button is pressed (see `pressed`).
	Press: boolean?,
	-- Ground arrows lead to this spot while the step shows (nil from the getter hides them).
	Guide: (() -> Vector3?)?,
	-- Part of the spirit hunt tutorial (only runs when Spirit Sight unlocks).
	Hunt: boolean?,
}

local STEP_SECONDS = 9
local GAP = 16
local BUBBLE_WIDTH = 320
-- Short tips get a narrower bubble (Dec 5 review: a 320 px box for four words dwarfed the button
-- it pointed at). Wide enough for the step count and Skip.
local BUBBLE_MIN_WIDTH = 230
-- One line of text plus the Next/Skip row; longer tips grow (setText).
local BUBBLE_MIN_HEIGHT = 72
-- Padding (10 top + 10 bottom); the Next/Skip row under the text adds its height.
local BUBBLE_PADDING = 20
-- The Next/Skip row, taller on phones (Dec 10 phone pass: 28 px buttons were about 22 px on a
-- phone under the HUD's 0.8 scale, too small for a thumb).
local ROW_HEIGHT = 34
local ROW_COMPACT_HEIGHT = 60
local TEXT_SIZE = 18
-- Wild weight (Ambience) that counts as being out in the wild.
local WILD_AT = 0.6
-- Peace after the tutorial, and between the later tips.
local TIP_GAP_SECONDS = 10
-- The hunt tutorial takes over the screen, so it leaves this long after the last menu closed: about
-- two rolls to enjoy the purchase that opened it (Dec 29 review).
local HUNT_CALM_SECONDS = 8
-- The later tips of the first run (step Trigger -> the setting that remembers it was done).
local LATER_TIPS = { Equip = "EquipTip", Spend = "SpendTip" }

-- Invisible anchor at the top center: world steps point their bubble down from here.
local TOP = "TutorialTopAnchor"
-- On a phone those sit this far down, between the roll card and the right-hand tiles (two tiles and
-- their margin, screen pixels), above the pads.
local BESIDE_REEL_TOP = 40
local BESIDE_REEL_GAP = 8
local RIGHT_TILES_WIDTH = 98
local BESIDE_REEL_MIN_WIDTH = 215
local ZONE_CONTEXT: ZoneGates.Context = {
	Areas = Config.Areas,
	World = Config.World,
	Bands = Config.HuntStreak,
	Gates = Config.ZoneGates,
}

-- The main screen, for Done checks that look at the HUD (set by Start).
local screenRef: ScreenGui? = nil
-- Set when a bind finished since the step started (BindResult).
local sealed = false

local function hudShown(name: string): boolean
	local screen = screenRef
	local object = screen and screen:FindFirstChild(name, true)
	while object and object ~= screen do
		if object:IsA("GuiObject") and not object.Visible then
			return false
		end
		object = object.Parent
	end
	return object ~= nil
end

local function number(player: Player, name: string): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- Values captured when a step starts, for steps that wait for a change.
local startCE = 0
-- Set when the step's target button (Press steps) was pressed since the step started.
local pressed = false

-- Where your own luck tag (LuckTag, a billboard above your head) sits on this screen, roughly:
-- the tag is 250 px wide and, with the next-seal line and a player title, spans about 90 px
-- around a point 2.6 studs above the head. Nil when there is no head or it is off screen.
local function ownTagRect(): Rect?
	local character = Players.LocalPlayer.Character
	local head = character and character:FindFirstChild("Head")
	local camera = workspace.CurrentCamera
	if not (head and head:IsA("BasePart") and camera) then
		return nil
	end
	local point, onScreen = camera:WorldToScreenPoint(head.Position + Vector3.new(0, 2.6, 0))
	if not onScreen then
		return nil
	end
	return Rect.new(point.X - 135, point.Y - 60, point.X + 135, point.Y + 30)
end

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function inWild(): boolean
	local position = rootPosition()
	return position ~= nil and WorldLayout.inWild(Config.World, position.X, position.Z)
end

local function menuShown(name: string): boolean
	local ui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local menu = ui and ui:FindFirstChild(name, true)
	return menu ~= nil and menu:IsA("GuiObject") and menu.Visible
end

-- Further than this from the collect pad (studs), the tip says to tap Home instead of walking.
local FAR_FROM_PAD = 300

-- The collect pad to walk to: one of your pedestals with coins waiting (brightest glow), nearest.
local function collectPad(): Vector3?
	local position = rootPosition()
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if not position or not plots then
		return nil
	end
	local best: Vector3?, bestScore = nil, math.huge
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") ~= Players.LocalPlayer.UserId then
			continue
		end
		local folder = plot:FindFirstChild("Pedestals")
		if not folder then
			continue
		end
		for _, pedestal in folder:GetChildren() do
			local pad = pedestal:FindFirstChild("CollectPad")
			local glow = pedestal:FindFirstChild("CollectGlow")
			local trigger = pedestal:FindFirstChild("CollectTrigger")
			if not (pad and pad:IsA("BasePart") and pad.Transparency < 1 and trigger and trigger:IsA("BasePart")) then
				continue
			end
			-- Ready pads glow brighter (lower transparency): prefer those, then the nearest.
			local glowT = if glow and glow:IsA("BasePart") then glow.Transparency else 1
			local score = glowT * 1000 + (trigger.Position - position).Magnitude
			if score < bestScore then
				best, bestScore = trigger.Position, score
			end
		end
	end
	return best
end

-- Nearest open wild spot (zone gates respected), refreshed once a second.
local wildCache: Vector3? = nil
local wildCachedAt = 0
local function wildSpot(): Vector3?
	if wildCache and os.clock() - wildCachedAt < 1 then
		return wildCache
	end
	local position = rootPosition()
	if not position then
		return nil
	end
	-- Through the street's wild gate (walking straight out would run into the plot's back wall).
	local x, z = WorldLayout.streetGate(Config.Plots, Config.World, Config.Travel.WildDepth)
	local luck = Players.LocalPlayer:GetAttribute("GateLuck")
	x, z = ZoneGates.nearestAllowed(ZONE_CONTEXT, if type(luck) == "number" then luck else 1, x, z, 8, true)
	wildCache, wildCachedAt = Vector3.new(x, position.Y, z), os.clock()
	return wildCache
end

local function nearestSpirit(): Vector3?
	local _, position = HuntController.GetNearestSignalAny()
	return position
end
-- Set when CE goes down (something was bought) since the step first showed.
local spent = false
-- Set when a potion was drunk (one of the counts went down) since the step started.
local drank = false

-- Dec 24 (funnel: 27 of 63 new players with a Rare never bought anything): the Backpack stayed open
-- after Equip Best with no tip showing. It closes by itself once the button's gain has played, and
-- after the first potion once its card has flashed and named the time left.
local EQUIP_CLOSE_SECONDS = 0.9
local DRINK_CLOSE_SECONDS = 1.6
local function closeBackpack(delaySeconds: number)
	local ui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local menu = ui and ui:FindFirstChild("RelicsMenu", true)
	if not (menu and menu:IsA("GuiObject")) then
		return
	end
	-- Closed by the player meanwhile: a Backpack they open again is theirs to close.
	local touched = false
	local connection = menu:GetPropertyChangedSignal("Visible"):Connect(function()
		touched = true
	end)
	task.delay(delaySeconds, function()
		connection:Disconnect()
		if not touched and menu.Visible then
			menu.Visible = false
		end
	end)
end

-- The next Luck rank's price, and whether the player can pay it now.
local function nextLuck(player: Player): (number, boolean)
	local cost = SkillConfig.cost(
		SkillConfig.ById.CoreLuck,
		number(player, "Skill_CoreLuck"),
		BalanceTrials.coreLuckCostOverride(),
		number(player, "Rebirths")
	) or 0
	return cost, number(player, "CE") + 1e-9 >= cost
end

-- Whether the pads are too far to walk to (the wild, the hub): the tip then says to tap Home first.
local function farFromPads(): boolean
	local position, pad = rootPosition(), collectPad()
	return position ~= nil and pad ~= nil and (position - pad).Magnitude > FAR_FROM_PAD
end

-- The first Luck rank the player pays for, from the pads to the price (Dec 24: the tip used to end
-- when Upgrades opened, before anything was bought). Picks up again wherever the player wanders to.
local function luckPrompt(player: Player): Prompt?
	local cost, affordable = nextLuck(player)
	if not menuShown("SkillsMenu") then
		if affordable then
			return { Target = "UpgradesButton", Side = "Above", Text = "Spend your CE: open Upgrades." }
		end
		return {
			Target = TOP,
			Side = "Below",
			Text = if farFromPads()
				then "Your coins (CE) are ready! Tap Home, then walk over your glowing pads."
				else "Your coins (CE) are ready! Walk over your glowing pads.",
		}
	elseif not affordable then
		return {
			Target = "SkillsMenu/Close",
			Side = "Left",
			Text = `Luck costs {Format.number(cost)} CE. Close this and collect more from your pads.`,
		}
	elseif hudShown("CoreLuck_1") then
		return { Target = "SkillsMenu/CoreLuck_Price", Side = "Right", Text = "Tap the price to buy Luck: rarer relics." }
	elseif hudShown("Hubs") then
		return { Target = "SkillsMenu/Resonance", Side = "Below", Text = "Tap Resonance: your Luck is in here." }
	end
	-- Another branch's map.
	return { Target = "SkillsMenu/Back", Side = "Below", Text = "Go back, then tap Resonance." }
end

-- Arrows to the pads while the next Luck rank still has to be collected.
local function guideToLuck(): Vector3?
	local _, affordable = nextLuck(Players.LocalPlayer)
	return if affordable or menuShown("SkillsMenu") then nil else collectPad()
end

-- Something was bought with the player's own CE (the first Luck rank may have been the gift).
local function boughtOwn(player: Player): boolean
	return spent or FirstUpgrade.rankSum(player) >= 2 or (not Config.SkillTreeUI and menuShown("SkillsMenu"))
end

-- Whether the Backpack is showing this page ("RelicsPage" / "ItemsPage"); it opens on the last one used.
local function backpackPage(name: string): boolean
	return menuShown("RelicsMenu") and menuShown(name)
end

-- Equip Best, from the HUD (`open` says why to open the Backpack) to the button.
local function equipPrompt(open: string): Prompt?
	if not menuShown("RelicsMenu") then
		return { Target = "BackpackButton", Side = "Left", Text = open }
	elseif not backpackPage("RelicsPage") then
		return { Target = "RelicsMenu/RelicsTab", Side = "Below", Text = "Tap Relics." }
	end
	-- Left of the button: above it the bubble covered the relic cards it talks about.
	return { Target = "RelicsMenu/EquipBest", Side = "Left", Text = "Tap Equip Best! Better relics earn more CE." }
end

-- The Backpack closes behind Equip Best, unless the next step is in there too.
local function afterEquip(next: any)
	if pressed and not (next and string.find(next.Target, "RelicsMenu/", 1, true)) then
		closeBackpack(EQUIP_CLOSE_SECONDS)
	end
end

-- The first step's rolls are in and the last one has landed (its animation starts a moment after
-- the count goes up). True at once for a player who joined with them behind them.
local landedAfter = 0
local function firstRollsLanded(player: Player): boolean
	if number(player, "TotalScans") < FirstUpgrade.Rolls then
		landedAfter = os.clock() + 0.4
		return false
	end
	return os.clock() >= landedAfter and not RollReel.IsRolling()
end

-- The potion to drink first: Luck when you hold one, else the first you hold. A potion already at
-- the time cap can't be used, so it never counts.
local function potionToDrink(player: Player): ItemConfig.Item?
	for _, item in ItemConfig.Items do
		local ends = player:GetAttribute(`BuffEnds_{item.Id}`)
		local left = if type(ends) == "number" then ends - workspace:GetServerTimeNow() else 0
		if number(player, `Item_{item.Id}`) > 0 and left < ItemConfig.MaxBuffSeconds - 1 then
			return item
		end
	end
	return nil
end

-- The first potion, from the HUD to its Use button (Dec 24, Denis: "make him use a potion").
local function potionPrompt(player: Player): Prompt?
	local item = potionToDrink(player)
	if not item then
		return nil
	elseif not menuShown("RelicsMenu") then
		return { Target = "BackpackButton", Side = "Left", Text = "You got a potion! Open your Backpack to drink it." }
	elseif not backpackPage("ItemsPage") then
		return { Target = "RelicsMenu/ItemsTab", Side = "Below", Text = "Potions live in Items." }
	end
	return { Target = `RelicsMenu/Use_{item.Id}`, Side = "Above", Text = `Tap Use to drink your {item.Name}.` }
end

local STEPS: { Step } = {
	-- The first run: these three (Dec 21 trim, Denis: "the tutorial is too long/boring"; Dec 29).
	-- The beginner's-luck Rare lands by the third roll (Config.BeginnerLuck).
	{
		Target = "RollButton",
		Side = "Above",
		LiftReel = true,
		Text = function(player)
			local left = FirstUpgrade.Rolls - number(player, "TotalScans")
			if left <= 0 then
				return "Here it comes..."
			end
			return if left == 1 then "Draw a relic! 1 more roll." else `Draw a relic! Roll {left} times.`
		end,
		Done = firstRollsLanded,
	},
	{
		-- Pops up above ROLL by itself once that roll has landed (UI/FirstUpgradeButton).
		Target = "FreeUpgrade",
		Side = "Left",
		Text = `{FirstUpgrade.Rolls} rolls done! Tap your free upgrade.`,
		Done = function(player)
			return FirstUpgrade.ofPlayer(player) == "Done"
		end,
	},
	{
		Target = "AutoRoll",
		-- Beside the switch: above it would cover the ROLL button, and right beside it the bubble
		-- covered half the Backpack button, so it keeps clear of the Backpack slot.
		Side = "Left",
		Clear = "BackpackButtonSlot",
		Text = "Let it roll for you: turn on Auto Roll.",
		Done = function(player)
			return player:GetAttribute("AutoRoll") ~= false
		end,
	},
	{
		-- One step from opening the Backpack to the button, so closing it or changing tab on the way
		-- brings the right pointer back.
		Target = "RelicsMenu/EquipBest",
		Replay = true,
		Side = "Left",
		Text = "Put your best relics on pedestals.",
		Where = function()
			return equipPrompt("Relics earn CE on pedestals. Open your Backpack.")
		end,
		Press = true,
		Done = function()
			return pressed
		end,
		After = afterEquip,
	},
	{
		Target = TOP,
		Replay = true,
		Side = "Below",
		-- The spirit tutorial ends in the wild, far from home: walking the arrows back is a trek.
		Text = function()
			if farFromPads() then
				return "Your pedestals fill up with coins (CE). Tap Home, then walk over the glowing pad to collect them!"
			end
			return "Your pedestals fill up with coins (CE). Follow the arrows and walk over the glowing pad to collect them!"
		end,
		Guide = collectPad,
		Done = function(player)
			return number(player, "CE") > startCE + 0.001
		end,
	},
	{
		Target = "ShrineMenu/Upgrade",
		Replay = true,
		Gate = "Pedestals",
		Side = "Below",
		Text = "Upgrade a pedestal to earn more CE.",
		Done = function()
			return spent
		end,
		Fallback = { Target = "ShrineButton", Side = "Right", Text = "Spend your CE: open Pedestals and upgrade one." },
	},
	{
		-- Done once something is bought (any upgrade counts), not when the menu opens.
		Target = "UpgradesButton",
		Replay = true,
		Side = "Above",
		Text = "Core Luck finds rarer relics. Tap it, then Buy.",
		Where = if Config.SkillTreeUI then luckPrompt else nil,
		Guide = guideToLuck,
		Done = boughtOwn,
	},
	-- The later tips of the first run (see `laterTips`): each comes once, when it is useful.
	{
		-- The free placing ends with the free upgrade: from the first better find on it is this button.
		Target = "RelicsMenu/EquipBest",
		Trigger = "Equip",
		Side = "Left",
		Text = "Put your best relics on pedestals.",
		Where = function()
			return equipPrompt("You found a better relic! Open your Backpack to place it.")
		end,
		Press = true,
		Done = function(player)
			return pressed or player:GetAttribute("BetterWaiting") ~= true
		end,
		After = afterEquip,
	},
	{
		Target = "UpgradesButton",
		Trigger = "Spend",
		Side = "Above",
		Text = "Core Luck finds rarer relics. Tap it, then Buy.",
		Where = if Config.SkillTreeUI then luckPrompt else nil,
		Guide = guideToLuck,
		Done = function(player)
			return Settings.Get("SpendTip") ~= "Due" or boughtOwn(player)
		end,
	},
	{
		Target = "GiftButton",
		Gate = "Gifts",
		Side = "Left",
		Text = "Free gifts while you play, even AFK. Claim them here.",
	},
	{
		Target = "CodexButton",
		Gate = "Codex",
		Side = "Right",
		Text = "Every relic you find goes here. Milestones give Luck.",
		Done = function()
			return menuShown("CodexMenu")
		end,
	},
	-- First walk into the wild before Spirit Sight: no hunting yet, but there is plenty to find.
	{
		Target = "NextUnlockChip",
		Trigger = "WildEntry",
		Side = "Below",
		Text = "Spirits stay hidden until Spirit Sight unlocks. For now, find Lost Ones and chiming offering boxes.",
	},
	-- The first potion you hold (Settings "PotionTip", until one is drunk; Dec 14 tester: "maybe indicate
	-- that potions exist and where they are to use it"). Done once one is drunk.
	{
		Target = "BackpackButton",
		Trigger = "Potions",
		Side = "Left",
		Text = "You got a potion! Open your Backpack to drink it.",
		Where = potionPrompt,
		Done = function(player)
			return drank or potionToDrink(player) == nil
		end,
		-- Stays open when the next step is in the Backpack too.
		After = function(next)
			if drank and not (next and string.find(next.Target, "RelicsMenu/", 1, true)) then
				closeBackpack(DRINK_CLOSE_SECONDS)
			end
		end,
	},
}

-- Spirit hunt tutorial (see the header): plays once when Spirit Sight unlocks.
-- Short on purpose: the intro already taught Pulse and Bind, so this only covers what is new
-- (getting to the wild, Spirit Sight) and reminds the keys in one line each.
local HUNT_STEPS: { Step } = {
	{
		Hunt = true,
		-- The Wild button itself (pointing at the whole bar put the arrow under its middle, Home/Hub).
		Target = "WildTravel",
		Side = "Below",
		Text = "Spirit Sight unlocked! Tap Wild to hunt spirits.",
		Guide = wildSpot,
		Fallback = { Target = "TravelBar", Side = "Below", Text = "Spirit Sight unlocked! Tap Wild to hunt spirits." },
		Done = function()
			return inWild()
		end,
	},
	{
		Hunt = true,
		Target = "SpiritSight",
		Side = "Left",
		Text = function()
			return pick("Press F for Spirit Sight.", "Tap Spirit Sight.")
		end,
		Done = function()
			return SpiritSight.IsEnabled()
		end,
	},
	{
		Hunt = true,
		Target = "Pulse",
		Side = "Left",
		Text = function()
			return pick("Press Q to find a spirit, then follow the arrows.", "Tap Pulse to find a spirit, then follow the arrows.")
		end,
		Guide = nearestSpirit,
		Done = function()
			return hudShown("Bind")
		end,
		Fallback = {
			Target = "SpiritSight",
			Side = "Left",
			Text = function()
				return pick("Press F for Spirit Sight again.", "Tap Spirit Sight again.")
			end,
		},
	},
	{
		Hunt = true,
		Target = "Bind",
		Side = "Left",
		Text = function()
			return pick("Hold E to bind it!", "Hold Bind to bind it!")
		end,
		Guide = nearestSpirit,
		Done = function()
			return sealed
		end,
		Fallback = { Target = TOP, Side = "Below", Text = "Get closer to the spirit: the Bind button appears." },
	},
	{
		-- Waits for the seal's results to finish (the bubble hides while they are up), then stays
		-- until you leave the spirit world (it used to time out unseen behind the results).
		Hunt = true,
		Target = "SpiritSight",
		Side = "Left",
		Text = function()
			return pick("Sealed! Every seal gives bonus rolls. Press F to leave.", "Sealed! Every seal gives bonus rolls. Tap Leave Sight.")
		end,
		Done = function()
			return not SpiritSight.IsEnabled()
		end,
	},
}
-- Direct children of the main screen that stay up during the spirit hunt tutorial. Rolling goes
-- on in the background, so a rare find's reveal (card, band, glow, dim, flashes) must still show.
local HUNT_KEEP = {
	-- MenuMotion owns the backdrop: hiding then restoring it here left an invisible full-screen
	-- button over the world after the tutorial (the camera could not be dragged).
	MenuBackdrop = true,
	HintBubble = true,
	-- Gift and potion pops (UI/RewardPop) stay visible during the hunt tutorial.
	RewardPop = true,
	-- The seal's results (the papers) are the payoff of the tutorial's capture. Hiding them meant
	-- they were never seen, and endHunt then "restored" the finished, empty panel (stuck header).
	HuntRolls = true,
	-- Spirit Sight's own HUD lines (signal count, streak, capture summary) are what the hunt
	-- tutorial teaches. They show only in Sight; hiding them here meant endHunt "restored" a line
	-- that Sight had since switched off (the signal line stuck on screen at home).
	SignalInfo = true,
	HuntStreak = true,
	CaptureSummary = true,
	TravelBar = true,
	HuntButtons = true,
	[TOP] = true,
	RevealCard = true,
	RevealBand = true,
	RevealGlow = true,
	RevealDim = true,
	RevealFlash = true,
	RollDim = true,
	RollFlash = true,
}

local ANCHORS: { [Side]: Vector2 } = {
	Right = Vector2.new(0, 0.5),
	Below = Vector2.new(0.5, 0),
	Above = Vector2.new(0.5, 1),
	Left = Vector2.new(1, 0.5),
}
-- Arrow glyph and where it sits on the bubble, pointing back at the target.
local ARROWS: { [Side]: { Text: string, Anchor: Vector2, Position: UDim2 } } = {
	Above = { Text = "▼", Anchor = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2) },
	Below = { Text = "▲", Anchor = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -2) },
	Right = { Text = "◀", Anchor = Vector2.new(1, 0.5), Position = UDim2.new(0, -2, 0.5, 0) },
	Left = { Text = "▶", Anchor = Vector2.new(0, 0.5), Position = UDim2.new(1, 2, 0.5, 0) },
}

-- The side of `target` where the bubble hides least of it once it is kept on screen: `wanted`,
-- unless that would cover the very thing the tip points at (a wide menu leaves no room beside it;
-- Dec 29: the Equip Best tip hid its own button on phones, tablets and laptops).
local function openSide(target: GuiObject, wanted: Side, bubbleSize: Vector2, screenSize: Vector2): Side
	local position, size = target.AbsolutePosition, target.AbsoluteSize
	local gap = GAP + 22
	local function hidden(side: Side): number
		local point = if side == "Right" then Vector2.new(position.X + size.X + gap, position.Y + size.Y / 2)
			elseif side == "Below" then Vector2.new(position.X + size.X / 2, position.Y + size.Y + gap)
			elseif side == "Above" then Vector2.new(position.X + size.X / 2, position.Y - gap)
			else Vector2.new(position.X - gap, position.Y + size.Y / 2)
		local corner = point - ANCHORS[side] * bubbleSize
		local x = math.clamp(corner.X, 8, math.max(8, screenSize.X - bubbleSize.X - 8))
		local y = math.clamp(corner.Y, 8, math.max(8, screenSize.Y - bubbleSize.Y - 8))
		local w = math.min(x + bubbleSize.X, position.X + size.X) - math.max(x, position.X)
		local h = math.min(y + bubbleSize.Y, position.Y + size.Y) - math.max(y, position.Y)
		return math.max(0, w) * math.max(0, h)
	end
	local best, least = wanted, hidden(wanted)
	for _, other in { "Above", "Below", "Right", "Left" } :: { Side } do
		if least <= 0 then
			break
		end
		local area = hidden(other)
		if area < least then
			best, least = other, area
		end
	end
	return best
end

function Onboarding.Start(screen: ScreenGui)
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	screenRef = screen
	local activeSteps: { Step } = {}
	-- Steps for features unlocked from here on wait their turn (one tip at a time).
	local waitingTips: { Step } = {}
	-- Hints was turned back on in Settings: the whole loop, not just the first run's three steps.
	local replay = false
	local function mainSteps(): { Step }
		local list = {}
		for _, step in STEPS do
			if
				not step.Skip
				and (replay or not step.Replay)
				and not step.Trigger
				and not step.Hunt
				and (not step.Gate or HudUnlocks.IsUnlocked(step.Gate))
			then
				table.insert(list, step)
			end
		end
		return list
	end
	activeSteps = mainSteps()

	UIKit.create("Frame", {
		Name = TOP,
		AnchorPoint = Vector2.new(0.5, 0),
		-- Below the unlock banner (top center) so the two never overlap.
		Position = UDim2.new(0.5, 0, 0, 190),
		Size = UDim2.fromOffset(1, 1),
		BackgroundTransparency = 1,
		Parent = screen,
	})
	local bubble = UIKit.create("Frame", {
		Name = "HintBubble",
		Size = UDim2.fromOffset(BUBBLE_WIDTH, BUBBLE_MIN_HEIGHT),
		BackgroundColor3 = colors.Panel,
		BackgroundTransparency = 0.03,
		Visible = false,
		ZIndex = 25,
		Parent = screen,
	}, { UIKit.corner(12), UIKit.padding(10), UIKit.stroke(colors.Gold, 2, 0) })
	UIKit.skinPanel(bubble, colors.Gold)
	UIKit.scaler(bubble)
	-- One guidance voice: the HUD's NEXT card steps aside while a tutorial bubble shows.
	bubble:GetPropertyChangedSignal("Visible"):Connect(function()
		Players.LocalPlayer:SetAttribute("TutorialShowing", bubble.Visible)
	end)
	local infoIcon = Icons.image(bubble, "Info", 30)
	if infoIcon then
		infoIcon.Position = UDim2.fromOffset(-24, -24)
		infoIcon.ZIndex = 27
	end
	local textLabel = UIKit.label({
		TextSize = TEXT_SIZE,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 1, -34),
		ZIndex = 26,
		Parent = bubble,
	})
	local stepLabel = UIKit.label({
		TextSize = 14,
		TextColor3 = colors.SubText,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(60, 28),
		ZIndex = 26,
		Parent = bubble,
	})
	local arrow = UIKit.label({
		Name = "Arrow",
		Text = "▼",
		TextSize = 34,
		TextColor3 = colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.2,
		Size = UDim2.fromOffset(36, 36),
		ZIndex = 27,
		Parent = bubble,
	})

	-- When something was last bought, and when each step first showed: a step that comes back after a
	-- tip or the hunt tutorial still counts what was bought meanwhile, instead of asking again.
	local spentAt = -math.huge
	local firstShown: { [Step]: number } = {}
	local lastCE = number(player, "CE")
	player:GetAttributeChangedSignal("CE"):Connect(function()
		local ce = number(player, "CE")
		if ce < lastCE - 0.5 then
			spent = true
			spentAt = os.clock()
			if Settings.Get("SpendTip") == "Due" then
				Settings.Set("SpendTip", "Seen")
			end
		end
		lastCE = ce
	end)
	for _, item in ItemConfig.Items do
		local name = `Item_{item.Id}`
		local last = number(player, name)
		player:GetAttributeChangedSignal(name):Connect(function()
			local count = number(player, name)
			if count < last then
				drank = true
				-- Only now is the potion tip never needed again (leaving before it keeps it for next time).
				Settings.Set("PotionTip", "Seen")
			end
			last = count
		end)
	end
	local bindResult = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BindResult") :: RemoteEvent
	bindResult.OnClientEvent:Connect(function(result)
		if type(result) == "table" and result.Ok then
			sealed = true
		end
	end)

	-- Grow the bubble to its text so long tips are never cut off (offsets are pre-UIScale, like
	-- the bubble's own size, so the scaler keeps them in step).
	local fittedText = ""
	local fittedWidth = BUBBLE_WIDTH
	local rowHeight = ROW_HEIGHT
	local function setText(text: string, maxWidth: number?)
		local widest = maxWidth or BUBBLE_WIDTH
		if text == fittedText and widest == fittedWidth then
			return
		end
		fittedText, fittedWidth = text, widest
		textLabel.Text = text
		local line = TextService:GetTextSize(text, TEXT_SIZE, textLabel.Font, Vector2.new(10000, 1000))
		local width = math.clamp(math.ceil(line.X) + 24, math.min(BUBBLE_MIN_WIDTH, widest), widest)
		local bounds = TextService:GetTextSize(text, TEXT_SIZE, textLabel.Font, Vector2.new(width - 20, 1000))
		local minHeight = BUBBLE_MIN_HEIGHT + rowHeight - ROW_HEIGHT
		bubble.Size =
			UDim2.fromOffset(width, math.max(minHeight, math.ceil(bounds.Y) + BUBBLE_PADDING + rowHeight + 4))
	end

	local index = 0
	local token = 0
	local running = false
	-- "main" (tutorial and unlock tips) or "hunt" (the spirit hunt tutorial).
	local mode = "main"
	local endHunt: () -> ()
	-- Spirit Sight has just unlocked: its tutorial starts any moment, so no other tip does.
	local huntDue = false
	-- When the last tutorial, tip or hunt tutorial ended (the later tips keep their distance).
	local quietSince = os.clock()

	local triggered: { [string]: boolean } = {}
	-- The first purchase with the player's own CE matters more than the unlock tips (Codex, Gifts):
	-- those wait while its tip is still to come (see the later tips below).
	local function spendTipNext(): boolean
		return not triggered.Spend
			and Settings.Get("SpendTip") == "Due"
			and Settings.Get("Hints") == "Unlocks"
			and number(player, "Rebirths") == 0
			and FirstUpgrade.ofPlayer(player) == "Done"
			and FirstUpgrade.rankSum(player) <= 1
	end

	local startTips: () -> ()
	-- Done with the steps: the tutorial leaves unlock tips on; tips just wait for the next unlock.
	local function finish()
		running = false
		quietSince = os.clock()
		token += 1
		bubble.Visible = false
		screen:SetAttribute("ReelLift", nil)
		GroundGuide.SetTarget(nil)
		player:SetAttribute("TutorialTarget", nil)
		if Settings.Get("Hints") == "On" then
			Settings.Set("Hints", "Unlocks")
		end
		task.defer(startTips)
	end
	local showStep: (number) -> ()
	-- Skip. In the first run it only leaves these steps: the free upgrade and the later tips still
	-- come (Dec 29: 58% press it, and got no help after that). On the Equip Best or first purchase
	-- tip it skips just that one, for good. Anywhere else (an unlock tip, a replay) it turns every
	-- tip off (the unlock banners still play).
	local function skip()
		local step = activeSteps[index]
		local own = step and step.Trigger and LATER_TIPS[step.Trigger]
		if own then
			Settings.Set(own, "Seen")
			showStep(index + 1)
			return
		end
		local firstRun = Settings.Get("Hints") == "On" and not replay
		table.clear(waitingTips)
		finish()
		if not firstRun then
			Settings.Set("Hints", "Off")
		end
	end

	local nextButton = UIKit.button({
		Text = "Next",
		TextSize = 15,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -35, 1, -14),
		Size = UDim2.fromOffset(70, 28),
		ZIndex = 26,
		Parent = bubble,
	})
	UIKit.skinButton(nextButton, "Gold")
	local skipButton = UIKit.button({
		Text = "Skip",
		TextSize = 13,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -35, 1, -14),
		Size = UDim2.fromOffset(64, 28),
		ZIndex = 26,
		Parent = bubble,
	}, function()
		if mode == "hunt" then
			endHunt()
		else
			skip()
		end
	end)
	UIKit.skinButton(skipButton, "Dark")

	-- Next sits in the bottom-right corner; Skip takes its place when there is no Next, else sits
	-- to its left.
	local function placeButtons()
		local compact = rowHeight > ROW_HEIGHT
		local buttonHeight = rowHeight - 6
		local nextWidth = if compact then 92 else 70
		local skipWidth = if compact then 84 else 64
		local y = -math.round(buttonHeight / 2)
		nextButton.Size = UDim2.fromOffset(nextWidth, buttonHeight)
		nextButton.Position = UDim2.new(1, -nextWidth / 2, 1, y)
		nextButton.TextSize = if compact then 18 else 15
		skipButton.Size = UDim2.fromOffset(skipWidth, buttonHeight)
		local skipX = if nextButton.Visible then -(nextWidth + 10 + skipWidth / 2) else -nextWidth / 2
		skipButton.Position = UDim2.new(1, skipX, 1, y)
		skipButton.TextSize = if compact then 16 else 13
		textLabel.Size = UDim2.new(1, 0, 1, -rowHeight)
		stepLabel.Size = UDim2.fromOffset(60, buttonHeight)
	end
	UIKit.watchCompact(function(compact)
		rowHeight = if compact then ROW_COMPACT_HEIGHT else ROW_HEIGHT
		placeButtons()
		local text = fittedText
		fittedText = ""
		if text ~= "" then
			setText(text)
		end
	end)

	function showStep(stepIndex: number)
		if stepIndex > #activeSteps then
			if mode == "hunt" then
				endHunt()
			else
				finish()
			end
			return
		end
		index = stepIndex
		token += 1
		local myToken = token
		local step = activeSteps[stepIndex]
		firstShown[step] = firstShown[step] or os.clock()
		spent = spentAt > firstShown[step]
		drank = false
		sealed = false
		pressed = false
		startCE = number(player, "CE")
		GroundGuide.SetTarget(step.Guide)
		if not step.LiftReel then
			screen:SetAttribute("ReelLift", nil)
		end
		stepLabel.Text = `{stepIndex}/{#activeSteps}`
		-- Skip on a later tip leaves just that one.
		skipButton.Text = if step.Trigger and LATER_TIPS[step.Trigger] then "Skip tip" else "Skip"
		-- Action steps wait for the action (Skip leaves the tutorial); tips have Next.
		nextButton.Visible = step.Done == nil
		placeButtons()
		Motion.shine(bubble, 0.6)
		if step.Done == nil then
			task.delay(STEP_SECONDS, function()
				if running and token == myToken then
					showStep(stepIndex + 1)
				end
			end)
		end
	end
	nextButton.Activated:Connect(function()
		showStep(index + 1)
	end)

	local function begin()
		if running then
			return
		end
		running = true
		-- Which features are still locked decides the steps: wait until HudUnlocks knows.
		local waited = 0
		while not HudUnlocks.IsReady() and waited < 20 do
			waited += task.wait(0.25)
		end
		if not running then
			return
		end
		activeSteps = mainSteps()
		table.clear(firstShown)
		-- Returning to the tips skips action steps the player has already done.
		local first = 1
		while first <= #activeSteps and activeSteps[first].Done and (activeSteps[first].Done :: any)(player) do
			first += 1
		end
		showStep(first)
	end

	local function shown(object: Instance): boolean
		local current: Instance? = object
		while current and current ~= screen do
			if current:IsA("GuiObject") and not current.Visible then
				return false
			end
			current = current.Parent
		end
		return current == screen
	end

	local function find(path: string): GuiObject?
		local menuName, name = string.match(path, "^(.-)/(.+)$")
		local root: Instance? = screen
		if menuName then
			root = screen:FindFirstChild(menuName, true)
		end
		local target = root and root:FindFirstChild(name or path, true)
		return if target and target:IsA("GuiObject") and shown(target) then target else nil
	end

	-- While a menu is open only hints pointing inside it show; anything else would cover it.
	local function menuOpen(): boolean
		for _, child in screen:GetChildren() do
			if child:IsA("GuiObject") and child.Visible and child:GetAttribute("Modal") then
				return true
			end
		end
		return false
	end

	local pressHooked: GuiButton? = nil
	local pressConnection: RBXScriptConnection? = nil
	local checkElapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		local step = activeSteps[index]
		if not running or not step then
			-- No bubble up: never leave the roll lifted (Dec 5: a lift left behind by a skipped
			-- step kept the auto-roll card floating mid-screen instead of on the ROLL box).
			if screen:GetAttribute("ReelLift") ~= nil then
				screen:SetAttribute("ReelLift", nil)
			end
			return
		end
		checkElapsed += dt
		if step.Done and checkElapsed >= 0.2 then
			checkElapsed = 0
			if step.Done(player) then
				Motion.pop(bubble, 0, 0.3)
				if step.After then
					step.After(activeSteps[index + 1])
				end
				showStep(index + 1)
				return
			end
		end
		-- HudUnlocks shows a still-locked HUD entry as soon as the tutorial points at it.
		local prompt = if step.Where then step.Where(player) else nil
		local targetName = if prompt then prompt.Target else step.Target
		if player:GetAttribute("TutorialTarget") ~= targetName then
			player:SetAttribute("TutorialTarget", targetName)
		end
		local target = if step.Where and not prompt then nil else find(targetName)
		local side, text = step.Side, (if type(step.Text) == "function" then (step.Text :: any)(player) else step.Text) :: string
		if prompt then
			side, text = prompt.Side, prompt.Text
		end
		if not target and step.Fallback then
			target = find(step.Fallback.Target)
			local fallbackText = step.Fallback.Text
			side, text = step.Fallback.Side, (if type(fallbackText) == "function" then (fallbackText :: any)(player) else fallbackText) :: string
		end
		local inMenu = string.find(targetName, "/", 1, true) ~= nil and target ~= nil and find(targetName) ~= nil
		-- A rare find's reveal, or the bonus rolls after a seal, has the screen: the tip waits behind
		-- it (the hunt tutorial too: nothing to point at while the seal's results are up).
		local reveal = screen:FindFirstChild("RevealCard")
		local bonus = screen:FindFirstChild("HuntRolls")
		local revealing = (reveal ~= nil and reveal:IsA("GuiObject") and reveal.Visible)
			or (bonus ~= nil and bonus:IsA("GuiObject") and bonus.Visible)
		if not target or revealing or (menuOpen() and not inMenu) then
			bubble.Visible = false
			screen:SetAttribute("ReelLift", nil)
			return
		end
		-- Press steps: listen to the step's own button (once per button instance), not to a button on
		-- the way to it: opening the Backpack is not pressing Equip Best.
		if step.Press and targetName == step.Target and target:IsA("GuiButton") and pressHooked ~= target then
			pressHooked = target
			if pressConnection then
				pressConnection:Disconnect()
			end
			pressConnection = target.Activated:Connect(function()
				pressed = true
			end)
		end
		-- On a phone the middle of the screen is ROLL's: at home a world step goes beside the roll card.
		local reel = screen:FindFirstChild("RollReel")
		local besideReel = target.Name == TOP and mode ~= "hunt" and UIKit.isCompact() and reel and reel:IsA("GuiObject")
		local besideX = 0
		if besideReel then
			local card = reel :: GuiObject
			besideX = card.AbsolutePosition.X + card.AbsoluteSize.X + BESIDE_REEL_GAP
			local room = screen.AbsoluteSize.X - RIGHT_TILES_WIDTH - besideX
			local pixels = math.max(bubble.AbsoluteSize.X / math.max(bubble.Size.X.Offset, 1), 0.01)
			setText(text, math.clamp(math.floor(room / pixels), BESIDE_REEL_MIN_WIDTH, BUBBLE_WIDTH))
		else
			setText(text)
		end
		if target.Name ~= TOP then
			side = openSide(target, side, bubble.AbsoluteSize, screen.AbsoluteSize)
		end
		bubble.AnchorPoint = if besideReel then Vector2.zero else ANCHORS[side]
		local shape = ARROWS[side]
		arrow.Text = shape.Text
		-- Top-anchored world steps point at nothing on screen: no arrow.
		arrow.Visible = target.Name ~= TOP
		arrow.AnchorPoint = shape.Anchor
		-- The arrow bobs toward the target.
		local bob = math.sin(os.clock() * 6) * 5
		local push = if side == "Above" then UDim2.fromOffset(0, bob)
			elseif side == "Below" then UDim2.fromOffset(0, -bob)
			elseif side == "Right" then UDim2.fromOffset(-bob, 0)
			else UDim2.fromOffset(bob, 0)
		arrow.Position = shape.Position + push
		local position, size = target.AbsolutePosition, target.AbsoluteSize
		local gap = GAP + 22
		local point = if side == "Right"
			then Vector2.new(position.X + size.X + gap, position.Y + size.Y / 2)
			elseif side == "Below" then Vector2.new(position.X + size.X / 2, position.Y + size.Y + gap)
			elseif side == "Above" then Vector2.new(position.X + size.X / 2, position.Y - gap)
			else Vector2.new(position.X - gap, position.Y + size.Y / 2)
		if besideReel then
			point = Vector2.new(besideX, BESIDE_REEL_TOP)
		end
		-- Stay above a frame the player must see (the roll reel shows what each roll found).
		local clear = step.Clear and target == find(targetName) and screen:FindFirstChild(step.Clear, true)
		if side == "Above" and clear and clear:IsA("GuiObject") then
			point = Vector2.new(point.X, math.min(point.Y, clear.AbsolutePosition.Y - (GAP + 22)))
		elseif side == "Left" and clear and clear:IsA("GuiObject") then
			point = Vector2.new(math.min(point.X, clear.AbsolutePosition.X - GAP), point.Y)
		end
		-- Keep the whole bubble on screen (a target near an edge would push it off).
		local bubbleSize = bubble.AbsoluteSize
		local screenSize = screen.AbsoluteSize
		local anchor = bubble.AnchorPoint
		local left = point.X - anchor.X * bubbleSize.X
		local top = point.Y - anchor.Y * bubbleSize.Y
		local shiftX = math.clamp(left, 8, math.max(8, screenSize.X - bubbleSize.X - 8)) - left
		local shiftY = math.clamp(top, 8, math.max(8, screenSize.Y - bubbleSize.Y - 8)) - top
		-- Top-anchored world steps: never cover your own luck tag (the label above your head that
		-- names your seal). If the bubble would, it slides sideways clear of it.
		if target.Name == TOP and not besideReel then
			local tag = ownTagRect()
			if tag then
				local x0, y0 = left + shiftX, top + shiftY
				local x1, y1 = x0 + bubbleSize.X, y0 + bubbleSize.Y
				if x0 < tag.Max.X and x1 > tag.Min.X and y0 < tag.Max.Y and y1 > tag.Min.Y then
					local toLeft = tag.Min.X - GAP - x1
					local toRight = tag.Max.X + GAP - x0
					local roomLeft = tag.Min.X - GAP - bubbleSize.X >= 8
					shiftX += if roomLeft or x0 + toRight + bubbleSize.X > screenSize.X - 8 then toLeft else toRight
					shiftX = math.clamp(left + shiftX, 8, math.max(8, screenSize.X - bubbleSize.X - 8)) - left
				end
			end
		end
		bubble.Position = UDim2.fromOffset(point.X + shiftX, point.Y + shiftY)
		-- The arrow stays level with the target when the bubble had to slide. Its offsets are inside
		-- the bubble's UIScale, so screen pixels are divided by that scale.
		-- Only along its own edge, and never past the bubble's corners (Dec 10 phone pass: on a small
		-- phone the bubble slid sideways over its target and a side arrow followed it inside, onto Skip).
		local scale = math.max(bubbleSize.X / math.max(bubble.Size.X.Offset, 1), 0.01)
		if side == "Left" or side == "Right" then
			local room = math.max(bubble.Size.Y.Offset / 2 - 14, 0)
			arrow.Position += UDim2.fromOffset(0, math.clamp(-shiftY / scale, -room, room))
		else
			local room = math.max(bubble.Size.X.Offset / 2 - 14, 0)
			arrow.Position += UDim2.fromOffset(math.clamp(-shiftX / scale, -room, room), 0)
		end
		bubble.Visible = true
		-- Roll steps lift the reel so its bottom clears the bubble's top. Any other bubble that would
		-- sit on the roll card (the last find) lifts it the same way, so a tip never hides a roll.
		if reel and reel:IsA("GuiObject") then
			local current = screen:GetAttribute("ReelLift")
			local lifted = if type(current) == "number" then current else 0
			local reelTop = reel.AbsolutePosition.Y + lifted
			local reelBottom = reelTop + reel.AbsoluteSize.Y
			local bubbleLeft = point.X + shiftX - bubble.AnchorPoint.X * bubbleSize.X
			local bubbleTop = point.Y + shiftY - bubble.AnchorPoint.Y * bubbleSize.Y
			local overlaps = reel.Visible
				and bubbleLeft < reel.AbsolutePosition.X + reel.AbsoluteSize.X
				and bubbleLeft + bubbleSize.X > reel.AbsolutePosition.X
				and bubbleTop < reelBottom
				and bubbleTop + bubbleSize.Y > reelTop
			if step.LiftReel or overlaps then
				screen:SetAttribute("ReelLift", math.max(0, reelBottom - (bubbleTop - 6)))
			elseif current ~= nil then
				screen:SetAttribute("ReelLift", nil)
			end
		end
	end)

	-- Unlock tips: shown one feature at a time, after the main tutorial, only while Hints is not Off.
	function startTips()
		if running or huntDue or #waitingTips == 0 or Settings.Get("Hints") == "Off" or spendTipNext() then
			return
		end
		running = true
		activeSteps = table.clone(waitingTips)
		table.clear(waitingTips)
		showStep(1)
	end
	-- Spirit hunt tutorial: hides everything but travel and the hunt buttons, and remembers what
	-- other code wanted visible meanwhile so it can be put back afterwards.
	local huntHidden: { [GuiObject]: boolean } = {}
	local huntConnections: { RBXScriptConnection } = {}
	local savedRun: { Steps: { Step }, Index: number, Running: boolean }? = nil
	local function startHunt()
		if mode == "hunt" then
			return
		end
		savedRun = { Steps = activeSteps, Index = index, Running = running }
		mode = "hunt"
		-- HuntController skips its own Spirit Sight hint while the tutorial explains the same.
		player:SetAttribute("HuntTutorial", true)
		token += 1
		for _, child in screen:GetChildren() do
			if not child:IsA("GuiObject") or HUNT_KEEP[child.Name] then
				continue
			end
			local gui = child :: GuiObject
			-- Open menus close for good; the HUD comes back as it was.
			huntHidden[gui] = gui.Visible and not gui:GetAttribute("Modal")
			gui.Visible = false
			table.insert(
				huntConnections,
				gui:GetPropertyChangedSignal("Visible"):Connect(function()
					if mode == "hunt" and gui.Visible then
						huntHidden[gui] = not gui:GetAttribute("Modal")
						gui.Visible = false
					end
				end)
			)
		end
		running = true
		activeSteps = table.clone(HUNT_STEPS)
		showStep(1)
	end
	function endHunt()
		if mode ~= "hunt" then
			return
		end
		mode = "main"
		huntDue = false
		quietSince = os.clock()
		player:SetAttribute("HuntTutorial", nil)
		for _, connection in huntConnections do
			connection:Disconnect()
		end
		table.clear(huntConnections)
		for gui, visible in huntHidden do
			if gui.Parent then
				gui.Visible = visible
			end
		end
		table.clear(huntHidden)
		GroundGuide.SetTarget(nil)
		local saved = savedRun
		savedRun = nil
		if saved and saved.Running and saved.Steps[saved.Index] and not saved.Steps[saved.Index].Hunt then
			activeSteps = saved.Steps
			showStep(saved.Index)
		else
			running = false
			token += 1
			bubble.Visible = false
			player:SetAttribute("TutorialTarget", nil)
			task.defer(startTips)
		end
	end

	HudUnlocks.Unlocked:Connect(function(gateId: string, announced: boolean)
		-- Spirit Sight's own unlock stops everything for the hunt tutorial (even with Hints off).
		if gateId == "Hunt" and announced then
			-- Not over an open menu: the last home step opens Upgrades to tap the Luck tile, and
			-- finishing that step is what opens Spirit Sight, so the menu would shut 2.5 s after it
			-- opened (Dec 11 walkthrough). Wait until the player closes it.
			huntDue = true
			task.delay(2.5, function()
				local calmSince = os.clock()
				while mode ~= "hunt" and os.clock() - calmSince < HUNT_CALM_SECONDS do
					if menuOpen() then
						calmSince = os.clock()
					end
					task.wait(0.5)
				end
				startHunt()
			end)
			return
		end
		-- Join-time and "everything unlocked" opens are silent: veterans get no tips.
		if not announced or Settings.Get("Hints") == "Off" then
			return
		end
		for _, step in STEPS do
			if step.Gate == gateId and not step.Skip and not step.Hunt and not step.Replay then
				table.insert(waitingTips, step)
			end
		end
		-- After the unlock banner has had its moment; during the tutorial they follow its last step.
		task.delay(2.5, startTips)
	end)

	-- Event tips (Trigger): they matter now, so they cut in front of the step showing, which
	-- comes back once the tip is read.
	local function fire(trigger: string)
		if triggered[trigger] or Settings.Get("Hints") == "Off" then
			return
		end
		triggered[trigger] = true
		-- In another menu the tip could not show, and it would take away the step's own pointer there
		-- (the first Luck purchase): it waits until that menu closes.
		while menuOpen() and not menuShown("RelicsMenu") do
			task.wait(0.5)
		end
		local tips = {}
		for _, step in STEPS do
			if step.Trigger == trigger then
				table.insert(tips, step)
			end
		end
		-- The hunt tutorial hides the Backpack and the rest of the HUD, so a tip cut in there could
		-- never be finished (a potion can drop from its own capture): it waits for the end instead.
		if running and mode ~= "hunt" and activeSteps[index] then
			for offset, step in tips do
				table.insert(activeSteps, index + offset - 1, step)
			end
			showStep(index)
		elseif running then
			for _, step in tips do
				table.insert(waitingTips, step)
			end
		else
			-- By itself, before the unlock tips still waiting (`finish` starts those).
			running = true
			activeSteps = tips
			showStep(1)
		end
	end
	-- First walk into the wild while Spirit Sight is still locked (once a session). Never during the
	-- intro hunt: its glade counts as wild, so after the intro it waits until the player has been
	-- sent home (out of the wild once) before it can fire.
	task.spawn(function()
		local beenHome = false
		while not triggered.WildEntry do
			task.wait(1)
			local wild = Ambience.WildWeight() >= WILD_AT
			if player:GetAttribute("IntroPending") == true then
				beenHome = false
			elseif not wild then
				beenHome = true
			end
			if beenHome and HudUnlocks.IsReady() and not HudUnlocks.IsUnlocked("Hunt") and wild then
				fire("WildEntry")
			elseif HudUnlocks.IsReady() and HudUnlocks.IsUnlocked("Hunt") then
				-- Spirit Sight is open: the sealing tutorial covers the wild from here.
				break
			end
		end
	end)

	-- The potion tip: the first time a potion is in the Backpack, until one has been drunk.
	task.spawn(function()
		local waited = 0
		while player:GetAttribute("Setting_PotionTip") == nil and waited < 20 do
			waited += task.wait(0.5)
		end
		local function check()
			if Settings.Get("PotionTip") ~= "Due" or Settings.Get("Hints") == "Off" or not HudUnlocks.IsReady() then
				return
			end
			if potionToDrink(player) then
				fire("Potions")
			end
		end
		for _, item in ItemConfig.Items do
			player:GetAttributeChangedSignal(`Item_{item.Id}`):Connect(check)
		end
		-- Hints turned back on later: a potion already held still gets its tip.
		player:GetAttributeChangedSignal("Setting_Hints"):Connect(check)
		-- Potions already held at join (a code, the Starter Pack) count once the HUD is ready.
		while not HudUnlocks.IsReady() do
			task.wait(1)
		end
		task.wait(8)
		check()
	end)

	-- The rest of the old tutorial, one tip at a time (Dec 29), for a player who has the free upgrade:
	-- first Equip Best, once a better relic waits in the Backpack; then the pads and the Upgrades
	-- menu, once there is enough CE for the next Luck rank. Each until it has been done once (the
	-- "EquipTip" and "SpendTip" settings), and never on top of something else.
	task.spawn(function()
		while true do
			task.wait(1)
			if
				player:GetAttribute("LoadingDone") ~= true
				or not HudUnlocks.IsReady()
				or FirstUpgrade.ofPlayer(player) ~= "Done"
			then
				quietSince = os.clock()
				continue
			end
			local equipDue, spendDue = Settings.Get("EquipTip") == "Due", Settings.Get("SpendTip") == "Due"
			if number(player, "Rebirths") > 0 or not (equipDue or spendDue) then
				break
			end
			if
				running
				or huntDue
				or mode == "hunt"
				or os.clock() - quietSince < TIP_GAP_SECONDS
				or Settings.Get("Hints") ~= "Unlocks"
			then
				continue
			end
			if equipDue and not triggered.Equip and player:GetAttribute("BetterWaiting") == true then
				fire("Equip")
			elseif spendDue and not triggered.Spend and FirstUpgrade.rankSum(player) <= 1 then
				local cost = nextLuck(player)
				if number(player, "CE") + number(player, "StoredCE") >= cost then
					fire("Spend")
				end
			end
		end
	end)

	-- Wait for the saved value before deciding, so returning players never see a flash of tips.
	task.spawn(function()
		local waited = 0
		while player:GetAttribute("Setting_Hints") == nil and waited < 20 do
			waited += task.wait(0.5)
		end
		local first = true
		Settings.Watch("Hints", function(value)
			-- The first value is the saved one; "On" after that is a replay from Settings.
			replay = not first
			first = false
			if value == "On" then
				if replay and mode ~= "hunt" then
					-- Whatever tip is up makes room: the replay covers it.
					running = false
					table.clear(waitingTips)
				end
				begin()
			elseif value == "Off" and running and mode ~= "hunt" then
				running = false
				bubble.Visible = false
				screen:SetAttribute("ReelLift", nil)
				GroundGuide.SetTarget(nil)
				player:SetAttribute("TutorialTarget", nil)
			end
		end)
	end)
end

return Onboarding
