-- The shop funnel LiveAnalytics logs to the Creator Dashboard (Dec 29: 0 sales, and nothing said
-- whether players never open the Shop, or open it and don't want what's in it). One "try" is one
-- opening of the Shop; each step goes out once per try, in order.
-- Pure, so Lune can test it.

local ShopFunnel = {}

-- The funnel's name on the dashboard.
ShopFunnel.Id = "Shop"

ShopFunnel.Steps = {
	{ Key = "Opened", Name = "Opened the Shop" },
	-- Roblox's own purchase window came up (it closed again, with or without buying).
	{ Key = "Tapped", Name = "Tapped an Item" },
	{ Key = "Bought", Name = "Bought" },
} :: { { Key: string, Name: string } }

-- Where the Shop can be opened from: what the client sends -> what the dashboard shows.
ShopFunnel.Sources = {
	Button = "Shop button",
	Stand = "Starter Pack stand",
} :: { [string]: string }
-- A purchase window with no Shop behind it (the Golden Pedestal card in the Pedestals menu).
ShopFunnel.Elsewhere = "Elsewhere"

-- Seconds a try stays open: a purchase window later than this came from somewhere else.
ShopFunnel.TrySeconds = 120
-- Opening the Shop again this soon is the same try (and flicking it open and shut costs no events).
ShopFunnel.ReopenSeconds = 30

export type Try = { Id: string, Source: string, At: number, Sent: number }

-- A new try, or nil when `source` is not one of ours (it comes from the client).
function ShopFunnel.open(id: string, source: unknown, now: number): Try?
	local label = if type(source) == "string" then ShopFunnel.Sources[source] else nil
	if not label then
		return nil
	end
	return { Id = id, Source = label, At = now, Sent = 0 }
end

function ShopFunnel.isReopen(last: Try?, now: number): boolean
	return last ~= nil and now - last.At < ShopFunnel.ReopenSeconds
end

function ShopFunnel.isOpen(try: Try?, now: number): boolean
	return try ~= nil and now - try.At <= ShopFunnel.TrySeconds
end

-- The step numbers to send now that `try` got as far as `key`: each once, in order.
function ShopFunnel.reach(try: Try, key: string): { number }
	local out = {}
	for number, step in ShopFunnel.Steps do
		if step.Key == key then
			while try.Sent < number do
				try.Sent += 1
				table.insert(out, try.Sent)
			end
		end
	end
	return out
end

-- How far along the player is, so newcomers and regulars can be told apart.
function ShopFunnel.stage(rebirths: number): string
	if rebirths <= 0 then
		return "Before Rebirth 1"
	elseif rebirths < 5 then
		return "Rebirth 1-4"
	elseif rebirths < 20 then
		return "Rebirth 5-19"
	end
	return "Rebirth 20+"
end

return ShopFunnel
