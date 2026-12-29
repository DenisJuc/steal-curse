-- The free first upgrade (Shared/FirstUpgrade), right above ROLL: once a new player's third roll has
-- landed, one tap gives the first Luck rank. Everybody who has never bought an upgrade gets it, also
-- after Skip or on a later visit. It pops in between rolls and stays until it is tapped.
-- It lives inside the roll bar, so it scales with it and hides with it under menus. While it shows,
-- the roll reel sits above it (screen attribute "GiftLift", screen pixels, see RollReel).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local FirstUpgrade = require(ReplicatedStorage.Shared.FirstUpgrade)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local LevelUpBurst = require(script.Parent.Parent.Effects.LevelUpBurst)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local RollReel = require(script.Parent.RollReel)
local UIKit = require(script.Parent.UIKit)

local SkillAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SkillAction") :: RemoteFunction

local FirstUpgradeButton = {}

-- The tutorial points at it by this name (Onboarding).
FirstUpgradeButton.Name = "FreeUpgrade"

local WIDTH = 236
-- Taller on phones: 44 px to tap at the 0.6 phone scale (RollBar's Auto Roll switch does the same).
local HEIGHT, COMPACT_HEIGHT = 58, 76
-- Above the roll bar, clear of the stamina bar that sits on it (SprintController).
local ABOVE_BAR = 26
-- Room the roll reel already leaves above the bar (RollReel LIFT), and the gap to keep under it.
local REEL_ROOM = 30
local REEL_GAP = 8
-- The roll has been over for this long before the button pops in.
local SETTLE_SECONDS = 0.5
local CHECK_SECONDS = 0.1

-- What the first rank is worth: "+21% Luck".
local function gainText(): string
	local trial = BalanceTrials.current()
	local luck = Formulas.coreLuck(1, if trial then trial.LuckDivisor else nil)
	return `+{math.floor((luck - 1) * 100 + 0.5)}% Luck`
end

local function shownUp(screen: ScreenGui, name: string): boolean
	local object = screen:FindFirstChild(name)
	return object ~= nil and object:IsA("GuiObject") and object.Visible
end

-- `middle` is the roll bar's middle slot. Returns SetAllowed (false hides it, e.g. in Spirit Sight).
function FirstUpgradeButton.Start(screen: ScreenGui, middle: Frame): (boolean) -> ()
	local player = Players.LocalPlayer
	if FirstUpgrade.ofPlayer(player) == "Done" then
		return function() end
	end
	local gain = gainText()
	local allowed = true
	-- Popped in once; from then on only menus, Spirit Sight or the claim hide it.
	local offered = false
	local claiming = false

	local claim: () -> ()
	local button, label = UIKit.chunkyButton({
		Name = FirstUpgradeButton.Name,
		Text = "FREE UPGRADE",
		TextSize = 23,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -ABOVE_BAR),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		Corner = 14,
		Parent = middle,
	}, "Green", function()
		claim()
	end)
	button.Visible = false
	button.ZIndex = 5
	label.ZIndex = 6
	label.TextXAlignment = Enum.TextXAlignment.Left
	local icon = Icons.image(button, "Luck", 46)
	if icon then
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 8, 0.5, 0)
		icon.ZIndex = 6
	end
	local gainLabel = UIKit.inkLabel({
		Name = "Gain",
		Text = gain,
		TextSize = 18,
		TextColor3 = UIKit.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 6,
		Parent = button,
	})
	UIKit.watchCompact(function(compact)
		local height = if compact then COMPACT_HEIGHT else HEIGHT
		button.Size = UDim2.fromOffset(WIDTH, height)
		label.Position = UDim2.new(0, 60, 0.5, -26)
		label.Size = UDim2.new(1, -64, 0, 28)
		gainLabel.Position = UDim2.new(0, 60, 0.5, 2)
		gainLabel.Size = UDim2.new(1, -64, 0, 22)
	end)
	Motion.shineLoop(button, 1.6, function()
		return button.Visible and not claiming
	end)

	local connection: RBXScriptConnection
	local function close()
		connection:Disconnect()
		button.Visible = false
		screen:SetAttribute("GiftLift", nil)
	end

	function claim()
		if claiming then
			return
		end
		claiming = true
		Motion.punch(button, 2)
		local ok, result = pcall(function()
			return SkillAction:InvokeServer("ClaimFirst")
		end)
		if not (ok and type(result) == "table" and result.Ok) then
			-- Not given (a hiccup, or already taken elsewhere: the state check below then closes it).
			claiming = false
			return
		end
		Motion.purchased(button)
		Motion.floatText(middle, gain, UIKit.Colors.Gold, UDim2.new(0.5, -44, 0, -ABOVE_BAR - HEIGHT - 14))
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			LevelUpBurst.Play(root.Position - Vector3.new(0, 2.5, 0), {
				Scale = 2,
				Color = LevelUpBurst.Gold,
				Pulses = 2,
				Gap = 0.25,
				Flash = 3,
				Sound = "Shine",
			})
		end
		task.wait(0.35)
		close()
	end

	-- Between rolls, with nothing else to look at: no loading screen, intro or reveal card up.
	local function quiet(): boolean
		return player:GetAttribute("LoadingDone") == true
			and player:GetAttribute("InIntro") ~= true
			and player:GetAttribute("IntroPending") ~= true
			and not RollReel.IsRolling()
			and not shownUp(screen, "RevealCard")
			and not shownUp(screen, "HuntRolls")
	end

	local elapsed, quietFor = 0, 0
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < CHECK_SECONDS then
			return
		end
		local step = elapsed
		elapsed = 0
		local state = FirstUpgrade.ofPlayer(player)
		-- Bought from the Upgrades menu instead (the claim closes itself after its flourish).
		if state == "Done" and not claiming then
			close()
			return
		end
		if state ~= "Ready" or not player:GetAttribute("Setting_Hints") then
			return
		end
		if not offered then
			quietFor = if quiet() then quietFor + step else 0
			if quietFor < SETTLE_SECONDS then
				return
			end
			offered = true
			button.Visible = allowed
			Motion.pop(button, 0, 0.3)
		end
		button.Visible = allowed
		local lift = 0
		if allowed then
			-- From the sizes, not the button's place on screen: it pops and pulses, the reel must not.
			local scale = middle.AbsoluteSize.X / math.max(middle.Size.X.Offset, 1)
			lift = math.max(0, math.ceil((ABOVE_BAR + button.Size.Y.Offset) * scale) + REEL_GAP - REEL_ROOM)
		end
		if screen:GetAttribute("GiftLift") ~= lift then
			screen:SetAttribute("GiftLift", lift)
		end
	end)

	return function(on: boolean)
		allowed = on
	end
end

return FirstUpgradeButton
