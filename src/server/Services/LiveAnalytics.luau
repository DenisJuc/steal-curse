-- Live player analytics (Roblox AnalyticsService -> Creator Dashboard). Logging only: it reads
-- saved data and listens to GameEvents, and never changes either.
--   Onboarding funnel  new players only (no rolls on their first load; progress saved in
--                      data.Funnel so later sessions carry on), each step once, in
--                      the order of Shared/OnboardingFunnel (Joined, Intro Done, First Roll, ...).
--                      Nothing the intro hands out counts as a roll or a find (Dec 13: its free
--                      relic used to log "First Scan" for players who never rolled).
--   Progression        Rebirth completes, with the new rebirth count as the level.
--   Custom             RareFind (Epic+ discoveries) with tier, size and source as custom fields;
--                      CodeRedeemed (a public Config.Codes code) with the code as a custom field;
--                      IntroOutcome (Sealed or Skipped); FriendJoinedByInvite (logged for the inviter);
--                      FreeUpgradeTaken (the gift after the third roll) with the Hints setting: On =
--                      still in the tutorial, Unlocks or Off = skipped or past it. The funnel's
--                      "First Upgrade" stays the first one the player pays for.
--   Shop               funnel per opening of the Shop (Shared/ShopFunnel: opened, tapped an item,
--                      bought) with where it was opened from and how far along the player is; and a
--                      ShopItem custom event per purchase window: the item, Bought or Closed, from where.
--   Economy            CE gained (LifetimeCE delta) and spent, summed every FLUSH_SECONDS and on leave,
--                      so the event budget stays tiny however fast players scan.
-- Nothing is sent from Studio (funnel steps are printed there instead).

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local OnboardingFunnel = require(ReplicatedStorage.Shared.OnboardingFunnel)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local ShopFunnel = require(ReplicatedStorage.Shared.ShopFunnel)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.GameEvents)
local RemoteGuard = require(script.Parent.RemoteGuard)

local LiveAnalytics = {}

local FLUSH_SECONDS = 300
local RARE_INDEX = RarityConfig.IndexById.Rare
local EPIC_INDEX = RarityConfig.IndexById.Epic

type Session = {
	New: boolean,
	-- The saved data.Funnel (Started, Reached, Sent), or nil when this player isn't new.
	Funnel: any,
	LastLifetime: number,
	Spent: number,
}

local sessions: { [Player]: Session } = {}
local enabled = not RunService:IsStudio()

local function call(name: string, fn: () -> ()): boolean
	if not enabled then
		return true
	end
	local ok, err = pcall(fn)
	if not ok then
		warn(`[LiveAnalytics] {name} failed: {err}`)
	end
	return ok
end

-- Marks a funnel milestone reached; steps go out strictly in order (OnboardingFunnel.release).
local function step(player: Player, key: string)
	local session = sessions[player]
	if not session or not session.Funnel then
		return
	end
	for _, number in OnboardingFunnel.release(session.Funnel, key) do
		local name = OnboardingFunnel.Steps[number].Name
		if not enabled then
			-- Studio sends nothing; the output shows the steps so a test play can check the funnel.
			print(`[LiveAnalytics] funnel step {number} {name}`)
		end
		local ok = call("funnel", function()
			AnalyticsService:LogOnboardingFunnelStepEvent(player, number, name)
		end)
		if not ok then
			-- Sent again with the next milestone (Roblox ignores a step it already has).
			session.Funnel.Sent = number - 1
			break
		end
	end
end

-- Each player's latest opening of the Shop (never saved).
local shopTries: { [Player]: ShopFunnel.Try } = {}

local function shopStep(player: Player, key: string)
	local try = shopTries[player]
	if not try or not ShopFunnel.isOpen(try, os.clock()) then
		return
	end
	local data = DataService.Get(player)
	local stage = ShopFunnel.stage(if data then data.Rebirths else 0)
	for _, number in ShopFunnel.reach(try, key) do
		local name = ShopFunnel.Steps[number].Name
		if not enabled then
			print(`[LiveAnalytics] shop step {number} {name} ({try.Source}, {stage})`)
		end
		call("shop funnel", function()
			AnalyticsService:LogFunnelStepEvent(player, ShopFunnel.Id, try.Id, number, name, {
				[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = try.Source,
				[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = stage,
			})
		end)
	end
end

local function shopItem(player: Player, item: string, result: string)
	local try = shopTries[player]
	local source = if try and ShopFunnel.isOpen(try, os.clock()) then try.Source else ShopFunnel.Elsewhere
	if not enabled then
		print(`[LiveAnalytics] shop item {item}: {result} ({source})`)
	end
	call("shop item", function()
		AnalyticsService:LogCustomEvent(player, "ShopItem", 1, {
			[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = item,
			[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = result,
			[Enum.AnalyticsCustomFieldKeys.CustomField03.Name] = source,
		})
	end)
end

local function nameOf(ids: { [string]: number }, id: number): string?
	for name, each in ids do
		if each == id and id > 0 then
			return name
		end
	end
	return nil
end

local function watchShop()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	-- Made here if a place synced before it existed (never wait for a new remote at boot).
	local opened = remotes:FindFirstChild("ShopOpened") :: RemoteEvent?
	if not opened then
		local created = Instance.new("RemoteEvent")
		created.Name = "ShopOpened"
		created.Parent = remotes
		opened = created
	end
	RemoteGuard.Event(opened :: RemoteEvent, function(player: Player, source: unknown)
		if ShopFunnel.isReopen(shopTries[player], os.clock()) then
			return
		end
		local try = ShopFunnel.open(HttpService:GenerateGUID(false), source, os.clock())
		if try and sessions[player] then
			shopTries[player] = try
			shopStep(player, "Opened")
		end
	end, "ShopOpened")

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		local name = nameOf(Config.GamePasses, passId)
		if name then
			shopStep(player, if purchased then "Bought" else "Tapped")
			shopItem(player, name, if purchased then "Bought" else "Closed")
		end
	end)
	-- A bought product counts when its receipt is granted, not when the window says so.
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, purchased: boolean)
		local player = Players:GetPlayerByUserId(userId)
		local name = nameOf(Config.DevProducts, productId)
		if player and name then
			shopStep(player, "Tapped")
			if not purchased then
				shopItem(player, name, "Closed")
			end
		end
	end)
	GameEvents.On("ProductGranted", function(player: Player, name: string, free: boolean)
		if not free then
			shopStep(player, "Bought")
			shopItem(player, name, "Bought")
		end
	end)
end

local function flushEconomy(player: Player)
	local session = sessions[player]
	local data = DataService.Get(player)
	if not session or not data then
		return
	end
	local gained = data.LifetimeCE - session.LastLifetime
	session.LastLifetime = data.LifetimeCE
	local spent = session.Spent
	session.Spent = 0
	local balance = data.CE
	if gained > 0 and gained < math.huge then
		call("economy source", function()
			AnalyticsService:LogEconomyEvent(
				player,
				Enum.AnalyticsEconomyFlowType.Source,
				"CE",
				gained,
				balance,
				Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
				"Earned"
			)
		end)
	end
	if spent > 0 and spent < math.huge then
		call("economy sink", function()
			AnalyticsService:LogEconomyEvent(
				player,
				Enum.AnalyticsEconomyFlowType.Sink,
				"CE",
				spent,
				balance,
				Enum.AnalyticsEconomyTransactionType.Shop.Name,
				"Upgrades"
			)
		end)
	end
end

function LiveAnalytics.Init()
	DataService.OnPlayerLoaded(function(player: Player)
		local data = DataService.Get(player)
		if not data or sessions[player] then
			return
		end
		-- A brand-new save starts the funnel; it then carries on in later sessions (data.Funnel).
		local funnel = data.Funnel
		if funnel and not funnel.Started and (data.TotalScans or 0) == 0 then
			funnel.Started = true
		end
		sessions[player] = {
			Funnel = if funnel and funnel.Started then funnel else nil,
			LastLifetime = data.LifetimeCE or 0,
			Spent = 0,
		}
		step(player, "Joined")
		-- Played before (this or an earlier session): a step that has no event of its own again.
		if data.IntroDone then
			step(player, "IntroDone")
		end
	end)

	DataService.OnPlayerLeaving(function(player: Player)
		flushEconomy(player)
		sessions[player] = nil
	end)
	watchShop()
	-- A save another server took over has no leaving callback (after it, so the last flush is never lost).
	Players.PlayerRemoving:Connect(function(player: Player)
		task.delay(1, function()
			sessions[player] = nil
			shopTries[player] = nil
		end)
	end)

	GameEvents.On("IntroFinished", function(player: Player, sealed: boolean)
		step(player, "IntroDone")
		-- Sealed or skipped, as its own event: funnel filters only read the first step's fields.
		call("intro", function()
			AnalyticsService:LogCustomEvent(player, "IntroOutcome", 1, {
				[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = if sealed then "Sealed" else "Skipped",
			})
		end)
	end)

	GameEvents.On("Discovery", function(player: Player, item: any)
		-- The intro's free relic is neither a roll nor a find of the player's own.
		if player:GetAttribute("IntroPending") == true then
			return
		end
		if item and item.Source == "Scan" then
			step(player, "FirstRoll")
		end
		local relic = item and RelicConfig.ById[item.Id]
		local index = relic and RarityConfig.IndexById[relic.Tier]
		if not index then
			return
		end
		-- Only the player's own rolls and hunts; a code's or gift's Fortune Slip isn't a find of theirs.
		local own = item.Source == "Scan" or item.Source == "Capture" or item.Source == "Bonus"
		if index >= RARE_INDEX and own then
			step(player, "FirstRare")
		end
		if index >= EPIC_INDEX then
			call("rare find", function()
				AnalyticsService:LogCustomEvent(player, "RareFind", 1, {
					[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = relic.Tier,
					[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = item.Size or "Normal",
					[Enum.AnalyticsCustomFieldKeys.CustomField03.Name] = item.Source or "Unknown",
				})
			end)
		end
	end)

	GameEvents.On("Spent", function(player: Player, amount: number)
		local session = sessions[player]
		if session then
			session.Spent += amount
			step(player, "FirstUpgrade")
		end
	end)

	GameEvents.On("FreeUpgrade", function(player: Player)
		local data = DataService.Get(player)
		call("free upgrade", function()
			AnalyticsService:LogCustomEvent(player, "FreeUpgradeTaken", 1, {
				[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = if data then tostring(data.Settings.Client.Hints) else "Unknown",
			})
		end)
	end)

	GameEvents.On("BindStarted", function(player: Player)
		step(player, "FirstBind")
	end)

	GameEvents.On("Captured", function(player: Player)
		step(player, "FirstCapture")
	end)

	GameEvents.On("CodexClaimed", function(player: Player)
		step(player, "FirstCodexClaim")
	end)

	GameEvents.On("FriendInvited", function(player: Player)
		call("invite", function()
			AnalyticsService:LogCustomEvent(player, "FriendJoinedByInvite", 1)
		end)
	end)

	GameEvents.On("CodeRedeemed", function(player: Player, code: string)
		call("code", function()
			AnalyticsService:LogCustomEvent(player, "CodeRedeemed", 1, {
				[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = code,
			})
		end)
	end)

	GameEvents.On("Rebirthed", function(player: Player)
		step(player, "FirstRebirth")
		local data = DataService.Get(player)
		local level = if data then data.Rebirths else 0
		call("progression", function()
			-- The level's name is not optional: without one Roblox rejects the event.
			AnalyticsService:LogProgressionCompleteEvent(player, "Rebirth", level, `Rebirth {level}`)
		end)
	end)

	task.spawn(function()
		while true do
			task.wait(FLUSH_SECONDS)
			for player in sessions do
				flushEconomy(player)
			end
		end
	end)
end

return LiveAnalytics
