-- Shop (Config.GamePasses, Config.DevProducts, Config.Shop).
--   Pass effects: DoubleLuck (Luck x2), FasterSeal (scan interval x0.75), MoreIncome (+50% income).
--   AutoEquip is handled by PedestalService.
--   Developer products go through one ProcessReceipt (rules in Receipts.luau): each PurchaseId is
--   granted once, retries wait for a grant in progress, and the receipt is only confirmed once
--   the id is in the SAVED data, so a purchase is never lost or paid twice. Every grant makes
--   its one change last and announces it with task.spawn, so nothing after the change can fail
--   the receipt and get the change repeated. Paid potions ignore the 99 stack cap.
--   Server Luck: workspace attribute ServerLuckEndsAt (server time); everyone's Luck x2 until then.
--   Event products (Config.Shop.Events): start that zone event for everyone now.
--   Starter Pack (StarterPack pass, Config.Shop.Starter): potions, lantern and title, given once
--   (data.ItemRewards.StarterPack) the first time the pass is seen with the profile loaded.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoSell = require(ReplicatedStorage.Shared.AutoSell)
local Config = require(ReplicatedStorage.Shared.Config)
local DiscoveryPipeline = require(script.Parent.Parent.DiscoveryPipeline)
local Receipts = require(script.Parent.Parent.Receipts)
local DataService = require(script.Parent.DataService)
local GamePassService = require(script.Parent.GamePassService)
local GameEvents = require(script.Parent.GameEvents)
local ItemService = require(script.Parent.ItemService)
local LanternService = require(script.Parent.LanternService)
local MultiplierService = require(script.Parent.MultiplierService)
local ScanService = require(script.Parent.ScanService)
local TitleService = require(script.Parent.TitleService)

local ShopService = {}

local SHOP = Config.Shop

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ServerLuckBought = Remotes:WaitForChild("ServerLuckBought") :: RemoteEvent
-- Tells the buyer what a pass or product just gave them ("Pass", name) / ("Product", name) (Dec 14
-- tester: "i used auto-equip code and i didnt even know it worked").
local PurchaseThanks = Remotes:WaitForChild("PurchaseThanks") :: RemoteEvent
local EventSummoned = Remotes:WaitForChild("EventSummoned") :: RemoteEvent

local function serverLuckActive(): boolean
	local ends = workspace:GetAttribute("ServerLuckEndsAt")
	return type(ends) == "number" and ends > workspace:GetServerTimeNow()
end

local function refreshAll()
	for _, player in Players:GetPlayers() do
		MultiplierService.Refresh(player)
	end
end

-- Potions for a purchase. Errors (so the receipt is retried) when the save isn't loaded rather
-- than confirming a purchase that gave nothing.
local function grantPotions(player: Player, potions: { [string]: number })
	if not DataService.Get(player) then
		error("no data loaded")
	end
	ItemService.Grant(player, potions, "purchase", false, true)
end

-- Product name -> grant(player). A grant that errors leaves the receipt unprocessed (retried), so
-- each one errors only before its change, and announces after it on another thread.
local grants: { [string]: (Player) -> () } = {
	LuckPotion = function(player)
		grantPotions(player, { LuckPotion = 1 })
	end,
	PotionBundle = function(player)
		grantPotions(player, SHOP.PotionBundle)
	end,
	ServerLuck = function(player)
		local now = workspace:GetServerTimeNow()
		local ends = workspace:GetAttribute("ServerLuckEndsAt")
		local from = if type(ends) == "number" and ends > now then ends else now
		workspace:SetAttribute("ServerLuckEndsAt", from + SHOP.ServerLuckSeconds)
		task.spawn(function()
			refreshAll()
			ServerLuckBought:FireAllClients(player.DisplayName, SHOP.ServerLuckSeconds)
		end)
		-- Luck falls back when it ends.
		task.delay(from + SHOP.ServerLuckSeconds - now + 0.5, refreshAll)
	end,
}

-- Event products: start that zone event for the whole server now, next to any running event;
-- buying one that is running adds a full Duration (ZoneEventService.Summon).
for _, entry in SHOP.Events do
	grants[entry.Name] = function(player)
		local ZoneEventService = require(script.Parent.ZoneEventService)
		local result = ZoneEventService.Summon(entry.Event)
		if not result then
			error(`unknown zone event {entry.Event}`)
		end
		task.spawn(function()
			EventSummoned:FireAllClients(player.DisplayName, entry.Event, result == "Renewed")
		end)
	end
end

-- Gives the Starter Pack once: needs the pass and a loaded profile (called from both, so the
-- order they arrive in doesn't matter).
local function claimStarter(player: Player)
	local starter = SHOP.Starter
	local data = DataService.Get(player)
	if not data then
		return
	end
	-- Dec 9 (Denis): the exclusive relic is locked as well as starred, so no sell or delete button
	-- can take it. Also catches copies granted before this change.
	for _, item in data.Inventory do
		if item.Id == starter.Relic.Id and item.Mutation == starter.Relic.Mutation then
			item.Locked = true
		end
	end
	if data.ItemRewards[starter.Name] ~= nil or not GamePassService.Owns(player, starter.Name) then
		return
	end
	-- Marked first so a second trigger (load, pass check, reset) can't claim it twice. The relic is
	-- granted before anything else: if it fails, the claim is given back with nothing handed out
	-- yet, so the next join retries without doubling the lantern and potions (Dec 11 review).
	data.ItemRewards[starter.Name] = os.time()
	-- Favourited first, so auto-sell and Sell All never take the one copy there will ever be.
	local relic = starter.Relic
	data.Favorites[AutoSell.favoriteKey(relic.Id, relic.Mutation, nil)] = true
	local ok, granted = pcall(DiscoveryPipeline.GrantBatch, player, { { Id = relic.Id, Mutation = relic.Mutation, Source = "Starter Pack" } })
	if not ok or #granted == 0 then
		data.ItemRewards[starter.Name] = nil
		warn(`[ShopService] Starter Pack relic for {player.Name} failed, will retry next join: {if ok then "nothing granted" else granted}`)
		return
	end
	for _, result in granted do
		for _, item in data.Inventory do
			if item.Uid == result.Uid then
				item.Locked = true
			end
		end
	end
	if data.TitleChoice == "Auto" then
		data.TitleChoice = starter.RewardTitle
	end
	LanternService.Grant(player, starter.Lantern, "Starter Pack", true)
	ItemService.Grant(player, starter.Potions, "Starter Pack", false, true)
	TitleService.Refresh(player)
	DataService.RequestSave(player)
end

local function productName(productId: number): string?
	for name, id in Config.DevProducts do
		if id > 0 and id == productId then
			return name
		end
	end
	return nil
end

local RECEIPT_DEPS: Receipts.Deps = {
	wait = function(seconds)
		task.wait(seconds)
	end,
	warn = function(message)
		warn(`[ShopService] {message}`)
	end,
}

-- Seconds a receipt waits for the buyer's save to load. Roblox re-sends an unconfirmed receipt
-- right as the player joins, often before the profile is open; answering NotProcessedYet then
-- pushed the product to their next join (Dec 11 review).
local RECEIPT_PROFILE_WAIT = 60

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = DataService.GetProfile(player)
	local deadline = os.clock() + RECEIPT_PROFILE_WAIT
	while not profile and player.Parent and os.clock() < deadline do
		task.wait(0.5)
		profile = DataService.GetProfile(player)
	end
	local name = productName(receipt.ProductId)
	local grant = name and grants[name]
	local decision = Receipts.process(profile, receipt.PurchaseId, if grant
		then function()
			grant(player)
			-- Inside the grant: a replayed receipt (already granted) is not logged twice.
			GameEvents.Fire("ProductGranted", player, name, false)
		end
		else nil, RECEIPT_DEPS)
	return if decision == "Granted"
		then Enum.ProductPurchaseDecision.PurchaseGranted
		else Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Studio /receipt command: the full receipt path for a product, as if Roblox sent it. The same
-- purchaseId twice must grant once.
function ShopService.DebugReceipt(player: Player, name: string, purchaseId: string): string
	local decision = processReceipt({
		PlayerId = player.UserId,
		ProductId = Config.DevProducts[name] or 0,
		PurchaseId = purchaseId,
	})
	return decision.Name
end

-- Runs a product's grant without Roblox (no receipt, nothing paid): the Studio /buy command and
-- the testers' product codes (CodeService, Config.TesterGrants). Errors when the grant fails.
function ShopService.GrantFree(player: Player, name: string): boolean
	local grant = grants[name]
	if not grant then
		return false
	end
	grant(player)
	GameEvents.Fire("ProductGranted", player, name, true)
	return true
end

ShopService.DebugGrant = ShopService.GrantFree

function ShopService.Init()
	MultiplierService.Register("Luck", "Pass", function(player)
		return if GamePassService.Owns(player, "DoubleLuck") then SHOP.DoubleLuckFactor else 1
	end)
	MultiplierService.Register("Luck", "ServerLuck", function()
		return if serverLuckActive() then SHOP.ServerLuckFactor else 1
	end)
	MultiplierService.Register("Income", "Pass", function(player)
		return if GamePassService.Owns(player, "MoreIncome") then SHOP.MoreIncomeBonus else 0
	end)
	ScanService.SetIntervalHook("FasterSeal", function(player)
		return if GamePassService.Owns(player, "FasterSeal") then SHOP.FasterSealFactor else 1
	end)
	GameEvents.On("GamePassChanged", function(player: Player, name: string, on: boolean, purchased: boolean?)
		if name == "FasterSeal" then
			ScanService.RefreshInterval(player)
		elseif name == SHOP.Starter.Name then
			claimStarter(player)
		else
			MultiplierService.Refresh(player)
		end
		if on and purchased then
			PurchaseThanks:FireClient(player, "Pass", name)
		end
	end)
	GameEvents.On("ProductGranted", function(player: Player, name: string)
		PurchaseThanks:FireClient(player, "Product", name)
	end)
	DataService.OnPlayerLoaded(claimStarter)
	GameEvents.On("DataReset", claimStarter)
	MarketplaceService.ProcessReceipt = processReceipt
end

return ShopService
