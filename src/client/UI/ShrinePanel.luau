-- Shrine menu (GDD 6.3-6.5): one card per pedestal. A card shows the relic (tap it to swap), what
-- it earns per second and its level as a bar ("Lv 12/50"). The Upgrade side shows the next level
-- ("Lv 3 -> 4") and a small gold boost (+10%) above one big price button ("+N Lv"). The padlock
-- keeps a pedestal's relic during Equip Best.
-- Under the CE pills, a Showcases banner opens the Showcase menu (GDD 6.7). Dec 9 (Denis): Equip Best
-- and the Auto-equip switch were duplicated here and in the Backpack, so they live in the Backpack
-- only, and their row became the banner so players find Showcases. Selling, item locks and
-- favorites live in the Backpack too.
-- The client only sends intents; the server validates costs and pushes the new state back on
-- ShrineState.
-- Buying levels: each row's price button buys one level (the x1 / x10 / Max toggle was removed on
-- 2026-11-09).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Format = require(ReplicatedStorage.Shared.Format)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local ShowcaseConfig = require(ReplicatedStorage.Shared.ShowcaseConfig)
local Showcases = require(ReplicatedStorage.Shared.Showcases)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Odds = require(script.Parent.Odds)
local PurchaseWindow = require(script.Parent.PurchaseWindow)
local RelicViewport = require(script.Parent.RelicViewport)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ShrineAction = Remotes:WaitForChild("ShrineAction") :: RemoteEvent
local ShrineState = Remotes:WaitForChild("ShrineState") :: RemoteEvent

local ShrinePanel = {}

local PANEL_WIDTH = 580
local ROW2_Y = 42
local BANNER_HEIGHT = 70
local BANNER_THUMB = 60
-- Cheapest Showcase sold for CE: the banner's red dot lights up once you can afford it.
local CHEAPEST_SHOWCASE = math.huge
for _, showcase in ShowcaseConfig.Showcases do
	if showcase.Unlock.Kind == "CE" and showcase.Unlock.Price then
		CHEAPEST_SHOWCASE = math.min(CHEAPEST_SHOWCASE, showcase.Unlock.Price)
	end
end
local CARD_HEIGHT = 116
local LOCKED_CARD_HEIGHT = 84
local THUMB = 88
local SIDE_WIDTH = 190
-- The Max button left of "+1 Lv" (Dec 14, Denis: "I gotta jitter click to upgrade pedestals").
local MAX_WIDTH = 64
local INFO_X = 12 + THUMB + 26
local LEVEL_TEXT = 72
local LEVEL_BAR = 8
local ARROW = "\u{2192}"

type Snapshot = {
	Slots: { any },
	IncomePerSec: number,
	IncomeMultiplier: number,
	AutoEquip: boolean?,
	AutoEquipOwned: boolean?,
}

local function relicColor(relicId: string, mutation: string?): Color3
	if mutation then
		return UIKit.mutationColor(mutation)
	end
	local relic = RelicConfig.ById[relicId]
	return if relic then UIKit.tierColor(relic.Tier) else UIKit.Colors.Text
end

local function toHex(color: Color3): string
	return "#" .. color:ToHex()
end

-- A rounded dark pill holding a coin value (header balance and income).
local function pill(parent: Instance, order: number): TextLabel
	local frame = UIKit.create("Frame", {
		BackgroundColor3 = UIKit.Colors.Track,
		BackgroundTransparency = 0.2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 32),
		LayoutOrder = order,
		Parent = parent,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(UIKit.Colors.Trim, 1, 0.6),
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 12) }),
	})
	local holder, label = UIKit.coinValue(frame, 22, 19)
	holder.Size = UDim2.fromScale(0, 1)
	return label
end

-- "Lv 12/30" and a slim gold bar filled to the current level. `maxLevel` is this Rebirth's cap.
-- Returns a setter, so a level-up can update the bar without rebuilding the card.
local function levelBar(parent: Instance, level: number, maxLevel: number): (number) -> ()
	local colors = UIKit.Colors
	local holder = UIKit.create("Frame", {
		Name = "Level",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(INFO_X, 78),
		Size = UDim2.new(1, -(INFO_X + SIDE_WIDTH + 20), 0, 22),
		Parent = parent,
	})
	local text = UIKit.label({
		Text = `Lv {level}/{maxLevel}`,
		TextSize = 16,
		TextColor3 = if level >= maxLevel then colors.Gold else colors.Text,
		Size = UDim2.new(0, LEVEL_TEXT, 1, 0),
		Parent = holder,
	})
	local track = UIKit.create("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, LEVEL_TEXT + 6, 0.5, 0),
		Size = UDim2.new(1, -(LEVEL_TEXT + 6), 0, LEVEL_BAR),
		BackgroundColor3 = colors.Track,
		BorderSizePixel = 0,
		Parent = holder,
	}, {
		UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UIKit.stroke(colors.Trim, 1, 0.6),
	})
	local fill = UIKit.create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(math.clamp(level / maxLevel, 0, 1), 1),
		BackgroundColor3 = colors.Gold,
		BorderSizePixel = 0,
		Parent = track,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	return function(newLevel: number)
		text.Text = `Lv {newLevel}/{maxLevel}`
		text.TextColor3 = if newLevel >= maxLevel then colors.Gold else colors.Text
		fill.Size = UDim2.fromScale(math.clamp(newLevel / maxLevel, 0, 1), 1)
	end
end

function ShrinePanel.Start(
	screen: ScreenGui,
	onChoose: (slot: number) -> (),
	onShowcases: () -> ()
): { Toggle: () -> (), Open: () -> (), SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	local snapshot: Snapshot? = nil
	-- Buttons whose color depends on affordability: { button, cost }.
	local costButtons: { { Button: TextButton, Cost: number } } = {}
	-- Upgrade buttons, re-priced whenever CE changes. MaxButton buys every level CE covers.
	local upgradeButtons: {
		{ Button: TextButton, MaxButton: TextButton, Slot: number, Level: number, Cap: number?, OneCost: number }
	} =
		{}
	-- Level-ups update the cards in place (Dec 5: rebuilding every card on each upgrade destroyed
	-- the button under the cursor, so fast clicks were lost). Full rebuild only when a card's
	-- layout changes; `updaters` patch an owned card's level, income and price.
	local updaters: { [number]: (slot: any) -> () } = {}
	local lastShape = ""

	local panel, content =
		UIKit.modal(screen, "ShrineMenu", "PEDESTALS", colors.Gold, Vector2.new(PANEL_WIDTH, 620), "Pedestals")

	local header = UIKit.create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 32),
		Parent = content,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	})
	local balanceLabel = pill(header, 1)
	local incomeLabel = pill(header, 2)
	-- Showcases banner (Dec 9, Denis: "bring more attention to showcases cause i feel liek currently
	-- players wouldnt even know about it"): the whole card opens the Showcase menu. A turning preview
	-- of your Showcase (or the first one while you have none), what it gives, and a red dot and a
	-- shine while you can afford to unlock or upgrade one.
	local banner = UIKit.button({
		Name = "ShowcaseBanner",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		ClipsDescendants = true,
		Position = UDim2.fromOffset(0, ROW2_Y),
		Size = UDim2.new(1, -4, 0, BANNER_HEIGHT),
		Parent = content,
	}, onShowcases)
	-- The button's own sheen is a UIGradient too, and only the first one counts: without removing it
	-- the white base showed through (Studio check, Dec 9).
	for _, child in banner:GetChildren() do
		if child:IsA("UIGradient") then
			child:Destroy()
		end
	end
	UIKit.create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(236, 186, 84)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(194, 122, 28)),
		}),
		Rotation = 90,
		Parent = banner,
	})
	local bannerCorner = banner:FindFirstChildOfClass("UICorner")
	if bannerCorner then
		bannerCorner.CornerRadius = UDim.new(0, 12)
	end
	UIKit.stroke(colors.Trim, 3, 0).Parent = banner
	local thumbHolder = UIKit.create("Frame", {
		Name = "Thumb",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(BANNER_THUMB, BANNER_THUMB),
		BackgroundColor3 = UIKit.Bright.BodyLow,
		BackgroundTransparency = 0,
		Parent = banner,
	}, { UIKit.corner(10), UIKit.stroke(colors.Trim, 2, 0) })
	UIKit.label({
		Name = "Heading",
		Text = "SHOWCASES",
		FontFace = UIKit.TitleFont,
		TextSize = 20,
		TextColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(BANNER_THUMB + 16, 10),
		Size = UDim2.new(1, -(BANNER_THUMB + 16 + 130), 0, 22),
		Parent = banner,
	})
	local bannerLine = UIKit.label({
		Name = "Status",
		Text = "",
		RichText = true,
		TextSize = 15,
		TextWrapped = true,
		TextColor3 = colors.Text,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(BANNER_THUMB + 16, 34),
		Size = UDim2.new(1, -(BANNER_THUMB + 16 + 130), 0, 32),
		Parent = banner,
	})
	local bannerAction = UIKit.label({
		Name = "Action",
		Text = "OPEN",
		FontFace = UIKit.TitleFont,
		TextSize = 17,
		TextColor3 = colors.Panel,
		BackgroundTransparency = 0,
		BackgroundColor3 = colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(112, 38),
		Parent = banner,
	})
	UIKit.corner(10).Parent = bannerAction
	-- A green chunky pill on the gold banner.
	UIKit.skinChunky(bannerAction, "Green")
	bannerAction.TextColor3 = Color3.new(1, 1, 1)
	local bannerDot = UIKit.create("Frame", {
		Name = "Ready",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -2, 0, 2),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = colors.Red,
		Visible = false,
		ZIndex = 5,
		Parent = bannerAction,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	UIKit.stroke(colors.Text, 2, 0).Parent = bannerDot
	Motion.badge(bannerDot)
	Motion.shineLoop(banner, 3, function()
		return bannerDot.Visible and panel.Visible
	end)

	-- The preview model ({id}_{level} in ReplicatedStorage.ShowcasePreviews, ShowcaseVisuals),
	-- rebuilt only when the Showcase or its level changes; it turns slowly while the menu is open.
	local thumbKey = ""
	local thumbModel: Model? = nil
	local thumbCamera: Camera? = nil
	local thumbBox: CFrame = CFrame.identity
	local thumbDistance = 1
	local function refreshThumb(id: string, level: number)
		local key = `{id}_{math.max(level, 1)}`
		if key == thumbKey then
			return
		end
		thumbKey = key
		for _, child in thumbHolder:GetChildren() do
			if child:IsA("ViewportFrame") then
				child:Destroy()
			end
		end
		thumbModel, thumbCamera = nil, nil
		local folder = ReplicatedStorage:FindFirstChild("ShowcasePreviews")
		local source = folder and folder:FindFirstChild(key)
		if not source or not source:IsA("Model") then
			-- The server builds the previews after join: try again once they arrive.
			thumbKey = ""
			return
		end
		local frame = UIKit.create("ViewportFrame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Ambient = Color3.fromRGB(190, 180, 210),
			LightColor = Color3.new(1, 1, 1),
			LightDirection = Vector3.new(-1, -1, 1),
			Parent = thumbHolder,
		})
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		camera.Parent = frame
		frame.CurrentCamera = camera
		local model = source:Clone()
		model.Parent = frame
		local box, size = model:GetBoundingBox()
		local radius = math.max(size.X, size.Y, size.Z) * 0.5
		thumbBox = box
		thumbDistance = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.05
		thumbModel, thumbCamera = model, camera
	end
	local thumbSpin = 0
	RunService.RenderStepped:Connect(function(dt)
		if not panel.Visible or not thumbModel or not thumbCamera then
			return
		end
		thumbSpin += dt * 0.5
		local offset = Vector3.new(math.sin(thumbSpin), 0.45, -math.cos(thumbSpin)) * thumbDistance
		thumbCamera.CFrame = CFrame.lookAt(thumbBox.Position + offset, thumbBox.Position)
	end)

	local function percent(value: number): string
		return `{string.format("%g", math.floor(value * 1000 + 0.5) / 10)}%`
	end
	local function refreshBanner()
		local active = player:GetAttribute("ShowcaseActive")
		local level = player:GetAttribute("ShowcaseLevel")
		local id = if type(active) == "string" then active else ""
		local lv = if type(level) == "number" then level else 0
		local showcase = ShowcaseConfig.ById[id]
		local ce = player:GetAttribute("CE") or 0
		local ready: boolean
		if showcase and lv >= 1 then
			local income, luck = Showcases.stats(showcase :: any, ShowcaseConfig.Levels, math.min(lv, ShowcaseConfig.MaxLevel))
			local nextLevel = ShowcaseConfig.Levels[lv + 1]
			bannerLine.Text = `{showcase.Name} <font color="#F0C268">Lv {lv}/{ShowcaseConfig.MaxLevel}</font>: +{percent(income)} income, +{percent(luck)} luck`
			ready = nextLevel ~= nil and nextLevel.Cost ~= nil and ce + 1e-9 >= nextLevel.Cost
			bannerAction.Text = if nextLevel then "UPGRADE" else "OPEN"
			refreshThumb(id, lv)
		else
			local first = ShowcaseConfig.Levels[1]
			bannerLine.Text = `Pose on your podium for +{percent(first.Income)} income and +{percent(first.Luck)} luck, up to +{percent(ShowcaseConfig.Levels[ShowcaseConfig.MaxLevel].Income * ShowcaseConfig.MaxPower)}`
			ready = ce + 1e-9 >= CHEAPEST_SHOWCASE
			bannerAction.Text = "UNLOCK"
			refreshThumb(ShowcaseConfig.Showcases[1].Id, 1)
		end
		if bannerDot.Visible ~= ready then
			bannerDot.Visible = ready
			if ready then
				Motion.pop(bannerDot, 0, 0.2)
			end
		end
	end
	player:GetAttributeChangedSignal("ShowcaseActive"):Connect(refreshBanner)
	player:GetAttributeChangedSignal("ShowcaseLevel"):Connect(refreshBanner)
	player:GetAttributeChangedSignal("CE"):Connect(refreshBanner)
	-- The server builds the previews after join; refresh when the folder or a model in it arrives
	-- (GPT 6.2 review: the folder can land before the model the banner wants).
	local function watchPreviews(folder: Instance)
		folder.ChildAdded:Connect(function()
			task.defer(refreshBanner)
		end)
		task.defer(refreshBanner)
	end
	local previews = ReplicatedStorage:FindFirstChild("ShowcasePreviews")
	if previews then
		watchPreviews(previews)
	else
		local added
		added = ReplicatedStorage.ChildAdded:Connect(function(child)
			if child.Name == "ShowcasePreviews" then
				added:Disconnect()
				watchPreviews(child)
			end
		end)
	end
	refreshBanner()

	local refreshAffordability: () -> ()

	local slotsFrame = UIKit.scrollList(content, 8)
	slotsFrame.Name = "Slots"
	-- On phones the window's own CE chip shows the balance and each card its income, so the pill
	-- row goes and the banner moves up (Dec 10 phone pass: the list showed about one card).
	UIKit.watchCompact(function(compact: boolean)
		local bannerY = if compact then 0 else ROW2_Y
		local listTop = bannerY + BANNER_HEIGHT + (if compact then 8 else 10)
		header.Visible = not compact
		banner.Position = UDim2.fromOffset(0, bannerY)
		slotsFrame.Position = UDim2.fromOffset(0, listTop)
		slotsFrame.Size = UDim2.new(1, 0, 1, -listTop)
	end)

	function refreshAffordability()
		local ce = player:GetAttribute("CE") or 0
		for _, entry in costButtons do
			UIKit.setAffordable(entry.Button, ce + 1e-9 >= entry.Cost, entry.Cost)
		end
		for _, entry in upgradeButtons do
			local cost = entry.OneCost
			UIKit.setPrice(entry.Button, "+1 Lv", cost)
			UIKit.setAffordable(entry.Button, ce + 1e-9 >= cost, cost)
			-- How many levels "Max" buys right now (the server counts again when it buys).
			local levels, total = Economy.maxAffordableUpgrades(Config.Economy, entry.Level, ce + 1e-9, entry.Slot, entry.Cap)
			entry.MaxButton.Text = if levels > 0 then `MAX\n+{levels}` else "MAX"
			UIKit.setAffordable(entry.MaxButton, levels > 0, total)
		end
	end

	local function refreshIncome()
		balanceLabel.Text = Format.ce(player:GetAttribute("CE") or 0)
		incomeLabel.Text = `+{Format.rate(player:GetAttribute("IncomePerSec") or 0)}`
	end

	-- Cards of the last render by slot number, and what each showed (to celebrate changes).
	local rowsBySlot: { [number]: Frame } = {}
	local lastSeen: { [number]: { Owned: boolean, Level: number, Locked: boolean } } = {}

	local function card(slot: any, height: number): Frame
		-- An owned Golden Pedestal sits right after the bought pedestals, above the sealed ones.
		local order = if slot.Golden and slot.Owned then (slot.AfterSlot or 6) * 10 + 5 else slot.Slot * 10
		local holder = UIKit.slot(slotsFrame, `Pedestal{slot.Slot}`, UDim2.new(1, -10, 0, height), order)
		local frame = UIKit.create("Frame", {
			Name = "Card",
			BackgroundColor3 = colors.Card,
			BackgroundTransparency = if slot.Owned or slot.IsNext then 0 else 0.5,
			Parent = holder,
		}, { UIKit.corner(12) })
		UIKit.fill(frame)
		UIKit.skinCard(frame, if slot.Locked or slot.Golden then colors.Gold else nil)
		frame:SetAttribute("PopIn", true)
		rowsBySlot[slot.Slot] = frame
		return frame
	end

	-- The relic picture (a button: tap to choose what the pedestal shows), with the slot number.
	local function thumbnail(parent: Frame, slot: any, size: number): GuiObject
		local thumb = UIKit.create("Frame", {
			Name = "Relic",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = colors.Track,
			Parent = parent,
		}, {
			UIKit.corner(10),
			UIKit.stroke(if slot.Id then relicColor(slot.Id, slot.Mutation) else colors.Trim, 2, if slot.Id then 0.1 else 0.6),
		})
		UIKit.create("TextLabel", {
			Name = "Number",
			Text = tostring(slot.Slot),
			Font = UIKit.Font,
			TextSize = 14,
			TextColor3 = colors.Text,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.fromOffset(24, 24),
			BackgroundColor3 = colors.Plum,
			ZIndex = 3,
			Parent = thumb,
		}, {
			UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
			UIKit.stroke(colors.Trim, 1.5, 0.2),
		})
		return thumb
	end

	local function ownedCard(slot: any)
		local frame = card(slot, CARD_HEIGHT)
		local slotNumber = slot.Slot
		local thumb = thumbnail(frame, slot, THUMB)
		UIKit.button({
			Name = "Swap",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Parent = thumb,
		}, function()
			onChoose(slotNumber)
		end)
		if slot.Id then
			RelicViewport.new(slot.Id, { ZIndex = 1 }, slot.Size).Parent = thumb
			-- Copies stacked on this pedestal (Dec 5 copy stacks): a gold "x2" / "x3" chip.
			if (slot.Stack or 1) > 1 then
				UIKit.create("TextLabel", {
					Name = "Stack",
					Text = `x{slot.Stack}`,
					Font = UIKit.Font,
					TextSize = 15,
					TextColor3 = colors.Panel,
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -4, 0, 4),
					Size = UDim2.fromOffset(30, 22),
					BackgroundColor3 = colors.Gold,
					ZIndex = 3,
					Parent = thumb,
				}, {
					UIKit.create("UICorner", { CornerRadius = UDim.new(0, 8) }),
				})
			end
		else
			UIKit.label({
				Text = "+",
				TextSize = 40,
				TextColor3 = colors.SubText,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.new(1, 0, 1, -16),
				Parent = thumb,
			})
		end
		local hint = UIKit.label({
			Name = "Hint",
			Text = if slot.Id then "SWAP" else "PLACE",
			TextSize = 17,
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0.3,
			BackgroundColor3 = colors.Panel,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -8, 0, 24),
			ZIndex = 2,
			Parent = thumb,
		})
		UIKit.corner(6).Parent = hint

		local lock = UIKit.button({
			Name = "Lock",
			Text = "",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 12 + THUMB - 4, 0.5, -THUMB / 2 + 6),
			Size = UDim2.fromOffset(40, 40),
			ZIndex = 4,
			Parent = frame,
		}, function()
			ShrineAction:FireServer("Lock", slotNumber, not slot.Locked)
		end)
		UIKit.skinButton(lock, if slot.Locked then "Gold" else "Dark")
		UIKit.corner(20).Parent = lock
		Icons.padlock(lock, 22, if slot.Locked then colors.Panel else colors.SubText, not slot.Locked)

		local infoWidth = UDim2.new(1, -(INFO_X + SIDE_WIDTH + 20), 0, 26)
		local nameLabel = UIKit.label({
			Name = "RelicName",
			Text = if slot.Id then Odds.displayName(slot.Id, slot.Mutation) else "Empty pedestal",
			TextSize = 20,
			TextScaled = true,
			TextColor3 = if slot.Id then relicColor(slot.Id, slot.Mutation) else colors.SubText,
			Position = UDim2.fromOffset(INFO_X, 12),
			Size = infoWidth,
			Parent = frame,
		})
		UIKit.create("UITextSizeConstraint", { MaxTextSize = 21, MinTextSize = 13, Parent = nameLabel })
		local incomeValue: TextLabel? = nil
		if slot.Id then
			local income, value = UIKit.coinValue(frame, 20, 19)
			income.Position = UDim2.fromOffset(INFO_X, 44)
			value.Text = Format.rate(slot.IncomePerSec)
			incomeValue = value
			-- Stacked copies earn together in that one rate (Dec 14 tester: "show their cumulative
			-- income/sec ... i didnt understand they were stacking").
			if (slot.Stack or 1) > 1 then
				local share = math.floor((Config.Economy.PedestalStackShare or 0) * 100 + 0.5)
				-- Its own line under the income, shrinking to the info column (Dec 15, Denis: beside the
				-- rate it ran under the MAX button).
				local note = UIKit.label({
					Name = "StackNote",
					Text = `{slot.Stack} stacked, +{share}% each`,
					TextScaled = true,
					TextColor3 = colors.Gold,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(INFO_X, 64),
					Size = UDim2.new(1, -(INFO_X + SIDE_WIDTH + 20), 0, 14),
					Parent = frame,
				})
				UIKit.create("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 9, Parent = note })
			end
		end
		local setLevel = levelBar(frame, slot.Level, slot.MaxLevel or Config.Economy.PedestalMaxLevel)
		local function updateCommon(newSlot: any)
			setLevel(newSlot.Level)
			if incomeValue then
				incomeValue.Text = Format.rate(newSlot.IncomePerSec)
			end
		end
		updaters[slotNumber] = updateCommon

		local function sideLabel(text: string, y: number, size: number, color: Color3): TextLabel
			return UIKit.label({
				Text = text,
				RichText = true,
				TextSize = size,
				TextColor3 = color,
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, y),
				Size = UDim2.fromOffset(SIDE_WIDTH, size + 4),
				Parent = frame,
			})
		end

		if slot.Golden then
			-- No upgrades: the Golden Pedestal follows the best pedestal's level, and adds its bonus.
			sideLabel(`x{Format.multiplier(slot.Multiplier)} income boost`, 14, 16, colors.Gold)
			local tag = UIKit.label({
				Text = `BEST LEVEL +{math.round((Config.Shop.GoldenIncomeFactor - 1) * 100)}%`,
				TextSize = 16,
				TextColor3 = colors.Panel,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0,
				BackgroundColor3 = colors.Gold,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, 44),
				Size = UDim2.fromOffset(SIDE_WIDTH, 36),
				Parent = frame,
			})
			UIKit.corner(8).Parent = tag
			return
		end

		if not slot.UpgradeCost then
			sideLabel(`x{Format.multiplier(slot.Multiplier)} income boost`, 14, 16, colors.Gold)
			-- At this Rebirth's cap (not the hard max): a Rebirth icon and how much the next one adds.
			local capped = (slot.MaxLevel or 0) < (slot.HardMaxLevel or 0)
			local maxed = UIKit.label({
				Text = if capped then `REBIRTH +{slot.CapPerRebirth or 0} LV` else "MAX LEVEL",
				TextSize = 17,
				TextColor3 = colors.Panel,
				TextXAlignment = Enum.TextXAlignment.Center,
				BackgroundTransparency = 0,
				BackgroundColor3 = colors.Gold,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, 44),
				Size = UDim2.fromOffset(SIDE_WIDTH, 36),
				Parent = frame,
			})
			UIKit.corner(8).Parent = maxed
			if capped then
				maxed.TextXAlignment = Enum.TextXAlignment.Right
				UIKit.create("UIPadding", { PaddingRight = UDim.new(0, 12) }).Parent = maxed
				local holder = UIKit.create("Frame", {
					Name = "RebirthIcon",
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 6, 0.5, 0),
					Size = UDim2.fromOffset(30, 30),
					Parent = maxed,
				})
				Icons.draw(holder, "Rebirth")
			end
			return
		end

		local jade = toHex(colors.Jade)
		local gold = toHex(colors.Gold)
		-- Boost % is not shown elsewhere on upgradeable rows; keep it next to the level arrow.
		local function arrowText(level: number): string
			local eco = Config.Economy
			local step = Economy.pedestalMultiplier(eco, level + 1) / Economy.pedestalMultiplier(eco, level)
			local pct = math.floor((step - 1) * 100 + 0.5)
			return `Lv {level} {ARROW} <font color="{jade}">{level + 1}</font>  <font color="{gold}">+{pct}%</font>`
		end
		local arrow = sideLabel(arrowText(slot.Level), 4, 18, colors.Text)

		local upgrade = UIKit.priceButton({
			Name = "Upgrade",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 44),
			Size = UDim2.fromOffset(SIDE_WIDTH - MAX_WIDTH - 6, 56),
			TextSize = 18,
			Parent = frame,
		}, "+1 Lv", slot.UpgradeCost, function()
			ShrineAction:FireServer("Upgrade", slotNumber, "One")
		end)
		local maxButton = UIKit.button({
			Name = "UpgradeMax",
			Text = "MAX",
			TextSize = 16,
			LineHeight = 0.9,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12 - (SIDE_WIDTH - MAX_WIDTH), 0, 44),
			Size = UDim2.fromOffset(MAX_WIDTH, 56),
			Parent = frame,
		}, function()
			ShrineAction:FireServer("Upgrade", slotNumber, "Max")
		end)
		local entry = {
			Button = upgrade,
			MaxButton = maxButton,
			Slot = slotNumber,
			Level = slot.Level,
			Cap = slot.MaxLevel,
			OneCost = slot.UpgradeCost,
		}
		table.insert(upgradeButtons, entry)
		updaters[slotNumber] = function(newSlot: any)
			updateCommon(newSlot)
			arrow.Text = arrowText(newSlot.Level)
			entry.Level = newSlot.Level
			entry.Cap = newSlot.MaxLevel
			entry.OneCost = newSlot.UpgradeCost
		end
	end

	-- The Golden Pedestal pass card (not owned): a 7th pedestal at the best pedestal's level.
	local function goldenCard(slot: any)
		local frame = card(slot, LOCKED_CARD_HEIGHT)
		UIKit.skinCard(frame, colors.Gold)
		local thumb = thumbnail(frame, slot, LOCKED_CARD_HEIGHT - 20)
		local icon = UIKit.create("Frame", {
			Name = "Icon",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.7, 0.7),
			Parent = thumb,
		})
		Icons.draw(icon, "Pedestals")
		local textWidth = UDim2.new(1, -(LOCKED_CARD_HEIGHT + 4 + SIDE_WIDTH + 20), 0, 24)
		UIKit.label({
			Text = "Golden Pedestal",
			TextSize = 20,
			TextColor3 = colors.Gold,
			Position = UDim2.fromOffset(LOCKED_CARD_HEIGHT + 4, 14),
			Size = textWidth,
			Parent = frame,
		})
		UIKit.label({
			Text = `Always at your best level, and its relic earns +{math.round((Config.Shop.GoldenIncomeFactor - 1) * 100)}%`,
			TextSize = 15,
			TextColor3 = colors.SubText,
			-- Two lines when it needs them (it was cut off at "best leve...").
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(LOCKED_CARD_HEIGHT + 4, 40),
			Size = UDim2.new(textWidth.X.Scale, textWidth.X.Offset, 0, 36),
			Parent = frame,
		})
		local id = tonumber(slot.PassId) or 0
		local buy = UIKit.button({
			Name = "Buy",
			Text = if id > 0 then "Get" else "Soon",
			FontFace = UIKit.TitleFont,
			TextSize = 18,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(SIDE_WIDTH, 38),
			Parent = frame,
		}, function()
			if id > 0 then
				PurchaseWindow.Pass(id)
			end
		end)
		UIKit.skinButton(buy, if id > 0 then "Gold" else "Dark")
		if id > 0 then
			task.spawn(function()
				local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, Enum.InfoType.GamePass)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" and buy.Parent then
					buy.Text = `R$ {info.PriceInRobux}`
				end
			end)
		else
			buy.TextColor3 = colors.SubText
		end
	end

	local function lockedCard(slot: any)
		if slot.Golden then
			goldenCard(slot)
			return
		end
		local frame = card(slot, LOCKED_CARD_HEIGHT)
		local thumb = thumbnail(frame, slot, LOCKED_CARD_HEIGHT - 20)
		Icons.padlock(thumb, 28, if slot.IsNext then colors.Gold else colors.SubText)
		local textWidth = UDim2.new(1, -(LOCKED_CARD_HEIGHT + 4 + SIDE_WIDTH + 20), 0, 24)
		UIKit.label({
			Text = `Pedestal {slot.Slot}`,
			TextSize = 20,
			TextColor3 = if slot.IsNext then colors.Text else colors.SubText,
			Position = UDim2.fromOffset(LOCKED_CARD_HEIGHT + 4, 14),
			Size = textWidth,
			Parent = frame,
		})
		local rebirths = player:GetAttribute("Rebirths") or 0
		local needs = slot.NeedsRebirths or 0
		local gated = slot.IsNext and rebirths < needs
		if gated then
			-- Rebirth icon + "Rebirth N" where the price button would be.
			local tag = UIKit.label({
				Text = `Rebirth {needs}`,
				TextSize = 18,
				TextColor3 = colors.Gold,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -12, 0.5, 0),
				Size = UDim2.fromOffset(SIDE_WIDTH, 38),
				Parent = frame,
			})
			local holder = UIKit.create("Frame", {
				Name = "RebirthIcon",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 24, 0.5, 0),
				Size = UDim2.fromOffset(34, 34),
				Parent = tag,
			})
			Icons.draw(holder, "Rebirth")
			UIKit.label({
				Text = `Unlocks at Rebirth {needs}`,
				TextSize = 15,
				TextColor3 = colors.SubText,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(LOCKED_CARD_HEIGHT + 4, 42),
				Size = textWidth,
				Parent = frame,
			})
		elseif not slot.IsNext then
			UIKit.label({
				Text = `Unlock pedestal {slot.Slot - 1} first`,
				TextSize = 15,
				TextColor3 = colors.SubText,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(LOCKED_CARD_HEIGHT + 4, 42),
				Size = textWidth,
				Parent = frame,
			})
		end
		if slot.IsNext and slot.Price and not gated then
			local buy = UIKit.priceButton({
				Name = "Unlock",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -12, 0.5, 0),
				Size = UDim2.fromOffset(SIDE_WIDTH, 38),
				TextSize = 18,
				Parent = frame,
			}, "Unlock", slot.Price, function()
				ShrineAction:FireServer("BuyPedestal")
			end)
			table.insert(costButtons, { Button = buy, Cost = slot.Price })
		end
	end

	-- What decides a card's layout; level, income and upgrade price are patched in place.
	local function shapeOf(state: Snapshot): string
		local parts = {}
		for _, slot in state.Slots do
			if slot.Owned then
				table.insert(
					parts,
					`O{slot.Slot}:{slot.Id}:{slot.Mutation}:{slot.Size}:{slot.Stack}:{slot.Locked}:{slot.UpgradeCost ~= nil}:{slot.MaxLevel}`
				)
			else
				local rebirths = player:GetAttribute("Rebirths") or 0
				table.insert(parts, `L{slot.Slot}:{slot.IsNext}:{slot.Price}:{rebirths >= (slot.NeedsRebirths or 0)}:{slot.PassId}`)
			end
		end
		return table.concat(parts, "|")
	end

	local function renderSlots()
		if snapshot then
			local shape = shapeOf(snapshot)
			if shape == lastShape then
				for _, slot in snapshot.Slots do
					local update = updaters[slot.Slot]
					if slot.Owned and update then
						update(slot)
					end
				end
				refreshAffordability()
				return
			end
			lastShape = shape
		else
			lastShape = ""
		end
		costButtons = {}
		upgradeButtons = {}
		updaters = {}
		rowsBySlot = {}
		-- A rebuild (a pedestal hit its level cap, Auto Equip swapped a relic) keeps the scroll
		-- where it was (Dec 11, Denis: upgrading the 4th pedestal jumped the list to the first).
		-- Set again a frame later: the automatic canvas size may only have grown back by then.
		local scrolledTo = slotsFrame.CanvasPosition
		task.defer(function()
			slotsFrame.CanvasPosition = scrolledTo
		end)
		task.delay(0, function()
			-- Only if it was clamped back to the top, so a scroll the player just made stays.
			if slotsFrame.CanvasPosition.Y < 1 and scrolledTo.Y >= 1 then
				slotsFrame.CanvasPosition = scrolledTo
			end
		end)
		for _, child in slotsFrame:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		if not snapshot then
			return
		end
		local bought = 0
		for _, slot in snapshot.Slots do
			if slot.Owned and not slot.Golden then
				bought = math.max(bought, slot.Slot)
			end
		end
		for _, slot in snapshot.Slots do
			slot.AfterSlot = bought
			if slot.Owned then
				ownedCard(slot)
			else
				lockedCard(slot)
			end
		end
		refreshAffordability()
	end

	-- Bought pedestals and new levels get the purchase celebration; locking gives a small bounce.
	local function celebrate()
		if not snapshot then
			return
		end
		for _, slot in snapshot.Slots do
			local before = lastSeen[slot.Slot]
			local row = rowsBySlot[slot.Slot]
			if before and row and panel.Visible then
				if (slot.Owned and not before.Owned) or (slot.Level or 0) > before.Level then
					Motion.purchased(row)
				elseif slot.Locked ~= before.Locked then
					Motion.punch(row, 0.6)
				end
			end
			lastSeen[slot.Slot] = { Owned = slot.Owned == true, Level = slot.Level or 0, Locked = slot.Locked == true }
		end
	end

	ShrineState.OnClientEvent:Connect(function(state: Snapshot)
		if type(state) ~= "table" or type(state.Slots) ~= "table" then
			return
		end
		snapshot = state
		renderSlots()
		celebrate()
	end)
	player:GetAttributeChangedSignal("CE"):Connect(function()
		refreshIncome()
		refreshAffordability()
	end)
	player:GetAttributeChangedSignal("IncomePerSec"):Connect(refreshIncome)
	refreshIncome()

	return {
		Toggle = function()
			UIKit.toggle(panel)
		end,
		Open = function()
			UIKit.show(panel)
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return ShrinePanel
