-- Developer product receipts (src/server/Receipts): a purchase is granted once, retries never pay
-- twice, a failed grant is retried, and the receipt is confirmed only after the save.

local Receipts = require("../../src/server/Receipts")
local expect = require("../lib/expect")

local function profile()
	local p = { Data = { PurchaseIdCache = {} }, LastSavedData = nil, Active = true, Saves = 0 }
	function p.IsActive(self)
		return self.Active
	end
	function p.Save(self)
		self.Saves += 1
		self.LastSavedData = { PurchaseIdCache = table.clone(self.Data.PurchaseIdCache) }
	end
	p.OnAfterSave = { Wait = function() end }
	return p
end

local deps = { wait = function() end, warn = function() end }

return {
	{
		Name = "receipt: granted once, confirmed after the save",
		Run = function()
			local p = profile()
			local grants = 0
			local result = Receipts.process(p, "a1", function()
				grants += 1
			end, deps)
			expect.equal(result, "Granted", "confirmed")
			expect.equal(grants, 1, "granted once")
			expect.truthy(table.find(p.LastSavedData.PurchaseIdCache, "a1") ~= nil, "id saved before confirming")
		end,
	},
	{
		Name = "receipt: the same purchase sent again is confirmed without a second grant",
		Run = function()
			local p = profile()
			local grants = 0
			local function grant()
				grants += 1
			end
			Receipts.process(p, "a1", grant, deps)
			local again = Receipts.process(p, "a1", grant, deps)
			expect.equal(again, "Granted", "still confirmed")
			expect.equal(grants, 1, "not paid twice")
		end,
	},
	{
		Name = "receipt: a grant that fails is not recorded, and the retry grants it",
		Run = function()
			local p = profile()
			local first = Receipts.process(p, "a1", function()
				error("store hiccup")
			end, deps)
			expect.equal(first, "NotProcessedYet", "left for Roblox to retry")
			expect.truthy(not Receipts.recorded(p, "a1"), "not recorded")
			local grants = 0
			local retry = Receipts.process(p, "a1", function()
				grants += 1
			end, deps)
			expect.equal(retry, "Granted", "retry confirmed")
			expect.equal(grants, 1, "granted on the retry")
		end,
	},
	{
		Name = "receipt: a retry that arrives during a slow grant waits instead of granting again",
		Run = function()
			local p = profile()
			local grants = 0
			local yielding = { wait = coroutine.yield, warn = function() end }
			local function slowGrant()
				grants += 1
				coroutine.yield()
			end
			local results = {}
			local first = coroutine.create(function()
				results.first = Receipts.process(p, "a1", slowGrant, yielding)
			end)
			local second = coroutine.create(function()
				results.second = Receipts.process(p, "a1", slowGrant, yielding)
			end)
			coroutine.resume(first) -- grant starts and yields
			coroutine.resume(second) -- retry arrives and waits
			coroutine.resume(first) -- grant finishes, saves, confirms
			coroutine.resume(second) -- retry sees the record
			expect.equal(grants, 1, "one grant for two calls")
			expect.equal(results.first, "Granted", "first confirmed")
			expect.equal(results.second, "Granted", "retry confirmed")
		end,
	},
	{
		Name = "receipt: nothing happens while the profile is not active",
		Run = function()
			local p = profile()
			p.Active = false
			local grants = 0
			local result = Receipts.process(p, "a1", function()
				grants += 1
			end, deps)
			expect.equal(result, "NotProcessedYet", "held")
			expect.equal(grants, 0, "no grant")
			expect.equal(Receipts.process(nil, "a1", function() end, deps), "NotProcessedYet", "no profile")
		end,
	},
	{
		Name = "receipt: a removed product settles what it granted and holds the rest",
		Run = function()
			local p = profile()
			Receipts.process(p, "old", function() end, deps)
			expect.equal(Receipts.process(p, "old", nil, deps), "Granted", "already granted")
			expect.equal(Receipts.process(p, "new", nil, deps), "NotProcessedYet", "never granted")
		end,
	},
	{
		Name = "receipt: the id list stays at its size",
		Run = function()
			local p = profile()
			for i = 1, Receipts.CacheSize + 5 do
				Receipts.process(p, `id{i}`, function() end, deps)
			end
			expect.equal(#p.Data.PurchaseIdCache, Receipts.CacheSize, "capped")
			expect.truthy(Receipts.recorded(p, `id{Receipts.CacheSize + 5}`), "newest kept")
		end,
	},
}
