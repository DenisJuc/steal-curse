-- Over every player's head: their Rebirth count as a small "R7" chip (Dec 8, Denis: "see others'
-- rebirths above them") and their earned title (zone mastery, purified zones; the "Title"
-- attribute set by MasteryService). Made on this client for every character.
-- Dec 9 (Denis: "this rebirth indicator is ugly make it less bulky"): the solid gold pill became a
-- slim dark chip with a thin gold ring and gold-gradient text.
-- Dec 14 (Denis: "all titles are the same"): each title has its own look (TitleStyle, TitleLook).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RebirthWisps = require(script.Parent.RebirthWisps)
local TitleLook = require(script.Parent.Parent.UI.TitleLook)
local WardrobePreview = require(script.Parent.WardrobePreview)

local PlayerTitles = {}

local NAME = "PlayerTitle"
local COLOR = Color3.fromRGB(255, 215, 120)
local INK = Color3.fromRGB(26, 20, 32)
-- Top to bottom gold on the chip number and the title.
local GOLD_TEXT = ColorSequence.new(Color3.fromRGB(255, 238, 186), Color3.fromRGB(240, 182, 78))

local function goldText(label: TextLabel)
	label.TextColor3 = Color3.new(1, 1, 1)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = GOLD_TEXT
	gradient.Parent = label
end

type Entry = { Gui: BillboardGui, Pill: Frame, PillText: TextLabel, Label: TextLabel }

local function make(head: BasePart): Entry
	local gui = Instance.new("BillboardGui")
	gui.Name = NAME
	gui.Size = UDim2.fromOffset(240, 20)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 80
	gui.LightInfluence = 0
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = gui
	local pill = Instance.new("Frame")
	pill.Name = "Rebirths"
	pill.LayoutOrder = 1
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(0, 18)
	pill.BackgroundColor3 = INK
	pill.BackgroundTransparency = 0.3
	pill.BorderSizePixel = 0
	pill.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = pill
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR
	stroke.Thickness = 1.25
	stroke.Transparency = 0.2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = pill
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = pill
	local pillText = Instance.new("TextLabel")
	pillText.BackgroundTransparency = 1
	pillText.AutomaticSize = Enum.AutomaticSize.X
	pillText.Size = UDim2.fromScale(0, 1)
	pillText.Font = Enum.Font.FredokaOne
	pillText.TextSize = 13
	goldText(pillText)
	pillText.Parent = pill
	local label = Instance.new("TextLabel")
	label.Name = "Title"
	label.LayoutOrder = 2
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromScale(0, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 17
	label.TextStrokeColor3 = INK
	label.TextStrokeTransparency = 0.55
	label.Parent = gui
	gui.Adornee = head
	gui.Parent = head
	return { Gui = gui, Pill = pill, PillText = pillText, Label = label }
end

function PlayerTitles.Start()
	-- Reborn players' companions: paper seals or shrine lanterns (one per Rebirth, a big one per five).
	RebirthWisps.Start()
	local shown: { [Player]: Entry } = {}
	Players.PlayerRemoving:Connect(function(player)
		shown[player] = nil
	end)
	local check = 0
	-- A title tried on in the Wardrobe shows at once.
	WardrobePreview.Changed:Connect(function()
		check = 1
	end)
	RunService.Heartbeat:Connect(function(dt)
		check += dt
		if check < 0.5 then
			return
		end
		check = 0
		for _, player in Players:GetPlayers() do
			local worn = player:GetAttribute("Title")
			local title = WardrobePreview.Title(player, if type(worn) == "string" then worn else nil)
			local hasTitle = type(title) == "string" and title ~= ""
			local rebirths = player:GetAttribute("Rebirths")
			local count = if type(rebirths) == "number" then rebirths else 0
			local character = player.Character
			local head = character and character:FindFirstChild("Head")
			local entry = shown[player]
			if (not hasTitle and count <= 0) or not (head and head:IsA("BasePart")) then
				if entry then
					entry.Gui:Destroy()
					shown[player] = nil
				end
				continue
			end
			if not entry or entry.Gui.Parent ~= head then
				if entry then
					entry.Gui:Destroy()
				end
				entry = make(head :: BasePart)
				shown[player] = entry
			end
			assert(entry, "title entry")
			entry.Pill.Visible = count > 0
			local pillText = `R{count}`
			if entry.PillText.Text ~= pillText then
				entry.PillText.Text = pillText
			end
			entry.Label.Visible = hasTitle
			-- Each title in its own look (TitleStyle): plain, gold, shimmering or one of a kind.
			local text = if hasTitle then title :: string else ""
			if entry.Label:GetAttribute("Shown") ~= text then
				entry.Label:SetAttribute("Shown", text)
				if hasTitle then
					TitleLook.apply(entry.Label, text)
				end
			end
		end
	end)
end

return PlayerTitles
