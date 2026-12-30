-- Fortune Slips from the client's side (Dec 30, Denis: "slips as items ... you can use them whenever
-- you want"). A slip a gift gave gets the big show with "Use now" and "Keep" (Keep: it flies into the
-- Backpack); using one, from there or from the Backpack's Slips tab, closes the menus, burns the slip
-- (UnlockShow) and asks the server for its roll, which RollReel then plays with its own card.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GiftRewards = require(ReplicatedStorage.Shared.GiftRewards)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local Toasts = require(script.Parent.Toasts)
local UIKit = require(script.Parent.UIKit)
local UnlockShow = require(script.Parent.UnlockShow)

local ItemAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemAction") :: RemoteFunction

local SlipUse = {}

-- The longest the screen is kept free for a burned slip's roll to start.
local ROLL_SECONDS = 1.5

local player = Players.LocalPlayer
local tierIds: { string } = {}
for _, tier in RarityConfig.Tiers do
	table.insert(tierIds, tier.Id)
end

local closeMenus: () -> () = function() end
local slipPlaying: () -> boolean = function()
	return false
end
local using = false
-- Burned, its roll not on the reel yet.
local rolling = false

-- The slip `slipId` is in the Backpack now: itself, what a Rebirth lifted it to, or nil once it is used.
local function heldSlip(slipId: string): ItemConfig.Slip?
	local slip = ItemConfig.SlipById[slipId]
	if not slip then
		return nil
	end
	local lifted = ItemConfig.SlipByTier[GiftRewards.slipTier(slip.Tier, (player:GetAttribute("Rebirths") or 0) :: any, Config.SlipFloors, tierIds, true)]
	for _, each in { slip, lifted } do
		if each and ((player:GetAttribute(`Item_{each.Id}`) or 0) :: any) > 0 then
			return each
		end
	end
	return nil
end

-- `from`: the slip's picture on screen, for it to take off from.
function SlipUse.Use(wanted: string, from: UnlockShow.Place?)
	local slip = heldSlip(wanted)
	if using or not slip then
		return
	end
	using = true
	closeMenus()
	task.spawn(function()
		UnlockShow.BurnSlip(slip.Icon, UIKit.tierColor(slip.Tier), from)
		-- No other show may open over the roll: the reel holds the screen as soon as it has it.
		rolling = true
		local ok, result = pcall(function()
			return ItemAction:InvokeServer("Use", slip.Id)
		end)
		local worked = ok and type(result) == "table" and result.Ok == true
		local stopAt = os.clock() + ROLL_SECONDS
		while worked and not slipPlaying() and os.clock() < stopAt do
			task.wait()
		end
		rolling = false
		using = false
		if not worked then
			Toasts.Show(if ok and type(result) == "table" and type(result.Message) == "string" then result.Message else "Try again in a moment.")
		end
	end)
end

-- The big show for a slip that just came out of a gift; it is in the Backpack already. Looked up when
-- the show's turn comes: used up by then, there is nothing to offer.
function SlipUse.Offer(slipId: string)
	UnlockShow.Play(function(): UnlockShow.Show?
		local slip = heldSlip(slipId)
		if not slip then
			return nil
		end
		return {
			Pictures = { { Icon = slip.Icon } },
			Ribbon = "FORTUNE SLIP!",
			Title = slip.Name,
			Text = `One free roll: {ItemConfig.slipPromise(slip)}, guaranteed`,
			Color = UIKit.tierColor(slip.Tier),
			ToBackpack = true,
			Choices = {
				{
					Text = "Use now",
					Kind = "Green",
					Run = function()
						SlipUse.Use(slip.Id)
					end,
				},
				{ Text = "Keep", Kind = "Blue" },
			},
		}
	end)
end

-- A burned slip's roll is about to start.
function SlipUse.IsRolling(): boolean
	return rolling
end

-- SlipPlaying: the reel is rolling a slip, or its card is up (RollReel).
function SlipUse.Start(callbacks: { CloseMenus: () -> (), SlipPlaying: () -> boolean })
	closeMenus = callbacks.CloseMenus
	slipPlaying = callbacks.SlipPlaying
end

return SlipUse
