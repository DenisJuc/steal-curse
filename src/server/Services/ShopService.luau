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
--   Starter Pack (StarterPack pass, Config.Shop.Starter): relic, potions, lantern and title, given once
--   the first time the pass is seen with the profile loaded (data.ItemRewards.StarterPack, and one
--   "StarterPack:<part>" key per part).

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
-- tester: "i used auto-equip code and i didnt even know it worked"), or that the Starter Pack was
-- handed out ("Starter", name).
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
	-- Silent: PurchaseThanks shows them.
	ItemService.Grant(player, potions, "purchase", true, true)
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
			ServerLuckBought:FireAllClients(player.DisplayName, SHOP.ServerLuckSeconds, player.UserId)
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

-- Relics a Starter Pack has held: this one, and the Moonlit blindfold of the first buyers (Dec 18-30).
local PACK_RELICS = {
	{ Id = SHOP.Starter.Relic.Id, Mutation = SHOP.Starter.Relic.Mutation },
	{ Id = "BlackenedRope", Mutation = "Moonlit" },
}

-- Dec 9 (Denis): the pack's relic is locked as well as starred, so no sell or delete button can take it.
local function lockPackRelics(data: any)
	for _, item in data.Inventory do
		for _, relic in PACK_RELICS do
			if item.Id == relic.Id and item.Mutation == relic.Mutation then
				item.Locked = true
			end
		end
	end
end

-- Hands out one part of the pack, once: marked in ItemRewards first, so a second trigger can't double it,
-- and unmarked if it could not be given, so only that part is tried again on the next join.
local function givePart(player: Player, data: any, key: string, give: () -> boolean): boolean
	if data.ItemRewards[key] ~= nil then
		return true
	end
	data.ItemRewards[key] = os.time()
	local ok, given = pcall(give)
	if ok and given then
		return true
	end
	data.ItemRewards[key] = nil
	warn(`[ShopService] {key} for {player.Name} failed, will retry next join: {if ok then "nothing granted" else given}`)
	return false
end

-- Gives the Starter Pack once: needs the pass and a loaded profile (called from both, so the
-- order they arrive in doesn't matter). ItemRewards.StarterPack = all of it was given (the title
-- counts from then on). The relic has its own key (Dec 30): whoever bought the pack while it held the
-- Moonlit blindfold keeps that one and gets The One Piece too, once.
local function claimStarter(player: Player)
	local starter = SHOP.Starter
	local data = DataService.Get(player)
	if not data then
		return
	end
	lockPackRelics(data)
	local relic = starter.Relic
	local relicKey = `{starter.Name}:{relic.Id}`
	local packGiven = data.ItemRewards[starter.Name] ~= nil
	if (packGiven and data.ItemRewards[relicKey] ~= nil) or not GamePassService.Owns(player, starter.Name) then
		return
	end
	-- What this call adds: the client shows only that, and waits for the relic's card only when there
	-- is one (a part that failed is given on a later join, long after the relic's).
	local lanternKey, potionsKey = `{starter.Name}:Lantern`, `{starter.Name}:Potions`
	local new = {
		Relic = false,
		Lantern = data.ItemRewards[lanternKey] == nil,
		Potions = data.ItemRewards[potionsKey] == nil,
		Title = false,
	}
	local relicGiven = givePart(player, data, relicKey, function()
		-- Favourited first, so auto-sell and Sell All never take the one copy there will ever be.
		data.Favorites[AutoSell.favoriteKey(relic.Id, relic.Mutation, nil)] = true
		local ok, err = pcall(DiscoveryPipeline.GrantBatch, player, { { Id = relic.Id, Mutation = relic.Mutation, Source = "Starter Pack" } })
		if not ok then
			warn(`[ShopService] Starter Pack relic: {err}`)
		end
		new.Relic = ok
		lockPackRelics(data)
		-- In the bag is what counts, even if announcing it failed.
		for _, item in data.Inventory do
			if item.Id == relic.Id and item.Mutation == relic.Mutation then
				return true
			end
		end
		return false
	end)
	-- An older buyer has the rest of the pack already.
	if packGiven then
		DataService.RequestSave(player)
		return
	end
	local lanternGiven = givePart(player, data, lanternKey, function()
		return LanternService.Grant(player, starter.Lantern, "Starter Pack", true) or LanternService.Owns(player, starter.Lantern)
	end)
	local potionsGiven = givePart(player, data, potionsKey, function()
		-- Silent: the buyer's client shows the whole pack (PurchaseThanks below).
		return next(ItemService.Grant(player, starter.Potions, "Starter Pack", true, true)) ~= nil
	end)
	new.Lantern = new.Lantern and lanternGiven
	new.Potions = new.Potions and potionsGiven
	new.Title = relicGiven and lanternGiven and potionsGiven
	if new.Title then
		data.ItemRewards[starter.Name] = os.time()
		if data.TitleChoice == "Auto" then
			data.TitleChoice = starter.RewardTitle
		end
		TitleService.Refresh(player)
	end
	-- A part that failed is shown when a later join gives it.
	if new.Title or new.Relic or new.Lantern or new.Potions then
		PurchaseThanks:FireClient(player, "Starter", starter.Name, new)
	end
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
		if on and purchased and name ~= SHOP.Starter.Name then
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
