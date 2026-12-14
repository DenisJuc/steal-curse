-- Zone events (ZoneEvents module): runs the server-wide schedule and publishes it on workspace
-- attributes for every client (beacon, ambience, buff pills, the in-zone chip):
--   ZoneEventEnds_<Id>                            server time each running event ends (nil = off)
--   ZoneEvent / ZoneEventArea / ZoneEventEndsAt   the first running event (older readers)
-- Bought events (Dec 5, Denis: "they should stack, and buying the same event resets it to 5 min")
-- run on their own timer next to the schedule: they start at once even while another event runs
-- (each event has its own area, so they never overlap), and buying one that is already running
-- sets it to a fresh full Duration. They used to wait in a queue until the running event ended.
-- Server-wide buffs (Dec 8, Denis's tester note "make it so that events are active anywhere you are
-- not zone specific"): an event still shows over its own area (beam, sky, particles), but its buff
-- counts for every player wherever they are. Factors() multiplies every running event together:
-- RollService adds the Luck to everyone's luck and the Mutation to every roll's mutation chance,
-- BindService adds the Bonus to every capture.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ZoneEvents = require(ReplicatedStorage.Shared.ZoneEvents)
local MultiplierService = require(script.Parent.MultiplierService)

local ZoneEventService = {}

local options = Config.ZoneEvents :: ZoneEvents.Options
local state: ZoneEvents.State = ZoneEvents.new(0, options)
local rng = Random.new()

local function nextNumber(): number
	return rng:NextNumber()
end

-- Bought events: id -> server time it ends.
local bought: { [string]: number } = {}

-- When `id` ends (the later of the schedule and a purchase), or nil when it isn't running.
local function endsOf(id: string, now: number): number?
	local ends = nil
	if state.Phase == "Active" and state.EventId == id and state.EndsAt > now then
		ends = state.EndsAt
	end
	local paid = bought[id]
	if paid and paid > now and (not ends or paid > ends) then
		ends = paid
	end
	return ends
end

local function runningList(now: number): { ZoneEvents.Event }
	local list = {}
	for _, event in options.Events do
		if endsOf(event.Id, now) then
			table.insert(list, event)
		end
	end
	return list
end

-- Ids of the running events at the last publish, so luck is refreshed only when the set changes.
local lastRunning = ""

local function publish()
	local now = workspace:GetServerTimeNow()
	local ids = {}
	for _, event in runningList(now) do
		table.insert(ids, event.Id)
	end
	local running = table.concat(ids, ",")
	if running ~= lastRunning then
		lastRunning = running
		-- Event luck counts for everyone: update every player's luck (and the HUD's xN) now.
		for _, player in Players:GetPlayers() do
			MultiplierService.Refresh(player)
		end
	end
	for _, event in options.Events do
		local ends = endsOf(event.Id, now)
		workspace:SetAttribute(`ZoneEventEnds_{event.Id}`, ends)
	end
	local first = runningList(now)[1]
	workspace:SetAttribute("ZoneEvent", if first then first.Id else nil)
	workspace:SetAttribute("ZoneEventArea", if first then first.Area else nil)
	workspace:SetAttribute("ZoneEventEndsAt", if first then endsOf(first.Id, now) else nil)
	-- No advance notice (2026-11-08): players find out when an event starts. The schedule still has
	-- its warning phase internally, it just isn't published.
	workspace:SetAttribute("ZoneEventSoon", nil)
	workspace:SetAttribute("ZoneEventStartsAt", nil)
end

-- Every running event (empty when none).
function ZoneEventService.Running(): { ZoneEvents.Event }
	return runningList(workspace:GetServerTimeNow())
end

-- What all running events add together, for every player anywhere (1 = no effect).
function ZoneEventService.Factors(): ZoneEvents.Factors
	local factors = { Luck = 1, Bonus = 1, Mutation = 1 }
	for _, event in ZoneEventService.Running() do
		factors.Luck *= event.Luck
		factors.Bonus *= event.Bonus
		factors.Mutation *= event.Mutation
	end
	factors.Luck = math.min(Config.Luck.MaxEvent, factors.Luck)
	return factors
end

-- The highest bonus-roll cap among running events (0 when none sets one).
function ZoneEventService.BonusCap(): number
	local cap = 0
	for _, event in ZoneEventService.Running() do
		cap = math.max(cap, event.BonusCap or 0)
	end
	return cap
end

-- The first running event (nil when none).
function ZoneEventService.Active(): ZoneEvents.Event?
	return runningList(workspace:GetServerTimeNow())[1]
end

-- Debug: start `id` now, or end the current event ("off").
function ZoneEventService.Force(id: string): boolean
	local now = workspace:GetServerTimeNow()
	if id == "off" then
		if state.Phase == "Active" then
			state.EndsAt = now
		end
		table.clear(bought)
		publish()
		return true
	end
	if not ZoneEvents.byId(options, id) then
		return false
	end
	ZoneEvents.force(state, id, now, options)
	publish()
	return true
end

-- Bought events (ShopService): start now for a full Duration, next to anything already running;
-- buying one that is already running (free or bought) adds a full Duration to its end (Dec 8
-- review: it used to restart at a full Duration, so a buy with 4 minutes left added 1).
-- Returns "Started" (or "Renewed").
function ZoneEventService.Summon(id: string): string?
	if not ZoneEvents.byId(options, id) then
		return nil
	end
	local now = workspace:GetServerTimeNow()
	local current = endsOf(id, now)
	local renewed = current ~= nil
	bought[id] = (current or now) + options.Duration
	publish()
	return if renewed then "Renewed" else "Started"
end

function ZoneEventService.Init()
	state = ZoneEvents.new(workspace:GetServerTimeNow(), options)
	publish()
	task.spawn(function()
		while true do
			task.wait(1)
			local changed = false
			while ZoneEvents.advance(state, workspace:GetServerTimeNow(), nextNumber, options) do
				changed = true
			end
			-- Republish on schedule changes and whenever a bought event runs out.
			local now = workspace:GetServerTimeNow()
			for eventId, ends in bought do
				if ends <= now then
					bought[eventId] = nil
					changed = true
				end
			end
			if changed then
				publish()
			end
		end
	end)
end

return ZoneEventService
