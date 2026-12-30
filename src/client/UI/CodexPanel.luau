-- Codex menu (GDD 7, 12.1). Bright restyle Dec 9 (Denis: "index ... very weak"; references: Heroes
-- RNG's Hero Index and Steal a Brainrot's Index). Three icon tabs on the top edge:
--   Relics: on the left a filter column: Normal / Huge / Titanic (one relic drawn at each size) and
--   the variants (the relic in the variant's colour, its multiplier on a pill), the filter's count and what it
--   means, the next Codex reward and a REWARDS button. On the right every relic as a hex tile
--   coloured by its rarity (by the mutation's colour on a mutation filter), grouped by rarity, with
--   its odds at your luck under it. Unknown relics are dark tiles with a black silhouette and a "?",
--   so you still see how rare each one is. Tapping a tile shows the relic over the filter column.
--   Goals (was Rewards, Dec 15): the Codex bonus stamps (green = earned, gold = claim it, grey =
--   locked) with Claim all, then a row per goal (KIND_HEADINGS note below). Zones: curse progress,
--   mastery, lore (ZonesPage).
--   Tapping a family stamp (Demonic, Spiritual...) that is not ready to claim opens the Relics page
--   showing only that family, still grouped by rarity with unknown relics hidden (Dec 10, Denis:
--   "let the player know which they are (but dont show them)"). The X by the rail title shows all.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Codex = require(ReplicatedStorage.Shared.Codex)
local CodexBook = require(ReplicatedStorage.Shared.CodexBook)
local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)
local Format = require(ReplicatedStorage.Shared.Format)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicIncome = require(ReplicatedStorage.Shared.RelicIncome)
local RollMath = require(ReplicatedStorage.Shared.RollMath)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local Banner = require(script.Parent.Banner)
local Icons = require(script.Parent.Icons)
local Motion = require(script.Parent.Motion)
local Odds = require(script.Parent.Odds)
local RelicViewport = require(script.Parent.RelicViewport)
local UIKit = require(script.Parent.UIKit)
local ZonesPage = require(script.Parent.ZonesPage)
local Sounds = require(script.Parent.Parent.Sounds)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetCodex = Remotes:WaitForChild("GetCodex") :: RemoteFunction
local ClaimCodex = Remotes:WaitForChild("ClaimCodex") :: RemoteFunction

local CodexPanel = {}

-- Dec 15 (Denis: "i dont rly like this screen family sets ... only 2 for full collection, only 2
-- for rarities, then there's also titles that no one even reads"): the Rewards tab became Goals.
-- On top the Codex bonus ladder (luck and income stamps, claimed as before); under it one row per
-- collection goal track (Config.CollectionGoals, the HUD's goals in full) and the Codex's title
-- ladders (full collection, rare mutations, families) as rows of the same kind. Each row shows its
-- steps, the current goal and bar, the next reward and the track's end reward; the separate
-- titles list is gone (a title shows as the reward that earns it).
local KIND_HEADINGS = {
	Essential = "Codex bonus milestones",
}
-- Goal rows: the hex width, a finished row's (deep green, not bright) background, mutated pink.
local GOAL_HEX = 70
local FINISHED_ROW = Color3.fromRGB(46, 84, 72)
local MUTATED_COLOR = Color3.fromRGB(236, 120, 255)
local REFRESH_SECONDS = 1
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- Relic tiles: hexagon width, its height, and the cell (room for the odds under the tile).
-- Relic tiles fill the grid's width: as many columns of at least TILE_MIN as fit, up to TILE_MAX
-- each (Dec 9, Denis: the relics should look bigger).
local TILE = 112
local TILE_MIN = 108
local TILE_MAX = 132
local GRID_GAP = 6
-- Variant filters: the hex, and how much bigger the selected one is.
local VARIANT_HEX = 54
local VARIANT_HEX_ON = 64
local SIZE_HEX = 66
local SIZE_HEX_ON = 84
-- How much of the tile the relic fills per size filter (Huge / Titanic read bigger).
local RENDER_FILL = { Normal = 1, Huge = 1.1, Titanic = 1.2 }
local RAIL_WIDTH = 256

local SIZE_IDS = { "Normal", "Huge", "Titanic" }
local SIZE_COLORS = {
	Normal = Color3.fromRGB(150, 158, 178),
	Huge = Color3.fromRGB(64, 156, 255),
	Titanic = Color3.fromRGB(255, 172, 36),
}

local STAMP = 80
-- Family stamps and the family-set rewards show the family's own icon.
local FAMILY_ICONS = {
	Demonic = "FamilyDemonic",
	Spiritual = "FamilySpiritual",
	Arcane = "FamilyArcane",
	Astral = "FamilyAstral",
}
local DONE_COLOR = Color3.fromRGB(88, 204, 64)

-- The picture on a reward stamp: what the milestone gives.
local function rewardIcon(milestone: Codex.Milestone): string
	local family = milestone.Family and FAMILY_ICONS[milestone.Family]
	if family then
		return family
	elseif milestone.Kind == "Collection" then
		return "Codex"
	elseif milestone.Kind == "MutatedTier" then
		return "AuraPurple"
	elseif milestone.Luck > 0 then
		return "Luck"
	elseif milestone.Income > 0 then
		return "CursedEnergy"
	elseif milestone.Title then
		return "Favorite"
	end
	return "Codex"
end

-- Short reward-track titles ("28 relics", "9 Demonic") instead of full goal sentences.
local function shortGoal(milestone: Codex.Milestone): string
	if milestone.Kind == "Essential" or milestone.Kind == "Collection" then
		return `{milestone.Need} relics`
	elseif milestone.Kind == "Frequency" or milestone.Kind == "SetComplete" then
		return `{milestone.Need} {milestone.Family}`
	elseif milestone.Kind == "MutatedTier" then
		return `mutated {milestone.Tier}`
	end
	return Codex.goalText(CodexBook, milestone)
end

-- Running world events (Star Fall) multiply everyone's mutation chance, as RollService.BuildContext
-- does on the server. Returns the factor and the name of the event giving it.
local function eventMutationFactor(): (number, string?)
	local factor, name = 1, nil
	local now = workspace:GetServerTimeNow()
	for _, event in Config.ZoneEvents.Events do
		local ends = workspace:GetAttribute(`ZoneEventEnds_{event.Id}`)
		if type(ends) == "number" and ends > now and (event.Mutation or 1) ~= 1 then
			factor *= event.Mutation
			name = event.Name
		end
	end
	return factor, name
end

-- Exclusive variant -> the relics that come in it (the Starter Pack's and the login calendar's).
local EXCLUSIVE_RELICS: { [string]: { [string]: boolean } } = {}
for _, gift in { Config.Shop.Starter.Relic, Config.LoginRelic } do
	if gift and gift.Mutation then
		EXCLUSIVE_RELICS[gift.Mutation] = EXCLUSIVE_RELICS[gift.Mutation] or {}
		EXCLUSIVE_RELICS[gift.Mutation][gift.Id] = true
	end
end

-- Every mutation the Codex lists: the rolled ones, then the exclusive ones.
local function allMutations(): { any }
	local list = table.clone(MutationConfig.Mutations)
	for _, mutation in MutationConfig.Exclusive do
		-- (The Starter Pack's old variant is nobody's to get any more: no page.)
		if EXCLUSIVE_RELICS[mutation.Id] then
			table.insert(list, mutation)
		end
	end
	return list
end

local function multiplierText(value: number): string
	return `x{string.format("%g", value)}`
end

local function tierIndex(tierId: string): number
	for index, tier in RarityConfig.Tiers do
		if tier.Id == tierId then
			return index
		end
	end
	return 0
end

function CodexPanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> (), OpenGoals: (string?) -> () }
	local player = Players.LocalPlayer
	local bright = UIKit.Bright
	local mutations = allMutations()

	local relicsPage: Frame, rewardsPage: ScrollingFrame, zonesPage: ScrollingFrame
	local refreshGoals: (() -> ())? = nil
	local function showPage(id: string)
		relicsPage.Visible = id == "Relics"
		rewardsPage.Visible = id == "Goals"
		zonesPage.Visible = id == "Zones"
		if id == "Zones" then
			ZonesPage.render(zonesPage)
		end
		-- Goal statuses arrive on their own remote, also while another tab shows: redraw on entry,
		-- from a tab click too (GPT rev22: only openTab did it).
		if id == "Goals" and refreshGoals then
			refreshGoals()
		end
	end
	local panel, content, restyleTabs, tabButtons = UIKit.window(screen, "CodexMenu", "Codex", Vector2.new(940, 580), {
		{ Id = "Relics", Text = "Relics", Icon = "Codex" },
		{ Id = "Goals", Text = "Goals", Icon = "Target" },
		{ Id = "Zones", Text = "Zones", Icon = "Journal" },
	}, showPage)
	local function openTab(id: string)
		if restyleTabs then
			restyleTabs(id)
		end
		showPage(id)
	end

	relicsPage = UIKit.create("Frame", { Name = "RelicsPage", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = content })
	rewardsPage = UIKit.brightScroll(content, 10)
	rewardsPage.Name = "RewardsPage"
	rewardsPage.Visible = false
	zonesPage = UIKit.brightScroll(content, 10)
	zonesPage.Name = "ZonesPage"
	zonesPage.Visible = false
	for _, page in { rewardsPage, zonesPage } do
		-- Left padding: the cards' ink borders sit outside them and were clipped at the edge.
		UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 12), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8), Parent = page })
	end

	-- Claim count on the Goals tab (Dec 8, Denis) and on the GOALS button.
	local tabBadge = UIKit.countBadge(tabButtons.Goals :: GuiObject, 26)
	local railBadge: Frame? = nil
	local function refreshBadges()
		local count = player:GetAttribute("CodexClaimable") or 0
		UIKit.setBadge(tabBadge, count)
		if railBadge then
			UIKit.setBadge(railBadge, count)
		end
	end
	player:GetAttributeChangedSignal("CodexClaimable"):Connect(refreshBadges)

	-- ---------------------------------------------------------------- Relics page
	local renders = RelicViewport.cache(#CodexBook.AllIds + 24)
	local tileSize = TILE
	-- Dec 11 (Denis: "normal/huge/titanic as toggles and mutations to follow them"): one size is
	-- always picked and a variant can be added on top (Huge + Corrupted). An exclusive variant
	-- (Moonlit, Sunlit) has its own page and takes the size back to Normal.
	local sizeFilter: string, mutationFilter: string? = "Normal", nil
	-- The picked size unless it is Normal, the picked variant, and an exclusive variant's config.
	local function pickedSize(): string?
		return if sizeFilter ~= "Normal" then sizeFilter else nil
	end
	local function pickedExclusive(): any
		return if mutationFilter and MutationConfig.isExclusive(mutationFilter) then MutationConfig.ById[mutationFilter] else nil
	end
	-- Only this family's relics in the grid (nil = all).
	local familyFilter: string? = nil
	local lastState: Codex.State = { Discovered = {}, Mutations = {} }
	local lastSizes: { [string]: { [string]: number } } = {}
	local lastExclusive: { [string]: { [string]: number } } = {}
	-- [relicId][size][mutation]: variants found at each size (CodexService.MarkVariant).
	local lastVariants: { [string]: { [string]: { [string]: number } } } = {}
	local lastClaimed: { [string]: any } = {}
	local selectedRelic: string? = nil

	local rail = UIKit.brightScroll(relicsPage, 8)
	rail.Name = "FilterRail"
	rail.Size = UDim2.new(0, RAIL_WIDTH, 1, 0)
	rail.ScrollBarThickness = 4
	UIKit.create("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8), Parent = rail })
	local railLayout = rail:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	railLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	UIKit.create("Frame", {
		Name = "Divider",
		BackgroundColor3 = bright.InsetEdge,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(RAIL_WIDTH + 6, 8),
		Size = UDim2.new(0, 3, 1, -16),
		Parent = relicsPage,
	}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })

	local grid = UIKit.brightScroll(relicsPage, 6)
	grid.Name = "RelicGrid"
	grid.Position = UDim2.fromOffset(RAIL_WIDTH + 18, 0)
	grid.Size = UDim2.new(1, -(RAIL_WIDTH + 18), 1, 0)
	UIKit.create("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8), Parent = grid })

	-- Rail header: "<Filter> Codex" and [found/total].
	local header = UIKit.create("Frame", { Name = "Header", LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 66), Parent = rail })
	local filterTitle = UIKit.inkLabel({
		Name = "FilterTitle",
		Text = "Normal Codex",
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 32),
		Parent = header,
	}, 3)
	local filterCount = UIKit.inkLabel({
		Name = "FilterCount",
		Text = "[0/0]",
		TextSize = 30,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 0, 36),
		Parent = header,
	}, 3.5)
	local clearFamily: () -> ()
	local familyClose = UIKit.chunkyButton({
		Name = "ShowAll",
		Text = "X",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -2, 0, 0),
		Size = UDim2.fromOffset(32, 32),
		Corner = 10,
		Parent = header,
	}, "Gray", function()
		clearFamily()
	end)
	familyClose.Visible = false
	local filterBlurb = UIKit.bodyLabel({
		Name = "FilterBlurb",
		LayoutOrder = 2,
		Text = "",
		RichText = true,
		TextSize = 15,
		TextColor3 = bright.Text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -4, 0, 40),
		Parent = rail,
	})

	-- Size filters: one relic drawn at each size on a hex in the size's colour.
	local sizeRow = UIKit.create("Frame", { Name = "Sizes", LayoutOrder = 3, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 96), Parent = rail }, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
	})
	local sizeButtons: { [string]: ImageButton } = {}
	local mutationButtons: { [string]: ImageButton } = {}
	-- Gold/coloured glow behind the selected filter and the lock on variants not unlocked yet.
	local filterGlows: { [ImageButton]: ImageLabel } = {}
	local mutationLocks: { [string]: GuiObject } = {}
	local selectedFilter = ""

	-- A filter hex tilts and glows a little under the mouse; the selected one keeps its glow.
	local function filterHex(cell: Frame, size: number, top: number, color: Color3, onClick: () -> ()): ImageButton
		local glow = UIKit.create("ImageLabel", {
			Name = "Glow",
			Image = UIKit.Images.HexGlow,
			BackgroundTransparency = 1,
			ImageColor3 = color:Lerp(WHITE, 0.25),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, top),
			Size = UDim2.fromOffset(SIZE_HEX_ON * 1.5, SIZE_HEX_ON * 1.5),
			Visible = false,
			Parent = cell,
		})
		local hex = UIKit.hexTile({
			Size = UDim2.fromOffset(size, math.round(size * UIKit.HEX_RATIO)),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, top),
			ZIndex = 2,
			Parent = cell,
		}, color, onClick) :: ImageButton
		filterGlows[hex] = glow
		local tilt = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		hex.MouseEnter:Connect(function()
			TweenService:Create(hex, tilt, { Rotation = -6 }):Play()
		end)
		hex.MouseLeave:Connect(function()
			TweenService:Create(hex, tilt, { Rotation = 0 }):Play()
		end)
		return hex
	end
	local renderGrid: () -> ()
	local refreshRail: () -> ()

	local function applyFilter(size: string, mutation: string?)
		if size == sizeFilter and mutation == mutationFilter then
			return
		end
		sizeFilter, mutationFilter = size, mutation
		selectedRelic = nil
		refreshRail()
		renderGrid()
	end
	-- A size keeps the picked variant (an exclusive one has no sizes, so it is dropped).
	local function pickSize(size: string)
		applyFilter(size, if pickedExclusive() then nil else mutationFilter)
	end
	-- A variant toggles on top of the size; tapping it again goes back to the size alone.
	local function toggleMutation(mutationId: string)
		if mutationFilter == mutationId then
			applyFilter(sizeFilter, nil)
		elseif MutationConfig.isExclusive(mutationId) then
			applyFilter("Normal", mutationId)
		else
			applyFilter(sizeFilter, mutationId)
		end
	end

	for index, sizeId in SIZE_IDS do
		local cell = UIKit.create("Frame", { Name = sizeId, LayoutOrder = index, BackgroundTransparency = 1, Size = UDim2.fromOffset(80, 96), Parent = sizeRow })
		local hex = filterHex(cell, SIZE_HEX, 38, SIZE_COLORS[sizeId], function()
			pickSize(sizeId)
		end)
		UIKit.inkLabel({
			Name = "Label",
			Text = sizeId,
			ZIndex = 3,
			TextSize = 17,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, 6, 0, 20),
			Parent = cell,
		}, 2.5)
		sizeButtons[sizeId] = hex
	end

	-- Mutation filters: a hex in the mutation's colour with its income multiplier.
	-- Variant filters: the relic drawn in the variant's colour on its hex, the income multiplier on a
	-- chunky pill across the bottom, the name under it (Dec 9, Denis: the plain hexes with "x2"
	-- weren't satisfying).
	local mutationGrid = UIKit.create("Frame", { Name = "Mutations", LayoutOrder = 4, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = rail }, {
		UIKit.create("UIGridLayout", {
			-- Four to a row so the column fits without scrolling on most screens (86 tall: at 90
			-- the REWARDS button's bottom edge was cut off, Dec 9 audit).
			CellSize = UDim2.fromOffset(60, 86),
			CellPadding = UDim2.fromOffset(1, 2),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local mutationLabels: { TextLabel } = {}
	for index, mutation in mutations do
		local color = Color3.fromHex(mutation.Color)
		local cell = UIKit.create("Frame", { Name = mutation.Id, LayoutOrder = index, BackgroundTransparency = 1, Parent = mutationGrid })
		local hex = filterHex(cell, VARIANT_HEX, 31, color, function()
			toggleMutation(mutation.Id)
		end)
		local pill = UIKit.create("Frame", {
			Name = "Multiplier",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 57),
			Size = UDim2.fromOffset(46, 22),
			ZIndex = 4,
			Parent = cell,
		}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		UIKit.skinChunky(pill, color)
		UIKit.inkLabel({
			Text = if mutation.MatchBest then "BEST" else multiplierText(mutation.IncomeMultiplier),
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 5,
			Parent = pill,
		}, 2)
		local lock = Icons.image(hex, "Lock", 24)
		if lock then
			lock.AnchorPoint = Vector2.new(0.5, 0.5)
			lock.Position = UDim2.fromScale(0.5, 0.45)
			lock.ZIndex = 4
			lock.Visible = false
			mutationLocks[mutation.Id] = lock
		end
		table.insert(
			mutationLabels,
			UIKit.inkLabel({
				Name = "Label",
				Text = mutation.Name,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 1),
				-- Inset so neighbours never touch ("Corrupted" ran into "Bloodmoon").
				Size = UDim2.new(1, -6, 0, 16),
				Parent = cell,
			}, 2)
		)
		mutationButtons[mutation.Id] = hex
	end
	-- One size for every name: the biggest at which the longest still fits its cell (Dec 9 with
	-- GPT 6.2: auto-sizing made "Bloodmoon" smaller than the rest).
	local labelWidth = 60 - 6 - 4
	local shared = 9
	for size = 13, 9, -1 do
		local fits = true
		for _, label in mutationLabels do
			if TextService:GetTextSize(label.Text, size, label.Font, Vector2.new(1000, 100)).X > labelWidth then
				fits = false
				break
			end
		end
		if fits then
			shared = size
			break
		end
	end
	-- The shared size is a ceiling: every name that fits renders at exactly that size, and one that
	-- does not (a larger Roblox text setting, a future long name) shrinks instead of clipping.
	for _, label in mutationLabels do
		label.TextSize = shared
		label.TextScaled = true
		UIKit.create("UITextSizeConstraint", { MaxTextSize = shared, Parent = label })
	end

	-- Next Codex reward and the REWARDS button.
	local nextBlock = UIKit.create("Frame", { Name = "NextReward", LayoutOrder = 5, BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 46), Parent = rail })
	local nextLabel = UIKit.bodyLabel({
		Name = "NextText",
		Text = "",
		TextSize = 14,
		TextColor3 = bright.Text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 32),
		Parent = nextBlock,
	})
	local _, nextFill = UIKit.brightBar({
		Position = UDim2.fromOffset(4, 32),
		Size = UDim2.new(1, -8, 0, 12),
		Parent = nextBlock,
	}, 0)
	local rewardsButton = UIKit.chunkyButton({
		Name = "RewardsButton",
		Text = "GOALS",
		TextSize = 24,
		LayoutOrder = 6,
		Size = UDim2.new(1, -16, 0, 50),
		Parent = rail,
	}, "Green", function()
		openTab("Goals")
	end)
	railBadge = UIKit.countBadge(rewardsButton, 26)
	refreshBadges()

	-- Relic details over the rail (tap a tile; tap it again or the X to close).
	local detail = UIKit.create("Frame", {
		Name = "Detail",
		BackgroundColor3 = bright.Inset,
		Size = UDim2.new(0, RAIL_WIDTH - 8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		Visible = false,
		ZIndex = 5,
		Parent = relicsPage,
	}, { UIKit.corner(16), UIKit.padding(10) })
	UIKit.ink(detail, 3, true)
	local detailHex = UIKit.hexTile({
		Size = UDim2.fromOffset(150, math.round(150 * UIKit.HEX_RATIO)),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		ZIndex = 6,
		Parent = detail,
	}, WHITE)
	local detailName = UIKit.inkLabel({
		Name = "RelicName",
		Text = "",
		TextSize = 22,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 138),
		Size = UDim2.new(1, 0, 0, 50),
		ZIndex = 6,
		Parent = detail,
	}, 3)
	UIKit.create("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = 16, Parent = detailName })
	local detailTier = UIKit.inkLabel({
		Name = "Tier",
		Text = "",
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(0, 188),
		Size = UDim2.new(1, 0, 0, 26),
		ZIndex = 6,
		Parent = detail,
	}, 2.5)
	local detailInfo = UIKit.bodyLabel({
		Name = "Info",
		Text = "",
		RichText = true,
		TextSize = 18,
		LineHeight = 1.15,
		TextColor3 = bright.Text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(4, 222),
		Size = UDim2.new(1, -8, 1, -222),
		ZIndex = 6,
		Parent = detail,
	})
	-- Short screens: a smaller hex so the text keeps room.
	UIKit.watchCompact(function(compact: boolean)
		local hexSize = if compact then 112 else 184
		local hexHeight = math.round(hexSize * UIKit.HEX_RATIO)
		detailHex.Size = UDim2.fromOffset(hexSize, hexHeight)
		local top = hexHeight + 8
		detailName.Position = UDim2.fromOffset(0, top)
		detailTier.Position = UDim2.fromOffset(0, top + 50)
		detailInfo.Position = UDim2.fromOffset(4, top + 84)
		detailInfo.Size = UDim2.new(1, -8, 1, -(top + 84))
		detailInfo.TextSize = if compact then 15 else 18
	end)

	local function closeDetail()
		selectedRelic = nil
		detail.Visible = false
		rail.Visible = true
	end
	UIKit.chunkyButton({
		Name = "CloseDetail",
		Text = "X",
		TextSize = 20,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 4, 0, -4),
		Size = UDim2.fromOffset(34, 34),
		Corner = 10,
		Parent = detail,
	}, "Gray", closeDetail)
	local detailRender: ViewportFrame? = nil

	local function known(relicId: string): boolean
		if pickedExclusive() then
			local seen = lastExclusive[relicId]
			return seen ~= nil and seen[mutationFilter :: string] ~= nil
		elseif mutationFilter then
			local bySize = lastVariants[relicId]
			local seen = bySize and bySize[sizeFilter]
			return seen ~= nil and seen[mutationFilter] ~= nil
		elseif sizeFilter == "Normal" then
			return lastState.Discovered[relicId] ~= nil
		end
		local seen = lastSizes[relicId]
		return seen ~= nil and seen[sizeFilter] ~= nil
	end

	-- The relics the grid goes through: the Codex's, or an exclusive variant's own (which can be a relic
	-- that never rolls, so it isn't one of the Codex's).
	local function listedIds(): { string }
		local relics = if pickedExclusive() then EXCLUSIVE_RELICS[mutationFilter :: string] else nil
		if not relics then
			return CodexBook.AllIds
		end
		local ids = {}
		for id in relics do
			table.insert(ids, id)
		end
		return ids
	end

	local function inFamily(relicId: string): boolean
		-- An exclusive variant's page lists only the relics that come in it (Dec 11, Denis: "why
		-- do we have moonlit and sunlit if we can only get one item from it").
		if pickedExclusive() then
			local relics = EXCLUSIVE_RELICS[mutationFilter :: string]
			if not (relics and relics[relicId]) then
				return false
			end
		end
		local relic = RelicConfig.ById[relicId]
		-- A size its tier never rolls (Commons are never Titanic) is left off that size's page
		-- instead of a row of "never" tiles (Dec 12, Denis).
		local sizeId = pickedSize()
		if sizeId and relic and SizeConfig.enabled() then
			local row = SizeConfig.ChanceByTier[relic.Tier]
			if not (row and ((row :: any)[sizeId] or 0) > 0) then
				return false
			end
		end
		if familyFilter == nil then
			return true
		end
		return relic ~= nil and relic.Family == familyFilter
	end

	-- Found and total of the relics the grid shows.
	local function foundCount(): (number, number)
		local found, total = 0, 0
		for _, relicId in listedIds() do
			if inFamily(relicId) then
				total += 1
				if known(relicId) then
					found += 1
				end
			end
		end
		return found, total
	end

	local function sizeLine(sizeId: string): string
		local early, late = SizeConfig.EarlyIncomeMult[sizeId], SizeConfig.IncomeMult[sizeId]
		return `{sizeId} relics earn <b>x{early}</b> CE up to Epic and <b>x{late}</b> from Legendary.`
	end

	local function mutationLine(mutation: any): string
		local multiplier = if mutation.MatchBest
			then "Always earns as much as <b>your best relic</b>"
			else `Earns <b>{multiplierText(mutation.IncomeMultiplier)}</b> CE`
		if mutation.Exclusive then
			return `{multiplier}. {mutation.Exclusive} only.`
		end
		local rank = player:GetAttribute("MutationRank")
		if (if type(rank) == "number" then rank else 0) < mutation.UnlockRank then
			return `{multiplier}. Unlocks at Mutations {mutation.UnlockRank} (Upgrades).`
		end
		local ctx = Odds.current()
		local eventFactor, eventName = eventMutationFactor()
		if eventFactor ~= 1 then
			ctx.MutationChance = math.min(1, ctx.MutationChance * eventFactor)
		end
		local odds = RollMath.mutationProbabilities(ctx)
		local during = if eventName then ` ({eventName} x{eventFactor} now)` else ""
		return `{multiplier}. <b>{Format.odds(odds[mutation.Id] or 0)}</b> finds{during}, more on rare relics.`
	end

	local function filterColor(): Color3
		if mutationFilter then
			local mutation = MutationConfig.ById[mutationFilter]
			return if mutation then Color3.fromHex(mutation.Color) else WHITE
		end
		return if sizeFilter == "Normal" then Color3.fromRGB(255, 214, 90) else SIZE_COLORS[sizeFilter]
	end

	-- "Huge Corrupted relics earn x31 CE up to Epic and x12 from Legendary." (size and variant
	-- bonuses combine as Economy.variantMultiplier does).
	local function comboLine(sizeId: string, mutation: any): string
		local function both(sizeMult: number): string
			local value = Economy.variantMultiplier(sizeMult, mutation.IncomeMultiplier)
			return multiplierText(math.floor(value * 10 + 0.5) / 10)
		end
		local early, late = SizeConfig.EarlyIncomeMult[sizeId], SizeConfig.IncomeMult[sizeId]
		return `{sizeId} {mutation.Name} relics earn <b>{both(early)}</b> CE up to Epic and <b>{both(late)}</b> from Legendary.`
	end

	local function nextMilestone(): Codex.Milestone?
		for _, milestone in CodexBook.Milestones do
			if milestone.Kind == "Essential" and lastClaimed[milestone.Id] == nil and milestone.Need > 0 then
				return milestone
			end
		end
		return nil
	end

	function refreshRail()
		local picked = if mutationFilter then MutationConfig.ById[mutationFilter] else nil
		local pickedSizeId = pickedSize()
		local plain = pickedSizeId == nil and picked == nil
		local name = if picked
			then (if pickedSizeId then `{pickedSizeId} {picked.Name}` else picked.Name)
			else sizeFilter
		local found, total = foundCount()
		filterTitle.Text = if familyFilter then (if plain then familyFilter else `{familyFilter} {name}`) else `{name} Codex`
		-- Long pairs ("Titanic Bloodmoon Codex") shrink to fit the rail.
		filterTitle.TextScaled = #filterTitle.Text > 16
		filterCount.Text = `[{found}/{total}]`
		filterCount.TextColor3 = filterColor()
		familyClose.Visible = familyFilter ~= nil
		if familyFilter and plain then
			filterBlurb.Text = `The <b>{familyFilter}</b> family by rarity. Unknown ones stay hidden until you find them.`
		elseif picked and pickedSizeId then
			filterBlurb.Text = comboLine(pickedSizeId, picked)
		elseif picked then
			filterBlurb.Text = mutationLine(picked)
		elseif sizeFilter == "Normal" then
			local luck, income = Codex.bonuses(CodexBook, lastClaimed)
			filterBlurb.Text = `Codex bonus <b>+{math.round(luck * 100)}% Luck</b>, <b>+{math.round(income * 100)}% CE</b>. Tap a relic to see it.`
		else
			filterBlurb.Text = sizeLine(sizeFilter)
		end
		-- The selected filter grows; locked mutations are greyed.
		local rank = player:GetAttribute("MutationRank")
		local resonance = if type(rank) == "number" then rank else 0
		local key = `{sizeFilter}|{mutationFilter or ""}`
		local changed = key ~= selectedFilter
		selectedFilter = key
		local grow = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local function markFilter(hex: ImageButton, on: boolean, width: number)
			local size = UDim2.fromOffset(width, math.round(width * UIKit.HEX_RATIO))
			if changed then
				TweenService:Create(hex, grow, { Size = size }):Play()
			else
				hex.Size = size
			end
			local glow = filterGlows[hex]
			if glow then
				if on and not glow.Visible and changed then
					Motion.pop(glow, 0, 0.6)
				end
				glow.Visible = on
			end
		end
		for sizeId, hex in sizeButtons do
			local on = sizeFilter == sizeId
			markFilter(hex, on, if on then SIZE_HEX_ON else SIZE_HEX)
		end
		for mutationId, hex in mutationButtons do
			local mutation = MutationConfig.ById[mutationId]
			local on = mutationFilter == mutationId
			local unlocked = mutation ~= nil and (mutation.Exclusive ~= nil or resonance >= mutation.UnlockRank)
			markFilter(hex, on, if on then VARIANT_HEX_ON else VARIANT_HEX)
			hex:SetAttribute("Unlocked", unlocked)
			if mutation then
				local color = Color3.fromHex(mutation.Color)
				hex.ImageColor3 = if unlocked then color else color:Lerp(bright.Gray, 0.75)
			end
			local lock = mutationLocks[mutationId]
			if lock then
				lock.Visible = not unlocked
			end
		end
		local nextOne = nextMilestone()
		if nextOne then
			local have = Codex.progress(nextOne, lastState)
			nextLabel.Text = `Next at {shortGoal(nextOne)}: {Codex.rewardText(nextOne)}`
			nextFill.Size = UDim2.fromScale(math.clamp(have / math.max(nextOne.Need, 1), 0, 1), 1)
		else
			nextLabel.Text = "All relic milestones earned!"
			nextFill.Size = UDim2.fromScale(1, 1)
		end
	end

	-- One relic drawn at each size on the size filters: the rarest relic found, else the first.
	local function refreshSizeRenders()
		local show = CodexBook.AllIds[1]
		local best = 0
		for _, relicId in CodexBook.AllIds do
			local relic = RelicConfig.ById[relicId]
			local index = if relic then tierIndex(relic.Tier) else 0
			if lastState.Discovered[relicId] and index >= best then
				show, best = relicId, index
			end
		end
		for sizeId, hex in sizeButtons do
			local render = renders.Get(`size|{show}|{sizeId}`, show, if sizeId == "Normal" then nil else sizeId)
			RelicViewport.refit(render, RENDER_FILL[sizeId])
			render.AnchorPoint = Vector2.new(0.5, 0.5)
			render.Position = UDim2.fromScale(0.5, 0.5)
			render.Size = UDim2.fromScale(0.96, 1.08)
			render.ImageColor3 = if lastState.Discovered[show] then WHITE else BLACK
			render.Parent = hex
		end
		-- The same relic on each variant filter, washed in the variant's colour (dark if locked).
		for mutationId, hex in mutationButtons do
			local mutation = MutationConfig.ById[mutationId]
			local render = renders.Get(`variant|{show}|{mutationId}`, show, nil)
			RelicViewport.refit(render, RENDER_FILL.Normal)
			render.AnchorPoint = Vector2.new(0.5, 0.5)
			render.Position = UDim2.fromScale(0.5, 0.46)
			render.Size = UDim2.fromScale(0.92, 0.98)
			local unlocked = hex:GetAttribute("Unlocked") ~= false
			render.ImageColor3 = if not lastState.Discovered[show] or not unlocked
				then Color3.fromRGB(70, 64, 84)
				elseif mutation then WHITE:Lerp(Color3.fromHex(mutation.Color), 0.35)
				else WHITE
			render.ZIndex = 3
			render.Parent = hex
		end
	end

	-- The picked variant when it is a rolled one (not Moonlit / Sunlit), else nil.
	local function rolledVariant(): any
		return if mutationFilter and not pickedExclusive() then MutationConfig.ById[mutationFilter] else nil
	end

	-- A rolled variant the player's Mutation Resonance has not unlocked yet.
	local function variantLocked(mutation: any): boolean
		local rank = player:GetAttribute("MutationRank")
		return (if type(rank) == "number" then rank else 0) < mutation.UnlockRank
	end

	-- Odds under a tile: the relic's own odds, times the picked variant's chance for its rarity
	-- (with running events, as the server rolls it), times the picked size's chance (its tier's
	-- size chance times the player's Attunement upgrade). Dec 11: Huge Golden shows Huge Golden odds.
	local function tileOdds(relicId: string): number
		local variant = rolledVariant()
		local probability
		if variant then
			local ctx = Odds.current()
			local eventFactor = eventMutationFactor()
			if eventFactor ~= 1 then
				ctx.MutationChance = math.min(1, ctx.MutationChance * eventFactor)
			end
			probability = RollMath.comboProbability(ctx, relicId, variant.Id)
		else
			probability = Odds.item(relicId)
		end
		local sizeId = pickedSize()
		if not sizeId then
			return probability
		end
		local relic = RelicConfig.ById[relicId]
		local row = if relic and SizeConfig.enabled() then SizeConfig.ChanceByTier[relic.Tier] else nil
		local chance = if row then (row :: any)[sizeId] or 0 else 0
		local attribute = player:GetAttribute(`Skill_{sizeId}Attunement`)
		local rank = if type(attribute) == "number" then attribute else 0
		local mult = if sizeId == "Huge" then SkillConfig.hugeChanceMult(rank) else SkillConfig.titanicChanceMult(rank)
		return probability * chance * mult
	end

	local function showDetail(relicId: string, keep: boolean?)
		if not keep and selectedRelic == relicId and detail.Visible then
			closeDetail()
			return
		end
		selectedRelic = relicId
		local relic = RelicConfig.ById[relicId]
		local exclusive = pickedExclusive()
		local isKnown = if RelicConfig.isExclusive(relicId) then known(relicId) else lastState.Discovered[relicId] ~= nil
		-- On a size or mutation filter the relic can be known but not yet found in that form.
		local formKnown = known(relicId)
		local tierColor = UIKit.tierColor(relic.Tier)
		local tier = RarityConfig.Get(relic.Tier)
		detailHex.ImageColor3 = if isKnown then tierColor else bright.Unknown
		if detailRender then
			detailRender.Parent = nil
		end
		local sizeId = pickedSize()
		local render = renders.Get(`detail|{relicId}|{sizeId or ""}`, relicId, sizeId)
		RelicViewport.refit(render, RENDER_FILL[sizeId or "Normal"])
		render.AnchorPoint = Vector2.new(0.5, 0.5)
		render.Position = UDim2.fromScale(0.5, 0.5)
		render.Size = UDim2.fromScale(0.94, 1.04)
		render.ImageColor3 = if formKnown then WHITE else BLACK
		render.ZIndex = 7
		render.Parent = detailHex
		detailRender = render
		detailName.Text = if isKnown then relic.Name else "???"
		detailTier.Text = if RelicConfig.isExclusive(relicId) then "Exclusive" elseif tier then tier.Name else relic.Tier
		detailTier.TextColor3 = tierColor
		-- An exclusive variant: where it comes from instead of odds.
		local lines = {
			if exclusive
				then `Only from the <b>{exclusive.Exclusive}</b>`
				else `<b>{Format.odds(Odds.item(relicId))}</b> at your luck`,
		}
		local variant = rolledVariant()
		if variant and variantLocked(variant) then
			table.insert(lines, `{variant.Name} unlocks at Mutations {variant.UnlockRank} (Upgrades)`)
		elseif sizeId or variant then
			local form = if variant then (if sizeId then `{sizeId} {variant.Name}` else variant.Name) else sizeId
			table.insert(lines, `<b>{Format.odds(tileOdds(relicId))}</b> as {form}`)
		end
		if isKnown and not formKnown then
			local mutation = if mutationFilter then MutationConfig.ById[mutationFilter] else nil
			local form = if mutation then (if sizeId then `{sizeId} {mutation.Name}` else mutation.Name) else sizeFilter
			table.insert(lines, `<font color="#{bright.Red:ToHex()}"><b>Not found as {form} yet</b></font>`)
		end
		if isKnown then
			table.insert(
				lines,
				if exclusive and exclusive.MatchBest
					then `<b>{string.upper(string.sub(exclusive.Effect, 1, 1))}{string.sub(exclusive.Effect, 2)}</b>`
					else `Earns <b>{Format.rate(RelicIncome.of(relicId, if exclusive then exclusive.Id else nil))}</b>`
			)
			local sizes = lastSizes[relicId] or {}
			local bySize = lastVariants[relicId] or {}
			local found = {}
			for _, id in { "Huge", "Titanic" } do
				if sizes[id] then
					-- "Huge (Golden, Corrupted)": the variants found at that size.
					local withVariants = {}
					for _, each in mutations do
						if bySize[id] and bySize[id][each.Id] then
							table.insert(withVariants, each.Name)
						end
					end
					local extra = if #withVariants > 0 then ` ({table.concat(withVariants, ", ")})` else ""
					table.insert(found, `<font color="#{SIZE_COLORS[id]:ToHex()}"><b>{id}</b></font>{extra}`)
				end
			end
			local seen = lastState.Mutations[relicId] or {}
			for _, mutation in mutations do
				if seen[mutation.Id] then
					local color = Color3.fromHex(mutation.Color):Lerp(BLACK, 0.25)
					table.insert(found, `<font color="#{color:ToHex()}"><b>{mutation.Name}</b></font>`)
				end
			end
			if #found > 0 then
				table.insert(lines, `Found as {table.concat(found, ", ")}`)
			end
			if relic.Description then
				table.insert(lines, `<i>{relic.Description}</i>`)
			end
		else
			table.insert(lines, "Not found yet.")
		end
		detailInfo.Text = table.concat(lines, "\n")
		if not detail.Visible then
			rail.Visible = false
			detail.Visible = true
			Motion.pop(detail, 0, 0.9)
		end
	end

	local function relicTile(parent: Frame, relicId: string, index: number)
		local exclusive = pickedExclusive()
		local relic = RelicConfig.ById[relicId]
		local isKnown = known(relicId)
		local mutation = if mutationFilter then MutationConfig.ById[mutationFilter] else nil
		local color = if not isKnown
			then bright.Unknown
			elseif mutation then Color3.fromHex(mutation.Color)
			else UIKit.tierColor(relic.Tier)
		local sizeId = pickedSize()
		local cell = UIKit.create("Frame", { Name = relicId, LayoutOrder = index, BackgroundTransparency = 1, Parent = parent })
		local hex = UIKit.hexTile({ Size = UDim2.fromOffset(tileSize, math.round(tileSize * UIKit.HEX_RATIO)), Parent = cell }, color, function()
			showDetail(relicId)
		end)
		local render = renders.Get(`{relicId}|{sizeId or ""}`, relicId, sizeId)
		RelicViewport.refit(render, RENDER_FILL[sizeId or "Normal"])
		render.AnchorPoint = Vector2.new(0.5, 0.5)
		render.Position = UDim2.fromScale(0.5, 0.5)
		render.Size = UDim2.fromScale(0.88, 0.98)
		render.ImageColor3 = if isKnown then WHITE else BLACK
		render.ZIndex = 2
		render.Parent = hex
		if not isKnown then
			UIKit.inkLabel({
				Name = "Unknown",
				Text = "?",
				TextSize = 40,
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 3,
				Parent = hex,
			}, 3.5)
		elseif sizeId then
			UIKit.inkLabel({
				Name = "SizeTag",
				Text = string.upper(sizeId),
				TextSize = 13,
				TextColor3 = SIZE_COLORS[sizeId],
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -4),
				Size = UDim2.fromOffset(70, 15),
				ZIndex = 3,
				Parent = hex,
			}, 2)
		end
		-- Variants already found on this relic at the picked size: little dots (no variant picked).
		local bySize = lastVariants[relicId]
		local seen = if bySize then bySize[sizeFilter] else nil
		if isKnown and seen and next(seen) ~= nil and mutationFilter == nil then
			local dots = UIKit.create("Frame", {
				Name = "Seen",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 7),
				Size = UDim2.fromOffset(60, 10),
				ZIndex = 3,
				Parent = hex,
			}, {
				UIKit.create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 2),
				}),
			})
			for mutationIndex, each in mutations do
				if seen[each.Id] then
					local dot = UIKit.create("Frame", {
						LayoutOrder = mutationIndex,
						Size = UDim2.fromOffset(9, 9),
						BackgroundColor3 = Color3.fromHex(each.Color),
						Parent = dots,
					}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
					UIKit.ink(dot, 1.5, true)
				end
			end
		end
		UIKit.inkLabel({
			Name = "Odds",
			-- An exclusive variant's page: where it comes from instead of roll odds; a variant not
			-- unlocked yet says so instead of "never".
			Text = if exclusive
				then exclusive.Exclusive
				elseif mutation and variantLocked(mutation) then "Locked"
				else Format.odds(tileOdds(relicId)),
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, 6, 0, 18),
			Parent = cell,
		}, 2.5)
	end

	-- Tile width that fills the grid: the grid's width in layout units (the page minus the rail,
	-- converted with the screen's UI scale) split into as many TILE_MIN columns as fit.
	local function fitTile(): number
		local pageWidth, gridWidth = relicsPage.AbsoluteSize.X, grid.AbsoluteSize.X
		local scale = (pageWidth - gridWidth) / (RAIL_WIDTH + 18)
		if scale <= 0 or gridWidth <= 0 then
			return tileSize
		end
		local width = gridWidth / scale - 12 - grid.ScrollBarThickness
		local columns = math.clamp(math.floor((width + GRID_GAP) / (TILE_MIN + GRID_GAP)), 2, 8)
		return math.clamp(math.floor((width - GRID_GAP * (columns - 1)) / columns), 64, TILE_MAX)
	end

	function renderGrid()
		tileSize = fitTile()
		renders.DetachAll()
		refreshSizeRenders()
		if selectedRelic and detail.Visible then
			showDetail(selectedRelic, true)
		end
		for _, child in grid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local listOrder = 0
		for _, tier in RarityConfig.Tiers do
			local ids = {}
			for _, relicId in listedIds() do
				local relic = RelicConfig.ById[relicId]
				if relic and relic.Tier == tier.Id and inFamily(relicId) then
					table.insert(ids, relicId)
				end
			end
			if #ids == 0 then
				continue
			end
			-- Most likely first, rarest last (Dec 12, Denis: "the 1 in more should be at the end").
			-- The order ignores a running hunt so tiles don't jump around while hunting.
			local ctx = Odds.current()
			ctx.HuntQuarryId = nil
			local chance, catalogue = {}, {}
			for index, relicId in ids do
				chance[relicId] = RollMath.itemProbability(ctx, relicId)
				catalogue[relicId] = index
			end
			table.sort(ids, function(a, b)
				if chance[a] ~= chance[b] then
					return chance[a] > chance[b]
				end
				return catalogue[a] < catalogue[b]
			end)
			local found = 0
			for _, relicId in ids do
				if known(relicId) then
					found += 1
				end
			end
			listOrder += 1
			local tierColor = UIKit.tierColor(tier.Id)
			local row = UIKit.create("Frame", { Name = `{tier.Id}Heading`, LayoutOrder = listOrder, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), Parent = grid })
			UIKit.inkLabel({
				Text = if RelicConfig.isExclusive(ids[1]) then "Exclusive" else tier.Name,
				TextSize = 22,
				TextColor3 = tierColor,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 28),
				Parent = row,
			}, 3)
			UIKit.inkLabel({
				Text = `{found}/{#ids}`,
				TextSize = 18,
				TextColor3 = if found == #ids then DONE_COLOR else WHITE,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -4, 0, 2),
				Size = UDim2.fromOffset(80, 26),
				Parent = row,
			}, 2.5)
			listOrder += 1
			local tiles = UIKit.create("Frame", {
				Name = `{tier.Id}Tiles`,
				LayoutOrder = listOrder,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Parent = grid,
			}, {
				UIKit.create("UIGridLayout", {
					CellSize = UDim2.fromOffset(tileSize, math.round(tileSize * UIKit.HEX_RATIO) + 14),
					CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			})
			for index, relicId in ids do
				relicTile(tiles, relicId, index)
			end
		end
	end

	-- A resized window (or screen) gets tiles that fill the new width.
	local refitQueued = false
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if refitQueued or not relicsPage.Visible then
			return
		end
		refitQueued = true
		task.delay(0.2, function()
			refitQueued = false
			if grid:IsDescendantOf(game) and relicsPage.Visible and fitTile() ~= tileSize then
				renderGrid()
			end
		end)
	end)

	-- A family stamp opens the grid on that family (Normal size); the rail's X (or reopening the
	-- Codex) shows all again, keeping the size or variant filter.
	local function setFamily(family: string?)
		familyFilter = family
		if family then
			sizeFilter, mutationFilter = "Normal", nil
		end
		closeDetail()
		refreshRail()
		renderGrid()
		grid.CanvasPosition = Vector2.zero
	end
	function clearFamily()
		setFamily(nil)
	end
	local function openFamily(family: string)
		openTab("Relics")
		setFamily(family)
	end

	-- ---------------------------------------------------------------- Rewards page
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	local claim: (string) -> ()

	-- One kind of milestone as a light card: title + earned/total, a wrap of hex stamps and the
	-- next goal with its bar.
	local function milestoneTrack(title: string, list: { Codex.Milestone }, state: Codex.State, claimed: { [string]: any }, ready: { [string]: any })
		local earned, nextOne = 0, nil
		for _, milestone in list do
			if claimed[milestone.Id] ~= nil or milestone.Need == 0 then
				earned += 1
			elseif not nextOne and ready[milestone.Id] == nil then
				nextOne = milestone
			end
		end
		local complete = earned == #list
		local card = UIKit.create("Frame", {
			Name = title,
			LayoutOrder = nextOrder(),
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = if complete then Color3.fromRGB(226, 248, 220) else bright.Inset,
			Parent = rewardsPage,
		}, {
			UIKit.corner(16),
			UIKit.padding(12),
			UIKit.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }),
		})
		UIKit.ink(card, 3, true)
		-- Family stamps open that family's relics: say so next to the title.
		local browsable = false
		for _, milestone in list do
			if milestone.Family and FAMILY_ICONS[milestone.Family] then
				browsable = true
			end
		end
		local head = UIKit.create("Frame", { LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), Parent = card })
		UIKit.inkLabel({
			Text = if browsable then `{title}  <font size="15" color="#BDB2E0">tap a family to see its relics</font>` else title,
			RichText = browsable,
			TextSize = 22,
			Size = UDim2.new(1, -90, 1, 0),
			Parent = head,
		}, 3)
		UIKit.inkLabel({
			Text = `{earned} / {#list}`,
			TextSize = 20,
			TextColor3 = if complete then DONE_COLOR else WHITE,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0, 90, 1, 0),
			Parent = head,
		}, 2.5)
		local stamps = UIKit.create("Frame", {
			LayoutOrder = 2,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = card,
		}, {
			UIKit.create("UIGridLayout", {
				CellSize = UDim2.fromOffset(104, math.round(STAMP * UIKit.HEX_RATIO) + 26),
				CellPadding = UDim2.fromOffset(4, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		for index, milestone in list do
			local done = claimed[milestone.Id] ~= nil or milestone.Need == 0
			local claimable = ready[milestone.Id] ~= nil and not done
			local cell = UIKit.create("Frame", { LayoutOrder = index, BackgroundTransparency = 1, Parent = stamps })
			local stamp = UIKit.hexTile({
				Name = milestone.Id,
				Size = UDim2.fromOffset(STAMP, math.round(STAMP * UIKit.HEX_RATIO)),
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0),
				Parent = cell,
			}, if claimable then bright.Gold elseif done then DONE_COLOR else Color3.fromRGB(176, 170, 192), function()
				if claimable then
					claim(milestone.Id)
				elseif milestone.Family and FAMILY_ICONS[milestone.Family] then
					openFamily(milestone.Family)
				end
			end)
			local picture = Icons.image(stamp, rewardIcon(milestone), 52)
			if picture then
				picture.AnchorPoint = Vector2.new(0.5, 0.5)
				picture.Position = UDim2.fromScale(0.5, 0.5)
				-- Locked rewards show what they will give, greyed out.
				picture.ImageTransparency = 0
				picture.ImageColor3 = if done or claimable then WHITE else Color3.fromRGB(196, 190, 210)
			end
			if claimable or done then
				local badge = UIKit.create("Frame", {
					Name = "Badge",
					BackgroundColor3 = if claimable then bright.Red else DONE_COLOR,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(1, -8, 0, 6),
					Size = UDim2.fromOffset(22, 22),
					ZIndex = 5,
					Parent = stamp,
				}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
				UIKit.ink(badge, 2, true)
				UIKit.inkLabel({
					Text = if claimable then "!" else "✓",
					TextSize = 15,
					TextXAlignment = Enum.TextXAlignment.Center,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 6,
					Parent = badge,
				}, 1.5)
			end
			if claimable then
				Motion.shineLoop(stamp, 2.2)
			elseif milestone.Family and FAMILY_ICONS[milestone.Family] then
				-- A small round "open" chip with a down arrow on the stamp's corner: it opens a list.
				local chip = UIKit.create("Frame", {
					Name = "OpenChip",
					BackgroundColor3 = bright.Purple,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(1, -10, 1, -10),
					Size = UDim2.fromOffset(26, 26),
					ZIndex = 5,
					Parent = stamp,
				}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
				UIKit.ink(chip, 2, true)
				for side = -1, 1, 2 do
					UIKit.create("Frame", {
						BackgroundColor3 = WHITE,
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.new(0.5, side * 3, 0.5, 1),
						Size = UDim2.fromOffset(10, 3),
						Rotation = -side * 45,
						ZIndex = 6,
						Parent = chip,
					}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
				end
				local tilt = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				stamp.MouseEnter:Connect(function()
					TweenService:Create(stamp, tilt, { Rotation = -6 }):Play()
				end)
				stamp.MouseLeave:Connect(function()
					TweenService:Create(stamp, tilt, { Rotation = 0 }):Play()
				end)
			end
			UIKit.bodyLabel({
				Text = shortGoal(milestone),
				TextSize = 16,
				TextScaled = true,
				TextColor3 = if done then bright.Green elseif claimable then bright.Gold else bright.TextSoft,
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.fromScale(0, 1),
				Size = UDim2.new(1, 0, 0, 20),
				Parent = cell,
			})
		end
		if nextOne then
			local have = Codex.progress(nextOne, state)
			UIKit.bodyLabel({
				LayoutOrder = 3,
				Text = `Next at {shortGoal(nextOne)}: {Codex.rewardText(nextOne)}`,
				TextSize = 16,
				TextColor3 = bright.Text,
				TextWrapped = true,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, 20),
				Parent = card,
			})
			UIKit.brightBar({ LayoutOrder = 4, Size = UDim2.new(1, -4, 0, 14), Parent = card }, have / math.max(nextOne.Need, 1))
		end
	end

	local function clear(list: Instance)
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	-- Collection goal tracks (CollectionGoalsService, GoalsState): every track's status, and
	-- whether they are still locked (before Rebirth MinRebirths).
	local goalStatuses: { any } = {}
	local goalsLocked = true
	local lastReady: { [string]: any } = {}
	local goalRows: { [string]: GuiObject } = {}
	-- Set by OpenGoals: the row to scroll to once the snapshot renders ("" = the top).
	local pendingFocus: string? = nil

	local function goalColor(track: any, step: number): Color3
		if track.Kind == "SizeUnique" then
			return SIZE_COLORS[track.Size] or bright.Gold
		elseif track.Kind == "MutatedUnique" or track.Kind == "MutatedTier" then
			return MUTATED_COLOR
		elseif track.Kind == "TierUnique" then
			return UIKit.tierColor(track.Tier)
		elseif track.Kind == "SizeTier" then
			return UIKit.tierColor((track.Tiers or {})[step] or "Legendary")
		end
		return bright.Gold
	end
	local function goalIcon(track: any): string
		if track.Kind == "SizeUnique" or track.Kind == "SizeTier" then
			return if track.Size == "Titanic" then "Diamond" else "Crown"
		elseif track.Kind == "MutatedUnique" or track.Kind == "MutatedTier" then
			return "AuraPurple"
		end
		return "Collection"
	end
	local function lanternColor(id: string): Color3
		for _, lantern in Config.Lanterns.List do
			if lantern.Id == id then
				return Color3.fromRGB(lantern.Color[1], lantern.Color[2], lantern.Color[3])
			end
		end
		return WHITE
	end
	local function lanternName(id: string): string
		for _, lantern in Config.Lanterns.List do
			if lantern.Id == id then
				return lantern.Name
			end
		end
		return id
	end

	-- One goal as a row: a hex with the track's icon and its steps, the name, the current goal with
	-- its count and bar, and what it gives (the next step's reward, and the end reward in gold).
	type RowSpec = {
		Id: string,
		Name: string,
		Color: Color3,
		Icon: string,
		Done: number,
		Steps: number,
		Text: string,
		Have: number,
		Goal: number,
		Next: string?,
		Final: string?,
		FinalLantern: string?,
		Finished: boolean,
		FinalEarned: boolean?,
		Locked: string?,
		OnClaim: (() -> ())?,
		Families: boolean?,
	}
	local function goalRow(spec: RowSpec)
		local row = UIKit.create("Frame", {
			Name = spec.Id,
			LayoutOrder = nextOrder(),
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = if spec.Finished then FINISHED_ROW else bright.Inset,
			Parent = rewardsPage,
		}, {
			UIKit.corner(14),
			UIKit.padding(10),
		})
		UIKit.ink(row, 3, true)
		goalRows[spec.Id] = row
		local hex = UIKit.hexTile({
			Name = "Hex",
			Size = UDim2.fromOffset(GOAL_HEX, math.round(GOAL_HEX * UIKit.HEX_RATIO)),
			Parent = row,
		}, if spec.Finished then DONE_COLOR elseif spec.Locked then bright.Unknown else spec.Color)
		local picture = Icons.image(hex, spec.Icon, 40)
		if picture then
			picture.AnchorPoint = Vector2.new(0.5, 0.5)
			picture.Position = UDim2.fromScale(0.5, 0.42)
		end
		UIKit.inkLabel({
			Name = "Steps",
			Text = if spec.Finished then "✓" else `{spec.Done}/{spec.Steps}`,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, 2),
			Size = UDim2.new(1, 0, 0, 18),
			Parent = hex,
		}, 2.5)
		local body = UIKit.create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(GOAL_HEX + 12, 0),
			Size = UDim2.new(1, -(GOAL_HEX + 12) - (if spec.OnClaim then 112 else 0), 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = row,
		}, {
			UIKit.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
		})
		local head = UIKit.create("Frame", { LayoutOrder = 1, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), Parent = body })
		UIKit.inkLabel({ Text = spec.Name, TextSize = 21, Size = UDim2.new(1, -80, 1, 0), Parent = head }, 3)
		if not spec.Finished and not spec.Locked and spec.Goal > 1 then
			UIKit.inkLabel({
				Text = `{spec.Have}/{spec.Goal}`,
				TextSize = 19,
				TextColor3 = bright.Gold,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0, 80, 1, 0),
				Parent = head,
			}, 2.5)
		end
		UIKit.bodyLabel({
			LayoutOrder = 2,
			Text = if spec.Finished then "Complete!" elseif spec.Locked then spec.Locked else spec.Text,
			TextSize = 16,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			TextColor3 = if spec.Finished then bright.Green else bright.Text,
			Size = UDim2.new(1, 0, 0, 20),
			Parent = body,
		})
		if not spec.Finished and not spec.Locked then
			UIKit.brightBar(
				{ LayoutOrder = 3, Size = UDim2.new(1, -4, 0, 12), Parent = body },
				if spec.Goal > 0 then math.clamp(spec.Have / spec.Goal, 0, 1) else 0,
				spec.Color
			)
		end
		-- What it gives: the next step's reward, then the end reward in gold (a lantern with its colour).
		local parts = {}
		if spec.Next and not spec.Finished then
			table.insert(parts, `Next: {spec.Next}`)
		end
		if spec.Final then
			-- A lantern's name in its own colour, a title in gold.
			local tint = if spec.FinalLantern then lanternColor(spec.FinalLantern) else Color3.fromRGB(242, 196, 106)
			table.insert(
				parts,
				`{if spec.Finished or spec.FinalEarned then "Earned" else "Track end"}: <font color="#{tint:ToHex()}"><b>{spec.Final}</b></font>`
			)
		end
		if #parts > 0 then
			local rewards = UIKit.create("Frame", {
				LayoutOrder = 4,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 20),
				Parent = body,
			})
			local x = 0
			UIKit.bodyLabel({
				Text = table.concat(parts, "   ·   "),
				RichText = true,
				TextSize = 15,
				TextColor3 = bright.TextSoft,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(x, 0),
				Size = UDim2.new(1, -x, 1, 0),
				Parent = rewards,
			})
		end
		if spec.Families then
			-- The four families: tap one to see its relics (the old family-set stamps).
			local chips = UIKit.create("Frame", {
				LayoutOrder = 5,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 40),
				Parent = body,
			}, {
				UIKit.create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 8),
				}),
			})
			for index, set in CodexBook.Sets do
				local icon = FAMILY_ICONS[set.Family]
				if icon and #set.Attainable > 0 then
					local have = 0
					for _, id in set.Attainable do
						if lastState.Discovered[id] ~= nil then
							have += 1
						end
					end
					local chip = UIKit.create("TextButton", {
						Name = set.Family,
						LayoutOrder = index,
						Text = "",
						AutoButtonColor = false,
						BackgroundColor3 = if have >= #set.Attainable then DONE_COLOR else bright.Purple,
						Size = UDim2.fromOffset(150, 38),
						Parent = chips,
					}, { UIKit.corner(10) })
					UIKit.ink(chip, 2, true)
					local chipIcon = Icons.image(chip, icon, 26)
					if chipIcon then
						chipIcon.AnchorPoint = Vector2.new(0, 0.5)
						chipIcon.Position = UDim2.new(0, 6, 0.5, 0)
					end
					UIKit.inkLabel({
						Text = `{set.Family} {have}/{#set.Attainable}`,
						TextSize = 15,
						Position = UDim2.fromOffset(36, 0),
						Size = UDim2.new(1, -40, 1, 0),
						Parent = chip,
					}, 2)
					chip.Activated:Connect(function()
						openFamily(set.Family)
					end)
				end
			end
		end
		if spec.OnClaim then
			local claimButton = UIKit.chunkyButton({
				Name = "Claim",
				Text = "CLAIM",
				TextSize = 20,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(100, 46),
				Parent = row,
			}, "Gold", spec.OnClaim)
			Motion.shineLoop(claimButton, 2.2)
		end
		return row
	end

	-- A Codex milestone ladder (Collection, MutatedTier, SetComplete) as one goal row: the next
	-- unclaimed milestone is the current goal, and a ready one shows CLAIM.
	local function milestoneRow(id: string, name: string, icon: string, color: Color3, list: { Codex.Milestone }, state: Codex.State, claimed: { [string]: any }, ready: { [string]: any }, families: boolean?)
		local done, current, claimable = 0, nil, nil
		for _, milestone in list do
			if claimed[milestone.Id] ~= nil or milestone.Need == 0 then
				done += 1
			elseif ready[milestone.Id] ~= nil then
				claimable = claimable or milestone
			elseif not current then
				current = milestone
			end
		end
		local finished = done >= #list
		local target = claimable or current or list[#list]
		local have = Codex.progress(target, state)
		local titles = {}
		for _, milestone in list do
			if milestone.Title and not table.find(titles, milestone.Title) then
				table.insert(titles, milestone.Title)
			end
		end
		local text = if families then "Find every Common-Legendary relic of one family" else Codex.goalText(CodexBook, target)
		-- The end title is earned once any milestone giving it is claimed (Families share one).
		local finalTitle = titles[#titles]
		local finalEarned = false
		for _, milestone in list do
			if milestone.Title == finalTitle and claimed[milestone.Id] ~= nil then
				finalEarned = true
			end
		end
		goalRow({
			Id = id,
			Name = name,
			Color = color,
			Icon = icon,
			Done = done,
			Steps = #list,
			Text = if claimable then "Ready! Claim your reward" else text,
			Have = math.min(have, target.Need),
			Goal = target.Need,
			Next = if target.Title and #titles > 1 then `the {target.Title} title` else nil,
			Final = if finalTitle then `the {finalTitle} title` else nil,
			FinalEarned = finalEarned,
			Finished = finished,
			OnClaim = if claimable
				then function()
					claim(claimable.Id)
				end
				else nil,
			Families = families,
		})
	end

	local function renderRewards(state: Codex.State, claimed: { [string]: any }, ready: { [string]: any })
		order = 0
		lastReady = ready
		table.clear(goalRows)
		clear(rewardsPage)
		local claimable = 0
		for id in ready do
			if not claimed[id] and CodexBook.ById[id] then
				claimable += 1
			end
		end
		local luck, income = Codex.bonuses(CodexBook, claimed)
		UIKit.inkLabel({
			LayoutOrder = nextOrder(),
			Text = `Codex bonus: +{math.round(luck * 100)}% Luck  +{math.round(income * 100)}% CE`,
			TextSize = 24,
			TextColor3 = Color3.fromRGB(255, 210, 70),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 32),
			Parent = rewardsPage,
		}, 3)
		if claimable > 0 then
			local claimAll = UIKit.chunkyButton({
				Name = "ClaimAll",
				Text = `CLAIM ALL ({claimable})`,
				TextSize = 24,
				LayoutOrder = nextOrder(),
				Size = UDim2.new(1, 0, 0, 54),
				Parent = rewardsPage,
			}, "Gold", function()
				claim("All")
			end)
			Motion.shineLoop(claimAll, 2.2)
		end
		-- The Common-Legendary ladder: the Codex's luck and income (its stamps, as before).
		local essential = {}
		for _, milestone in CodexBook.Milestones do
			if milestone.Kind == "Essential" then
				table.insert(essential, milestone)
			end
		end
		milestoneTrack(KIND_HEADINGS.Essential, essential, state, claimed, ready)

		UIKit.inkLabel({
			LayoutOrder = nextOrder(),
			Text = if goalsLocked
				then `Goals  <font size="16" color="#BDB2E0">start paying at Rebirth {Config.CollectionGoals.MinRebirths}</font>`
				else `Goals  <font size="16" color="#BDB2E0">every step gives a potion, every track ends in a title or lantern</font>`,
			RichText = true,
			TextSize = 24,
			Size = UDim2.new(1, 0, 0, 34),
			Parent = rewardsPage,
		}, 3)
		local byTrack: { [string]: any } = {}
		for _, status in goalStatuses do
			byTrack[status.TrackId] = status
		end
		for _, track in Config.CollectionGoals.Tracks :: { any } do
			local status = byTrack[track.Id]
			if status then
				local final = track.Final or {}
				local finalText = if final.Title
					then `the {final.Title} title`
					elseif final.Lantern then `the {lanternName(final.Lantern)} lantern`
					else nil
				goalRow({
					Id = track.Id,
					Name = track.Name or track.Id,
					Color = goalColor(track, status.Done + 1),
					Icon = goalIcon(track),
					Done = status.Done,
					Steps = status.Steps,
					Text = status.Text,
					Have = status.Have,
					Goal = status.Goal,
					Next = if status.Done + 1 >= status.Steps then "3 potions" else "a potion",
					Final = finalText,
					FinalLantern = final.Lantern,
					Finished = status.Finished,
					Locked = if goalsLocked then `{status.Text} (from Rebirth {Config.CollectionGoals.MinRebirths})` else nil,
				})
			end
		end
		-- The Codex's title ladders, as rows like the goals.
		local byKind: { [string]: { Codex.Milestone } } = {}
		for _, milestone in CodexBook.Milestones do
			byKind[milestone.Kind] = byKind[milestone.Kind] or {}
			table.insert(byKind[milestone.Kind], milestone)
		end
		if byKind.Collection then
			milestoneRow("FullCollection", "Full collection", "Codex", bright.Gold, byKind.Collection, state, claimed, ready)
		end
		if byKind.MutatedTier then
			milestoneRow("RareMutations", "Rare mutations", "AuraPurple", MUTATED_COLOR, byKind.MutatedTier, state, claimed, ready)
		end
		if byKind.SetComplete then
			milestoneRow("Families", "Families", "Favorite", bright.Purple, byKind.SetComplete, state, claimed, ready, true)
		end
	end

	-- Scrolls the Goals tab to a track's row and flashes it.
	local function focusGoal(trackId: string?)
		if not trackId then
			rewardsPage.CanvasPosition = Vector2.zero
			return
		end
		-- After a layout pass, and the row as it is then (a redraw may have replaced it).
		task.delay(0.05, function()
			local row = goalRows[trackId]
			if not row or not row.Parent then
				return
			end
			local offset = row.AbsolutePosition.Y - rewardsPage.AbsolutePosition.Y + rewardsPage.CanvasPosition.Y
			rewardsPage.CanvasPosition = Vector2.new(0, math.max(offset - 12, 0))
			Motion.flash(row, bright.Gold, 0.4)
		end)
	end
	local goalsRemote = Remotes:WaitForChild("GoalsState") :: RemoteEvent
	goalsRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" or type(payload.All) ~= "table" then
			return
		end
		goalStatuses = payload.All
		goalsLocked = payload.Locked == true
		if panel.Visible and rewardsPage.Visible and refreshGoals then
			refreshGoals()
		end
	end)
	refreshGoals = function()
		local scroll = rewardsPage.CanvasPosition
		renderRewards(lastState, lastClaimed, lastReady)
		rewardsPage.CanvasPosition = scroll
		if pendingFocus ~= nil and pendingFocus ~= "" and goalRows[pendingFocus] then
			local target = pendingFocus
			pendingFocus = nil
			focusGoal(target)
		end
	end

	local function render(snapshot: any)
		local state: Codex.State = { Discovered = snapshot.Discovered or {}, Mutations = snapshot.Mutations or {} }
		lastState = state
		lastSizes = snapshot.Sizes or {}
		lastExclusive = snapshot.Exclusive or {}
		lastVariants = snapshot.Variants or {}
		lastClaimed = snapshot.Claimed or {}
		refreshRail()
		renderGrid()
		renderRewards(state, lastClaimed, snapshot.Ready or {})
		-- Keep a track focus pending until its row exists (statuses come on their own remote).
		if pendingFocus ~= nil and (pendingFocus == "" or goalRows[pendingFocus]) then
			local target = pendingFocus
			pendingFocus = nil
			focusGoal(if target == "" then nil else target)
		end
	end

	local claiming = false
	function claim(which: string)
		if claiming then
			return
		end
		claiming = true
		task.spawn(function()
			local ok, result = pcall(function()
				return ClaimCodex:InvokeServer(which)
			end)
			claiming = false
			if not ok or type(result) ~= "table" then
				return
			end
			if result.Snapshot and panel.Visible then
				render(result.Snapshot)
			end
			local milestones = {}
			for _, id in result.Claimed or {} do
				local milestone = CodexBook.ById[id]
				if milestone then
					table.insert(milestones, milestone)
				end
			end
			if #milestones > 0 then
				Sounds.Play("Shine")
				local title = if #milestones == 1 then "MILESTONE CLAIMED!" else `{#milestones} MILESTONES CLAIMED!`
				Banner.Show(title, Codex.combinedRewardText(milestones), UIKit.Colors.Gold, 1, "Codex")
			end
		end)
	end

	local function load()
		if zonesPage.Visible then
			ZonesPage.render(zonesPage)
		end
		task.spawn(function()
			local ok, snapshot = pcall(function()
				return GetCodex:InvokeServer()
			end)
			if ok and type(snapshot) == "table" and panel.Visible then
				render(snapshot)
			end
		end)
	end

	local refreshQueued = false
	local function queueRefresh()
		if not panel.Visible or refreshQueued then
			return
		end
		refreshQueued = true
		task.delay(REFRESH_SECONDS, function()
			refreshQueued = false
			if panel.Visible then
				load()
			end
		end)
	end
	player:GetAttributeChangedSignal("DiscoveredCount"):Connect(queueRefresh)
	-- Variant finds (a first Huge, a new mutation) leave DiscoveredCount alone; the new-find count moves.
	player:GetAttributeChangedSignal("CodexNew"):Connect(queueRefresh)
	-- A new size x variant pairing (Huge Corrupted after Normal Corrupted) moves neither (Dec 11).
	player:GetAttributeChangedSignal("CodexCombos"):Connect(queueRefresh)
	-- The Zones tab follows cleansing and mastery live while it is open.
	local function refreshZones()
		if panel.Visible and zonesPage.Visible then
			ZonesPage.render(zonesPage)
		end
	end
	player:GetAttributeChangedSignal("Cleansed"):Connect(refreshZones)
	for _, area in Config.Areas do
		player:GetAttributeChangedSignal(`Mastery_{area.Id}`):Connect(refreshZones)
	end
	-- Index odds are 1/p_i at current luck: refresh when luck or the sampler changes.
	player:GetAttributeChangedSignal("EffectiveLuck"):Connect(queueRefresh)
	player:GetAttributeChangedSignal("FullLuck"):Connect(queueRefresh)
	player:GetAttributeChangedSignal("RaritySampler"):Connect(queueRefresh)
	-- Mutation odds follow Mutation Resonance and running world events (Star Fall).
	player:GetAttributeChangedSignal("MutationRank"):Connect(queueRefresh)
	for _, event in Config.ZoneEvents.Events do
		if (event.Mutation or 1) ~= 1 then
			workspace:GetAttributeChangedSignal(`ZoneEventEnds_{event.Id}`):Connect(queueRefresh)
		end
	end

	return {
		Toggle = function()
			if UIKit.toggle(panel) then
				familyFilter = nil
				load()
			end
		end,
		-- Opens on the Goals tab at a track's row (the HUD's collection goals; nil = the top).
		OpenGoals = function(trackId: string?)
			openTab("Goals")
			pendingFocus = trackId or ""
			if not panel.Visible then
				familyFilter = nil
				UIKit.toggle(panel)
			end
			load()
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return CodexPanel
