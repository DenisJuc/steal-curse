-- Auto-sell rules menu (GDD 9.2). Every change is sent at once and the server's cleaned-up rules
-- are redrawn. The preview runs the same AutoSell.decide the server uses.
-- Layout (Dec 8, Denis: "selling dupes is kinda weird, it should sell something you've already
-- discovered that is very weak", and the old menu was confusing): one big switch, "Sell weak
-- finds" (already in your Codex and Equip Best wouldn't put them on your board), then "Always
-- keep": a rarity ladder (that rarity and rarer are never sold, lit in their colours) and two
-- switches (mutations, Huge & Titanic). One line on your likely next find closes it.
-- Dec 12 (Denis: "we're in auto-sell not auto-keep, makes it confusing"): every choice now reads
-- as what gets SOLD: "Sell up to" a rarity (lit chips are the ones that can go), "Sell mutations",
-- "Sell Huge & Titanic". The saved rules are unchanged (KeepFrom = the rarity after the last one
-- sold; the switches are the inverse of KeepMutated / ProtectSized). Cosmic is never sold.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoSell = require(ReplicatedStorage.Shared.AutoSell)
local RarityConfig = require(ReplicatedStorage.Shared.RarityConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicIncome = require(ReplicatedStorage.Shared.RelicIncome)
local RollMath = require(ReplicatedStorage.Shared.RollMath)
local Icons = require(script.Parent.Icons)
local Odds = require(script.Parent.Odds)
local UIKit = require(script.Parent.UIKit)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GetInventory = Remotes:WaitForChild("GetInventory") :: RemoteFunction
local InventoryAction = Remotes:WaitForChild("InventoryAction") :: RemoteFunction
local GetCodex = Remotes:WaitForChild("GetCodex") :: RemoteFunction

local AutoSellPanel = {}

local ROW_HEIGHT = 52
local HERO_HEIGHT = 92
local LADDER_HEIGHT = 50
local KEEP_COLOR = Color3.fromRGB(120, 230, 140)

local TIER_IDS = {}
for _, tier in RarityConfig.Tiers do
	table.insert(TIER_IDS, tier.Id)
end

function AutoSellPanel.Start(screen: ScreenGui): { Open: () -> (), SetVisible: (boolean) -> () }
	local colors = UIKit.Colors
	local state: any = nil
	local discovered: { [string]: number } = {}

	local panel, content =
		UIKit.modal(screen, "AutoSellMenu", "AUTO-SELL", colors.Coral, Vector2.new(560, 560), "Backpack")
	local body = UIKit.scrollList(content, 10)
	body.ScrollBarImageColor3 = colors.Trim
	local order = 0

	local function nextOrder(): number
		order += 1
		return order
	end

	local function clear()
		order = 0
		for _, child in body:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function heading(value: string)
		UIKit.heading({
			LayoutOrder = nextOrder(),
			Text = value,
			TextSize = 19,
			Size = UDim2.new(1, -10, 0, 24),
			Parent = body,
		})
	end

	local function line(value: string, color: Color3?, size: number?): TextLabel
		return UIKit.label({
			LayoutOrder = nextOrder(),
			Text = value,
			TextSize = size or 18,
			TextColor3 = color or colors.SubText,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, -10, 0, 0),
			Parent = body,
		})
	end

	local render: () -> ()

	local function save(change: (any) -> ())
		if not state then
			return
		end
		local draft = table.clone(state.AutoSell)
		change(draft)
		state.AutoSell = draft
		render()
		task.spawn(function()
			local ok, result = pcall(function()
				return InventoryAction:InvokeServer("SetAutoSell", draft)
			end)
			if ok and type(result) == "table" and result.State then
				state = result.State
				render()
			end
		end)
	end

	-- A half-width card in a horizontal row: label left, switch right.
	local function switchCard(parent: Frame, index: number, label: string, on: boolean, onToggle: (boolean) -> ())
		local frame = UIKit.create("Frame", {
			LayoutOrder = index,
			Size = UDim2.new(0.5, -4, 1, 0),
			BackgroundColor3 = colors.Card,
			Parent = parent,
		}, { UIKit.corner(10) })
		UIKit.skinCard(frame)
		UIKit.label({
			Text = label,
			TextSize = 18,
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -96, 1, 0),
			Parent = frame,
		})
		UIKit.switch(frame, on, onToggle, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
		})
	end

	-- What your most likely next find (most common rarity at your luck, a relic you own) would do.
	local function nextFindLine(): (string, Color3)
		local ctx = Odds.current()
		local masses = RollMath.tierMasses(ctx.Tiers, ctx.Luck)
		local bestIndex = 1
		for index, mass in masses do
			if mass > masses[bestIndex] then
				bestIndex = index
			end
		end
		local tierId = ctx.Tiers[bestIndex].Id
		local relic: RelicConfig.Relic? = nil
		for _, candidate in RelicConfig.Relics do
			if candidate.Tier == tierId and discovered[candidate.Id] ~= nil then
				relic = candidate
				break
			end
		end
		if not relic then
			return "", colors.SubText
		end
		local rules = state.AutoSell
		local weakBelow = if type(state.WeakBelow) == "number" then state.WeakBelow else 0
		local sell, reason = AutoSell.decide(rules, {
			First = false,
			Favorite = false,
			Mutated = false,
			Sized = false,
			KeepTier = AutoSell.keepsTier(rules, relic.Tier, TIER_IDS),
			Weak = RelicIncome.of(relic.Id) < weakBelow,
		})
		local verb = if sell then "SOLD" else "KEPT"
		return `Another {relic.Name}: {verb} ({AutoSell.ReasonText[reason]})`, if sell then colors.Red else KEEP_COLOR
	end

	function render()
		clear()
		if not state then
			return
		end
		local rules = state.AutoSell
		if state.Count >= state.Capacity then
			line(`Backpack full ({state.Count}/{state.Capacity}): sell relics to keep scanning.`, colors.Red)
		end

		-- The one rule, as a big card: coin icon, what it sells, the switch.
		local hero = UIKit.create("Frame", {
			Name = "SellWeak",
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, -10, 0, HERO_HEIGHT),
			BackgroundColor3 = colors.Card,
			Parent = body,
		}, { UIKit.corner(12) })
		UIKit.skinCard(hero)
		local heroStroke = hero:FindFirstChildOfClass("UIStroke")
		if heroStroke then
			heroStroke.Color = if rules.SellWeak then colors.Coral else colors.Trim
			heroStroke.Thickness = if rules.SellWeak then 2.5 else 1.5
		end
		local coin = Icons.image(hero, "CoinGold", 56)
		if coin then
			coin.AnchorPoint = Vector2.new(0, 0.5)
			coin.Position = UDim2.new(0, 14, 0.5, 0)
		end
		UIKit.label({
			Text = "Sell weak finds",
			FontFace = UIKit.TitleFont,
			TextSize = 22,
			Position = UDim2.fromOffset(84, 14),
			Size = UDim2.new(1, -184, 0, 28),
			Parent = hero,
		})
		UIKit.label({
			Text = "Already in your Codex and too weak for your pedestals.",
			TextSize = 15,
			TextWrapped = true,
			TextColor3 = colors.SubText,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(84, 44),
			Size = UDim2.new(1, -184, 0, 40),
			Parent = hero,
		})
		UIKit.switch(hero, rules.SellWeak, function(on)
			save(function(draft)
				draft.SellWeak = on
			end)
		end, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
		})

		-- Sell up to: the chosen rarity and everything more common light up in their colours.
		heading("Sell up to")
		local count = #RarityConfig.Tiers - 1
		-- One row of chips; two rows on phones (Dec 10 phone pass: eight across, "Legendary" shrank
		-- to about 8 px).
		local rows = if UIKit.isCompact() then 2 else 1
		-- A "None" chip first (sell no rarity), then Common..Celestial.
		local perRow = math.ceil((count + 1) / rows)
		local ladder = UIKit.create("Frame", {
			Name = "KeepFrom",
			LayoutOrder = nextOrder(),
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 0, rows * LADDER_HEIGHT + (rows - 1) * 5 + 8),
			Parent = body,
		}, {
			-- Room for the chosen chip's thick outline (the list clips its edges).
			UIKit.create("UIPadding", {
				PaddingLeft = UDim.new(0, 4),
				PaddingRight = UDim.new(0, 4),
				PaddingTop = UDim.new(0, 4),
				PaddingBottom = UDim.new(0, 4),
			}),
			-- One unit of slack per cell: an exact fit rounds over and wraps the last chip.
			UIKit.create("UIGridLayout", {
				CellSize = UDim2.new(1 / perRow, -6 + 5 / perRow, 0, LADDER_HEIGHT),
				CellPadding = UDim2.fromOffset(5, 5),
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		-- The last rarity that can be sold (0 = none): the one just before KeepFrom.
		local sellTop = (table.find(TIER_IDS, rules.KeepFrom) or #TIER_IDS) - 1
		for index = 0, count do
			local tier = RarityConfig.Tiers[index]
			local lit = index >= 1 and index <= sellTop
			local chosen = index == sellTop
			local tint = if tier then UIKit.tierColor(tier.Id) else colors.SubText
			local chip = UIKit.button({
				Name = if tier then tier.Id else "None",
				LayoutOrder = index,
				Text = if tier then tier.Name else "None",
				TextSize = 15,
				TextScaled = true,
				Parent = ladder,
			}, function()
				save(function(draft)
					draft.KeepFrom = TIER_IDS[index + 1]
				end)
			end)
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 15, Parent = chip })
			UIKit.create("UIPadding", {
				PaddingLeft = UDim.new(0, 3),
				PaddingRight = UDim.new(0, 3),
				PaddingTop = UDim.new(0, 10),
				PaddingBottom = UDim.new(0, 10),
				Parent = chip,
			})
			-- Rarities that can be sold are lit in their own colour with white inked text; the kept
			-- ones are quiet dark chips whose names keep a light hint of their colour (Dec 10: tinted
			-- names on the old chips were unreadable).
			if lit then
				UIKit.skinChunky(chip, tint:Lerp(Color3.new(0, 0, 0), 0.08))
				chip.TextColor3 = Color3.new(1, 1, 1)
			else
				UIKit.skinButton(chip, "Dark")
				chip.TextColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.55)
			end
			local stroke = chip:FindFirstChild("InkBorder") :: UIStroke?
			if stroke then
				stroke.Color = if chosen then Color3.new(1, 1, 1) else UIKit.Ink
				stroke.Thickness = if chosen then 3 else 2
			end
		end
		-- From the same index as the chips, so an unknown saved value can't disagree with them.
		local fromTier = RarityConfig.Tiers[sellTop + 1]
		local fromName = if fromTier then fromTier.Name else ""
		local firstName = RarityConfig.Tiers[1].Name
		local topTier = RarityConfig.Tiers[sellTop]
		local range = if sellTop <= 1 then firstName elseif topTier then `{firstName} to {topTier.Name}` else firstName
		line(
			if sellTop <= 0
				then "No rarity is sold: pick the rarest you're happy to sell."
				else `Sells weak {range} finds. {fromName} and rarer are always kept.`,
			if sellTop <= 0 then colors.SubText else KEEP_COLOR,
			17
		)

		local protect = UIKit.create("Frame", {
			Name = "Protect",
			LayoutOrder = nextOrder(),
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 0, ROW_HEIGHT),
			Parent = body,
		}, {
			UIKit.create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
		})
		switchCard(protect, 1, "Sell mutations", not rules.KeepMutated, function(on)
			save(function(draft)
				draft.KeepMutated = not on
			end)
		end)
		switchCard(protect, 2, "Sell Huge & Titanic", not rules.ProtectSized, function(on)
			save(function(draft)
				draft.ProtectSized = not on
			end)
		end)
		line("Never sold: new discoveries, new variants, favorites, locked and placed relics.", colors.SubText, 15)

		local text, color = nextFindLine()
		if text ~= "" then
			line(text, color, 18)
		end
	end

	local function load()
		task.spawn(function()
			local okInventory, inventory = pcall(function()
				return GetInventory:InvokeServer()
			end)
			local okCodex, codex = pcall(function()
				return GetCodex:InvokeServer()
			end)
			if okCodex and type(codex) == "table" then
				discovered = codex.Discovered or {}
			end
			if okInventory and type(inventory) == "table" then
				state = inventory
				render()
			end
		end)
	end

	-- The rarity chips go to two rows on phones: rebuild if that switches while the menu is open.
	UIKit.watchCompact(function()
		if panel.Visible then
			render()
		end
	end)

	return {
		Open = function()
			UIKit.show(panel)
			load()
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return AutoSellPanel
