-- Over every player's head: their Rebirth count as a gold "R7" pill (Dec 8, Denis: "see others'
-- rebirths above them") and their earned title (zone mastery, purified zones; the "Title"
-- attribute set by MasteryService). Made on this client for every character.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local PlayerTitles = {}

local NAME = "PlayerTitle"
local COLOR = Color3.fromRGB(255, 215, 120)
local INK = Color3.fromRGB(26, 20, 32)

type Entry = { Gui: BillboardGui, Pill: Frame, PillText: TextLabel, Label: TextLabel }

local function make(head: BasePart): Entry
	local gui = Instance.new("BillboardGui")
	gui.Name = NAME
	gui.Size = UDim2.fromOffset(240, 24)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 80
	gui.LightInfluence = 0
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = gui
	local pill = Instance.new("Frame")
	pill.Name = "Rebirths"
	pill.LayoutOrder = 1
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(0, 22)
	pill.BackgroundColor3 = COLOR
	pill.BorderSizePixel = 0
	pill.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = pill
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = pill
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 7)
	padding.PaddingRight = UDim.new(0, 7)
	padding.Parent = pill
	local pillText = Instance.new("TextLabel")
	pillText.BackgroundTransparency = 1
	pillText.AutomaticSize = Enum.AutomaticSize.X
	pillText.Size = UDim2.fromScale(0, 1)
	pillText.Font = Enum.Font.FredokaOne
	pillText.TextSize = 17
	pillText.TextColor3 = INK
	pillText.Parent = pill
	local label = Instance.new("TextLabel")
	label.Name = "Title"
	label.LayoutOrder = 2
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromScale(0, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 19
	label.TextColor3 = COLOR
	label.TextStrokeTransparency = 0.4
	label.Parent = gui
	gui.Adornee = head
	gui.Parent = head
	return { Gui = gui, Pill = pill, PillText = pillText, Label = label }
end

function PlayerTitles.Start()
	local shown: { [Player]: Entry } = {}
	Players.PlayerRemoving:Connect(function(player)
		shown[player] = nil
	end)
	local check = 0
	RunService.Heartbeat:Connect(function(dt)
		check += dt
		if check < 0.5 then
			return
		end
		check = 0
		for _, player in Players:GetPlayers() do
			local title = player:GetAttribute("Title")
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
			local text = if hasTitle then title :: string else ""
			if entry.Label.Text ~= text then
				entry.Label.Text = text
			end
		end
	end)
end

return PlayerTitles
