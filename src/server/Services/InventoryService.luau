-- Backpack (GDD 9.2, 9.3): every relic is its own item with a unique Uid. The client sees the
-- backpack grouped by relic + mutation, which stays small however many copies are held. Relics on
-- pedestals are listed too (Dec 9, Denis: "show equipped objects in the backpack just with a
-- checkmark"): counted in Placed, never sold by any sell button, and they don't use backpack slots;
-- they come back with E on the pedestal (PedestalService "Grab") or from the Shrine menu.
--   Favorite (per relic + mutation): pinned to the top, never auto-sold or sold by Sell all.
--   Lock (per copy; the UI locks a whole group): the copies can't be sold at all.
--   Floating: the one copy hovering beside the player (CosmeticEquipService); never sold.
-- Remotes: GetInventory (snapshot) and InventoryAction (Favorite, Lock, Sell, SellAll,
-- SetAutoSell, Float), which returns the fresh snapshot so the menu redraws from server truth.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoSell = require(ReplicatedStorage.Shared.AutoSell)
local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local AutoSellService = require(script.Parent.AutoSellService)
local CosmeticEquipService = require(script.Parent.CosmeticEquipService)
local DataService = require(script.Parent.DataService)
local PedestalService = require(script.Parent.PedestalService)
local RemoteGuard = require(script.Parent.RemoteGuard)
local SellService = require(script.Parent.SellService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetInventory = Remotes:WaitForChild("GetInventory") :: RemoteFunction
local InventoryAction = Remotes:WaitForChild("InventoryAction") :: RemoteFunction

local InventoryService = {}

export type Group = {
	Id: string,
	Mutation: string?,
	Size: string?,
	-- Copies in the backpack (they use slots).
	Count: number,
	-- Copies on pedestals (no slots, never sold). A group can be all pedestal copies (Count 0).
	Placed: number,
	-- Locked copies, backpack and pedestal (Lock locks the whole group).
	Locked: number,
	-- Copies that can be sold right now (in the backpack, not locked, not floating).
	Sellable: number,
	Favorite: boolean,
	-- One of the copies floats beside the player.
	Floating: boolean,
	IncomePerSec: number,
	SellValue: number,
}

-- Uids the "Sell weak" button would sell right now (AutoSell.sellWeak): copies Equip Best would
-- not place, while every unlocked pedestal has a relic.
local function sellAllUids(player: Player, data: any): { number }
	local placed, full = PedestalService.WouldPlace(player)
	local copies = {}
	for _, item in data.Inventory do
		local key = AutoSell.favoriteKey(item.Id, item.Mutation, item.Size)
		table.insert(copies, {
			Uid = item.Uid,
			Displayed = PedestalService.IsDisplayed(player, item.Uid),
			Locked = item.Locked == true,
			Favorite = data.Favorites[key] == true,
			Floating = CosmeticEquipService.IsFloating(player, item.Uid),
			Weak = full and not placed[item.Uid],
			Sized = item.Size == "Huge" or item.Size == "Titanic",
		})
	end
	return AutoSell.sellWeak(copies)
end

-- The income of the weakest copy Equip Best would place, or 0 while a pedestal would be empty.
local function weakBelow(player: Player, data: any): number
	local placed, full = PedestalService.WouldPlace(player)
	if not full then
		return 0
	end
	local lowest = math.huge
	for _, item in data.Inventory do
		if placed[item.Uid] then
			lowest = math.min(lowest, PedestalService.IncomeFor(player, item))
		end
	end
	return if lowest == math.huge then 0 else lowest
end

-- Preview for the button: how many copies it sells and for how much CE.
-- Sized: how many of them are Huge or Titanic (the confirm tap names them).
local function sellAllPreview(player: Player, data: any): { Count: number, Value: number, Sized: number }
	local sell = {}
	for _, uid in sellAllUids(player, data) do
		sell[uid] = true
	end
	local count, value, sized = 0, 0, 0
	for _, item in data.Inventory do
		if sell[item.Uid] then
			count += 1
			value += SellService.SellValue(player, item)
			if item.Size == "Huge" or item.Size == "Titanic" then
				sized += 1
			end
		end
	end
	return { Count = count, Value = value, Sized = sized }
end

function InventoryService.Groups(player: Player): { Group }
	local data = DataService.Get(player)
	if not data then
		return {}
	end
	local byKey: { [string]: Group } = {}
	local list = {}
	for _, item in data.Inventory do
		local placed = PedestalService.IsDisplayed(player, item.Uid)
		local key = AutoSell.favoriteKey(item.Id, item.Mutation, item.Size)
		local group = byKey[key]
		if not group then
			group = {
				Id = item.Id,
				Mutation = item.Mutation,
				Size = item.Size,
				Count = 0,
				Placed = 0,
				Locked = 0,
				Sellable = 0,
				Favorite = data.Favorites[key] == true,
				Floating = false,
				IncomePerSec = PedestalService.IncomeFor(player, item),
				SellValue = SellService.SellValue(player, item),
			}
			byKey[key] = group
			table.insert(list, group)
		end
		if item.Locked then
			group.Locked += 1
		end
		-- A floating copy may be on a pedestal too (Dec 14, option A).
		local floating = CosmeticEquipService.IsFloating(player, item.Uid)
		if floating then
			group.Floating = true
		end
		if placed then
			group.Placed += 1
		else
			group.Count += 1
			if not floating and not item.Locked then
				group.Sellable += 1
			end
		end
	end
	table.sort(list, function(a, b)
		if (a.Placed > 0) ~= (b.Placed > 0) then
			return a.Placed > 0
		end
		if a.Floating ~= b.Floating then
			return a.Floating
		end
		if a.Favorite ~= b.Favorite then
			return a.Favorite
		end
		if a.IncomePerSec ~= b.IncomePerSec then
			return a.IncomePerSec > b.IncomePerSec
		end
		return AutoSell.favoriteKey(a.Id, a.Mutation, a.Size) < AutoSell.favoriteKey(b.Id, b.Mutation, b.Size)
	end)
	return list
end

function InventoryService.State(player: Player)
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	return {
		Groups = InventoryService.Groups(player),
		Count = DataService.BackpackCount(data, player),
		Capacity = Config.Inventory.Capacity,
		AutoSell = AutoSellService.Rules(player),
		SellAll = sellAllPreview(player, data),
		-- A new copy earning less than this would be weak (0 = a pedestal is still empty).
		WeakBelow = weakBelow(player, data),
		-- The Auto-equip pass switch, shown in the backpack footer to pass owners (Dec 9: it moved
		-- here from the Pedestals menu). Toggled with ShrineAction "SetAutoEquip".
		AutoEquip = data.Settings.AutoEquip == true,
	}
end

local function validGroup(relicId: any, mutationId: any, sizeId: any): boolean
	if type(relicId) ~= "string" or not RelicConfig.ById[relicId] then
		return false
	end
	if not (mutationId == nil or (type(mutationId) == "string" and MutationConfig.ById[mutationId] ~= nil)) then
		return false
	end
	return sizeId == nil or sizeId == "" or sizeId == "Huge" or sizeId == "Titanic"
end

local function sizeMatch(itemSize: any, want: any): boolean
	local a = if itemSize == "Huge" or itemSize == "Titanic" then itemSize else nil
	local b = if want == "Huge" or want == "Titanic" then want else nil
	return a == b
end

local ACTIONS: { [string]: (Player, any, ...any) -> string? } = {
	Favorite = function(_player, data, relicId, mutationId, on, sizeId)
		if not validGroup(relicId, mutationId, sizeId) or type(on) ~= "boolean" then
			return nil
		end
		local size = if sizeId == "Huge" or sizeId == "Titanic" then sizeId else nil
		data.Favorites[AutoSell.favoriteKey(relicId, mutationId, size)] = if on then true else nil
		return nil
	end,

	Lock = function(_player, data, relicId, mutationId, on, sizeId)
		if not validGroup(relicId, mutationId, sizeId) or type(on) ~= "boolean" then
			return nil
		end
		for _, item in data.Inventory do
			if item.Id == relicId and item.Mutation == mutationId and sizeMatch(item.Size, sizeId) then
				item.Locked = if on then true else nil
			end
		end
		return nil
	end,

	Sell = function(player, _data, relicId, mutationId, amount, sizeId)
		if not validGroup(relicId, mutationId, sizeId) then
			return nil
		end
		local count
		if amount == "All" then
			count = math.huge
		elseif type(amount) == "number" and amount == math.floor(amount) and amount >= 1 then
			count = amount
		else
			return nil
		end
		local sold, earned = SellService.Sell(player, relicId, mutationId, count, sizeId)
		if sold == 0 then
			local sized = sizeId == "Huge" or sizeId == "Titanic"
			return if sized
				then "Keeping your last Huge/Titanic of this kind (locked/floating also stay)."
				else "Nothing to sell (locked and floating copies are kept)."
		end
		local relic = RelicConfig.ById[relicId]
		local sizeLabel = if sizeId == "Huge" or sizeId == "Titanic" then `{sizeId} ` else ""
		local name = if mutationId then `{mutationId} {relic.Name}` else relic.Name
		return `Sold {sold} x {sizeLabel}{name} for {Format.number(earned)} CE`
	end,

	SellAll = function(player, data)
		local sell = {}
		for _, uid in sellAllUids(player, data) do
			sell[uid] = true
		end
		local sold, earned = SellService.SellWhere(player, function(item)
			return sell[item.Uid] == true
		end)
		if sold == 0 then
			return "Nothing weak to sell: everything you hold would go on your pedestals."
		end
		return `Sold {sold} weak relic{if sold == 1 then "" else "s"} for {Format.number(earned)} CE.`
	end,

	SetAutoSell = function(player, _data, rules)
		AutoSellService.SetRules(player, rules)
		return "Auto-sell rules saved."
	end,

	-- on: float a copy beside the player, or put it away (display only, GDD 9.1).
	Float = function(player, _data, relicId, mutationId, on, sizeId)
		return CosmeticEquipService.FloatGroup(player, relicId, mutationId, on, sizeId)
	end,
}

local function onAction(player: Player, action: any, ...: any)
	local data = DataService.Get(player)
	local handler = type(action) == "string" and ACTIONS[action]
	if not data or not handler then
		return nil
	end
	local message = handler(player, data, ...)
	return { State = InventoryService.State(player), Message = message }
end

function InventoryService.Init()
	RemoteGuard.Function(GetInventory, InventoryService.State, "Inventory")
	RemoteGuard.Function(InventoryAction, onAction, "Inventory")
end

return InventoryService
