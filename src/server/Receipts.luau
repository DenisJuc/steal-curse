-- Developer product receipts (ShopService wires in the profile, the grant and task.wait). Pure, so
-- Lune covers it (tests/specs/receipts_spec.luau). ProfileStore's dev-product pattern plus the
-- Dec 8 hardening (GPT review: retries could overlap a slow grant, a grant that failed late could
-- be repeated, a removed product could never settle):
--   * A PurchaseId is granted at most once. It goes into data.PurchaseIdCache with the grant,
--     and a retry that arrives while the first call is still granting waits for it.
--   * A grant that errors leaves the purchase unrecorded, so Roblox retries it later. Grants make
--     their one change last and announce it on another thread, so nothing after the change can
--     error and get it repeated.
--   * The receipt is confirmed only once the id is in the SAVED data, so a purchase is never lost
--     to a crash between granting and saving.
--   * A product no longer in Config settles receipts it already granted and holds the rest.

local Receipts = {}

export type Profile = {
	Data: any,
	LastSavedData: any,
	IsActive: (any) -> boolean,
	Save: (any) -> (),
	OnAfterSave: any,
}

export type Deps = {
	wait: (number) -> (),
	warn: (string) -> (),
}

export type Decision = "Granted" | "NotProcessedYet"

-- Ids kept per player. Roblox only re-sends a receipt that was never confirmed, and it does so on
-- the player's next join, so 100 newer purchases in between can't happen in practice.
Receipts.CacheSize = 100
-- Seconds between save attempts while the store is failing.
Receipts.RetryWait = 10
-- Seconds a retry waits between checks while the first call is still granting.
Receipts.OverlapWait = 0.25

local applying: { [string]: boolean } = {}

function Receipts.recorded(profile: Profile, purchaseId: string): boolean
	return table.find(profile.Data.PurchaseIdCache, purchaseId) ~= nil
end

-- Runs the grant unless this purchase is already recorded. True = recorded (now or before).
function Receipts.applyOnce(profile: Profile, purchaseId: string, grant: () -> (), deps: Deps): boolean
	while applying[purchaseId] do
		deps.wait(Receipts.OverlapWait)
	end
	if not profile:IsActive() then
		return false
	end
	local cache = profile.Data.PurchaseIdCache
	if table.find(cache, purchaseId) ~= nil then
		return true
	end
	applying[purchaseId] = true
	local ok, err = pcall(grant)
	if ok then
		while #cache >= Receipts.CacheSize do
			table.remove(cache, 1)
		end
		table.insert(cache, purchaseId)
	end
	applying[purchaseId] = nil
	if not ok then
		deps.warn(`Grant failed for {purchaseId}: {err}`)
	end
	return ok
end

local function savedHas(profile: Profile, purchaseId: string): boolean
	local last = profile.LastSavedData
	local cache = last and last.PurchaseIdCache
	return cache ~= nil and table.find(cache, purchaseId) ~= nil
end

-- Saves until the purchase is in the saved data. True = safe to confirm the receipt.
function Receipts.waitSaved(profile: Profile, purchaseId: string, deps: Deps): boolean
	while profile:IsActive() do
		if savedHas(profile, purchaseId) then
			return true
		end
		local last = profile.LastSavedData
		profile:Save()
		if profile.LastSavedData == last then
			profile.OnAfterSave:Wait()
		end
		if savedHas(profile, purchaseId) then
			return true
		end
		if profile:IsActive() then
			deps.wait(Receipts.RetryWait)
		end
	end
	return false
end

-- The whole receipt: grant once, then confirm only after it is saved. `grant` is nil when the
-- receipt's product is not in Config.
function Receipts.process(profile: Profile?, purchaseId: string, grant: (() -> ())?, deps: Deps): Decision
	if profile == nil or not profile:IsActive() then
		return "NotProcessedYet"
	end
	if grant == nil then
		if not Receipts.recorded(profile, purchaseId) then
			return "NotProcessedYet"
		end
	elseif not Receipts.applyOnce(profile, purchaseId, grant, deps) then
		return "NotProcessedYet"
	end
	return if Receipts.waitSaved(profile, purchaseId, deps) then "Granted" else "NotProcessedYet"
end

return Receipts
