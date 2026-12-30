-- The Starter Pack beside your pedestals (Dec 29, Denis approved): its relic (Moonlit Gojo's
-- Blindfold) floats over a small stand between your 2nd and 4th pedestal, with the pack's name and
-- price under it. Tapping it, or the prompt up close, opens the Shop at the pack; never Roblox's own
-- purchase window, because the pack holds paid luck and the Shop's card is where its odds are.
-- Built on this client only, so visitors don't see it. It waits out the first minute (the roll
-- tutorial and the free first upgrade), and isn't there once the pack is owned, in regions that
-- restrict paid random items, or while the pass has no id.
-- Its relic is an ordinary "RelicDisplay", so PedestalFloat turns it and PedestalAuras dresses it.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FirstUpgrade = require(ReplicatedStorage.Shared.FirstUpgrade)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RelicModels = require(ReplicatedStorage.Shared.RelicModels)
local PedestalRise = require(script.Parent.Parent.Effects.PedestalRise)
local Icons = require(script.Parent.Parent.UI.Icons)

local StarterStand = {}

local player = Players.LocalPlayer
local starter = Config.Shop.Starter
local PASS = `Pass{starter.Name}`

-- The stand against a real pedestal: smaller, so it never reads as one of yours.
local STAND_SCALE = 0.75
local RELIC_SCALE = 1.25
local RELIC_LIFT = 1.75
local TAP_RANGE = 60
local PROMPT_RANGE = 9
local SIGN_RANGE = 80
local CHECK_SECONDS = 1
-- Shown from this many rolls even with the tutorial left open (HudUnlocks opens everything there).
local ANYWAY_ROLLS = 75

local GOLD = Color3.fromRGB(255, 205, 80)
local GREEN = Color3.fromRGB(80, 200, 90)
local INK = Color3.fromRGB(24, 18, 38)
local WHITE = Color3.new(1, 1, 1)

-- Past the first minute? Nil until the save has loaded.
local function settledIn(): boolean?
	local hints = player:GetAttribute("Setting_Hints")
	local rolls = player:GetAttribute("TotalScans")
	local gift = FirstUpgrade.ofPlayer(player)
	if hints == nil or type(rolls) ~= "number" or gift == nil then
		return nil
	end
	return rolls >= ANYWAY_ROLLS or (hints ~= "On" and gift == "Done")
end

local function forSale(): boolean
	return player:GetAttribute(PASS) == false and player:GetAttribute("PaidRandomRestricted") == false
end

local function ownPlot(): Model?
	local index = player:GetAttribute("PlotIndex")
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	for _, plot in if plots and index then plots:GetChildren() else {} do
		if plot:IsA("Model") and plot:GetAttribute("PlotIndex") == index then
			return plot
		end
	end
	return nil
end

local function decor(part: BasePart)
	part.Anchored = true
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
end

local function text(name: string, words: string, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = words
	label.TextScaled = true
	label.TextColor3 = color
	-- WorldInk swaps this for the round ink outline.
	label.TextStrokeTransparency = 0.3
	label.Parent = parent
	return label
end

-- STARTER PACK and a green price, the Shop's own look, on the front of the stand.
local function makeSign(parent: BasePart, lift: number, price: number?)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	-- Part studs, part pixels, like the pedestals' labels: readable from the gate, not huge up close.
	gui.Size = UDim2.new(3, 84, 1.1, 30)
	gui.StudsOffset = Vector3.new(0, lift, 2.6)
	gui.LightInfluence = 0
	gui.MaxDistance = SIGN_RANGE
	text("Title", starter.Title, GOLD, gui).Size = UDim2.fromScale(1, 0.5)
	if price then
		local pill = Instance.new("Frame")
		pill.Name = "Price"
		pill.AnchorPoint = Vector2.new(0.5, 1)
		pill.Position = UDim2.fromScale(0.5, 0.98)
		pill.Size = UDim2.fromScale(0.46, 0.44)
		pill.BackgroundColor3 = GREEN
		pill.BorderSizePixel = 0
		pill.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.4, 0)
		corner.Parent = pill
		local edge = Instance.new("UIStroke")
		edge.Color = INK
		edge.Thickness = 2
		edge.Parent = pill
		local icon = Icons.image(pill, "Shop", 20)
		if icon then
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.fromScale(0.1, 0.5)
			icon.Size = UDim2.fromScale(0.36, 0.9)
		end
		local amount = text("Amount", tostring(price), WHITE, pill)
		amount.Position = UDim2.fromScale(0.46, 0.06)
		amount.Size = UDim2.fromScale(0.46, 0.88)
	end
	gui.Parent = parent
end

local function build(plot: Model, rise: boolean, price: number?, onOpen: () -> ()): Model?
	local pedestals = plot:FindFirstChild("Pedestals")
	local before = pedestals and pedestals:FindFirstChild("Pedestal2")
	local after = pedestals and pedestals:FindFirstChild("Pedestal4")
	local beforeTop = before and before:FindFirstChild("Top")
	local afterTop = after and after:FindFirstChild("Top")
	local look = before and before:FindFirstChild("Look")
	if not (look and look:IsA("Model") and beforeTop and beforeTop:IsA("BasePart") and afterTop and afterTop:IsA("BasePart")) then
		return nil
	end
	local lookAt, lookSize = look:GetBoundingBox()
	local middle = beforeTop.Position:Lerp(afterTop.Position, 0.5)
	local foot = Vector3.new(middle.X, lookAt.Position.Y - lookSize.Y / 2, middle.Z)

	local stand = Instance.new("Model")
	stand.Name = "StarterStand"
	local copy = look:Clone()
	copy:ScaleTo(copy:GetScale() * STAND_SCALE)
	local at, size = copy:GetBoundingBox()
	copy:PivotTo(copy:GetPivot() + foot + Vector3.new(0, size.Y / 2, 0) - at.Position)
	copy.Parent = stand

	-- What you bump into and tap. A cylinder on its side named Base, like a pedestal's: PedestalRise
	-- lifts it together with the look.
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Shape = Enum.PartType.Cylinder
	base.Size = Vector3.new(size.Y, size.X * 0.8, size.X * 0.8)
	base.CFrame = CFrame.new(foot + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	decor(base)
	base.Parent = stand
	local floating = foot + Vector3.new(0, size.Y + RELIC_LIFT, 0)
	local zone = Instance.new("Part")
	zone.Name = "TapZone"
	zone.Size = Vector3.new(4, 3.4, 4)
	zone.CFrame = CFrame.new(floating)
	zone.CanCollide = false
	decor(zone)
	zone.Parent = stand

	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = TAP_RANGE
	click.MouseClick:Connect(onOpen)
	click.Parent = stand
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open Starter Pack"
	prompt.ObjectText = "Its relic earns as much as your best"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(onOpen)
	prompt.Parent = base
	stand.Parent = workspace

	local function dress()
		if not stand.Parent then
			return
		end
		makeSign(base, size.Y / 2 - 0.6, price)
		local relic = RelicModels.build(starter.Relic.Id, CFrame.new(floating), RELIC_SCALE)
		if not relic then
			return
		end
		local mutation = MutationConfig.ById[starter.Relic.Mutation]
		relic.Name = "RelicDisplay"
		relic:SetAttribute("RelicId", starter.Relic.Id)
		relic:SetAttribute("DisplayScale", RELIC_SCALE)
		relic:SetAttribute("Mutation", starter.Relic.Mutation)
		local glow = Instance.new("PointLight")
		glow.Color = if mutation then Color3.fromHex(mutation.Color) else WHITE
		glow.Brightness = 2.5
		glow.Range = 10
		glow.Shadows = false
		glow.Parent = relic
		relic.Parent = stand
	end
	if rise then
		PedestalRise.Rise(stand)
		task.delay(PedestalRise.Seconds, dress)
	else
		dress()
	end
	return stand
end

function StarterStand.Start(onOpen: () -> ())
	local passId = Config.GamePasses[starter.Name] or 0
	if passId <= 0 then
		return
	end
	local stand: Model? = nil
	local standPlot: Model? = nil
	local function clear()
		if stand then
			stand:Destroy()
		end
		stand, standPlot = nil, nil
	end
	player:GetAttributeChangedSignal(PASS):Connect(function()
		if not forSale() then
			clear()
		end
	end)
	task.spawn(function()
		local price: number? = nil
		local asked = false
		-- Seen without it this session: it rises out of the floor when its time comes.
		local waited = false
		while true do
			local ready = settledIn()
			waited = waited or ready == false
			local plot = if ready and forSale() then ownPlot() else nil
			if plot ~= standPlot then
				clear()
				if plot and not asked then
					asked = true
					local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, passId, Enum.InfoType.GamePass)
					price = if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then info.PriceInRobux else nil
				end
				-- The lookup takes a moment: the pack may have been bought meanwhile.
				if plot and forSale() then
					stand = build(plot, waited, price, onOpen)
					standPlot = if stand then plot else nil
				end
			end
			task.wait(CHECK_SECONDS)
		end
	end)
end

return StarterStand
