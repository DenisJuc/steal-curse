-- Roblox's chat on a computer. It opens at the top left, right over our left column, and takes the
-- clicks: with it open, Pedestals and the Upgrades "< Hubs" button did nothing (Dec 24, test Studio).
-- So it sits at the bottom left, where the HUD has no buttons, and steps aside while a menu is open.
-- It also waits out a tutorial whose tip would sit under it (the tips left of the Backpack).
-- Phones keep Roblox's own placement: the thumbstick is at the bottom left, and chat starts closed.

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

local Settings = require(script.Parent.Settings)
local UIKit = require(script.Parent.UI.UIKit)

local ChatPlace = {}

-- A little shorter than Roblox's own, so it ends below the left column on a 720p screen.
local HEIGHT_SCALE = 0.8
-- Put away for a tip, the chat comes back once the tips have stayed clear of it this long (or ended):
-- not in and out with every step, and not gone for good behind a last tip the player ignores.
local CLEAR_SECONDS = 20

-- "ChatActive" is what the player's own chat icon switches, so a chat they closed stays closed. The
-- Enabled switches are left to the scenes that hide every interface (Effects/WildFinds).
local function isOpen(): boolean
	local ok, open = pcall(StarterGui.GetCore, StarterGui, "ChatActive")
	return ok and open == true
end

function ChatPlace.Start(screen: ScreenGui)
	local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	local input = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if Settings.IsTouchDevice() or not window or not input then
		return
	end
	window.VerticalAlignment = Enum.VerticalAlignment.Bottom
	window.HeightScale = HEIGHT_SCALE

	-- Who needs the space now; the chat comes back when nobody does, if it was open before.
	local needs = { Menu = false, Tutorial = false }
	local putAway = false
	local function need(who: string, value: boolean)
		if needs[who] == value then
			return
		end
		needs[who] = value
		if value then
			if isOpen() then
				putAway = pcall(StarterGui.SetCore, StarterGui, "ChatActive", false) or putAway
			end
		elseif putAway and not needs.Menu and not needs.Tutorial then
			putAway = false
			pcall(StarterGui.SetCore, StarterGui, "ChatActive", true)
		end
	end
	UIKit.watchMenus(screen, function(menuOpen: boolean)
		need("Menu", menuOpen)
	end)

	-- Both rectangles are in the same space (below Roblox's top bar).
	local function tipUnderChat(): boolean
		local tip = screen:FindFirstChild("HintBubble")
		if not (tip and tip:IsA("GuiObject") and tip.Visible) then
			return false
		end
		local low, high = window.AbsolutePosition, input.AbsolutePosition + input.AbsoluteSize
		local right = math.max(high.X, low.X + window.AbsoluteSize.X)
		local from, to = tip.AbsolutePosition, tip.AbsolutePosition + tip.AbsoluteSize
		return from.X < right and to.X > low.X and from.Y < high.Y and to.Y > low.Y
	end
	task.spawn(function()
		local player = Players.LocalPlayer
		local coveredAt = 0
		while true do
			task.wait(0.2)
			if tipUnderChat() then
				coveredAt = os.clock()
				if isOpen() and not input.IsFocused then
					need("Tutorial", true)
				end
			elseif player:GetAttribute("TutorialTarget") == nil or os.clock() - coveredAt > CLEAR_SECONDS then
				need("Tutorial", false)
			end
		end
	end)
end

return ChatPlace
