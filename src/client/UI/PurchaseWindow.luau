-- Roblox's own purchase window. Every prompt this client opens goes through here, so a purchase's show
-- (Announcements, UnlockShow) can wait until the window is out of the way: the product is granted while
-- it still says "Purchase completed". Nothing open (a receipt that arrives on joining, a tester code)
-- means nothing to wait for.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local PurchaseWindow = {}

-- A window that never reported back counts as closed after this long: soon when only the server knows
-- whether it opened one, late when this client opened it (somebody may just leave it open).
local ASKED_SECONDS = 60
local OPENED_SECONDS = 600

local player = Players.LocalPlayer
-- Open until then (os.clock), nil when closed.
local openUntil: number? = nil

local function prompt(open: () -> (), seconds: number)
	openUntil = os.clock() + seconds
	local ok, problem = pcall(open)
	if not ok then
		openUntil = nil
		warn(`[PurchaseWindow] {problem}`)
	end
end

function PurchaseWindow.Pass(id: number)
	prompt(function()
		MarketplaceService:PromptGamePassPurchase(player, id)
	end, OPENED_SECONDS)
end

function PurchaseWindow.Product(id: number)
	prompt(function()
		MarketplaceService:PromptProductPurchase(player, id)
	end, OPENED_SECONDS)
end

-- The server opens this one (products with odds: it checks the player may buy them first).
function PurchaseWindow.FromServer(ask: () -> ())
	prompt(ask, ASKED_SECONDS)
end

function PurchaseWindow.IsOpen(): boolean
	return openUntil ~= nil and os.clock() < openUntil
end

-- `onBought` runs when a window closes on a purchase.
function PurchaseWindow.Start(onBought: () -> ())
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who: Instance, _, purchased: boolean)
		if who == player then
			openUntil = nil
			if purchased then
				onBought()
			end
		end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, _, purchased: boolean)
		if userId == player.UserId then
			openUntil = nil
			if purchased then
				onBought()
			end
		end
	end)
end

return PurchaseWindow
