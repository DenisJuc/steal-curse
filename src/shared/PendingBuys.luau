-- Upgrades shown as bought before the server has answered (Dec 31, Denis: spamming upgrades felt
-- delayed). Every tap counts at once: it goes in here, the menu shows the rank and takes the price off
-- what you can spend, and the server is asked for a bundle at a time. When its own rank arrives, the
-- buys it has taken leave the list; what is still here after its answer was refused. Pure, so Lune
-- tests cover it; the server checks every rank and price itself (SkillService).

local PendingBuys = {}

export type Entry = { Id: string, Cost: number, Sent: boolean }
export type Ledger = {
	-- The server's ranks, and those plus everything still on its way.
	Known: { [string]: number },
	Shown: { [string]: number },
	Entries: { Entry },
}

function PendingBuys.new(): Ledger
	return { Known = {}, Shown = {}, Entries = {} }
end

local function count(ledger: Ledger, id: string)
	local shown = ledger.Known[id] or 0
	for _, entry in ledger.Entries do
		if entry.Id == id then
			shown += 1
		end
	end
	ledger.Shown[id] = shown
end

-- What the buys the server has not taken yet cost together.
function PendingBuys.owed(ledger: Ledger): number
	local total = 0
	for _, entry in ledger.Entries do
		total += entry.Cost
	end
	return total
end

function PendingBuys.add(ledger: Ledger, id: string, cost: number)
	table.insert(ledger.Entries, { Id = id, Cost = cost, Sent = false })
	count(ledger, id)
end

-- The server's rank of `id`. Higher than before: that many asked-for buys went through. Lower (a
-- Rebirth, a data reset): the ones on their way were for ranks that are gone.
function PendingBuys.known(ledger: Ledger, id: string, rank: number)
	local before = ledger.Known[id] or 0
	ledger.Known[id] = rank
	local settle = if rank < before then math.huge else rank - before
	local index = 1
	while settle > 0 and index <= #ledger.Entries do
		local entry = ledger.Entries[index]
		if entry.Id == id and (entry.Sent or rank < before) then
			table.remove(ledger.Entries, index)
			settle -= 1
		else
			index += 1
		end
	end
	count(ledger, id)
end

-- The next bundle to ask for: the oldest unsent buy and the ones right behind it of the same upgrade
-- (in order, because the first rank of one upgrade can open the next). Nil: nothing to ask.
function PendingBuys.take(ledger: Ledger, most: number): (string?, number)
	local id, taken = nil :: string?, 0
	for _, entry in ledger.Entries do
		if not entry.Sent then
			if (id and entry.Id ~= id) or taken >= most then
				break
			end
			id = entry.Id
			entry.Sent = true
			taken += 1
		end
	end
	return id, taken
end

-- The server has answered and its ranks are in (`known`): how many of the asked-for buys it refused.
-- A refusal drops everything still waiting too, since those prices built on it.
function PendingBuys.answered(ledger: Ledger): number
	local refused = 0
	for _, entry in ledger.Entries do
		if entry.Sent then
			refused += 1
		end
	end
	if refused > 0 then
		PendingBuys.clear(ledger)
	end
	return refused
end

function PendingBuys.clear(ledger: Ledger)
	local touched = {}
	for _, entry in ledger.Entries do
		touched[entry.Id] = true
	end
	table.clear(ledger.Entries)
	for id in touched do
		count(ledger, id)
	end
end

return PendingBuys
