-- Rebirth 1 ceremony (Dec 12, Denis: "there's no real way we tell them to change their garden or
-- crest but i dont want to just point an arrow to it ... make it a reward at rebirth 1"). The first
-- Rebirth turns the crest Bronze and unlocks the Withered Grove garden, so it shows both off:
--   1. the camera swings up to the crest on the hall, which flares, whirls and plays its signature
--      move (CrestFX.Celebrate), with a "Crest upgraded" banner;
--   2. the crest picker opens ("Your crest is now Bronze: choose its symbol");
--   3. when that closes, the garden picker opens with the newly unlocked garden tagged NEW;
--   4. then the altar picker (Dec 14, Denis: crest -> garden -> best relic), to choose the relic
--      the Great Altar shows.
-- It waits until the player is home (near their shrine) and the Rebirth menu and burst are done;
-- a Rebirth made away from home plays the ceremony the next time they come back this session.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BaseDecor = require(ReplicatedStorage.Shared.BaseDecor)
local Banner = require(script.Parent.Parent.UI.Banner)
local CrestFX = require(script.Parent.CrestFX)
local Sounds = require(script.Parent.Parent.Sounds)

local RebirthCeremony = {}

-- The player counts as home within this many studs of their shrine's pivot.
local HOME_RANGE = 90
-- After the Rebirth: let the Rebirth burst (LevelUpBurst) play first.
local AFTER_BURST = 2.2
local SWING = TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
-- How long the camera holds on the crest before the picker opens.
local HOLD = 3.4

type Picker = { Celebrate: (title: string, highlight: string?, onClosed: ((finished: boolean) -> ())?) -> () }
export type Options = { Crest: Picker, Garden: Picker, Altar: Picker?, CloseMenus: () -> () }

local function myPlot(player: Player): Model?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	local index = player:GetAttribute("PlotIndex")
	if not plots or index == nil then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("PlotIndex") == index then
			return plot
		end
	end
	return nil
end

local function rootPart(player: Player): BasePart?
	local character = player.Character
	local found = character and character:FindFirstChild("HumanoidRootPart")
	return if found and found:IsA("BasePart") then found else nil
end

-- Gives the camera back to the player, but only if it is still the one the ceremony scripted.
local function releaseCamera(took: Camera?)
	if took and took == workspace.CurrentCamera and took.CameraType == Enum.CameraType.Scriptable then
		took.CameraType = Enum.CameraType.Custom
	end
end

function RebirthCeremony.Start(options: Options)
	local player = Players.LocalPlayer
	local pending = false
	local running = false
	-- Once a session: a debug /rebirths 0 then 1 (or any later dip) does not replay it.
	local played = false
	local rebirthedAt = 0
	local last = player:GetAttribute("Rebirths")

	player:GetAttributeChangedSignal("Rebirths"):Connect(function()
		local now = player:GetAttribute("Rebirths")
		local before = last
		last = now
		-- The first Rebirth only (not the value set when data loads): 0 -> 1 exactly.
		if not played and before == 0 and now == 1 then
			pending = true
			rebirthedAt = os.clock()
		end
	end)

	local function run(plot: Model)
		running = true
		pending = false
		played = true
		options.CloseMenus()
		local rebirths = player:GetAttribute("Rebirths")
		local tier = BaseDecor.crestTierFor(if type(rebirths) == "number" then rebirths else 1)
		local crestId = plot:GetAttribute("CrestId")
		local crest = BaseDecor.crestById(crestId)
		local color = if crest then Color3.fromRGB(crest.Accent[1], crest.Accent[2], crest.Accent[3]) else Color3.fromRGB(236, 184, 78)

		-- 1. Up to the crest on the hall.
		local hall = plot:FindFirstChild("HallCrest", true)
		local plate = hall and hall:FindFirstChild("CrestPlate")
		local camera = workspace.CurrentCamera
		local took: Camera? = nil
		if plate and plate:IsA("BasePart") and camera then
			took = camera
			camera.CameraType = Enum.CameraType.Scriptable
			local eye = plate.Position + plate.CFrame.LookVector * 12 + Vector3.new(0, 1, 0)
			TweenService:Create(camera, SWING, { CFrame = CFrame.lookAt(eye, plate.Position + Vector3.new(0, 1.2, 0)) }):Play()
			task.wait(0.9)
			if not plot.Parent then
				running = false
				releaseCamera(took)
				return
			end
			CrestFX.Celebrate(plot)
			Sounds.Play("Shine")
			Banner.Show("Crest upgraded", `Your crest is now {tier.Name}!`, color, 2)
			task.wait(HOLD)
		end

		-- 2. The crest picker, then 3. the garden picker with the new garden.
		local newGarden = nil
		for _, garden in BaseDecor.Gardens do
			if garden.Rebirths == 1 then
				newGarden = garden
			end
		end
		-- Hand the camera back in the same frame the picker takes it (the picker scripts its own
		-- view and restores it on close), so the ceremony never has to restore it later and cannot
		-- clobber a camera some other menu took meanwhile.
		releaseCamera(took)
		options.Crest.Celebrate(`Your crest is now {tier.Name}: choose its symbol`, nil, function(finished)
			-- The garden only follows when the player closed the crest picker themselves; if another
			-- menu, walking off or dying interrupted it, the ceremony ends there.
			if not newGarden or not finished then
				running = false
				return
			end
			options.Garden.Celebrate(`New garden unlocked: {newGarden.Name}`, newGarden.Id, function(gardenFinished)
				local altar = options.Altar
				if not altar or not gardenFinished then
					running = false
					return
				end
				altar.Celebrate("Choose the relic your altar shows", nil, function()
					running = false
				end)
			end)
		end)
	end

	task.spawn(function()
		while true do
			task.wait(1)
			if not pending or running or os.clock() - rebirthedAt < AFTER_BURST then
				continue
			end
			-- Not while the Rebirth menu is still up.
			local gui = player:FindFirstChildOfClass("PlayerGui")
			local menu = gui and gui:FindFirstChild("RebirthMenu", true)
			if menu and menu:IsA("GuiObject") and menu.Visible then
				continue
			end
			local plot = myPlot(player)
			local root = rootPart(player)
			if plot and root and (root.Position - plot:GetPivot().Position).Magnitude <= HOME_RANGE then
				task.spawn(run, plot)
			end
		end
	end)
end

return RebirthCeremony
