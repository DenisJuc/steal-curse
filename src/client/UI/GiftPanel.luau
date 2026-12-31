-- Gifts menu (Dec 9, Denis: "separate them"; new look Dec 31): two tabs in a bright window, each built
-- like the Upgrades and Slips cards.
--   Daily      the 7-day login calendar as a stamp card (DailyTab).
--   Playtime   today's play time gifts, one big and the road to the last (PlaytimeTab).
-- This module holds what they share: the claims (one at a time), the clocks, the red dots, and the
-- GIFTS and BOUNTIES tiles under SHOP. The GIFTS tile counts down to the next playtime gift (once all
-- are taken, to tomorrow's login gift) and shows a red dot when any gift is ready.
-- Opening lands on a tab with a gift ready, Daily first. On a new day the menu opens by itself once, as
-- soon as the screen is free, for players who have claimed a login gift before.
-- Each tab shows what a claim paid in its own way; a Fortune Slip then gets its own show (SlipUse.Offer:
-- use it now or keep it in the Backpack).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local CardMotion = require(script.Parent.CardMotion)
local DailyTab = require(script.Parent.DailyTab)
local GiftKit = require(script.Parent.GiftKit)
local HudTile = require(script.Parent.HudTile)
local Motion = require(script.Parent.Motion)
local PlaytimeTab = require(script.Parent.PlaytimeTab)
local Sounds = require(script.Parent.Parent.Sounds)
local Toasts = require(script.Parent.Toasts)
local UIKit = require(script.Parent.UIKit)
local UnlockShow = require(script.Parent.UnlockShow)

local GiftPanel = {}

local PANEL_SIZE = Vector2.new(980, 680)
local REFRESH_EVERY = 0.25
-- The screen has been free this long before the menu opens by itself, and it gives up after this long.
local GREET_QUIET, GREET_WITHIN = 2.5, 90
-- After a claim that went through, taps wait for the claimed state to arrive, at most this long.
local CLAIM_SETTLE = 1

local player = Players.LocalPlayer

local function now(): number
	return workspace:GetServerTimeNow()
end

local function claimed(index: number): boolean
	local list = player:GetAttribute("PlaytimeClaimed")
	if type(list) ~= "string" then
		return false
	end
	for part in string.gmatch(list, "%d+") do
		if tonumber(part) == index then
			return true
		end
	end
	return false
end

-- Seconds until playtime gift `index` unlocks (<= 0 = ready); nil before the session starts.
local function secondsLeft(index: number): number?
	local start = player:GetAttribute("PlaytimeStart")
	if type(start) ~= "number" then
		return nil
	end
	return start + Config.PlaytimeGifts[index].Minutes * 60 - now()
end

-- Login gift: ready now, or seconds until it is. The server mirrors LoginReady every 15 s, so
-- the client counts down to the UTC midnight after the day it saw the gift taken and offers the
-- claim the moment that passes (the server checks the day itself). One second of margin keeps a
-- tap from landing just before the server's midnight.
local takenDay: number? = nil
local function loginState(): (boolean, number, number)
	local nextDay = player:GetAttribute("LoginNext")
	local upcoming = if type(nextDay) == "number" then nextDay else 1
	if player:GetAttribute("LoginReady") == true then
		takenDay = nil
		-- The gift after this one opens at the next UTC midnight.
		return true, GiftKit.DAY - now() % GiftKit.DAY, upcoming
	end
	if takenDay == nil then
		takenDay = now() // GiftKit.DAY
	end
	local left = ((takenDay :: number) + 1) * GiftKit.DAY - now()
	return left <= -1, left, upcoming
end

-- Playtime gifts ready now and seconds to the next one (math.huge when none is left today).
local function playtimeStatus(): (number, number)
	local ready, nextLeft = 0, math.huge
	for index in Config.PlaytimeGifts do
		local left = secondsLeft(index)
		if left and not claimed(index) then
			if left <= 0 then
				ready += 1
			else
				nextLeft = math.min(nextLeft, left)
			end
		end
	end
	return ready, nextLeft
end

-- `isFree`: nothing outside the menus has the screen (Spirit Sight hides them).
function GiftPanel.Start(
	screen: ScreenGui,
	onOpen: () -> (),
	onBounties: () -> (),
	isFree: () -> boolean
): { Toggle: () -> (), SetVisible: (boolean) -> () }
	type Tab = { Refresh: () -> (), Step: (number) -> (), Opened: () -> () }
	local tabs: { [string]: Tab } = {}
	local pages: { [string]: Frame } = {}
	local currentTab = "Daily"
	local panel, content, selectTab, tabButtons

	local function show(id: string)
		currentTab = id
		for name, page in pages do
			page.Visible = name == id
		end
		if selectTab then
			selectTab(id)
		end
		if panel.Visible and panel:GetAttribute("Closing") ~= true then
			tabs[id].Opened()
		end
	end
	panel, content, selectTab, tabButtons = UIKit.window(screen, "GiftsMenu", "Gifts", PANEL_SIZE, {
		{ Id = "Daily", Text = "Daily", Icon = "Gift" },
		{ Id = "Playtime", Text = "Playtime", Icon = "Clock" },
	}, function(id)
		if id ~= currentTab then
			show(id)
		end
	end)
	local badges = { Daily = UIKit.countBadge(tabButtons.Daily, 24), Playtime = UIKit.countBadge(tabButtons.Playtime, 24) }
	for id in badges do
		pages[id] = UIKit.create("Frame", {
			Name = `{id}Page`,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = id == currentTab,
			Parent = content,
		})
	end

	local function refreshAll()
		tabs[currentTab].Refresh()
	end

	-- One claim at a time: on a slow connection a second tap used to send another request while the
	-- first was on its way, and its "Already claimed" popped up beside the reward (Dec 11 review).
	local claiming = false
	local function claim(remote: RemoteFunction, argument: any?): any?
		if claiming then
			return nil
		end
		claiming = true
		local ok, answer = pcall(remote.InvokeServer, remote, argument)
		if not ok or type(answer) ~= "table" then
			claiming = false
			Toasts.Show(if ok and type(answer) == "string" then answer else "Try again in a moment.")
			return nil
		end
		-- Until the claimed state lands, the gift would still read ready.
		local stopAt = os.clock() + CLAIM_SETTLE
		while os.clock() < stopAt and (if argument then not claimed(argument) else player:GetAttribute("LoginReady") == true) do
			task.wait()
		end
		claiming = false
		if not argument then
			-- Just after midnight LoginReady was still false here, so nothing else restarts the countdown.
			takenDay = nil
		end
		Sounds.Play("Collect")
		local reward = if type(answer.Reward) == "table" then answer.Reward else {}
		if #GiftKit.paid(reward) == 0 and type(answer.Text) == "string" then
			-- Nothing to show (the potion stacks are full): say why.
			Toasts.Show(answer.Text)
		end
		return reward
	end

	local host: GiftKit.Host = {
		Claim = claim,
		Login = loginState,
		OnScreen = function(page: GuiObject): boolean
			return panel.Visible and panel:GetAttribute("Closing") ~= true and page.Visible
		end,
	}
	tabs.Daily = DailyTab.Build(pages.Daily, host)
	tabs.Playtime = PlaytimeTab.Build(pages.Playtime, host, { Secs = secondsLeft, Claimed = claimed })

	-- HUD tiles under SHOP: Gifts (timer chip until one is ready) and Bounties (its own menu).
	local giftTile = HudTile.make(screen, "GiftButton", 2, "Gifts", "Gift", onOpen)
	local bountyTile = HudTile.make(screen, "BountyButton", 3, "Bounties", "Journal", onBounties)

	local elapsed = REFRESH_EVERY
	RunService.RenderStepped:Connect(function(dt)
		if panel.Visible then
			tabs[currentTab].Step(dt)
		end
		elapsed += dt
		if elapsed < REFRESH_EVERY then
			return
		end
		elapsed = 0
		local playReady, nextLeft = playtimeStatus()
		local loginReady, loginLeft = loginState()
		UIKit.setBadge(badges.Daily, if loginReady then 1 else 0)
		UIKit.setBadge(badges.Playtime, playReady)
		HudTile.setReady(giftTile, loginReady or playReady > 0)
		HudTile.setReady(bountyTile, ((player:GetAttribute("BountiesReady") or 0) :: any) > 0)
		local left = if nextLeft < math.huge then nextLeft else loginLeft
		giftTile.Chip.Visible = playReady == 0 and not loginReady and player:GetAttribute("PlaytimeStart") ~= nil
		giftTile.Chip.Text = Format.duration(math.ceil(math.max(0, left)))
		if panel.Visible then
			refreshAll()
		end
	end)
	-- A new claim (or the server's day change) restarts the countdown from the day it was seen.
	for _, attribute in { "LoginReady", "LoginNext" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			takenDay = nil
		end)
	end
	-- Opening the menu lands on a tab with a gift ready (Daily first).
	-- (Shrinking away, the window shows itself once more: MenuMotion's "Closing".)
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.Visible and panel:GetAttribute("Closing") ~= true then
			local loginReady = loginState()
			local playReady = playtimeStatus()
			show(if loginReady then "Daily" elseif playReady > 0 then "Playtime" else currentTab)
		end
	end)

	local pictures = table.clone(GiftKit.Pictures)
	for _, slip in ItemConfig.Slips do
		table.insert(pictures, slip.Icon)
	end
	CardMotion.preload(pictures)

	-- A new day for someone who has claimed before: today's gift comes to them, once a visit. Never over
	-- another menu, a show, Spirit Sight or the AFK camera, nor for somebody who is away.
	task.spawn(function()
		local stopAt = os.clock() + GREET_WITHIN
		local freeSince = os.clock()
		while os.clock() < stopAt do
			task.wait(0.25)
			if panel.Visible then
				return
			end
			local loginReady, _, upcoming = loginState()
			local known = loginReady and (upcoming > 1 or player:GetAttribute("LoginRelicDone") == true)
			local gui = screen.Parent
			local free = known
				and giftTile.Holder.Visible
				and screen.Enabled
				and isFree()
				and player:GetAttribute("Afk") ~= true
				and not (gui and gui:FindFirstChild("IntroUI"))
				and not UIKit.anyMenuOpen(screen)
				and not UnlockShow.IsPlaying()
				and not UnlockShow.ScreenTaken()
			if not free then
				freeSince = os.clock()
			elseif os.clock() - freeSince >= GREET_QUIET then
				Motion.punch(giftTile.Button, 4)
				onOpen()
				return
			end
		end
	end)

	return {
		Toggle = function()
			UIKit.toggle(panel)
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return GiftPanel
