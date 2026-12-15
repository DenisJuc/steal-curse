-- Where you are in the wild: a banner at the top of the screen that stays up the whole time you are
-- in a named area (Dec 14, Denis: "move the zone indicator at the top and don't remove it until
-- they leave the zone or move in another, and tell people how much more luck in that zone"). It
-- used to show at the bottom for four seconds when you entered an area.
-- The title is the area and its depth (The Edge, The Deep, Heart of the Wild); the line under it
-- says what hunting here is worth: the chance of each spirit type at this distance (coloured dots)
-- and how many bonus rolls a capture here gives next to the first ring of the wild ("x1.4 rolls").
-- Areas do not change luck; the spirit mix by distance (Config.Spirits.SpawnWeights) and a
-- purified zone's bonus (Config.Curse.PurifiedBonus) do, so that is what it shows.
-- Going deeper still shows a banner explaining the band (when spirit types are off).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Curse = require(ReplicatedStorage.Shared.Curse)
local HuntStreak = require(ReplicatedStorage.Shared.HuntStreak)
local WildLayout = require(ReplicatedStorage.Shared.WildLayout)
local WorldLayout = require(ReplicatedStorage.Shared.WorldLayout)
local Banner = require(script.Parent.Banner)
local Spring = require(script.Parent.Spring)
local UIKit = require(script.Parent.UIKit)

local ZoneLabel = {}

local CHECK_SECONDS = 0.25
-- A band's banner shows at most this often (walking back and forth on the line).
local BANNER_COOLDOWN = 30
local RANK = { Edge = 1, Deep = 2, Heart = 3 }
local BANNER_TEXT = {
	Deep = "Captures here build your Hunt Streak twice as fast and give double mastery XP. Cursed Shrines hide out here.",
	Heart = "The most dangerous ground. Captures here build your streak fastest and give triple mastery XP.",
}
local WIDTH, HEIGHT = 420, 50

local areaNames: { [string]: string } = {}
for _, area in Config.Areas do
	areaNames[area.Id] = area.Name
end

local function rgb(color: { number }): Color3
	return Color3.fromRGB(color[1], color[2], color[3])
end

local function bandColor(band: string): Color3
	return rgb(Config.HuntStreak.Bands[band].Color)
end

-- The spawn ring (index into Config.Spirits.SpawnWeights) at `distance` from the hub center.
local function ringAt(distance: number): number
	local rings = Config.Spirits.SpawnWeights
	for index, ring in rings do
		if not ring.UpTo or distance <= ring.UpTo then
			return index
		end
	end
	return #rings
end

-- Average bonus rolls of a capture in a ring, from its spawn weights.
local function averageBonus(ring: number): number
	local weights = Config.Spirits.SpawnWeights[ring].Weights
	local total, sum = 0, 0
	for id, weight in weights do
		local spirit = Config.Spirits.Types[id]
		if spirit then
			total += weight
			sum += weight * spirit.Bonus
		end
	end
	return if total > 0 then sum / total else 0
end

local function factorText(value: number): string
	local rounded = math.floor(value * 10 + 0.5) / 10
	return if rounded == math.floor(rounded) then string.format("x%d", rounded) else string.format("x%.1f", rounded)
end

-- The line under the title: a dot per spirit type with its chance here, then the rolls factor.
local function spiritLine(ring: number, purified: boolean): string
	local weights = Config.Spirits.SpawnWeights[ring].Weights
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local parts = {}
	for _, id in Config.Spirits.Order do
		local weight = weights[id] or 0
		local spirit = Config.Spirits.Types[id]
		if spirit and weight > 0 and total > 0 then
			table.insert(
				parts,
				`<font color="#{rgb(spirit.Color):ToHex()}">\u{25CF}</font> {math.floor(weight / total * 100 + 0.5)}%`
			)
		end
	end
	local base = averageBonus(1)
	local factor = if base > 0 then averageBonus(ring) / base else 1
	if purified then
		factor *= Config.Curse.PurifiedBonus
	end
	-- "per capture" (Dec 15, Denis): the factor is about hunting spirits, not the AFK rolls.
	local rolls = `<font color="#F0C268"><b>{factorText(factor)} rolls per capture</b></font>`
	local extra = if purified then ` <font color="#F0C268">(purified)</font>` else ""
	return `{table.concat(parts, "   ")}      {rolls}{extra}`
end

local function purifiedArea(player: Player, area: string): boolean
	local cleansed = {}
	local text = player:GetAttribute("Cleansed")
	if type(text) == "string" and text ~= "" then
		for _, id in string.split(text, ",") do
			cleansed[id] = true
		end
	end
	return Curse.purified(cleansed, WildLayout.CursedShrines, area)
end

function ZoneLabel.Start(screen: ScreenGui)
	local colors = UIKit.Colors
	local holder = UIKit.create("Frame", {
		Name = "ZoneLabel",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = screen,
	})
	UIKit.scaler(holder)
	local card = UIKit.create("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.Panel,
		BackgroundTransparency = 0.2,
		Parent = holder,
	}, { UIKit.corner(12) })
	local pop = UIKit.create("UIScale", { Scale = 1, Parent = card })
	local stroke = UIKit.stroke(colors.Trim, 2, 0.15)
	stroke.Parent = card
	local title = UIKit.label({
		Name = "Where",
		FontFace = UIKit.TitleFont,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = card,
	})
	local detail = UIKit.label({
		Name = "Worth",
		RichText = true,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = colors.Text,
		Position = UDim2.fromOffset(0, 27),
		Size = UDim2.new(1, 0, 0, 17),
		Parent = card,
	})
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 10, Parent = detail })

	-- Under the next-unlock chip while it shows; the feed and the phone timer row start under this
	-- banner while it shows (UIKit.topStack).
	local function report()
		local top = screen:GetAttribute("TopChipHeight")
		local y = math.max(8, if type(top) == "number" then top else 0)
		if holder.Position.Y.Offset ~= y then
			holder.Position = UDim2.new(0.5, 0, 0, y)
		end
		local bottom = if holder.Visible
			then math.ceil(y + holder.AbsoluteSize.Y + 6)
			else 0
		if screen:GetAttribute("ZoneLabelBottom") ~= bottom then
			screen:SetAttribute("ZoneLabelBottom", bottom)
		end
	end
	screen:GetAttributeChangedSignal("TopChipHeight"):Connect(report)
	holder:GetPropertyChangedSignal("Visible"):Connect(report)
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(report)

	local menuOpen = false
	UIKit.watchMenus(screen, function(open: boolean)
		menuOpen = open
	end)

	local player = Players.LocalPlayer
	local shownKey: string? = nil
	local lastBand: string? = nil
	local bannerAt: { [string]: number } = {}
	local elapsed = 0

	local function changed(key: string, color: Color3)
		if key == shownKey then
			return
		end
		local fresh = shownKey == nil
		shownKey = key
		title.TextColor3 = color
		stroke.Color = color
		-- A small pop on a change of area or depth (none when the banner first appears).
		if not fresh then
			pop.Scale = 1.08
			Spring.target(pop, 4, 0.5, { Scale = 1 })
		end
	end

	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < CHECK_SECONDS then
			return
		end
		elapsed = 0
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local position = if root and root:IsA("BasePart") then root.Position else nil
		if not position or not WorldLayout.inWild(Config.World, position.X, position.Z) then
			holder.Visible = false
			lastBand = nil
			shownKey = nil
			return
		end
		local band = HuntStreak.band(position.X, position.Z, Config.HuntStreak :: any)
		local area = WorldLayout.areaAt(Config.Areas, Config.World, position.X, position.Z)
		-- Between named areas there is nothing to say; out of the way for seal moments and menus.
		local quiet = screen:GetAttribute("SealMoment") == true or menuOpen
		holder.Visible = area ~= nil and not quiet
		if area == nil then
			return
		end
		local bandInfo = Config.HuntStreak.Bands[band]
		title.Text = `{areaNames[area] or area}  ·  {bandInfo.Name}`
		if Config.Spirits.Enabled then
			local ring = ringAt(math.sqrt(position.X * position.X + position.Z * position.Z))
			local purified = purifiedArea(player, area)
			detail.Text = spiritLine(ring, purified)
			changed(`{area}|{band}|{ring}`, bandColor(band))
			return
		end
		detail.Text = `Each capture: +{Config.HuntStreak.Gains[band]} streak, {Config.Mastery.Xp[band]} mastery XP`
		changed(`{area}|{band}`, bandColor(band))
		local now = os.clock()
		if lastBand and RANK[band] > RANK[lastBand] and BANNER_TEXT[band] then
			if now - (bannerAt[band] or -math.huge) > BANNER_COOLDOWN then
				bannerAt[band] = now
				Banner.Show(string.upper(bandInfo.Name), BANNER_TEXT[band], bandColor(band), 1, "Target")
			end
		end
		lastBand = band
	end)
end

return ZoneLabel
