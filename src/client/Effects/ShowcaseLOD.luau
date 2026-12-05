-- Client-side level of detail for the Showcases on every plot (built by the server's
-- ShowcaseVisuals). Nearby, each "ShowcaseVfx" anchor gets its premade effect (RelicAura), the
-- front piece moves (slips sway, candles flicker, mushrooms pulse, stars twinkle, chimes swing)
-- and the star orrery turns; far away (or with Low effects) effects, particles and lights are
-- dropped on this client. Also hides the pose prompt on plots that aren't ours (only
-- the owner can pose) and while we are posing, so it doesn't cover the pose.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent.Settings)
local RelicAura = require(script.Parent.RelicAura)

local ShowcaseLOD = {}

-- Beyond this distance only the solid structure is drawn.
local DETAIL_RANGE = 150
local CHECK_SECONDS = 0.5
-- Seal slips that sway ("Sway" on Ornaments): radians of side-to-side sway, studs of bob, and
-- their speeds.
local SWAY_ANGLE = math.rad(3)
local SWAY_SPEED = 0.7
local SWAY_BOB = 0.15
local SWAY_BOB_SPEED = 1.3
local ORRERY_SPEED = math.rad(14)
-- Front piece parts by their "Anim" attribute (Dec 5): how far transparency moves, and speeds.
local FLICKER_SPEED = 9
local PULSE_SPEED = 1.6
local PULSE_DEPTH = 0.45
local TWINKLE_SPEED = 1.4
-- Wind chimes ("Swing" models): radians of swing on each axis and their speeds.
local SWING_ANGLE = math.rad(9)
local SWING_SPEED = 1.7

type Anim = { Kind: string, Phase: number, Part: BasePart?, Model: Model?, Transparency: number, Size: Vector3?, Origin: CFrame? }

type Entry = {
	Display: Model,
	Near: boolean?,
	Low: boolean?,
	Origin: CFrame?,
	OrreryOrigin: CFrame?,
	Effects: { RelicAura.Handle },
	Prompt: ProximityPrompt?,
	Anims: { Anim },
}

local function collectAnims(ornaments: Instance): { Anim }
	local anims = {}
	for _, item in ornaments:GetDescendants() do
		local kind = item:GetAttribute("Anim")
		if type(kind) ~= "string" then
			continue
		end
		local phase = item:GetAttribute("Phase")
		local anim: Anim = { Kind = kind, Phase = if type(phase) == "number" then phase else 0, Transparency = 0 }
		if item:IsA("Model") then
			anim.Model = item
			anim.Origin = item:GetPivot()
		elseif item:IsA("BasePart") then
			anim.Part = item
			anim.Transparency = item.Transparency
			anim.Size = item.Size
		else
			continue
		end
		table.insert(anims, anim)
	end
	return anims
end

local function stepAnims(anims: { Anim }, t: number)
	for _, anim in anims do
		local part = anim.Part
		if anim.Kind == "Swing" and anim.Model and anim.Origin then
			local p = anim.Phase
			anim.Model:PivotTo(
				anim.Origin
					* CFrame.Angles(
						math.sin(t * SWING_SPEED + p) * SWING_ANGLE,
						0,
						math.sin(t * SWING_SPEED * 0.73 + p * 1.3) * SWING_ANGLE * 0.6
					)
			)
		elseif part and anim.Size then
			local p = anim.Phase
			if anim.Kind == "Flicker" then
				-- Two out-of-step waves read as a candle flame, not a blink.
				local wave = math.sin(t * FLICKER_SPEED + p) * 0.5 + math.sin(t * FLICKER_SPEED * 1.7 + p * 2.3) * 0.5
				part.Transparency = math.clamp(anim.Transparency + 0.15 + wave * 0.15, 0, 1)
				part.Size = anim.Size * Vector3.new(1, 1 + wave * 0.18, 1)
			elseif anim.Kind == "Pulse" then
				part.Transparency = math.clamp(anim.Transparency + (0.5 + 0.5 * math.sin(t * PULSE_SPEED + p)) * PULSE_DEPTH, 0, 1)
			elseif anim.Kind == "Twinkle" then
				-- Mostly bright, with a short dip now and then.
				local dip = math.max(0, math.sin(t * TWINKLE_SPEED + p)) ^ 6
				part.Transparency = math.clamp(anim.Transparency + dip * 0.7, 0, 1)
				part.Size = anim.Size * (1 - dip * 0.3)
			end
		end
	end
end

local function plotsFolder(): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("Plots")
end

local function setDetail(entry: Entry, on: boolean)
	for _, descendant in entry.Display:GetDescendants() do
		if descendant:IsA("PointLight") or descendant:IsA("ParticleEmitter") then
			descendant.Enabled = on
		end
	end
	for _, handle in entry.Effects do
		handle:Destroy()
	end
	entry.Effects = {}
	if not on then
		return
	end
	for _, anchor in entry.Display:GetDescendants() do
		local name = anchor:GetAttribute("ShowcaseVfx")
		local template = type(name) == "string" and RelicAura.template(name)
		if template and anchor:IsA("BasePart") then
			local scale = anchor:GetAttribute("VfxScale")
			local tint = anchor:GetAttribute("VfxTint")
			local strength = anchor:GetAttribute("VfxTintStrength")
			table.insert(entry.Effects, RelicAura.attach(anchor, template, {
				Scale = if type(scale) == "number" then scale else 1,
				-- Palette pass: pack effects pulled toward the Showcase's glow colour.
				Tint = if typeof(tint) == "Color3" then tint else nil,
				TintStrength = if type(strength) == "number" then strength else nil,
			}))
			-- Beams only: drop the pack effect's particles (its flat circles), keep its beams.
			if anchor:GetAttribute("VfxBeamsOnly") then
				local aura = anchor:FindFirstChild("RelicAura")
				for _, item in if aura then aura:GetDescendants() else {} do
					if item:IsA("ParticleEmitter") then
						item:Destroy()
					end
				end
			end
		end
	end
end

function ShowcaseLOD.Start()
	local entries: { [Model]: Entry } = {}
	local elapsed = 0

	local function check()
		local folder = plotsFolder()
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not folder or not root or not root:IsA("BasePart") then
			return
		end
		local low = Settings.LowEffects()
		local seen = {}
		for _, plot in folder:GetChildren() do
			local podium = plot:FindFirstChild("ShowcasePodium")
			local display = podium and podium:FindFirstChild("Display")
			if not display or not display:IsA("Model") then
				continue
			end
			seen[display] = true
			local entry = entries[display]
			if not entry then
				entry = { Display = display, Effects = {}, Anims = {} }
				entries[display] = entry
				local prompt = display:FindFirstChild("PosePrompt", true)
				if prompt and prompt:IsA("ProximityPrompt") then
					entry.Prompt = prompt
				end
				local ornaments = display:FindFirstChild("Ornaments")
				if ornaments and ornaments:IsA("Model") then
					entry.Origin = ornaments:GetPivot()
					entry.Anims = collectAnims(ornaments)
				end
				local orrery = display:FindFirstChild("Orrery")
				if orrery and orrery:IsA("Model") then
					entry.OrreryOrigin = orrery:GetPivot()
				end
			end
			if entry.Prompt then
				local posing = character:GetAttribute("ShowcasePose") ~= nil
				entry.Prompt.Enabled = entry.Prompt:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId
					and not posing
			end
			local near = (display:GetPivot().Position - root.Position).Magnitude <= DETAIL_RANGE
			if entry.Near ~= near or entry.Low ~= low then
				entry.Near, entry.Low = near, low
				setDetail(entry, near and not low)
			end
		end
		for display, entry in entries do
			if not seen[display] then
				for _, handle in entry.Effects do
					handle:Destroy()
				end
				entries[display] = nil
			end
		end
	end

	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CHECK_SECONDS then
			elapsed = 0
			check()
		end
		for _, entry in entries do
			local ornaments = entry.Display:FindFirstChild("Ornaments")
			if entry.Near and not entry.Low and entry.Origin and ornaments and ornaments:IsA("Model") then
				stepAnims(entry.Anims, os.clock())
				if ornaments:GetAttribute("Sway") then
					-- Seal slips along the dais front: a slow sway and bob, not an orbit.
					local t = os.clock()
					ornaments:PivotTo(
						entry.Origin
							* CFrame.new(0, math.sin(t * SWAY_BOB_SPEED) * SWAY_BOB, 0)
							* CFrame.Angles(0, math.sin(t * SWAY_SPEED) * SWAY_ANGLE, 0)
					)
				end
			end
			local orrery = entry.Display:FindFirstChild("Orrery")
			if entry.Near and not entry.Low and entry.OrreryOrigin and orrery and orrery:IsA("Model") then
				orrery:PivotTo(entry.OrreryOrigin * CFrame.Angles(0, os.clock() * ORRERY_SPEED, 0))
			end
		end
	end)
end

return ShowcaseLOD
