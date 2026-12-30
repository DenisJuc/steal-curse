-- AFK camera (Denis, Dec 29: "a cool 360 turning anim when afk"). Go idle while posing on your
-- Showcase and, once the game counts you as AFK (a minute without input), the HUD steps aside and the
-- camera slowly circles you and your relics. Rolls, big finds and the anti-AFK warning still show. Any
-- input puts everything back at once. After an anti-AFK server move it starts again by itself: the
-- server puts you back into the pose (ShowcaseService.ResumePose).
-- Looks only: posing earns no extra CE and no Luck.
-- The circle is measured once, when it starts (OrbitPath): the camera moves in where a wall or a
-- relic's aura is close, and hurries past the angles where the Showcase's own scenery (the tree, the
-- throne, the statue) would hide you.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local OrbitPath = require(ReplicatedStorage.Shared.OrbitPath)
local RevealController = require(script.Parent.Parent.Controllers.RevealController)
local Settings = require(script.Parent.Parent.Settings)
local UIKit = require(script.Parent.Parent.UI.UIKit)

local AfkOrbit = {}

local CHECK_SECONDS = 0.5
-- One full turn at the slow pace.
local TURN_SECONDS = 45
-- The part of the slow pace's time spent on an angle where you can't be seen.
local HURRY = 0.35
-- Easing from the player's own camera onto the circle.
local GLIDE_SECONDS = 3
-- Studs from the middle of the body: out, and up.
local RADIUS = 11
local HEIGHT = 3.5
-- Never closer than this, whatever is in the way.
local NEAREST = 5
-- The view is tipped down a little, so you sit above the middle and the rolls play under you.
local TILT = math.rad(5)
-- How fast the view follows the body (a floating pose bobs up and down).
local FOLLOW_SPEED = 1.5
-- Angles measured around the circle, and how many of them a wall or a hidden stretch is eased over.
local PLACES = 72
local WALL_EASE = 6
local HURRY_EASE = 2
-- Studs kept clear around a relic on a pedestal: a big aura is about this wide.
local RELIC_ROOM = 7.5
-- See-through things (petals, glows, glass) don't hide the body.
local SEE_THROUGH = 0.6

export type Hooks = {
	-- Nobody at the controls (AfkController).
	IsAway: () -> boolean,
	-- False while something else has put the HUD away (Spirit Sight).
	HudShown: () -> boolean,
	SetHud: (visible: boolean) -> (),
}

type State = {
	Character: Model,
	From: CFrame,
	Clock: number,
	Angle: number,
	Focus: Vector3,
	-- Per angle: how far out the camera stands, and the share of the slow pace's time it gets.
	Path: { number },
	Pace: { number },
	Prompts: boolean,
	-- Parts the camera script had made see-through (first person), with their value.
	Faded: { [Instance]: number },
}

local player = Players.LocalPlayer
local state: State? = nil

local function part(character: Model, name: string): BasePart?
	local found = character:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

-- The middle of the body as posed (a floating pose is well above the HumanoidRootPart).
local function bodyPoint(character: Model): Vector3?
	local head, hips = part(character, "Head"), part(character, "LowerTorso")
	if head and hips then
		return (head.Position + hips.Position) / 2
	end
	local root = part(character, "HumanoidRootPart")
	return if root then root.Position else nil
end

local function eyeAt(focus: Vector3, angle: number, radius: number): Vector3
	return focus + Vector3.new(math.sin(angle) * radius, HEIGHT * radius / RADIUS, math.cos(angle) * radius)
end

-- True when something solid to the eye stands between `eye` and `point`.
local function hidden(eye: Vector3, point: Vector3, params: RaycastParams): boolean
	local from = eye
	for _ = 1, 8 do
		local hit = workspace:Raycast(from, point - from, params)
		if not hit then
			return false
		end
		if hit.Instance.Transparency < SEE_THROUGH then
			return true
		end
		from = hit.Position + (point - eye).Unit * 0.05
	end
	return false
end

local function ownPlot(): Model?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

-- Goes once round the circle and returns the camera's distance and pace for every angle.
local function measure(character: Model, focus: Vector3): ({ number }, { number })
	local plot = ownPlot()
	local podium = plot and plot:FindFirstChild("ShowcasePodium")
	local pedestals = plot and plot:FindFirstChild("Pedestals")
	local relics: { Vector3 } = {}
	for _, pedestal in if pedestals then pedestals:GetChildren() else {} do
		local top = pedestal:FindFirstChild("Top")
		if top and top:IsA("BasePart") then
			table.insert(relics, top.Position - focus)
		end
	end

	-- Walls stop the camera. The podium's own scenery doesn't: the camera flies round outside it.
	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Exclude
	walls.FilterDescendantsInstances = if podium then { character, podium } else { character }
	walls.RespectCanCollide = true
	local sight = RaycastParams.new()
	sight.FilterType = Enum.RaycastFilterType.Exclude
	sight.FilterDescendantsInstances = { character }

	local head, hips = part(character, "Head"), part(character, "LowerTorso")
	local path, pace = table.create(PLACES, RADIUS), table.create(PLACES, 1)
	for place = 1, PLACES do
		local angle = (place - 1) / PLACES * 2 * math.pi
		local out = eyeAt(focus, angle, RADIUS) - focus
		local hit = workspace:Spherecast(focus, 0.6, out, walls)
		local free = if hit then RADIUS * hit.Distance / out.Magnitude else RADIUS
		for _, relic in relics do
			free = math.min(free, OrbitPath.reachBefore(relic.X, relic.Z, RELIC_ROOM, angle))
		end
		free = math.max(free, NEAREST)
		path[place] = free
		local eye = eyeAt(focus, angle, free)
		local blocked = 0
		for _, point in { if head then head.Position else focus, focus, if hips then hips.Position else focus } do
			blocked += if hidden(eye, point, sight) then 1 else 0
		end
		pace[place] = if blocked >= 2 then HURRY else 1
	end
	return OrbitPath.smooth(path, WALL_EASE), OrbitPath.smooth(pace, HURRY_EASE)
end

function AfkOrbit.IsRunning(): boolean
	return state ~= nil
end

function AfkOrbit.Start(screen: ScreenGui, hooks: Hooks)
	local function stop()
		local s = state
		if not s then
			return
		end
		state = nil
		-- The normal camera carries on from the direction the circle was looking in. Only the camera
		-- taken here is given back, not one something else has taken since.
		local camera = workspace.CurrentCamera
		if camera and camera.CameraType == Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Custom
		end
		for item, value in s.Faded do
			(item :: any).LocalTransparencyModifier = value
		end
		ProximityPromptService.Enabled = s.Prompts
		UIKit.setCinema(screen, false)
		-- Spirit Sight may have been switched on by the very key that ended this.
		hooks.SetHud(hooks.HudShown())
		RevealController.SetAway(false)
	end

	local function posingCharacter(): Model?
		local character = player.Character
		return if character and character:GetAttribute("ShowcasePose") then character else nil
	end

	local function start(character: Model, camera: Camera)
		local focus = bodyPoint(character)
		if not focus then
			return
		end
		local path, pace = measure(character, focus)
		local faded = {}
		for _, item in character:GetDescendants() do
			if (item:IsA("BasePart") or item:IsA("Decal")) and item.LocalTransparencyModifier > 0 then
				faded[item] = item.LocalTransparencyModifier
				item.LocalTransparencyModifier = 0
			end
		end
		local from = camera.CFrame.Position - focus
		state = {
			Character = character,
			From = camera.CFrame,
			Clock = 0,
			Angle = math.atan2(from.X, from.Z),
			Focus = focus,
			Path = path,
			Pace = pace,
			Prompts = ProximityPromptService.Enabled,
			Faded = faded,
		}
		camera.CameraType = Enum.CameraType.Scriptable
		-- The pose's own "Meditate" prompt would hang in the middle of the shot.
		ProximityPromptService.Enabled = false
		hooks.SetHud(false)
		UIKit.setCinema(screen, true)
		RevealController.SetAway(true)
	end

	RunService.RenderStepped:Connect(function(dt)
		local s = state
		if not s then
			return
		end
		local camera = workspace.CurrentCamera
		local body = if posingCharacter() == s.Character then bodyPoint(s.Character) else nil
		if not body or not hooks.IsAway() or not camera or camera.CameraType ~= Enum.CameraType.Scriptable then
			stop()
			return
		end
		s.Clock += dt
		s.Focus = s.Focus:Lerp(body, 1 - math.exp(-dt * FOLLOW_SPEED))
		s.Angle += dt * 2 * math.pi / TURN_SECONDS / OrbitPath.at(s.Pace, s.Angle)
		local goal = CFrame.lookAt(eyeAt(s.Focus, s.Angle, OrbitPath.at(s.Path, s.Angle)), s.Focus)
			* CFrame.Angles(-TILT, 0, 0)
		local t = math.clamp(s.Clock / GLIDE_SECONDS, 0, 1)
		camera.CFrame = if t < 1 then s.From:Lerp(goal, t * t * (3 - 2 * t)) else goal
		camera.Focus = CFrame.new(s.Focus)
	end)

	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			local camera = workspace.CurrentCamera
			local character = posingCharacter()
			if
				not state
				and character
				and camera
				and camera.CameraType == Enum.CameraType.Custom
				and hooks.IsAway()
				and hooks.HudShown()
				and screen.Enabled
				and not UIKit.anyMenuOpen(screen)
				and player:GetAttribute("TutorialShowing") ~= true
				and player:GetAttribute("LoadingDone") == true
				and Settings.Get("Camera") == "On"
				and not GuiService.ReducedMotionEnabled
			then
				start(character, camera)
			end
		end
	end)
end

return AfkOrbit
