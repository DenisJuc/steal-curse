-- The street's crossbars pulse once as you cross one (Dec 10, GPT 6.2's idea, Denis picked it): a
-- soft violet line runs from the middle of the bar out to both ends and fades in under a second.
-- Local only: each player sees their own crossings, so a full server never lights the street up.
-- Bars are the "StreetBar"-tagged parts WildBuilder lays down the street; their local Z runs
-- along the street, so crossing one flips the sign of your Z in its frame.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local StreetPulse = {}

local CHECK_SECONDS = 0.08
local PULSE_SECONDS = 0.7
local NEAR = 40 -- bars farther than this from you are forgotten
local DEAD_ZONE = 0.35 -- studs either side of a bar that keep your last side (no double pulses)
local MAX_SPEED = 70 -- studs/s between two settled samples; faster is a teleport, not a crossing

type Track = { Side: number, At: Vector3, Time: number }

local active: { [BasePart]: boolean } = {}

local function pulse(bar: BasePart)
	if active[bar] then
		return
	end
	local model = bar.Parent
	local seam = model and model:FindFirstChild("Seam")
	if not seam or not seam:IsA("BasePart") then
		return
	end
	active[bar] = true
	local glow = seam:Clone()
	glow.Name = "Pulse"
	glow.Transparency = 0
	glow.Size = Vector3.new(0.2, seam.Size.Y + 0.02, seam.Size.Z * 2.5)
	glow.CFrame = seam.CFrame * CFrame.new(0, 0.01, 0)
	glow.Parent = model
	local info = TweenInfo.new(PULSE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(glow, info, {
		Size = Vector3.new(seam.Size.X + 0.4, glow.Size.Y, glow.Size.Z),
		Transparency = 1,
	}):Play()
	task.delay(PULSE_SECONDS + 0.05, function()
		glow:Destroy()
		active[bar] = nil
	end)
end

-- Did the walk from `from` to `to` pass over the bar itself (not around its ends)?
local function crossedBar(bar: BasePart, from: Vector3, to: Vector3): boolean
	local a = bar.CFrame:PointToObjectSpace(from)
	local b = bar.CFrame:PointToObjectSpace(to)
	if a.Z == b.Z then
		return false
	end
	local t = a.Z / (a.Z - b.Z)
	local hit = a:Lerp(b, t)
	return math.abs(hit.X) <= bar.Size.X / 2 + 1 and math.abs(hit.Y) <= 8
end

function StreetPulse.Start()
	-- Per bar: your last settled side and where and when you were then. The crossing is tested on
	-- the walk between two settled samples, so diagonal crossings count and grazing the plane or a
	-- teleport across it does not.
	local tracks: { [BasePart]: Track } = {}
	local lastRoot: BasePart? = nil
	CollectionService:GetInstanceRemovedSignal("StreetBar"):Connect(function(bar)
		if bar:IsA("BasePart") then
			tracks[bar] = nil
			active[bar] = nil
		end
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < CHECK_SECONDS then
			return
		end
		elapsed = 0
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") or root ~= lastRoot then
			-- No character, or a new one (respawn): start fresh.
			table.clear(tracks)
			lastRoot = if root and root:IsA("BasePart") then root else nil
			return
		end
		local now = os.clock()
		local position = root.Position
		for _, bar in CollectionService:GetTagged("StreetBar") do
			if not bar:IsA("BasePart") then
				continue
			end
			if (bar.Position - position).Magnitude > NEAR then
				tracks[bar] = nil
				continue
			end
			local z = bar.CFrame:PointToObjectSpace(position).Z
			if math.abs(z) < DEAD_ZONE then
				continue
			end
			local side = if z > 0 then 1 else -1
			local track = tracks[bar]
			if track and track.Side ~= side then
				local speed = (position - track.At).Magnitude / math.max(now - track.Time, 1e-3)
				if speed <= MAX_SPEED and crossedBar(bar, track.At, position) then
					pulse(bar)
				end
			end
			tracks[bar] = { Side = side, At = position, Time = now }
		end
	end)
end

return StreetPulse
