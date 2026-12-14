-- The new-player (onboarding) funnel LiveAnalytics logs to the Creator Dashboard, in the order a
-- first session usually goes. Each step is a milestone the player reaches themselves, logged once
-- per player; the dashboard shows how many reach each one, so the biggest drop says what to fix.
-- Session length, retention and purchases are on Roblox's own dashboards, so they aren't steps.
-- Renumbering mixes old and new data on the dashboard: add new steps at the end after launch.
-- Roblox counts a logged step as passing every earlier one, so steps are sent strictly in order
-- (OnboardingFunnel.release): one reached early (a bind before the first Rare+) waits until every
-- step before it is reached, and a player shows at step N only if they really did 1..N.

local OnboardingFunnel = {}

export type Step = { Key: string, Name: string }

OnboardingFunnel.Steps = {
	{ Key = "Joined", Name = "Joined" },
	-- The intro hunt ended (sealed or skipped; the step's field says which).
	{ Key = "IntroDone", Name = "Intro Done" },
	-- A real roll (Source "Scan"), not the intro's free relic.
	{ Key = "FirstRoll", Name = "First Roll" },
	-- From the player's own rolls and hunts (not a code's or gift's Fortune Slip). There is no
	-- "First Display": empty pedestals fill themselves, so the intro relic already counts.
	{ Key = "FirstRare", Name = "First Rare+" },
	{ Key = "FirstUpgrade", Name = "First Upgrade" },
	-- Back in the wild after the intro: held Bind on a spirit.
	{ Key = "FirstBind", Name = "First Bind Started" },
	{ Key = "FirstCapture", Name = "First Wild Capture" },
	{ Key = "FirstCodexClaim", Name = "First Codex Reward" },
	{ Key = "FirstRebirth", Name = "First Rebirth" },
} :: { Step }

local numbers: { [string]: number } = {}
for index, step in OnboardingFunnel.Steps do
	numbers[step.Key] = index
end

function OnboardingFunnel.numberOf(key: string): number?
	return numbers[key]
end

-- Marks `key` reached and returns the step numbers to send now, in order: every step after the
-- last one sent whose earlier steps are all reached. `state` is { Reached, Sent } per player.
export type State = { Reached: { [string]: boolean }, Sent: number }

function OnboardingFunnel.newState(): State
	return { Reached = {}, Sent = 0 }
end

function OnboardingFunnel.release(state: State, key: string): { number }
	local out = {}
	if not numbers[key] then
		return out
	end
	state.Reached[key] = true
	while state.Sent < #OnboardingFunnel.Steps and state.Reached[OnboardingFunnel.Steps[state.Sent + 1].Key] do
		state.Sent += 1
		table.insert(out, state.Sent)
	end
	return out
end

function OnboardingFunnel.nameOf(key: string): string?
	local index = numbers[key]
	return if index then OnboardingFunnel.Steps[index].Name else nil
end

return OnboardingFunnel
