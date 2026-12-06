-- Zone events (ZoneEvents module): runs the server-wide schedule and publishes it on workspace
-- attributes for every client (beacon, ambience, buff pills, the in-zone chip):
--   ZoneEventEnds_<Id>                            server time each running event ends (nil = off)
--   ZoneEvent / ZoneEventArea / ZoneEventEndsAt   the first running event (older readers)
-- Bought events (Dec 5, Denis: "they should stack, and buying the same event resets it to 5 min")
-- run on their own timer next to the schedule: they start at once even while another event runs
-- (each event has its own area, so they never overlap), and buying one that is already running
-- sets it to a fresh full Duration. They used to wait in a queue until the running event ended.
-- BindService asks Factors(area) for every capture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ZoneEvents = require(ReplicatedStorage.Shared.ZoneEvents)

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

local function publish()
	local now = workspace:GetServerTimeNow()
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

-- The running event over `area` (nil when none).
function ZoneEventService.ActiveIn(area: string): ZoneEvents.Event?
	local now = workspace:GetServerTimeNow()
	for _, event in options.Events do
		if event.Area == area and endsOf(event.Id, now) then
			return event
		end
	end
	return nil
end

function ZoneEventService.Factors(area: string): ZoneEvents.Factors
	local event = ZoneEventService.ActiveIn(area)
	if not event then
		return { Luck = 1, Bonus = 1, Mutation = 1 }
	end
	return { Luck = math.min(Config.Luck.MaxEvent, event.Luck), Bonus = event.Bonus, Mutation = event.Mutation }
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
-- the same event bought again restarts at a full Duration. Returns "Started" (or "Renewed").
function ZoneEventService.Summon(id: string): string?
	if not ZoneEvents.byId(options, id) then
		return nil
	end
	local now = workspace:GetServerTimeNow()
	local renewed = endsOf(id, now) ~= nil
	bought[id] = now + options.Duration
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
