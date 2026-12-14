-- Social features (Dec 13): friend-invite eligibility, the return-notification schedule and the
-- Config.Social rewards (SocialRules, SocialFeatures).

local Config = require("../../src/shared/Config")
local GiftRewards = require("../../src/shared/GiftRewards")
local ItemConfig = require("../../src/shared/ItemConfig")
local RarityConfig = require("../../src/shared/RarityConfig")
local SocialRules = require("../../src/shared/SocialRules")
local expect = require("../lib/expect")

local DAY = 86400

local function ce(amount: number): string
	return tostring(math.floor(amount))
end

return {
	{
		Name = "invites: only a brand-new save invited by someone else, once",
		Run = function()
			expect.equal(SocialRules.inviteeEligible(42, 7, true, false), true, "new save, invited")
			expect.equal(SocialRules.inviteeEligible(nil, 7, true, false), false, "not invited")
			expect.equal(SocialRules.inviteeEligible(0, 7, true, false), false, "no referrer id")
			expect.equal(SocialRules.inviteeEligible(7, 7, true, false), false, "invited themself")
			expect.equal(SocialRules.inviteeEligible(42, 7, false, false), false, "an old save can't claim")
			expect.equal(SocialRules.inviteeEligible(42, 7, true, true), false, "only once")
			expect.equal(SocialRules.inviterEligible(0, 10), true, "first friend")
			expect.equal(SocialRules.inviterEligible(10, 10), false, "capped")
		end,
	},
	{
		Name = "notifications: shrine full when the offline cap fills, day gift after the UTC day turns",
		Run = function()
			local options = Config.Social.Notifications
			local now = 100 * DAY + 5 * 3600
			local notices = SocialRules.leaveNotices(now, {
				ShrineFullCE = 5000,
				CapSeconds = 7200,
				LoginClaimedToday = true,
				NextLoginDay = 3,
			}, options, ce)
			expect.equal(#notices, 2, "two notices")
			expect.equal(notices[1].Kind, "ShrineFull", "shrine first")
			expect.equal(notices[1].DueAt, now + 7200, "when the cap fills")
			expect.equal(notices[1].Params.amount, "5000", "amount")
			expect.equal(notices[2].Kind, "DailyGift", "gift")
			expect.equal(notices[2].DueAt, 101 * DAY + options.GiftDelaySeconds, "after the next UTC day")
			expect.equal(notices[2].Params.day, "3", "which day")
		end,
	},
	{
		Name = "notifications: no shrine notice without income; an unclaimed gift is due sooner",
		Run = function()
			local options = Config.Social.Notifications
			local now = 100 * DAY + 5 * 3600
			local notices = SocialRules.leaveNotices(now, {
				ShrineFullCE = 0,
				CapSeconds = 7200,
				LoginClaimedToday = false,
				NextLoginDay = 1,
			}, options, ce)
			expect.equal(#notices, 1, "only the gift")
			expect.equal(notices[1].Kind, "DailyGift", "gift")
			expect.equal(notices[1].DueAt, now + options.UnclaimedGiftSeconds, "soon")
		end,
	},
	{
		Name = "social config: rewards are valid gifts, the favorite tier exists, sending is off until set up",
		Run = function()
			local known = { Tiers = {}, Pools = {}, Lanterns = {}, Items = {} }
			for _, tier in RarityConfig.Tiers do
				known.Tiers[tier.Id] = true
			end
			for id in Config.MysteryGifts do
				known.Pools[id] = true
			end
			for _, lantern in Config.Lanterns.List do
				known.Lanterns[lantern.Id] = true
			end
			for _, item in ItemConfig.Items do
				known.Items[item.Id] = true
			end
			local invite = Config.Social.Invite
			local problems = GiftRewards.validate({ invite.InviterReward :: any, invite.InviteeReward :: any }, known, "Invite")
			expect.equal(#problems, 0, table.concat(problems, "; "))
			expect.truthy(RarityConfig.IndexById[Config.Social.Favorite.MinTier] ~= nil, "favorite tier exists")
			expect.truthy(invite.MaxInviterRewards > 0, "inviter cap")
			-- Sending needs the dashboard strings; turning Send on without them would only warn.
			local notifications = Config.Social.Notifications
			if notifications.Send then
				local any = false
				for _, id in notifications.MessageIds do
					any = any or id ~= ""
				end
				expect.truthy(any, "Send is on but no MessageIds are filled in")
			end
			for kind in notifications.MessageIds do
				expect.truthy(kind == "ShrineFull" or kind == "DailyGift", `known notice kind {kind}`)
			end
		end,
	},
}
