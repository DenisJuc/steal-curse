-- Pure rules for the social features (SocialService, Config.Social): who earns a friend-invite
-- reward, and when the "come back" notifications are due. Kept free of Roblox types so the
-- headless Lune tests can check them.

local SocialRules = {}

local DAY = 86400

-- An invited friend's welcome gift: only a brand-new save (no rolls yet) that was really invited by
-- someone else, and only once.
function SocialRules.inviteeEligible(referrerId: number?, ownId: number, newSave: boolean, alreadyRewarded: boolean): boolean
	return type(referrerId) == "number" and referrerId > 0 and referrerId ~= ownId and newSave and not alreadyRewarded
end

-- The inviter's reward for one more friend, up to `max` friends in total (stops alt-account farming).
function SocialRules.inviterEligible(rewardedSoFar: number, max: number): boolean
	return rewardedSoFar < max
end

export type LeaveInfo = {
	-- The offline payout waiting once the cap is reached (0 = no income, nothing to say).
	ShrineFullCE: number,
	-- Seconds of absence the offline payout keeps growing for.
	CapSeconds: number,
	-- Today's login gift is claimed (the next one opens at the next UTC day), and which one it is.
	LoginClaimedToday: boolean,
	NextLoginDay: number,
}

export type Notice = { Kind: string, DueAt: number, Params: { [string]: string } }

-- What to tell a player who leaves at `now` (UTC seconds), and when. `options` = Config.Social.
-- Notifications: ShrineFullMinCE, GiftDelaySeconds (after the UTC day turns), UnclaimedGiftSeconds.
-- Roblox delivers at most one a day per player, so the earlier one usually wins.
function SocialRules.leaveNotices(now: number, info: LeaveInfo, options: any, formatCE: (number) -> string): { Notice }
	local notices = {}
	if info.ShrineFullCE >= (options.ShrineFullMinCE or 1) and info.CapSeconds > 0 then
		table.insert(notices, {
			Kind = "ShrineFull",
			DueAt = now + info.CapSeconds,
			Params = { amount = formatCE(info.ShrineFullCE) },
		})
	end
	local giftAt = if info.LoginClaimedToday
		then (now // DAY + 1) * DAY + (options.GiftDelaySeconds or 0)
		else now + (options.UnclaimedGiftSeconds or 3 * 3600)
	table.insert(notices, {
		Kind = "DailyGift",
		DueAt = giftAt,
		Params = { day = tostring(info.NextLoginDay) },
	})
	return notices
end

return SocialRules
