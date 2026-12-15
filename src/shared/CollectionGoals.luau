-- Collection goals (Dec 14, Denis approved): three tracked goals on the HUD from Rebirth
-- Config.CollectionGoals.MinRebirths on, so Rebirths 6-15 always have something close to finish.
-- Each track is a ladder of steps read straight from the Codex save (Huges, Titanics, mutations,
-- rare tiers); a step is done the moment the Codex has it, and the next step takes its place. Pure
-- (no Roblox APIs) so Lune tests cover it; CollectionGoalsService saves the steps done and pays.

local CollectionGoals = {}

export type Track = {
	Id: string,
	-- "SizeUnique" (relics found at Size), "MutatedUnique" (relics found with any mutation),
	-- "TierUnique" (relics of Tier), "SizeTier" (a relic of each of Tiers at Size, in order),
	-- "MutatedTier" (a mutated relic of each of Tiers, in order).
	Kind: string,
	Steps: { number }?,
	Tiers: { string }?,
	Size: string?,
	Tier: string?,
	-- Text with {goal} and {total} (and {tier} for the tier ladders); TextOne for a goal of 1.
	Text: string,
	TextOne: string?,
	-- Dec 15: the row heading on the Codex Goals tab, the HUD's short line (ShortOne for a goal of
	-- 1) and what finishing the whole track gives besides potions.
	Name: string?,
	Short: string?,
	ShortOne: string?,
	Final: { Title: string?, Lantern: string? }?,
}
export type Options = { Tracks: { Track }, Shown: number }
-- The Codex save: base relics found, sizes found, mutations found (exclusive ones never count).
export type Saved = {
	Discovered: { [string]: any }?,
	CodexSizes: { [string]: { [string]: any } }?,
	CodexMutations: { [string]: { [string]: any } }?,
}
export type Relic = { Id: string, Tier: string }
export type Goal = {
	TrackId: string,
	-- 1-based step on its track.
	Step: number,
	Steps: number,
	Text: string,
	-- Short HUD line ("5 Huges", "Huge Mythic").
	Short: string,
	Have: number,
	Goal: number,
}
-- One track on the Codex Goals tab: steps done, and the next step (Have/Goal/Text/Short) unless
-- the track is finished.
export type Status = {
	TrackId: string,
	Done: number,
	Steps: number,
	Have: number,
	Goal: number,
	Text: string,
	Short: string,
	Finished: boolean,
}

local function count(map: { [string]: any }?): boolean
	return type(map) == "table" and next(map) ~= nil
end

local function tierTotal(relics: { Relic }, tier: string): number
	local total = 0
	for _, relic in relics do
		if relic.Tier == tier then
			total += 1
		end
	end
	return total
end

-- Steps a track has (tier ladders: one per tier).
function CollectionGoals.stepCount(track: Track): number
	if track.Kind == "SizeTier" or track.Kind == "MutatedTier" then
		return #(track.Tiers or {})
	end
	return #(track.Steps or {})
end

-- How far `saved` is on step `step` of `track`: (have, goal, text).
function CollectionGoals.measure(track: Track, step: number, saved: Saved, relics: { Relic }): (number, number, string)
	local sizes = saved.CodexSizes or {}
	local mutations = saved.CodexMutations or {}
	local discovered = saved.Discovered or {}
	if track.Kind == "SizeTier" or track.Kind == "MutatedTier" then
		local tier = (track.Tiers or {})[step] or "?"
		local have = 0
		for _, relic in relics do
			if relic.Tier == tier then
				local found = if track.Kind == "SizeTier"
					then type(sizes[relic.Id]) == "table" and sizes[relic.Id][track.Size or "Huge"] ~= nil
					else count(mutations[relic.Id])
				if found then
					have = 1
					break
				end
			end
		end
		local text = string.gsub(track.Text, "{tier}", tier)
		return have, 1, text
	end
	local goal = (track.Steps or {})[step] or 0
	local have = 0
	local total = 0
	for _, relic in relics do
		if track.Kind == "SizeUnique" then
			total += 1
			if type(sizes[relic.Id]) == "table" and sizes[relic.Id][track.Size or "Huge"] ~= nil then
				have += 1
			end
		elseif track.Kind == "MutatedUnique" then
			total += 1
			if count(mutations[relic.Id]) then
				have += 1
			end
		elseif track.Kind == "TierUnique" and relic.Tier == track.Tier then
			total += 1
			if discovered[relic.Id] ~= nil then
				have += 1
			end
		end
	end
	if track.Kind == "TierUnique" then
		total = tierTotal(relics, track.Tier or "")
	end
	goal = math.min(goal, total)
	local template = if goal == 1 and track.TextOne then track.TextOne else track.Text
	local text = string.gsub(string.gsub(template, "{goal}", tostring(goal)), "{total}", tostring(total))
	return math.min(have, goal), goal, text
end

-- The HUD's short line for a step: the track's Short with {goal} and {tier} (the full Text when the
-- track has none).
function CollectionGoals.shortText(track: Track, step: number, goal: number): string
	local template = if goal == 1 and track.ShortOne then track.ShortOne else track.Short
	if not template then
		return (select(1, string.gsub(track.Text, "{goal}", tostring(goal))))
	end
	local tier = (track.Tiers or {})[step] or ""
	return (string.gsub(string.gsub(template, "{goal}", tostring(goal)), "{tier}", tier))
end

-- Every track with its steps done and its next step, in config order (the Codex Goals tab).
function CollectionGoals.statuses(options: Options, saved: Saved, relics: { Relic }, done: { [string]: number }): { Status }
	local list = {}
	for _, track in options.Tracks do
		local steps = CollectionGoals.stepCount(track)
		local at = math.clamp(math.floor(tonumber(done[track.Id]) or 0), 0, steps)
		local step = math.min(at + 1, steps)
		local have, goal, text = CollectionGoals.measure(track, step, saved, relics)
		local finished = at >= steps
		table.insert(list, {
			TrackId = track.Id,
			Done = at,
			Steps = steps,
			Have = if finished then goal else have,
			Goal = goal,
			Text = text,
			Short = CollectionGoals.shortText(track, step, goal),
			Finished = finished,
		})
	end
	return list
end

-- Titles and lantern ids the finished tracks give (in config order).
function CollectionGoals.finalRewards(options: Options, done: { [string]: number }): ({ string }, { string })
	local titles, lanterns = {}, {}
	for _, track in options.Tracks do
		local final = track.Final
		local steps = CollectionGoals.stepCount(track)
		if final and steps > 0 and (tonumber(done[track.Id]) or 0) >= steps then
			if final.Title then
				table.insert(titles, final.Title)
			end
			if final.Lantern then
				table.insert(lanterns, final.Lantern)
			end
		end
	end
	return titles, lanterns
end

-- Steps newly done: walks each track from its saved step while the Codex already has the next one.
-- Returns the new done counts by track and the finished steps in order.
function CollectionGoals.advance(
	options: Options,
	saved: Saved,
	relics: { Relic },
	done: { [string]: number }
): ({ [string]: number }, { { TrackId: string, Step: number, Final: boolean } })
	local nextDone = table.clone(done)
	local finished = {}
	for _, track in options.Tracks do
		local steps = CollectionGoals.stepCount(track)
		local at = math.clamp(math.floor(tonumber(nextDone[track.Id]) or 0), 0, steps)
		while at < steps do
			local have, goal = CollectionGoals.measure(track, at + 1, saved, relics)
			if goal <= 0 or have < goal then
				break
			end
			at += 1
			table.insert(finished, { TrackId = track.Id, Step = at, Final = at == steps })
		end
		nextDone[track.Id] = at
	end
	return nextDone, finished
end

-- The goals to show: each unfinished track's next step, closest to done first (ties keep the
-- config order), at most options.Shown.
function CollectionGoals.shown(options: Options, saved: Saved, relics: { Relic }, done: { [string]: number }): { Goal }
	local list = {}
	for order, track in options.Tracks do
		local steps = CollectionGoals.stepCount(track)
		local at = math.clamp(math.floor(tonumber(done[track.Id]) or 0), 0, steps)
		if at < steps then
			local have, goal, text = CollectionGoals.measure(track, at + 1, saved, relics)
			if goal > 0 then
				table.insert(list, {
					Goal = {
						TrackId = track.Id,
						Step = at + 1,
						Steps = steps,
						Text = text,
						Short = CollectionGoals.shortText(track, at + 1, goal),
						Have = have,
						Goal = goal,
					},
					Fraction = have / goal,
					Order = order,
				})
			end
		end
	end
	table.sort(list, function(a, b)
		if a.Fraction ~= b.Fraction then
			return a.Fraction > b.Fraction
		end
		return a.Order < b.Order
	end)
	local out = {}
	for index = 1, math.min(options.Shown, #list) do
		out[index] = list[index].Goal
	end
	return out
end

return CollectionGoals
