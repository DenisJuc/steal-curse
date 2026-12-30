-- Old Skills list (kept as a fallback for the tree, Config.SkillTreeUI = false) (GDD 6.6): three branch tabs (Resonance, Sanctuary, Binding Arts), one row per node
-- with its rank, what it does now and at the next rank, and one price button that buys 1, 10 or
-- Max ranks (the x1 / x10 / Max toggle above the list).
-- Costs come from SkillConfig (shared with the server); the server re-checks every purchase and
-- answers with the fresh ranks.
-- Feel: rows pop in one after another when the menu opens (MenuMotion "PopIn") or the tab changes; a purchase flashes
-- the row gold, springs its rank bar forward and plays the upgrade sound (plus a shine when the
-- node maxes); buttons you can't afford shake "no" (Toasts says how much CE is missing).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Formulas = require(ReplicatedStorage.Shared.Formulas)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)

local function coreLuckCostOverride(): SkillConfig.CostOverride?
	return BalanceTrials.coreLuckCostOverride()
end
local Motion = require(script.Parent.Motion)
local Spring = require(script.Parent.Spring)
local Toasts = require(script.Parent.Toasts)
local UIKit = require(script.Parent.UIKit)
local Sounds = require(script.Parent.Parent.Sounds)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SkillAction = Remotes:WaitForChild("SkillAction") :: RemoteFunction

local SkillTreePanel = {}

local ROW_HEIGHT = 84
local MODE_HEIGHT = 40
local LIST_TOP = UIKit.TAB_HEIGHT + 8 + MODE_HEIGHT + 8
local STAGGER = 0.045
local BUTTON_WIDTH = 168
local BUTTON_HEIGHT = 56
local BUY_MODES = { { Id = "One", Text = "x1" }, { Id = "Ten", Text = "x10" }, { Id = "Max", Text = "Max" } }
-- What each mode asks the server for (SkillAction "Buy", nodeId, 1 | 10 | "Max").
local BUY_AMOUNTS: { [string]: any } = { One = 1, Ten = 10, Max = "Max" }

local function percent(value: number): string
	return `{Format.number(value * 100)}%`
end

-- What a node does at `rank`, in a few words.
local function effectText(nodeId: string, rank: number): string
	if nodeId == "CoreLuck" then
		local trial = BalanceTrials.current()
		return `x{Format.number(Formulas.coreLuck(rank, if trial then trial.LuckDivisor else nil))} luck`
	elseif nodeId == "ScanSpeed" then
		return `scan every {Format.seconds(SkillConfig.scanInterval(rank))}`
	elseif nodeId == "MutationResonance" then
		if rank <= 0 then
			return "no mutations"
		end
		local unlocked = 0
		for _, mutation in MutationConfig.Mutations do
			if mutation.UnlockRank <= rank then
				unlocked += 1
			end
		end
		local chance = MutationConfig.ChanceAt(rank)
		local cosmic = MutationConfig.chanceFor(chance, "Cosmic")
		return `{percent(chance)} mutated, more on Mythic+ (Cosmic {percent(cosmic)}), {unlocked} variant{if unlocked == 1 then "" else "s"}`
	elseif nodeId == "EnergyConduction" then
		return `+{percent(SkillConfig.incomeBonus(rank))} income`
	elseif nodeId == "SpiritMerchant" then
		return `+{percent(SkillConfig.sellBonus(rank))} sell value`
	elseif nodeId == "SpiritReservoir" then
		return `offline up to {Format.duration(SkillConfig.offlineCapSeconds(rank))}`
	elseif nodeId == "SpiritSight" then
		return `see {Format.number(SkillConfig.sightRange(rank))} studs, pulse {Format.seconds(SkillConfig.pulseCooldown(rank))}`
	elseif nodeId == "BindingEfficiency" then
		return `bind in {Format.seconds(SkillConfig.holdSeconds(rank))}`
	elseif nodeId == "ResonantHarvest" then
		return `+{percent(SkillConfig.harvestMultiplier(rank) - 1)} bonus finds`
	elseif nodeId == "SpiritHaven" then
		return `up to {SkillConfig.signalMax(rank)} spirits at once`
	elseif nodeId == "SpiritLure" then
		return `a new spirit every {Format.seconds(SkillConfig.signalRegenSeconds(rank))}`
	elseif nodeId == "SwiftStep" then
		return `walk speed {Format.number(SkillConfig.walkSpeed(rank))}`
	elseif nodeId == "PedestalMastery" then
		return `+{percent(rank * SkillConfig.Effects.IncomePerMasteryRank)} pedestal income`
	elseif nodeId == "HugeAttunement" then
		return `Huge chance x{Format.number(SkillConfig.hugeChanceMult(rank))}`
	elseif nodeId == "TitanicAttunement" then
		return `Titanic chance x{Format.number(SkillConfig.titanicChanceMult(rank))}`
	elseif nodeId == "Kindred" then
		return `+{percent(Config.Friends.LuckPerFriend + SkillConfig.kindredBonus(rank))} luck per friend`
	end
	return ""
end

SkillTreePanel.effectText = effectText

-- What rank `rank` gives in a few characters, for the tiles of the Upgrades map ("x3.8", "+14%").
function SkillTreePanel.valueText(nodeId: string, rank: number): string
	if nodeId == "CoreLuck" then
		local trial = BalanceTrials.current()
		return `x{Format.number(Formulas.coreLuck(rank, if trial then trial.LuckDivisor else nil))}`
	elseif nodeId == "ScanSpeed" then
		return Format.seconds(SkillConfig.scanInterval(rank))
	elseif nodeId == "MutationResonance" then
		return percent(MutationConfig.ChanceAt(rank))
	elseif nodeId == "EnergyConduction" then
		return `+{percent(SkillConfig.incomeBonus(rank))}`
	elseif nodeId == "SpiritMerchant" then
		return `+{percent(SkillConfig.sellBonus(rank))}`
	elseif nodeId == "SpiritReservoir" then
		return Format.duration(SkillConfig.offlineCapSeconds(rank))
	elseif nodeId == "SpiritSight" then
		return `{Format.number(SkillConfig.sightRange(rank))} studs`
	elseif nodeId == "BindingEfficiency" then
		return Format.seconds(SkillConfig.holdSeconds(rank))
	elseif nodeId == "ResonantHarvest" then
		return `+{percent(SkillConfig.harvestMultiplier(rank) - 1)}`
	elseif nodeId == "SpiritHaven" then
		return `up to {SkillConfig.signalMax(rank)}`
	elseif nodeId == "SpiritLure" then
		return Format.seconds(SkillConfig.signalRegenSeconds(rank))
	elseif nodeId == "SwiftStep" then
		return `speed {Format.number(SkillConfig.walkSpeed(rank))}`
	elseif nodeId == "PedestalMastery" then
		return `+{percent(rank * SkillConfig.Effects.IncomePerMasteryRank)}`
	elseif nodeId == "HugeAttunement" then
		return `x{Format.number(SkillConfig.hugeChanceMult(rank))}`
	elseif nodeId == "TitanicAttunement" then
		return `x{Format.number(SkillConfig.titanicChanceMult(rank))}`
	elseif nodeId == "Kindred" then
		return `+{percent(Config.Friends.LuckPerFriend + SkillConfig.kindredBonus(rank))}`
	end
	return ""
end

type RowParts = { Card: Frame, Fill: Frame, Rank: TextLabel, MaxRank: number }

function SkillTreePanel.Start(screen: ScreenGui): { Toggle: () -> (), SetVisible: (boolean) -> () }
	local player = Players.LocalPlayer
	local colors = UIKit.Colors
	local ranks: { [string]: number } = {}
	local branch = SkillConfig.Branches[1].Id
	local costButtons: { any } = {}
	local buyMode = "One"
	local rows: { [string]: RowParts } = {}
	local popNext = false

	local panel, content =
		UIKit.modal(screen, "SkillsMenu", "SKILLS", colors.Accent, Vector2.new(560, 620), "Upgrades")

	local tabs = UIKit.create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, UIKit.TAB_HEIGHT),
		Parent = content,
	}, {
		UIKit.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	})
	local list = UIKit.scrollList(content, 6)
	list.Position = UDim2.fromOffset(0, LIST_TOP)
	list.Size = UDim2.new(1, 0, 1, -LIST_TOP)
	list.ScrollBarImageColor3 = colors.Trim

	local render: () -> ()
	local tabButtons: { [string]: TextButton } = {}
	for index, each in SkillConfig.Branches do
		tabButtons[each.Id] = UIKit.button({
			Text = each.Name,
			TextSize = 15,
			LayoutOrder = index,
			Size = UDim2.new(1 / #SkillConfig.Branches, -4, 1, 0),
			Parent = tabs,
		}, function()
			if branch == each.Id then
				return
			end
			branch = each.Id
			popNext = true
			render()
		end)
	end

	-- Prices each row's button for the buy mode: x10 and Max buy as many ranks as CE allows (up to
	-- 10 / the cap), like the server; with none affordable the button shows the next rank's price.
	local function refreshAffordability()
		local ce = player:GetAttribute("CE") or 0
		for _, entry in costButtons do
			local count, cost = 1, entry.OneCost
			if buyMode ~= "One" then
				local limit = if buyMode == "Ten" then math.min(10, entry.Remaining) else entry.Remaining
				local bought, total = SkillConfig.affordable(entry.Node, entry.Rank, ce, limit, entry.Override, player:GetAttribute("Rebirths") or 0)
				if bought > 0 then
					count, cost = bought, total
				end
			end
			UIKit.setPrice(entry.Button, `+{count}`, cost)
			UIKit.setAffordable(entry.Button, ce + 1e-9 >= cost, cost)
		end
	end
	UIKit.tabBar(content, BUY_MODES, buyMode, function(id)
		buyMode = id
		refreshAffordability()
	end, {
		Name = "BuyMode",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, UIKit.TAB_HEIGHT + 8),
		Size = UDim2.fromOffset(204, MODE_HEIGHT),
	})

	-- Celebrates the rows whose rank went up (rows were just rebuilt by render).
	local function celebrate(before: { [string]: number })
		for nodeId, parts in rows do
			local old = before[nodeId] or 0
			local new = ranks[nodeId] or 0
			if new <= old then
				continue
			end
			parts.Fill.Size = UDim2.fromScale(math.clamp(old / parts.MaxRank, 0, 1), 1)
			Spring.target(parts.Fill, 3, 0.6, { Size = UDim2.fromScale(math.clamp(new / parts.MaxRank, 0, 1), 1) })
			Motion.purchased(parts.Card)
			Motion.punch(parts.Rank, 3)
			if new >= parts.MaxRank then
				Motion.shine(parts.Card, 0.9)
				Sounds.Play("Shine")
			end
		end
	end

	-- The buy button last pressed, for the refused cue.
	local pressed: GuiButton? = nil
	local function send(action: string, ...: any)
		local args = table.pack(...)
		-- Ranks before the call: the Skill_<id> attribute usually lands before the reply, so a copy
		-- taken after it would already hold the new rank and the buy would look refused.
		local before = table.clone(ranks)
		task.spawn(function()
			local ok, result = pcall(function()
				return SkillAction:InvokeServer(action, table.unpack(args, 1, args.n))
			end)
			if ok and type(result) == "table" and type(result.State) == "table" then
				ranks = result.State.Ranks or ranks
				render()
				if action == "Buy" then
					if result.Ok then
						celebrate(before)
					elseif pressed and pressed.Parent then
						-- Refused by the server (spent elsewhere, capped): same cue as the tree.
						Motion.deny(pressed)
						if type(result.Message) == "string" then
							Toasts.Show(result.Message)
						end
					end
				end
			end
		end)
	end

	function render()
		costButtons = {}
		rows = {}
		for id, tab in tabButtons do
			UIKit.skinTab(tab, id == branch)
		end
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local order = 0
		local rebirths = player:GetAttribute("Rebirths") or 0
		for _, node in SkillConfig.Nodes do
			if node.Branch ~= branch then
				continue
			end
			if not BalanceTrials.skillNodeEnabled(node.Id) then
				continue
			end
			order += 1
			local rank = ranks[node.Id] or 0
			local trialMax = BalanceTrials.skillMaxRank(node.Id, rebirths)
			local maxed = rank >= trialMax
			local slot = UIKit.slot(list, node.Id, UDim2.new(1, -10, 0, ROW_HEIGHT), order)
			local card = UIKit.create("Frame", {
				Name = "Card",
				BackgroundColor3 = colors.Card,
				Parent = slot,
			}, {
				UIKit.corner(10),
				UIKit.stroke(if maxed then colors.Gold else colors.Trim, 1.5, if maxed then 0.2 else 0.7),
				UIKit.create("UIGradient", {
					Rotation = 90,
					Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 145, 160)),
				}),
			})
			UIKit.fill(card)
			UIKit.create("Frame", {
				Name = "Spine",
				Position = UDim2.fromOffset(0, 10),
				Size = UDim2.new(0, 3, 1, -20),
				BackgroundColor3 = if maxed then colors.Gold else colors.Accent,
				BorderSizePixel = 0,
				Parent = card,
			}, { UIKit.corner(2) })
			local textWidth = UDim2.new(1, -(12 + BUTTON_WIDTH + 20), 0, 0)
			UIKit.label({
				Text = node.Name,
				TextSize = 21,
				Position = UDim2.fromOffset(12, 8),
				Size = textWidth + UDim2.fromOffset(-70, 26),
				Parent = card,
			})
			local rankLabel = UIKit.label({
				Name = "Rank",
				Text = `{rank}/{trialMax}`,
				TextSize = 18,
				TextColor3 = if maxed then colors.Gold else colors.SubText,
				TextXAlignment = Enum.TextXAlignment.Right,
				Position = UDim2.new(1, -(BUTTON_WIDTH + 20 + 70), 0, 8),
				Size = UDim2.fromOffset(70, 26),
				Parent = card,
			})
			-- Now -> next on one line that shrinks to fit (never cut off).
			local now = effectText(node.Id, rank)
			local effect = UIKit.label({
				Name = "Effect",
				Text = if maxed then now else `{now}  \u{2192}  {effectText(node.Id, rank + 1)}`,
				TextSize = 18,
				TextScaled = true,
				TextColor3 = colors.Cyan,
				Position = UDim2.fromOffset(12, 38),
				Size = textWidth + UDim2.fromOffset(0, 22),
				Parent = card,
			})
			UIKit.create("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 12, Parent = effect })
			local track = UIKit.create("Frame", {
				Name = "RankBar",
				Position = UDim2.new(0, 12, 1, -14),
				Size = textWidth + UDim2.fromOffset(0, 6),
				BackgroundColor3 = colors.Track,
				BorderSizePixel = 0,
				Parent = card,
			}, { UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			local fill = UIKit.create("Frame", {
				Name = "Fill",
				Size = UDim2.fromScale(math.clamp(rank / trialMax, 0, 1), 1),
				BackgroundColor3 = if maxed then colors.Gold else colors.Accent,
				BorderSizePixel = 0,
				Parent = track,
			}, {
				UIKit.create("UICorner", { CornerRadius = UDim.new(1, 0) }),
				UIKit.create("UIGradient", {
					Color = ColorSequence.new(Color3.fromRGB(200, 200, 210), Color3.new(1, 1, 1)),
				}),
			})
			rows[node.Id] = { Card = card, Fill = fill, Rank = rankLabel, MaxRank = trialMax }
			card:SetAttribute("PopIn", true)
			if popNext then
				Motion.pop(card, (order - 1) * STAGGER, 0.6)
			end

			local nodeId = node.Id
			if maxed then
				local tag = UIKit.label({
					Text = "MAXED",
					TextSize = 20,
					TextColor3 = colors.Panel,
					TextXAlignment = Enum.TextXAlignment.Center,
					BackgroundTransparency = 0,
					BackgroundColor3 = colors.Gold,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -10, 0.5, 0),
					Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT),
					Parent = card,
				})
				UIKit.corner(8).Parent = tag
				continue
			end
			local costOverride = if nodeId == "CoreLuck" then coreLuckCostOverride() else nil
			local oneCost = SkillConfig.cost(node, rank, costOverride, player:GetAttribute("Rebirths") or 0) or 0
			local upgrade: GuiButton
			upgrade = UIKit.priceButton({
				Name = "Upgrade",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT),
				TextSize = 20,
				Parent = card,
			}, "+1", oneCost, function()
				pressed = upgrade
				send("Buy", nodeId, BUY_AMOUNTS[buyMode])
			end)
			table.insert(costButtons, {
				Button = upgrade,
				Node = node,
				Rank = rank,
				Remaining = trialMax - rank,
				OneCost = oneCost,
				Override = costOverride,
			})
		end
		popNext = false
		refreshAffordability()
	end
	player:GetAttributeChangedSignal("CE"):Connect(refreshAffordability)

	return {
		Toggle = function()
			if UIKit.toggle(panel) then
				send("Get")
			end
		end,
		SetVisible = function(visible: boolean)
			if not visible then
				panel.Visible = false
			end
		end,
	}
end

return SkillTreePanel
