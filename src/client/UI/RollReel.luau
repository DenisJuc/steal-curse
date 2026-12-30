-- The roll animation above the bottom bar (Slice 9, restyled). Every reward is already rolled and
-- saved by the server; the animation only plays out to it, in the style picked in Settings
-- ("RollStyle": Omikuji, Flicker or Flame, see UI/RollStyles). Plain scan batches (up to
-- Config.Scan.MaxCatchUpScans finds) and Fortune Slips (free gifts, PlaytimeService) roll first and
-- land on the rarest find; big batches skip the roll. Other batches that arrive while a roll is
-- playing (a gift relic) wait for it to land. A hunt's batch (capture + bonus finds) waits for HuntController, which rolls it on
-- the hunt papers (HuntRolls) after the capture animation.
-- This module owns the DiscoveryResult connection for the feed and the reveals: they receive each
-- batch through RollReel.OnResults once the roll has landed (right away when there is no roll).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local ReelStrip = require(ReplicatedStorage.Shared.ReelStrip)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local Settings = require(script.Parent.Parent.Settings)
local RollKit = require(script.Parent.RollStyles.RollKit)
local UIKit = require(script.Parent.UIKit)
local HuntRolls = require(script.Parent.HuntRolls)

local DiscoveryResult = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DiscoveryResult") :: RemoteEvent

local RollReel = {}

local STYLES: { [string]: { new: (GuiObject) -> RollKit.Style } } = {
	Flicker = require(script.Parent.RollStyles.Flicker),
	Flame = require(script.Parent.RollStyles.Flame),
	Omikuji = require(script.Parent.RollStyles.Omikuji),
}
-- How long the result stays up after landing (longer while the tutorial points at ROLL).
local HOLD_SECONDS = 1.8
local TUTORIAL_HOLD_SECONDS = 3.2
-- A tap on ROLL shows its card even in Spirit Sight (which turns the roll off): results within
-- this many seconds of the tap count as that roll.
local MANUAL_WINDOW = 2
-- Gap between the roll and the top of the bottom bar (room for the stamina bar, SprintController).
local LIFT = 30

local roster: { ReelStrip.Entry } = {}
for _, relic in RelicConfig.Relics do
	table.insert(roster, { Id = relic.Id, Tier = relic.Tier })
end
local stripOptions = {
	Length = Config.Roll.StripLength,
	LandIndex = Config.Roll.LandIndex,
	TierWeights = Config.Roll.TeaserTierWeights,
}

-- A hunt's batch waits this long for HuntController to take it (after the capture animation)
-- before it is shown the plain way.
local HUNT_WAIT_SECONDS = 20

local listeners: { ({ any }, boolean) -> () } = {}
local rng = Random.new()
local style: RollKit.Style? = nil
local spinning = false
local spinTicket = 0
-- os.clock() when the playing roll lands.
local landAt = 0
local enabled = true
local manualAt = -math.huge
local reelFrame: Frame? = nil
-- Finds that came with the roll playing now: its own batch (catch-up scans) plus scan batches that
-- landed while it spun (fast rolls). More than one shows an "x3 ROLLS AT ONCE" pill when it lands
-- (Dec 14 tester: 2-3 rolls at the same time with nothing saying why).
local rollFinds = 0
local multiPill: Frame? = nil
local multiText: TextLabel? = nil
local pendingHunt: { any }? = nil
-- A Fortune Slip has the stage (Dec 11, Denis: "it went over what I was rolling so it was
-- skipped"): from its roll until its reveal card is closed (RollReel.ReleaseSlip), other batches
-- wait here instead of rolling over it. SLIP_MAX_HOLD is the safety net.
local slipFocus = 0
local slipWaiting: { any } = {}
local SLIP_MAX_HOLD = 60
local SLIP_EXTRA_SECONDS = 1.2
local onResults: (results: any) -> ()

local function nextNumber(): number
	return rng:NextNumber()
end

local function tierIndex(relicId: string): number
	local relic = RelicConfig.ById[relicId]
	return if relic then RarityConfig.IndexById[relic.Tier] or 0 else 0
end

-- `hunt` marks a hunt's batch that has already been rolled on the papers (HuntRolls).
local function dispatch(results: { any }, hunt: boolean?)
	for _, listener in listeners do
		task.spawn(listener, results, hunt == true)
	end
end

local function isHunt(results: { any }): boolean
	for _, result in results do
		if type(result) == "table" and result.Source == "Capture" then
			return true
		end
	end
	return false
end

local function rollSeconds(): number
	local interval = Players.LocalPlayer:GetAttribute("ScanInterval")
	return ReelStrip.duration(
		tostring(Settings.Get("RollAnimation")),
		if type(interval) == "number" then interval else Config.Scan.BaseIntervalSeconds,
		Config.Roll
	)
end

-- Plays the roll; returns its full length (rare results get a hush before landing).
local function spin(target: { Id: string, Mutation: string? }, seconds: number): number
	local current = style
	if not current then
		return 0
	end
	spinTicket += 1
	local ticket = spinTicket
	spinning = true
	-- The last roll's "xN ROLLS AT ONCE" goes with it (its own hide is skipped once a new roll starts).
	if multiPill then
		multiPill.Visible = false
	end
	local result = RollKit.info(target.Id, target.Mutation)
	local suspense = RollKit.suspense(result) * (if Settings.Get("RollAnimation") == "Fast" then 0.5 else 1)
	seconds += suspense
	landAt = os.clock() + seconds
	current.Play({
		Result = result,
		Teasers = ReelStrip.strip(target.Id, nextNumber, roster, stripOptions),
		Seconds = seconds,
		Suspense = suspense,
	})
	task.delay(seconds, function()
		if spinTicket ~= ticket then
			return
		end
		spinning = false
		local finds = rollFinds
		rollFinds = 0
		if finds > 1 and multiPill and multiText then
			multiText.Text = `x{finds} ROLLS AT ONCE`
			multiPill.Visible = true
			task.delay(HOLD_SECONDS + suspense, function()
				if spinTicket == ticket and multiPill then
					multiPill.Visible = false
				end
			end)
		end
		local screen = reelFrame and reelFrame.Parent
		local tutorial = screen ~= nil and screen:GetAttribute("ReelLift") ~= nil
		task.delay((if tutorial then TUTORIAL_HOLD_SECONDS else HOLD_SECONDS) + suspense * 1.5, function()
			if spinTicket == ticket and style then
				style.Hide()
			end
		end)
	end)
	return seconds
end

-- Sources the roll plays for: plain scans and Fortune Slips.
local ROLLED_SOURCES = { Scan = true, ["Fortune Slip"] = true }

-- A scan or Fortune Slip batch the roll can play for: returns the rarest find, else nil.
local function rollTarget(results: { any }): any?
	if #results == 0 or #results > Config.Scan.MaxCatchUpScans then
		return nil
	end
	local best = nil
	for _, result in results do
		if type(result) ~= "table" or not ROLLED_SOURCES[result.Source] or type(result.Id) ~= "string" then
			return nil
		end
		if not best or tierIndex(result.Id) > tierIndex(best.Id) then
			best = result
		end
	end
	return best
end

local function releaseSlip(ticket: number)
	if slipFocus ~= ticket then
		return
	end
	slipFocus = 0
	local waiting = slipWaiting
	slipWaiting = {}
	for _, results in waiting do
		onResults(results)
	end
end

-- Dec 21 (Denis: free rolls "should roll like when u hunt", not just land in the Backpack): a
-- bounty's or offering box's reward rolls play on the hunt's papers (HuntRolls), one batch at a
-- time and never over a hunt's own, then reach the feed and reveals like a hunt's finds.
local REWARD_TITLES = { Bounty = "Bounty reward", Offering = "Offering" }
local rewardBusy = false
local mainScreen: ScreenGui? = nil
-- A menu is open (the Bounties board where the reward was claimed): the papers wait until it closes.
local function menuOpen(): boolean
	for _, child in if mainScreen then mainScreen:GetChildren() else {} do
		if child:IsA("GuiObject") and child.Visible and child:GetAttribute("Modal") then
			return true
		end
	end
	return false
end
local rewardWaiting: { { any } } = {}
local function rewardTitle(results: { any }): string?
	for _, result in results do
		if type(result) == "table" and REWARD_TITLES[result.Source] then
			return `{REWARD_TITLES[result.Source]}!  +{#results} rolls`
		end
	end
	return nil
end
local playReward: (results: { any }) -> ()
function playReward(results: { any })
	if rewardBusy then
		table.insert(rewardWaiting, results)
		return
	end
	rewardBusy = true
	task.spawn(function()
		-- Never cut a hunt's papers short, nor roll behind an open menu (at most ~20 s, then roll).
		local deadline = os.clock() + 60
		while (HuntRolls.IsPlaying() or menuOpen()) and os.clock() < deadline do
			task.wait(0.25)
		end
		HuntRolls.Play(results, { Title = rewardTitle(results) }, function()
			dispatch(results, true)
			rewardBusy = false
			local nextBatch = table.remove(rewardWaiting, 1)
			if nextBatch then
				playReward(nextBatch)
			end
		end)
	end)
end

function onResults(results: any)
	if type(results) ~= "table" then
		return
	end
	if rewardTitle(results) then
		playReward(results)
		return
	end
	if isHunt(results) then
		if pendingHunt then
			dispatch(pendingHunt)
		end
		pendingHunt = results
		task.delay(HUNT_WAIT_SECONDS, function()
			if pendingHunt == results then
				pendingHunt = nil
				dispatch(results)
			end
		end)
		return
	end
	local target = rollTarget(results)
	local slip = target ~= nil and target.Source == "Fortune Slip"
	-- While a slip has the stage, everything else waits its turn, other slips too (one at a time,
	-- so a card's close always releases its own slip).
	if slipFocus ~= 0 then
		table.insert(slipWaiting, results)
		return
	end
	if slip and target and style then
		-- The stage is taken now, so Auto Roll can't keep pushing the slip back. It waits for a
		-- roll already playing to land, then gets its own longer roll (even with the roll turned
		-- off), then its card (RevealController, which calls ReleaseSlip when it closes).
		local ticket = os.clock()
		slipFocus = ticket
		local function go()
			if slipFocus ~= ticket then
				return
			end
			rollFinds = 0
			local seconds = spin(target, math.max(rollSeconds(), Config.Roll.ReelMaxSeconds) + SLIP_EXTRA_SECONDS)
			task.delay(seconds, dispatch, results)
		end
		if spinning then
			task.delay(math.max(0.05, landAt - os.clock() + 0.05), go)
		else
			go()
		end
		task.delay(SLIP_MAX_HOLD, releaseSlip, ticket)
		return
	end
	local allowed = enabled or os.clock() - manualAt < MANUAL_WINDOW
	local seconds = if target and allowed and not spinning and style then rollSeconds() else 0
	if target and spinning then
		-- A scan batch that landed while a roll spins: counted on that roll's pill.
		rollFinds += #results
	end
	if seconds <= 0 then
		local wait = landAt - os.clock()
		if spinning and not target and wait > 0 then
			task.delay(wait, dispatch, results)
		else
			dispatch(results)
		end
		return
	end
	rollFinds = #results
	task.delay(spin(target, seconds), dispatch, results)
end

-- The Fortune Slip's card was closed (RevealController): batches that waited play now.
function RollReel.ReleaseSlip()
	releaseSlip(slipFocus)
end

-- A Fortune Slip has the screen: from its roll until its card is closed.
function RollReel.SlipPlaying(): boolean
	return slipFocus ~= 0
end

-- Spirit Sight turns the roll off (its bind bar uses the same screen space); results then show
-- right away.
function RollReel.SetEnabled(on: boolean)
	enabled = on
	if not on and style then
		spinTicket += 1
		spinning = false
		style.Hide()
	end
end

-- The landed result steps aside for a reveal card of the same find (Dec 9, GPT 6.2 review: an
-- Uncommon showed the big card and the landed slip under it). A roll still playing is left alone.
function RollReel.HideResult()
	if style and not spinning then
		spinTicket += 1
		style.Hide()
		if multiPill then
			multiPill.Visible = false
		end
	end
end

-- A reveal card is up (RevealController): the reel steps out from under it. Rolls keep landing
-- and handing their results on; only the slips are out of sight (Dec 9: scans that landed while a
-- Legendary card waited for its click peeked out under the card).
function RollReel.SetCovered(on: boolean)
	if reelFrame then
		reelFrame.Visible = not on
	end
end

-- The ROLL button was tapped (RollBar): the next result rolls even in Spirit Sight.
function RollReel.NoteManualRoll()
	manualAt = os.clock()
end

-- True while a roll is playing (its result has not landed yet).
function RollReel.IsRolling(): boolean
	return spinning
end

-- Runs `callback(results, hunt)` for every DiscoveryResult batch, after its roll (if any) has
-- landed. `hunt` is true for a hunt's batch that already rolled on the hunt papers.
function RollReel.OnResults(callback: ({ any }, boolean) -> ())
	table.insert(listeners, callback)
end

-- The last hunt's batch (its capture and bonus finds), waiting up to `seconds` for it to arrive.
-- Taking it means the caller rolls it and hands it back with FinishHunt.
function RollReel.TakeHunt(seconds: number): { any }?
	local deadline = os.clock() + seconds
	while not pendingHunt and os.clock() < deadline do
		task.wait(0.05)
	end
	local results = pendingHunt
	pendingHunt = nil
	return results
end

function RollReel.FinishHunt(results: { any })
	dispatch(results, true)
end

-- Plays a roll for `relicId` without granting anything (Studio /rolldemo).
function RollReel.Demo(relicId: string, mutation: string?)
	local seconds = rollSeconds()
	spin({ Id = relicId, Mutation = mutation }, if seconds > 0 then seconds else Config.Roll.ReelMaxSeconds)
end

-- `anchor` is the bottom bar: the roll sits centered just above it, following its size changes.
function RollReel.Start(screen: ScreenGui, anchor: GuiObject?)
	mainScreen = screen
	local holder = UIKit.create("Frame", {
		Name = "RollReel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -170),
		Size = UDim2.fromOffset(340, 180),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = screen,
	})
	reelFrame = holder
	-- "x3 ROLLS AT ONCE" over the landed roll (see rollFinds).
	local pill = UIKit.create("Frame", {
		Name = "MultiRoll",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -6),
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = UIKit.Colors.Gold,
		Visible = false,
		ZIndex = 6,
		Parent = holder,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
	})
	multiText = UIKit.label({
		Name = "Text",
		FontFace = UIKit.TitleFont,
		TextSize = 17,
		TextColor3 = Color3.fromRGB(30, 20, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 7,
		Parent = pill,
	})
	multiPill = pill
	-- A lower floor than the HUD: the result strip sits mid-screen, so on a phone it shrinks to about
	-- 0.51 and the world stays visible while rolling (Dec 12, Denis).
	UIKit.scaler(holder, 0.68)
	RollKit.Start(screen)
	if anchor then
		RunService.RenderStepped:Connect(function()
			local offset = anchor.AbsolutePosition - screen.AbsolutePosition
			-- The AFK camera's shot: the bar is away, so the roll drops to the bottom edge, clear of you.
			if screen:GetAttribute("Cinema") then
				holder.Position = UDim2.fromOffset(offset.X + anchor.AbsoluteSize.X / 2, screen.AbsoluteSize.Y - LIFT)
				return
			end
			-- "ReelLift" (screen pixels): extra room the tutorial asks for when its bubble sits right
			-- above ROLL, so the result card shows above the bubble instead of under it. "GiftLift":
			-- the same for the free first upgrade's button (FirstUpgradeButton).
			local lift = 0
			for _, name in { "ReelLift", "GiftLift" } do
				local extra = screen:GetAttribute(name)
				lift += if type(extra) == "number" then extra else 0
			end
			holder.Position = UDim2.fromOffset(offset.X + anchor.AbsoluteSize.X / 2, offset.Y - LIFT - lift)
		end)
	end

	local styleName = ""
	Settings.Watch("RollStyle", function(value)
		local name = if STYLES[tostring(value)] then tostring(value) else "Omikuji"
		if name == styleName then
			return
		end
		styleName = name
		local build = STYLES[name]
		if style then
			style.Destroy()
		end
		spinTicket += 1
		spinning = false
		style = build.new(holder)
	end)

	-- Finds that arrive while the loading screen is up or the intro runs (a pass reward granted on
	-- join, Auto Roll ticking during loading) wait until the player can see them, then play in order
	-- (Dec 11 review: the Starter Pack reveal used to play behind the loading screen). Hunt batches
	-- (captures) are never held: the hunt that sent them is waiting to roll them.
	local player = Players.LocalPlayer
	local held: { any } = {}
	-- Until the server's verdict is "no intro" (IntroPending false: none due, or it finished), an
	-- intro may still start: IntroController waits up to a minute after the loading screen for it.
	-- Past that it never starts, so finds show even if the verdict is still missing or stuck.
	local loadedAt: number? = nil
	local function noteLoaded()
		if not loadedAt and player:GetAttribute("LoadingDone") == true then
			loadedAt = os.clock()
		end
	end
	noteLoaded()
	player:GetAttributeChangedSignal("LoadingDone"):Connect(noteLoaded)
	local function canShow(): boolean
		if not loadedAt or player:GetAttribute("InIntro") == true then
			return false
		end
		return player:GetAttribute("IntroPending") == false or os.clock() - loadedAt > 62
	end
	DiscoveryResult.OnClientEvent:Connect(function(results: any)
		if type(results) == "table" and isHunt(results) then
			onResults(results)
			return
		end
		if #held == 0 and canShow() then
			onResults(results)
			return
		end
		table.insert(held, results)
		if #held > 1 then
			return
		end
		task.spawn(function()
			while not canShow() do
				task.wait(0.2)
			end
			while #held > 0 do
				onResults(table.remove(held, 1))
			end
		end)
	end)
end

return RollReel
