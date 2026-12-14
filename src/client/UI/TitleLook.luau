-- Paints a title label in its TitleStyle (over heads, PlayerTitles, and in the Spirit Wardrobe):
-- a gradient, a soft glow and, for the moving styles, a shimmer: the colours flow across the text
-- in a loop (the palette is sampled at a moving phase every frame, so there is no seam).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TitleStyle = require(ReplicatedStorage.Shared.TitleStyle)

local TitleLook = {}

-- Keypoints per moving gradient (more = smoother colour flow).
local SAMPLES = 9

type Flow = { Palette: { Color3 }, Speed: number }
local moving: { [UIGradient]: Flow } = {}
local connection: RBXScriptConnection? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function sequence(colors: { { number } }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(rgb(colors[1]))
	end
	local points = {}
	for index, color in colors do
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), rgb(color)))
	end
	return ColorSequence.new(points)
end

-- The palette as a loop: u in [0, 1) walks every colour and back to the first.
local function colorAt(palette: { Color3 }, u: number): Color3
	local count = #palette
	local position = (u % 1) * count
	local index = math.floor(position)
	local a = palette[index + 1]
	local b = palette[(index + 1) % count + 1]
	return a:Lerp(b, position - index)
end

local function flowSequence(flow: Flow, phase: number): ColorSequence
	local points = {}
	for i = 0, SAMPLES - 1 do
		local t = i / (SAMPLES - 1)
		-- Half the loop across the text, so a title shows about two colours at once.
		table.insert(points, ColorSequenceKeypoint.new(t, colorAt(flow.Palette, phase + t * 0.5)))
	end
	return ColorSequence.new(points)
end

local function animate()
	if connection then
		return
	end
	connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for gradient, flow in moving do
			if not gradient.Parent then
				moving[gradient] = nil
				continue
			end
			gradient.Color = flowSequence(flow, -now * flow.Speed)
		end
		if next(moving) == nil and connection then
			connection:Disconnect()
			connection = nil
		end
	end)
end

-- Text, colours and shimmer for `title` on `label` (replaces an earlier look on it).
function TitleLook.apply(label: TextLabel, title: string)
	local style = TitleStyle.of(title)
	label.Text = TitleStyle.text(title)
	label.TextColor3 = Color3.new(1, 1, 1)
	local gradient = label:FindFirstChild("TitleGradient") :: UIGradient?
	if not gradient then
		local made = Instance.new("UIGradient")
		made.Name = "TitleGradient"
		made.Parent = label
		gradient = made
	end
	assert(gradient, "gradient")
	if style.Moving then
		local palette = {}
		for _, color in style.Colors do
			table.insert(palette, rgb(color))
		end
		local flow = { Palette = palette, Speed = style.Moving }
		gradient.Rotation = 0
		gradient.Color = flowSequence(flow, 0)
		moving[gradient] = flow
		animate()
	else
		gradient.Rotation = 90
		gradient.Color = sequence(style.Colors)
		moving[gradient] = nil
	end
	if style.Glow then
		label.TextStrokeColor3 = rgb(style.Glow)
		label.TextStrokeTransparency = 0.25
	else
		label.TextStrokeColor3 = Color3.fromRGB(26, 20, 32)
		label.TextStrokeTransparency = 0.55
	end
end

return TitleLook
