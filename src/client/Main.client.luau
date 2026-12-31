-- Client entry point: builds the UI and hunt controls. The client only shows information and sends intents.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientSettings = require(ReplicatedStorage.Shared.ClientSettings)
local Config = require(ReplicatedStorage.Shared.Config)
local HUD = require(script.Parent.UI.HUD)
local AutoSellPanel = require(script.Parent.UI.AutoSellPanel)
local SealPanel = require(script.Parent.UI.SealPanel)
local EventBanner = require(script.Parent.UI.EventBanner)
local Banner = require(script.Parent.UI.Banner)
local ZoneUnlockBanner = require(script.Parent.UI.ZoneUnlockBanner)
local SealUpBanner = require(script.Parent.UI.SealUpBanner)
local BountyPanel = require(script.Parent.UI.BountyPanel)
local BuffTimers = require(script.Parent.UI.BuffTimers)
local CodexPanel = require(script.Parent.UI.CodexPanel)
local InventoryPanel = require(script.Parent.UI.InventoryPanel)
local MenuMotion = require(script.Parent.UI.MenuMotion)
local Onboarding = require(script.Parent.UI.Onboarding)
local PlaytestAnalyticsPanel = require(script.Parent.UI.PlaytestAnalyticsPanel)
local RebirthPanel = require(script.Parent.UI.RebirthPanel)
local RollBar = require(script.Parent.UI.RollBar)
local RollReel = require(script.Parent.UI.RollReel)
local HuntRolls = require(script.Parent.UI.HuntRolls)
local TravelBar = require(script.Parent.UI.TravelBar)
local SettingsPanel = require(script.Parent.UI.SettingsPanel)
local ShopPanel = require(script.Parent.UI.ShopPanel)
local GiftPanel = require(script.Parent.UI.GiftPanel)
local ShowcasePanel = require(script.Parent.UI.ShowcasePanel)
local ShrinePanel = require(script.Parent.UI.ShrinePanel)
local SkillListPanel = require(script.Parent.UI.SkillListPanel)
local RewardPop = require(script.Parent.UI.RewardPop)
local Toasts = require(script.Parent.UI.Toasts)
local UIKit = require(script.Parent.UI.UIKit)
local WardrobePanel = require(script.Parent.UI.WardrobePanel)
local ShrinePicker = require(script.Parent.UI.ShrinePicker)
local WelcomeBack = require(script.Parent.UI.WelcomeBack)
local ZoneLabel = require(script.Parent.UI.ZoneLabel)
local EventZoneChip = require(script.Parent.UI.EventZoneChip)
local GroupInvite = require(script.Parent.UI.GroupInvite)
local SocialPrompts = require(script.Parent.UI.SocialPrompts)
local FeedbackPanel = require(script.Parent.UI.FeedbackPanel)
local SoundMixer = require(script.Parent.UI.SoundMixer)
local Announcements = require(script.Parent.Announcements)
local ChatPlace = require(script.Parent.ChatPlace)
local ChatTips = require(script.Parent.ChatTips)
local AfkController = require(script.Parent.Controllers.AfkController)
local GamepadController = require(script.Parent.Controllers.GamepadController)
local KioskController = require(script.Parent.Controllers.KioskController)
local PedestalPrompts = require(script.Parent.Controllers.PedestalPrompts)
local SprintController = require(script.Parent.Controllers.SprintController)
local StarterStand = require(script.Parent.Controllers.StarterStand)
local AfkOrbit = require(script.Parent.Effects.AfkOrbit)
local Ambience = require(script.Parent.Effects.Ambience)
local SealBurst = require(script.Parent.Effects.SealBurst)
local ScanSeal = require(script.Parent.Effects.ScanSeal)
local PedestalAuras = require(script.Parent.Effects.PedestalAuras)
local CollectFX = require(script.Parent.Effects.CollectFX)
local DiscoveryFeed = require(script.Parent.UI.DiscoveryFeed)
local PedestalRise = require(script.Parent.Effects.PedestalRise)
local EquipFlourish = require(script.Parent.Effects.EquipFlourish)
local MonumentSpin = require(script.Parent.Effects.MonumentSpin)
local PedestalFloat = require(script.Parent.Effects.PedestalFloat)
local CrestFX = require(script.Parent.Effects.CrestFX)
local RebirthCeremony = require(script.Parent.Effects.RebirthCeremony)
local MapLightLOD = require(script.Parent.Effects.MapLightLOD)
local SpiritPads = require(script.Parent.Effects.SpiritPads)
local DecorLOD = require(script.Parent.Effects.DecorLOD)
local LabelEdges = require(script.Parent.Effects.LabelEdges)
local WorldInk = require(script.Parent.Effects.WorldInk)
local ParticleLOD = require(script.Parent.Effects.ParticleLOD)
local Music = require(script.Parent.Effects.Music)
local IntroController = require(script.Parent.Intro.IntroController)
local CameraSnap = require(script.Parent.Effects.CameraSnap)
local OtherBinds = require(script.Parent.Effects.OtherBinds)
local ShowcaseLOD = require(script.Parent.Effects.ShowcaseLOD)
local LevelUpBurst = require(script.Parent.Effects.LevelUpBurst)
local ShowcasePose = require(script.Parent.Effects.ShowcasePose)
local SpiritLantern = require(script.Parent.Effects.SpiritLantern)
local WildVeil = require(script.Parent.Effects.WildVeil)
local StreamLanterns = require(script.Parent.Effects.StreamLanterns)
local WildLife = require(script.Parent.Effects.WildLife)
local LowMist = require(script.Parent.Effects.LowMist)
local WildSounds = require(script.Parent.Effects.WildSounds)
local ZoneBeacon = require(script.Parent.Effects.ZoneBeacon)
local WildFinds = require(script.Parent.Effects.WildFinds)
local LightningAura = require(script.Parent.Effects.LightningAura)
local PlayerTitles = require(script.Parent.Effects.PlayerTitles)
local LuckTag = require(script.Parent.Effects.LuckTag)
local SealBadge = require(script.Parent.Effects.SealBadge)
local ZoneGateView = require(script.Parent.Effects.ZoneGateView)
local SlipUse = require(script.Parent.UI.SlipUse)
local UnlockShow = require(script.Parent.UI.UnlockShow)
local UpgradesPanel = require(script.Parent.UI.UpgradesPanel)
local HudUnlocks = require(script.Parent.UI.HudUnlocks)
local NextUnlockChip = require(script.Parent.UI.NextUnlockChip)
local CursedShrines = require(script.Parent.Effects.CursedShrines)
local RevealController = require(script.Parent.Controllers.RevealController)
local HuntController = require(script.Parent.Hunt.HuntController)
local Settings = require(script.Parent.Settings)
local StudioCommands = require(script.Parent.StudioCommands)

local screen = Instance.new("ScreenGui")
screen.Name = "RelicCollectorUI"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
-- The right column reaches past the safe area toward the corner (UIKit.trackRightReach).
screen.ClipToDeviceSafeArea = false
screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
UIKit.trackRightReach(screen)
-- Light text everywhere on screen gets an ink outline (Dec 9 cohesion pass, see UIKit.autoInk).
UIKit.autoInkScreens(screen.Parent)

Settings.Watch("InterfaceSize", function(value)
	UIKit.SetUserScale(ClientSettings.InterfaceScale[value :: string] or 1)
end)

-- Every menu opens in the screen center; only one is open at a time.
type Menu = { SetVisible: (boolean) -> () }
local menus: { Menu } = {}
local function closeAllExcept(keep: Menu?)
	for _, menu in menus do
		if menu ~= keep then
			menu.SetVisible(false)
		end
	end
end

local autoSellPanel = AutoSellPanel.Start(screen)
local shrinePanel
local inventoryPanel = InventoryPanel.Start(screen, {
	OnOpenAutoSell = function()
		closeAllExcept(autoSellPanel)
		autoSellPanel.Open()
	end,
	OnPickDone = function()
		closeAllExcept(shrinePanel)
		shrinePanel.Open()
	end,
})
local showcasePanel = ShowcasePanel.Start(screen, function()
	closeAllExcept(shrinePanel)
	shrinePanel.Open()
end)
shrinePanel = ShrinePanel.Start(screen, function(slot: number)
	closeAllExcept(inventoryPanel)
	inventoryPanel.Pick(slot)
end, function()
	closeAllExcept(showcasePanel)
	showcasePanel.Open()
end)
local skillPanel = if Config.SkillTreeUI then UpgradesPanel.Start(screen) else SkillListPanel.Start(screen)
local codexPanel = CodexPanel.Start(screen)
local bountyPanel = BountyPanel.Start(screen)
local wardrobePanel
-- Rolling keeps going on the server, but in the dressing room its reel, ROLL bar and reveals stay
-- out of sight (Dec 15, Denis: "when in wardrobe rolling should be hidden"); reveals wait in their
-- queue until the room closes. ScanSeal skips its roll aura there itself.
local rollUi: { Frame: Frame }? = nil
-- Spirit Sight turns the reel off too; closing the room must not turn it back on there.
local managementVisible = true
wardrobePanel = WardrobePanel.Start(screen, function()
	closeAllExcept(wardrobePanel)
	wardrobePanel.Toggle()
end, function(open: boolean)
	RollReel.SetEnabled(not open and managementVisible)
	if rollUi then
		rollUi.Frame.Visible = not open
	end
	if open then
		RevealController.Hold(math.huge)
	else
		RevealController.Release()
	end
end)
local gardenPicker
gardenPicker = ShrinePicker.Garden(screen, function()
	closeAllExcept(gardenPicker)
	gardenPicker.Open()
end)
local crestPicker
crestPicker = ShrinePicker.Crest(screen, function()
	closeAllExcept(crestPicker)
	crestPicker.Open()
end)
local altarPicker
altarPicker = ShrinePicker.Altar(screen, function()
	closeAllExcept(altarPicker)
	altarPicker.Open()
end)
local settingsPanel = SettingsPanel.Start(screen)
local shopPanel
shopPanel = ShopPanel.Start(screen, function()
	closeAllExcept(shopPanel)
	shopPanel.Toggle()
end)
local giftPanel
giftPanel = GiftPanel.Start(screen, function()
	closeAllExcept(giftPanel)
	giftPanel.Toggle()
end, function()
	closeAllExcept(bountyPanel)
	bountyPanel.Toggle()
end, function()
	return managementVisible
end)
local rebirthPanel = RebirthPanel.Start(screen)
local sealPanel = SealPanel.Start(screen)
local welcomeBack = WelcomeBack.Start(screen)
local feedbackPanel = if Config.Feedback.Enabled then FeedbackPanel.Start(screen) else nil
menus = {
	shrinePanel,
	rebirthPanel,
	showcasePanel,
	inventoryPanel,
	autoSellPanel,
	skillPanel,
	codexPanel,
	bountyPanel,
	wardrobePanel,
	gardenPicker,
	crestPicker,
	altarPicker,
	settingsPanel,
	shopPanel,
	giftPanel,
	welcomeBack,
	sealPanel,
}
if feedbackPanel then
	table.insert(menus, feedbackPanel)
end
MenuMotion.Start(screen)

local function toggleOnly(menu: Menu & { Toggle: () -> () })
	return function()
		closeAllExcept(menu)
		menu.Toggle()
	end
end

local openers = {
	Shrine = toggleOnly(shrinePanel),
	Relics = toggleOnly(inventoryPanel),
	Skills = toggleOnly(skillPanel),
	Codex = toggleOnly(codexPanel),
	Bounties = toggleOnly(bountyPanel),
	Wardrobe = toggleOnly(wardrobePanel),
	Settings = toggleOnly(settingsPanel),
	Rebirth = toggleOnly(rebirthPanel),
}
-- Roll-only start: a menu still locked in HudUnlocks explains itself ("Unlocks at 50 rolls (you:
-- 12)") instead of opening, whether from a HUD button, a hub kiosk or a shortcut.
for menu, open in openers do
	openers[menu] = HudUnlocks.Guard(menu, open)
end
local hud = HUD.Start(screen, {
	OnShrine = openers.Shrine,
	OnRebirth = openers.Rebirth,
	OnCodex = openers.Codex,
	-- The collection goals card: Codex > Goals at the tapped track (Dec 15).
	OnGoals = function(trackId: string?)
		HudUnlocks.Guard("Codex", function()
			closeAllExcept(codexPanel)
			codexPanel.OpenGoals(trackId)
		end)()
	end,
	OnSettings = openers.Settings,
	OnSeals = toggleOnly(sealPanel),
})
local rollBar = RollBar.Start(screen, {
	OnBackpack = openers.Relics,
	OnUpgrades = openers.Skills,
})
local travelBar = TravelBar.Start(screen)
BuffTimers.Start(screen)
ZoneLabel.Start(screen)
EventZoneChip.Start(screen)
GroupInvite.Start(screen)
SocialPrompts.Start()
if feedbackPanel then
	task.spawn(FeedbackPanel.Button, screen, toggleOnly(feedbackPanel))
end
KioskController.Start(openers)
PedestalPrompts.Start()
StarterStand.Start(function()
	-- Spirit Sight and its tip keep the menus away.
	if managementVisible then
		closeAllExcept(shopPanel)
		shopPanel.Open("Stand")
	end
end)
rollUi = rollBar
RollReel.Start(screen, rollBar.Frame)
HuntRolls.Start(screen)
DiscoveryFeed.Start(screen)
RevealController.Start(screen)
-- SealBurst.Start only wires AFK scan seals when PREMADE.PLAY_ON_SCAN (off by default).
SealBurst.Start()
ScanSeal.Start()
PedestalAuras.Start()
CollectFX.Start()
PedestalRise.Start()
EquipFlourish.Start()
MonumentSpin.Start()
PedestalFloat.Start()
CrestFX.Start()
RebirthCeremony.Start({
	Crest = crestPicker,
	Garden = gardenPicker,
	Altar = altarPicker,
	CloseMenus = function()
		closeAllExcept(nil)
	end,
})
Toasts.Start(screen)
local function closeMenus()
	closeAllExcept(nil)
end
-- A purchase or slip show waits for a find's card, a slip's roll and rewards still flying.
UnlockShow.Start(screen, function()
	return RevealController.IsShowing() or RollReel.SlipPlaying() or SlipUse.IsRolling() or RewardPop.IsUp()
end, RewardPop.IsUp)
SlipUse.Start({ CloseMenus = closeMenus, SlipPlaying = RollReel.SlipPlaying })
RewardPop.Start(screen)
Banner.Start(screen)
ZoneUnlockBanner.Start(screen)
SealUpBanner.Start(screen)
EventBanner.Start(screen)
Announcements.Start({ CloseMenus = closeMenus })
ChatPlace.Start(screen)
ChatTips.Start()
HuntController.Start(screen, {
	-- Spirit Sight hides management UI; scanning itself never stops.
	SetManagementVisible = function(visible: boolean)
		managementVisible = visible
		hud.SetVisible(visible)
		rollBar.SetSideVisible(visible)
		travelBar.SetVisible(visible)
		RollReel.SetEnabled(visible)
		if not visible then
			closeAllExcept(nil)
		end
	end,
	-- Sealing hides this whole screen; the bind bar lives in its own ScreenGui.
	SetSealing = function(sealing: boolean)
		screen.Enabled = not sealing
		if sealing then
			closeAllExcept(nil)
		end
	end,
})
GamepadController.Start(screen, function()
	return screen:FindFirstChild("Buttons", true)
end)
OtherBinds.Start()
ShowcaseLOD.Start()
LevelUpBurst.Start()
ShowcasePose.Start()
Ambience.Start()
SpiritLantern.Start()
WildVeil.Start()
StreamLanterns.Start()
WildLife.Start()
LowMist.Start()
WildSounds.Start()
ZoneBeacon.Start()
WildFinds.Start()
LightningAura.Start()
PlayerTitles.Start()
LuckTag.Start()
SealBadge.Start()
ZoneGateView.Start()
CursedShrines.Start()
MapLightLOD.Start()
SpiritPads.Start()
DecorLOD.Start()
LabelEdges.Start(screen)
WorldInk.Start()
ParticleLOD.Start()
Music.Start()
IntroController.Start(screen)
CameraSnap.Start()
SprintController.Start(screen, rollBar.Frame)
Onboarding.Start(screen)
HudUnlocks.Start(screen)
NextUnlockChip.Start(screen)
local afk = AfkController.Start()
AfkOrbit.Start(screen, {
	IsAway = afk.IsAway,
	HudShown = function()
		return managementVisible
	end,
	SetHud = function(visible: boolean)
		hud.SetVisible(visible)
		travelBar.SetVisible(visible)
	end,
})

if RunService:IsStudio() then
	StudioCommands.Start({ SkipToHopWarning = afk.SkipToHopWarning, PreviewAfk = afk.Preview })
	-- TEMP: SFX volume mixer (bottom-right "SFX" button). Remove with SoundMixer.luau when done.
	if not Config.Debug.ShowcaseStart then
		SoundMixer.Start(screen)
	end
	-- After TravelBar/HUD exist; never block gameplay if analytics UI fails.
	task.defer(function()
		if Config.Debug.ShowcaseStart then
			return
		end
		local ok, err = pcall(PlaytestAnalyticsPanel.Start, screen)
		if not ok then
			warn(`[PlaytestAnalytics] HUD skipped: {err}`)
		end
	end)
end
