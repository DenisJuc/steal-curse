-- Assigns each player one shrine plot, labels it, and spawns the player there.

local Players = game:GetService("Players")

local PedestalVisuals = require(script.Parent.Parent.World.PedestalVisuals)
local ShowcaseVisuals = require(script.Parent.Parent.World.ShowcaseVisuals)
local GameEvents = require(script.Parent.GameEvents)

local PlotService = {}

local plots: { Model } = {}
local owners: { [number]: Player } = {}

local signTexts: { [Model]: string } = {}

local function escape(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- The sign shows `text`, after the owner's crest symbol in its metal colour (Batch 3: the plot's
-- CrestGlyph and CrestColor attributes, set by BaseDecorService; none on an unclaimed shrine).
local function renderSign(plot: Model)
	local sign = plot:FindFirstChild("OwnerSign", true)
	local label = sign and sign:FindFirstChild("Label", true)
	if not (label and label:IsA("TextLabel")) then
		return
	end
	local text = escape(signTexts[plot] or "")
	local glyph = plot:GetAttribute("CrestGlyph")
	local color = plot:GetAttribute("CrestColor")
	label.RichText = true
	if type(glyph) == "string" and typeof(color) == "Color3" then
		label.Text = `<font color="#{color:ToHex()}">{escape(glyph)}</font>  {text}`
	else
		label.Text = text
	end
end

local function setSignText(plot: Model, text: string)
	signTexts[plot] = text
	renderSign(plot)
end

local function spawnAtPlot(player: Player, character: Model)
	local home = PlotService.HomeCFrame(player)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if home and root then
		character:PivotTo(home)
	end
end

-- Dec 8 (Denis: "put a dezoom limit"): default 128 studs let the camera fly out over the map; 40 still
-- shows a whole shrine row.
local MAX_ZOOM = 40

local function assign(player: Player)
	player.CameraMaxZoomDistance = MAX_ZOOM
	for index = 1, #plots do
		if not owners[index] then
			owners[index] = player
			local plot = plots[index]
			plot:SetAttribute("OwnerUserId", player.UserId)
			player:SetAttribute("PlotIndex", index)
			-- Dec 8 (Denis): the owner sign shows their Rebirth count too.
			local function refreshSign()
				local rebirths = player:GetAttribute("Rebirths")
				local count = if type(rebirths) == "number" then rebirths else 0
				setSignText(plot, if count > 0 then `{player.DisplayName}'s Shrine  ·  Rebirth {count}` else `{player.DisplayName}'s Shrine`)
			end
			refreshSign()
			player:GetAttributeChangedSignal("Rebirths"):Connect(function()
				if owners[index] == player then
					refreshSign()
				end
			end)
			GameEvents.Fire("PlotAssigned", player, plot)
			break
		end
	end
	if not player:GetAttribute("PlotIndex") then
		warn(`[PlotService] No free plot for {player.Name}; set Max Players to {#plots} or fewer.`)
	end

	player.CharacterAdded:Connect(function(character)
		task.defer(spawnAtPlot, player, character)
	end)
	if player.Character then
		task.defer(spawnAtPlot, player, player.Character)
	end
end

local function release(player: Player)
	for index, owner in owners do
		if owner == player then
			owners[index] = nil
			GameEvents.Fire("PlotReleased", player, plots[index])
			plots[index]:SetAttribute("OwnerUserId", nil)
			setSignText(plots[index], "Unclaimed Shrine")
			PedestalVisuals.Reset(plots[index])
			ShowcaseVisuals.Apply(plots[index], nil)
		end
	end
end

function PlotService.Init(builtPlots: { Model })
	plots = builtPlots
	for _, plot in plots do
		for _, name in { "CrestGlyph", "CrestColor" } do
			plot:GetAttributeChangedSignal(name):Connect(function()
				renderSign(plot)
			end)
		end
	end
	Players.PlayerAdded:Connect(assign)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		task.spawn(assign, player)
	end
end

function PlotService.GetPlot(player: Player): Model?
	for index, owner in owners do
		if owner == player then
			return plots[index]
		end
	end
	return nil
end

-- Standing on the plot's spawn pad, facing the shrine (away from the hub entrance).
function PlotService.HomeCFrame(player: Player): CFrame?
	local plot = PlotService.GetPlot(player)
	local pad = plot and plot:FindFirstChild("SpawnPad")
	if pad and pad:IsA("BasePart") then
		return pad.CFrame * CFrame.new(0, 4, 0) * CFrame.Angles(0, math.pi, 0)
	end
	return nil
end

return PlotService
