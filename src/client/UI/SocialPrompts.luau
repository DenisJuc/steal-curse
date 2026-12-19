-- Roblox's own social prompts (Config.Social, server side in SocialFeatures):
--   * invite(): the friend invite prompt (the Invite button beside the luck pill opens it); the
--     invite carries the sender's id as launch data, and Roblox fills ReferredByPlayerId for the
--     friend who joins, which the server rewards;
--   * "Favorite" from the server: "Favorite this game?" once, after a first big find, unless it's
--     already a favorite;
--   * "Notify" from the server: the notifications opt-in, after a login-calendar claim (Roblox
--     itself skips it for players under 13, already opted in, or asked in the last 30 days).
-- Every call is pcalled: some platforms can't show a prompt, and Studio can't show most of them.

local AvatarEditorService = game:GetService("AvatarEditorService")
local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local SocialPrompt = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SocialPrompt") :: RemoteEvent

local SocialPrompts = {}

local player = Players.LocalPlayer
local social = Config.Social

-- Opens the invite prompt; false when this player can't send invites here.
function SocialPrompts.invite(): boolean
	local canOk, can = pcall(function()
		return game:GetService("SocialService"):CanSendGameInviteAsync(player)
	end)
	if not canOk or can ~= true then
		return false
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.PromptMessage = social.Invite.PromptMessage
	if social.Invite.InviteMessageId ~= "" then
		options.InviteMessageId = social.Invite.InviteMessageId
	end
	options.LaunchData = HttpService:JSONEncode({ from = player.UserId })
	local ok = pcall(function()
		game:GetService("SocialService"):PromptGameInvite(player, options)
	end)
	return ok
end

local function promptFavorite()
	local placeId = game.PlaceId
	if placeId <= 0 then
		return
	end
	local readOk, favorite = pcall(AvatarEditorService.GetFavoriteAsync, AvatarEditorService, placeId, Enum.AvatarItemType.Asset)
	if readOk and favorite == true then
		return
	end
	pcall(AvatarEditorService.PromptSetFavorite, AvatarEditorService, placeId, Enum.AvatarItemType.Asset, true)
end

local function promptNotifications()
	local ok, can = pcall(ExperienceNotificationService.CanPromptOptInAsync, ExperienceNotificationService)
	if ok and can == true then
		pcall(ExperienceNotificationService.PromptOptIn, ExperienceNotificationService)
	end
end

function SocialPrompts.Start()
	SocialPrompt.OnClientEvent:Connect(function(kind: unknown)
		-- No favorite / notification popups while recording the Studio showcase video.
		if Config.Debug.ShowcaseStart and game:GetService("RunService"):IsStudio() then
			return
		end
		if kind == "Favorite" then
			promptFavorite()
		elseif kind == "Notify" then
			promptNotifications()
		end
	end)
end

return SocialPrompts
