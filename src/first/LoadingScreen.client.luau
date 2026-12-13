-- Loading screen (redone Dec 4). Replaces Roblox's default one, plays the loading track
-- (Config.Music.Loading) and preloads the game's images, meshes and textures in five named steps,
-- so the intro forest, the menus, the relic models, the street and the wild don't pop in on first use.
--
-- Looks: a real night shot of the hub (uploaded image, fetched first) behind a dark vignette, the
-- title on a hanging wooden plaque, and five paper seals (ofuda) along the bottom, one per step:
-- the current one fills with ink, a finished one gets a red 封 stamp. The step line under them
-- names what is loading, with real counts. Amber motes drift up. Skip (after a moment) closes it
-- at once while preloading carries on behind.
-- When it closes it sets the LocalPlayer attribute "LoadingDone" (Music and the intro hunt wait for it).
-- Skip, the last step or the time cap only ask it to close: it stays up until the server has said
-- whether this is a brand-new player (the "IntroPending" attribute, set once the save loads), so a
-- new player never sees their base before the intro's black screen takes over (Dec 11 review).

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local LOADING_TRACK = "rbxassetid://100971756298760" -- same as Config.Music.Loading
local BACKDROP = "rbxassetid://81699880567595" -- the hub at night (work/loading/ShrineNight.png)
local SKIP_AFTER = 2
local MAX_SECONDS = 30
-- After a close is asked, wait at most this long for the server's IntroPending verdict. A save
-- that fails to load kicks the player, so this only guards against something unexpected.
local VERDICT_MAX = 60
local BATCH = 40

local INK = Color3.fromRGB(12, 9, 16)
local CREAM = Color3.fromRGB(238, 220, 178)
local AMBER = Color3.fromRGB(255, 214, 161)
local PAPER = Color3.fromRGB(226, 214, 186)
local SEAL_RED = Color3.fromRGB(168, 46, 40)
local WOOD = Color3.fromRGB(104, 66, 40)
local WOOD_DARK = Color3.fromRGB(52, 32, 20)

local function make(className: string, props: { [string]: any }, children: { Instance }?): any
	local item = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(item :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = item
	end
	item.Parent = props.Parent
	return item
end

local function corner(radius: number): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, radius) })
end

local gui = make("ScreenGui", {
	Name = "LoadingScreen",
	DisplayOrder = 1000,
	ResetOnSpawn = false,
})
-- The whole window, edge to edge on phones too (Dec 13: it stopped at the safe area and left a
-- strip on both sides). Same settings as UIKit.overlayGui, which ReplicatedFirst can't load yet.
-- ScreenInsets goes after IgnoreGuiInset, a legacy switch that rewrites it.
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None
gui.ClipToDeviceSafeArea = false
gui.Parent = playerGui
-- A plain Frame, not a CanvasGroup: a full-screen CanvasGroup can render blank on low-memory
-- devices. close() fades each piece instead.
local root = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = INK,
	BorderSizePixel = 0,
	Parent = gui,
})

-- Backdrop: the hub at night, slowly drifting. Hidden until fetched so it never pops in half-drawn.
local backdrop = make("ImageLabel", {
	Image = BACKDROP,
	ScaleType = Enum.ScaleType.Crop,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1.12, 1.12),
	BackgroundTransparency = 1,
	ImageTransparency = 1,
	ImageColor3 = Color3.fromRGB(200, 190, 210),
	Parent = root,
})
task.spawn(function()
	pcall(function()
		ContentProvider:PreloadAsync({ backdrop })
	end)
	TweenService:Create(backdrop, TweenInfo.new(1.2), { ImageTransparency = 0 }):Play()
end)

-- Vignette: dark at the edges and heavy at the bottom, where the seals and text sit.
make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = INK,
	BorderSizePixel = 0,
	Parent = root,
}, {
	make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.35, 0.75),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
	}),
})
make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = INK,
	BorderSizePixel = 0,
	Parent = root,
}, {
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.22, 1),
			NumberSequenceKeypoint.new(0.78, 1),
			NumberSequenceKeypoint.new(1, 0.2),
		}),
	}),
})

-- Amber motes drifting up (fireflies over the street).
local motes = {}
local random = Random.new()
for i = 1, 18 do
	local size = random:NextInteger(3, 6)
	local mote = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = AMBER,
		BackgroundTransparency = random:NextNumber(0.2, 0.6),
		BorderSizePixel = 0,
		Parent = root,
	}, { corner(size) })
	table.insert(motes, {
		Frame = mote,
		X = random:NextNumber(0.03, 0.97),
		Phase = random:NextNumber(0, 1),
		Speed = random:NextNumber(0.025, 0.06),
		Sway = random:NextNumber(0.004, 0.015),
		Index = i,
	})
end

-- The title on a hanging wooden plaque (ema), swinging a little from its two ropes.
local plaque = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.13),
	Size = UDim2.fromOffset(500, 150),
	BackgroundColor3 = WOOD,
	BorderSizePixel = 0,
	Parent = root,
}, {
	corner(10),
	make("UIStroke", { Color = WOOD_DARK, Thickness = 5 }),
	make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 236, 214), Color3.fromRGB(150, 128, 112)),
	}),
})
-- Narrower on a phone: the plaque never takes more than 70% of the screen width.
local plaqueScale = make("UIScale", { Parent = plaque })
local function fitPlaque()
	local width = root.AbsoluteSize.X
	if width <= 0 then
		return
	end
	plaqueScale.Scale = math.min(1, width * 0.7 / 500)
end
fitPlaque()
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPlaque)
-- Grain: a few darker planks lines across the board.
for i, y in { 0.3, 0.55, 0.8 } do
	make("Frame", {
		Position = UDim2.fromScale(0.04, y),
		Size = UDim2.new(0.92, 0, 0, 2),
		BackgroundColor3 = WOOD_DARK,
		BackgroundTransparency = 0.55 + i * 0.1,
		BorderSizePixel = 0,
		Parent = plaque,
	})
end
for _, x in { 0.18, 0.82 } do
	-- Rope up off the top of the screen, with a knot where it meets the board.
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(x, 0),
		Size = UDim2.fromOffset(4, 400),
		BackgroundColor3 = Color3.fromRGB(196, 168, 120),
		BorderSizePixel = 0,
		Parent = plaque,
	})
	make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(x, 0, 0, 10),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Color3.fromRGB(170, 140, 96),
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = plaque,
	}, { corner(7), make("UIStroke", { Color = WOOD_DARK, Thickness = 2 }) })
end
make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.9, 0.62),
	BackgroundTransparency = 1,
	Font = Enum.Font.FredokaOne,
	Text = "SEAL A CURSE",
	TextScaled = true,
	TextColor3 = CREAM,
	ZIndex = 2,
	Parent = plaque,
}, {
	make("UIStroke", { Color = WOOD_DARK, Thickness = 4 }),
	make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 205), Color3.fromRGB(235, 193, 123)),
	}),
})

-- Five paper seals, one per loading step.
local STEP_NAMES = { "Forest", "Menus", "Relics", "Street", "Wild" }
local sealRow = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -96),
	Size = UDim2.fromOffset(5 * 46 + 4 * 18, 104),
	BackgroundTransparency = 1,
	Parent = root,
}, {
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 18),
	}),
})
type Seal = { Paper: Frame, Ink: Frame, Stamp: TextLabel }
local seals: { Seal } = {}
for i = 1, #STEP_NAMES do
	local paper = make("Frame", {
		LayoutOrder = i,
		Size = UDim2.fromOffset(46, 104),
		BackgroundColor3 = PAPER,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Rotation = (i % 2 == 0) and 2 or -2,
		Parent = sealRow,
	}, {
		corner(3),
		make("UIStroke", { Color = Color3.fromRGB(120, 100, 80), Thickness = 1.5, Transparency = 0.3 }),
	})
	-- Ink rises from the bottom while the step loads.
	local ink = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromOffset(6, 0),
		BackgroundColor3 = Color3.fromRGB(40, 30, 34),
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Parent = paper,
	}, { corner(3) })
	local stamp = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(38, 38),
		BackgroundColor3 = SEAL_RED,
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = "封",
		TextSize = 24,
		TextColor3 = PAPER,
		TextTransparency = 1,
		Rotation = -8,
		ZIndex = 2,
		Parent = paper,
	}, { corner(6) })
	table.insert(seals, { Paper = paper, Ink = ink, Stamp = stamp })
end

local stepLabel = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -56),
	Size = UDim2.new(0.8, 0, 0, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.FredokaOne,
	Text = "Opening the shrine gate...",
	TextSize = 22,
	TextColor3 = CREAM,
	TextStrokeTransparency = 0.5,
	Parent = root,
})
local tip = make("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -24),
	-- Narrow enough to stay clear of Skip in the corner on a phone.
	Size = UDim2.new(0.55, 0, 0, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = "",
	TextSize = 16,
	TextColor3 = Color3.fromRGB(200, 188, 210),
	TextTransparency = 0.15,
	Parent = root,
})

local skip = make("TextButton", {
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -24, 1, -24),
	Size = UDim2.fromOffset(120, 44),
	BackgroundColor3 = WOOD,
	Font = Enum.Font.FredokaOne,
	Text = "Skip",
	TextSize = 22,
	TextColor3 = CREAM,
	Visible = false,
	Parent = root,
}, { corner(8), make("UIStroke", { Color = WOOD_DARK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
-- The screen covers the whole window, but Skip stays inside the phone's safe area (clear of a
-- notch or rounded corner): an empty default ScreenGui marks where that area ends.
local safeArea = make("ScreenGui", { Name = "LoadingSafeArea", ResetOnSpawn = false, Parent = playerGui })
local function keepSkipSafe()
	local right = (gui.AbsolutePosition.X + gui.AbsoluteSize.X) - (safeArea.AbsolutePosition.X + safeArea.AbsoluteSize.X)
	local bottom = (gui.AbsolutePosition.Y + gui.AbsoluteSize.Y) - (safeArea.AbsolutePosition.Y + safeArea.AbsoluteSize.Y)
	skip.Position = UDim2.new(1, -24 - math.max(0, math.floor(right)), 1, -24 - math.max(0, math.floor(bottom)))
end
safeArea:GetPropertyChangedSignal("AbsoluteSize"):Connect(keepSkipSafe)
safeArea:GetPropertyChangedSignal("AbsolutePosition"):Connect(keepSkipSafe)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(keepSkipSafe)
gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(keepSkipSafe)
keepSkipSafe()

local music = make("Sound", {
	Name = "LoadingMusic",
	SoundId = LOADING_TRACK,
	Volume = 0.3,
	Looped = true,
	Parent = SoundService,
})
music:Play()

local TIPS = {
	"Seal cursed relics and set them on your pedestals.",
	"Walk over the glowing pads to collect your Cursed Energy.",
	"Rarer relics earn far more. Luck finds them.",
	"Spirit Sight reveals what hides in the wild.",
}

-- closed: faded out (LoadingDone sent). leaving: Skip, the last step or the cap asked to close.
local closed = false
local leaving = false
local function fadeOut()
	if closed then
		return
	end
	closed = true
	player:SetAttribute("LoadingDone", true)
	local fade = TweenInfo.new(0.7)
	TweenService:Create(root, fade, { BackgroundTransparency = 1 }):Play()
	for _, item in root:GetDescendants() do
		if item:IsA("ImageLabel") then
			TweenService:Create(item, fade, { ImageTransparency = 1 }):Play()
		elseif item:IsA("TextLabel") or item:IsA("TextButton") then
			TweenService:Create(item, fade, { TextTransparency = 1, TextStrokeTransparency = 1, BackgroundTransparency = 1 }):Play()
		elseif item:IsA("Frame") then
			TweenService:Create(item, fade, { BackgroundTransparency = 1 }):Play()
		elseif item:IsA("UIStroke") then
			TweenService:Create(item, fade, { Transparency = 1 }):Play()
		end
	end
	TweenService:Create(music, TweenInfo.new(2.5), { Volume = 0 }):Play()
	task.delay(2.6, function()
		music:Destroy()
		gui:Destroy()
		safeArea:Destroy()
	end)
end
local function close()
	if leaving then
		return
	end
	leaving = true
	skip.Visible = false
	task.spawn(function()
		local waited = 0
		while player:GetAttribute("IntroPending") == nil and waited < VERDICT_MAX do
			if waited >= 0.3 then
				stepLabel.Text = "Entering the shrine..."
			end
			waited += task.wait(0.1)
		end
		fadeOut()
	end)
end
skip.Activated:Connect(close)
task.delay(SKIP_AFTER, function()
	skip.Visible = not leaving
end)
task.delay(MAX_SECONDS, close)

task.spawn(function()
	local t = 0
	while not closed do
		t += task.wait()
		plaque.Rotation = math.sin(t * 0.9) * 1.2
		backdrop.Position = UDim2.fromScale(0.5 + math.sin(t * 0.05) * 0.02, 0.5 + math.cos(t * 0.04) * 0.01)
		for _, mote in motes do
			local life = (mote.Phase + t * mote.Speed) % 1
			mote.Frame.Position = UDim2.fromScale(mote.X + math.sin(t * 0.8 + mote.Index) * mote.Sway, 1.02 - life * 0.75)
			-- Fade in at the bottom and out near the top.
			mote.Frame.BackgroundTransparency = 0.25 + 0.75 * math.max(0, math.abs(life - 0.45) / 0.55)
		end
	end
end)
task.spawn(function()
	local index = 0
	while not closed do
		index = index % #TIPS + 1
		tip.Text = TIPS[index]
		task.wait(4)
	end
end)

-- One instance per piece of content worth fetching up front. Instances, not id strings: given a
-- bare string, PreloadAsync has to guess the asset type and fetches mesh ids as images ("Asset
-- type does not match requested type", ~200 errors per join). An instance tells it the type.
-- Deduplicated by content id across all steps; surface appearances and material variants go in as they are.
local seen: { [string]: boolean } = {}
local function collect(roots: { Instance }): { any }
	local list: { any } = {}
	local function add(item: Instance, ...: any)
		local fresh = false
		for _, id in { ... } do
			if type(id) == "string" and id ~= "" and not seen[id] then
				seen[id] = true
				fresh = true
			end
		end
		if fresh then
			table.insert(list, item)
		end
	end
	for _, folder in roots do
		-- The root itself too: a prop parented straight to Map is its own root.
		local items = folder:GetDescendants()
		table.insert(items, folder)
		for _, item in items do
			pcall(function()
				if item:IsA("ImageLabel") or item:IsA("ImageButton") then
					add(item, item.Image)
				elseif item:IsA("Decal") or item:IsA("Texture") or item:IsA("ParticleEmitter") or item:IsA("Beam") then
					add(item, (item :: any).Texture)
				elseif item:IsA("MeshPart") then
					add(item, item.MeshId, item.TextureID)
				elseif item:IsA("SpecialMesh") then
					add(item, item.MeshId, item.TextureId)
				elseif item:IsA("Sound") then
					add(item, item.SoundId)
				elseif item:IsA("SurfaceAppearance") or item:IsA("MaterialVariant") then
					table.insert(list, item)
				end
			end)
		end
	end
	return list
end

local function stamp(index: number)
	local seal = seals[index]
	seal.Ink.Size = UDim2.new(0, 6, 1, -12)
	seal.Stamp.Size = UDim2.fromOffset(60, 60)
	local pop = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(seal.Stamp, pop, {
		Size = UDim2.fromOffset(38, 38),
		BackgroundTransparency = 0.05,
		TextTransparency = 0,
	}):Play()
	TweenService:Create(seal.Ink, TweenInfo.new(0.25), { BackgroundTransparency = 0.7 }):Play()
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end
-- The menus are built by the client scripts a moment after load.
playerGui:WaitForChild("RelicCollectorUI", 10)
local map = workspace:WaitForChild("Map", 10)
local function children(parent: Instance?, names: { string }): { Instance }
	local found = {}
	for _, name in names do
		local child = parent and parent:FindFirstChild(name)
		if child then
			table.insert(found, child)
		end
	end
	return found
end
-- The game's sounds and music (Config.Sounds, Config.Music) only exist as ids until first played,
-- so each gets a throwaway Sound here: the first reveal or chime then plays on time.
local soundFolder = Instance.new("Folder")
pcall(function()
	local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
	local ids: { [string]: boolean } = {}
	local function scan(value: any)
		if type(value) == "string" then
			if string.sub(value, 1, 13) == "rbxassetid://" or string.sub(value, 1, 11) == "rbxasset://" then
				ids[value] = true
			end
		elseif type(value) == "table" then
			for _, inner in value do
				scan(inner)
			end
		end
	end
	scan(Config.Sounds)
	scan(Config.Music)
	for id in ids do
		local sound = Instance.new("Sound")
		sound.SoundId = id
		sound.Parent = soundFolder
	end
end)
local relicFolder = ReplicatedStorage:FindFirstChild("RelicModels")
local relicCount = if relicFolder then #relicFolder:GetChildren() else 0

-- The intro forest plays first, so it loads first; the wild is last because nobody reaches it
-- in the first minute.
local streetRoots = children(map, { "Hub", "Plots" })
for _, child in if map then map:GetChildren() else {} do
	if not table.find({ "IntroGlade", "Hub", "Plots", "Wild" }, child.Name) then
		table.insert(streetRoots, child)
	end
end
local wildRoots = children(map, { "Wild" })
for _, folder in children(ReplicatedStorage, { "VFX", "HuntModels" }) do
	table.insert(wildRoots, folder)
end
local forestRoots = children(map, { "IntroGlade" })
table.insert(forestRoots, game:GetService("Lighting"))
table.insert(forestRoots, game:GetService("MaterialService"))
local steps = {
	{ Text = "Waking the forest...", Roots = forestRoots },
	{ Text = "Painting the menus...", Roots = { playerGui, soundFolder } },
	{ Text = if relicCount > 0 then `Gathering {relicCount} relics...` else "Gathering relics...", Roots = if relicFolder then { relicFolder } else {} },
	{ Text = "Lighting Shrine Street...", Roots = streetRoots },
	{ Text = "Stirring the wild...", Roots = wildRoots },
}

for index, step in steps do
	if not leaving then
		stepLabel.Text = step.Text
	end
	local list = collect(step.Roots)
	local ink = seals[index].Ink
	for start = 1, #list, BATCH do
		local batch = table.move(list, start, math.min(start + BATCH - 1, #list), 1, {})
		pcall(function()
			ContentProvider:PreloadAsync(batch)
		end)
		if not leaving then
			local progress = math.min(1, (start + BATCH - 1) / #list)
			TweenService:Create(ink, TweenInfo.new(0.2), { Size = UDim2.new(0, 6, progress, -12) }):Play()
		end
	end
	if not leaving then
		stamp(index)
		task.wait(0.15)
	end
end
if not leaving then
	stepLabel.Text = "The shrine is ready."
	task.wait(0.5)
end
close()
