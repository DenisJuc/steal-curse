-- Details for a paid random shop item (Config.PaidRandom; Dec 15, Denis: "add details too").
-- Roblox's paid random items policy: before buying, show every outcome's odds as percentages and
-- what the boost changes, kept up to date while boosts run. Opened by the Details button on the
-- card; drawn over the Shop window itself (not a second menu), X goes back to the Shop.
--   Rolls / Captures: your scans, or a hunt capture (hunt luck, and missing relics weigh more).
--   Each rarity: its chance now and with the item (LuckOdds.luckWith: one already running adds
--   time, not luck). Tap a rarity for every relic in it and its Huge / Titanic chance.
--   Mutations: each one's chance per roll (a first find is never mutated). Star Fall changes these;
--   Spirit Storm and Faster Rolls only change how many rolls you get, so one column.
-- Built from the same roll context the server uses (Odds.current + RollMath). Waits for the
-- luck attributes before showing anything (the server mirrors them after the save loads).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalanceTrials = require(ReplicatedStorage.Shared.BalanceTrials)
local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local LuckOdds = require(ReplicatedStorage.Shared.LuckOdds)
local RollMath = require(ReplicatedStorage.Shared.RollMath)
local RollRules = require(ReplicatedStorage.Shared.RollRules)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local SkillConfig = require(ReplicatedStorage.Shared.SkillConfig)
local Odds = require(script.Parent.Odds)
local UIKit = require(script.Parent.UIKit)

local player = Players.LocalPlayer
local GetCodex = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GetCodex") :: RemoteFunction

local OddsPopup = {}

local ROW_HEIGHT = 40
local SUB_HEIGHT = 32

local function luckSources(): { { Name: string, Value: number } }
	local raw = player:GetAttribute("LuckSources")
	if type(raw) ~= "string" then
		return {}
	end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok and type(list) == "table" then list else {}
end

-- The luck attributes are in: before that the odds would be for 1x luck on the wrong sampler.
function OddsPopup.ready(): boolean
	return type(player:GetAttribute("FullLuck")) == "number"
		and player:GetAttribute("RaritySampler") ~= nil
		and type(player:GetAttribute("LuckSources")) == "string"
end

-- Is this item's boost already running for this player (buying again only adds time)?
local function running(effect: any): boolean
	if effect.Event then
		return Odds.eventRunning(effect.Event)
	end
	for _, entry in luckSources() do
		if type(entry) == "table" and entry.Name == effect.Source and type(entry.Value) == "number" then
			return entry.Value >= effect.Factor
		end
	end
	return false
end

local function huntLuck(): number
	local trial = BalanceTrials.current()
	return if trial and trial.Hunt and trial.Hunt.HuntLuckFactor then trial.Hunt.HuntLuckFactor else 1
end

-- The roll context now, or with the item; `capture` = a hunt capture's roll (x hunt luck).
local function contextFor(effect: any, withIt: boolean, capture: boolean): RollMath.Context
	local now = Odds.current()
	local full = player:GetAttribute("FullLuck") :: number
	local luck = full
	if withIt and effect.Kind == "Luck" then
		luck = LuckOdds.luckWith(full, luckSources(), effect.Source, effect.Factor, running(effect))
	end
	if capture then
		luck *= huntLuck()
	end
	local ctx = now
	if luck ~= full then
		local mutationRank = player:GetAttribute("MutationRank")
		ctx = RollMath.contextFor(RollRules, {
			FullLuck = luck,
			RarityFocus = (player:GetAttribute("RarityFocus") :: string?) or "MaxLuck",
			Frequency = "All",
			FrequencyRank = 0,
			MutationRank = if type(mutationRank) == "number" then mutationRank else 0,
			Sampler = now.Sampler,
		})
		ctx.MutationChance = now.MutationChance
	else
		ctx = table.clone(now)
	end
	if withIt and effect.Kind == "Mutation" and not running(effect) then
		ctx.MutationChance = math.min(1, now.MutationChance * effect.Factor)
	end
	return ctx
end

local function skillRank(id: string): number
	local value = player:GetAttribute(`Skill_{id}`)
	return if type(value) == "number" then value else 0
end

function OddsPopup.make(window: GuiObject): { Show: (name: string, title: string) -> (), Hide: () -> () }
	local bright = UIKit.Bright
	local overlay = UIKit.create("Frame", {
		Name = "OddsDetails",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Visible = false,
		Active = true,
		Parent = window,
	}, {
		UIKit.corner(22),
		UIKit.create("UIGradient", { Rotation = 90, Color = ColorSequence.new(bright.Body, bright.BodyLow) }),
	})
	local titleLabel = UIKit.label({
		Name = "Title",
		FontFace = UIKit.TitleFont,
		TextSize = 30,
		TextColor3 = bright.Text,
		Position = UDim2.fromOffset(24, 16),
		Size = UDim2.new(1, -110, 0, 40),
		ZIndex = 41,
		Parent = overlay,
	})
	local effectLabel = UIKit.label({
		Name = "Effect",
		TextSize = 17,
		TextColor3 = bright.TextSoft,
		TextWrapped = true,
		Position = UDim2.fromOffset(24, 56),
		Size = UDim2.new(1, -330, 0, 44),
		ZIndex = 41,
		Parent = overlay,
	})
	local hideFn: () -> ()
	UIKit.chunkyButton({
		Name = "Close",
		Text = "X",
		TextSize = 30,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -36, 0, 36),
		Size = UDim2.fromOffset(48, 48),
		Corner = 12,
		ZIndex = 42,
		Parent = overlay,
	}, "Red", function()
		hideFn()
	end)

	-- Rolls / Captures.
	local capture = false
	local renderFn: () -> ()
	local modeButtons: { [string]: TextButton } = {}
	local function paintModes()
		UIKit.skinChunky(modeButtons.Rolls, if capture then "Gray" else "Gold")
		UIKit.skinChunky(modeButtons.Captures, if capture then "Gold" else "Gray")
	end
	for index, mode in { "Rolls", "Captures" } do
		modeButtons[mode] = UIKit.chunkyButton({
			Name = mode,
			Text = mode,
			TextSize = 18,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -84 - (2 - index) * 116, 0, 60),
			Size = UDim2.fromOffset(108, 36),
			Corner = 10,
			ZIndex = 42,
			Parent = overlay,
		}, "Gray", function()
			capture = mode == "Captures"
			paintModes()
			renderFn()
		end)
	end
	paintModes()

	local header = UIKit.create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(24, 108),
		Size = UDim2.new(1, -48, 0, 26),
		ZIndex = 41,
		Parent = overlay,
	})
	local function headerCell(text: string, x: number, width: number): TextLabel
		return UIKit.label({
			Text = text,
			FontFace = UIKit.TitleFont,
			TextSize = 18,
			TextColor3 = bright.TextSoft,
			Position = UDim2.fromScale(x, 0),
			Size = UDim2.fromScale(width, 1),
			TextXAlignment = if x > 0 then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
			ZIndex = 41,
			Parent = header,
		})
	end
	headerCell("Rarity (tap for relics)", 0, 0.34)
	local nowHeader = headerCell("Now", 0.34, 0.33)
	local withHeader = headerCell("With it", 0.67, 0.33)

	local listHolder = UIKit.create("Frame", {
		Name = "Rows",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(19, 136),
		Size = UDim2.new(1, -38, 1, -150),
		ZIndex = 41,
		Parent = overlay,
	})
	local list = UIKit.scrollList(listHolder, 4)
	list.ZIndex = 41

	local current: string? = nil
	local expanded: { [string]: boolean } = {}
	local discovered: { [string]: any } = {}
	local lastSignature = ""

	local function cell(parent: Instance, x: number, width: number, p: number, strong: boolean, small: boolean?)
		UIKit.label({
			Text = LuckOdds.percent(p),
			FontFace = UIKit.TitleFont,
			TextSize = if small then 16 else 19,
			TextColor3 = if strong then bright.Green else bright.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromScale(x, 0),
			Size = UDim2.fromScale(width, 0.6),
			ZIndex = 42,
			Parent = parent,
		})
		UIKit.label({
			Text = Format.odds(p),
			TextSize = if small then 12 else 13,
			TextColor3 = bright.TextSoft,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromScale(x, 0.58),
			Size = UDim2.fromScale(width, 0.4),
			ZIndex = 42,
			Parent = parent,
		})
	end

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function line(height: number, indent: number, color: Color3?, onClick: (() -> ())?): GuiObject
		local frame = UIKit.create(if onClick then "TextButton" else "Frame", {
			LayoutOrder = nextOrder(),
			BackgroundColor3 = color or bright.Inset,
			BackgroundTransparency = if color then 0.55 else 0.25,
			Size = UDim2.new(1, -6 - indent, 0, height),
			ZIndex = 41,
			Parent = list,
		}, { UIKit.corner(10) })
		if onClick then
			local button = frame :: TextButton
			button.Text = ""
			button.AutoButtonColor = false
			button.Activated:Connect(onClick)
		end
		return frame
	end

	local function note(text: string)
		local label = UIKit.label({
			LayoutOrder = nextOrder(),
			Text = text,
			TextSize = 15,
			TextColor3 = bright.TextSoft,
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, -12, 0, 0),
			ZIndex = 41,
			Parent = list,
		})
		return label
	end

	local function labelIn(parent: GuiObject, text: string, color: Color3, size: number, x: number)
		UIKit.label({
			Text = text,
			FontFace = UIKit.TitleFont,
			TextSize = size,
			TextColor3 = color,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.new(0.34, -x, 1, 0),
			ZIndex = 42,
			Parent = parent,
		})
	end

	local function signature(): string
		local events = {}
		for _, event in Config.ZoneEvents.Events do
			table.insert(events, if Odds.eventRunning(event.Id) then "1" else "0")
		end
		local keys = {}
		for id in expanded do
			table.insert(keys, id)
		end
		table.sort(keys)
		local count = 0
		for _ in discovered do
			count += 1
		end
		return table.concat({
			tostring(current),
			tostring(capture),
			tostring(player:GetAttribute("FullLuck")),
			tostring(player:GetAttribute("LuckSources")),
			tostring(player:GetAttribute("MutationRank")),
			tostring(player:GetAttribute("RaritySampler")),
			table.concat(events),
			table.concat(keys, ","),
			tostring(count),
		}, "|")
	end

	local function render()
		local name = current
		local effect = if name then LuckOdds.effectOf(name) else nil
		if not effect then
			return
		end
		lastSignature = signature()
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		order = 0
		effectLabel.Text = effect.Text or ""
		if not OddsPopup.ready() then
			note("Loading your odds...")
			return
		end
		SizeConfig.syncFromTrials()
		local twoColumns = effect.Kind ~= "Rolls"
		local active = running(effect)
		nowHeader.Text = if twoColumns then "Now" else "Each roll"
		nowHeader.Size = UDim2.fromScale(if twoColumns then 0.33 else 0.66, 1)
		withHeader.Visible = twoColumns
		withHeader.Text = if active then "With it (already on)" else "With it"
		local weight = if capture then Config.Hunt.UndiscoveredWeight else Config.CodexFill.UndiscoveredWeight
		local now = contextFor(effect, false, capture)
		local with = contextFor(effect, true, capture)
		local nowTiers = LuckOdds.tierRows(now)
		local withTiers = LuckOdds.tierRows(with)
		local nowRelics, nowMutations = LuckOdds.relicRows(now, discovered, weight)
		local withRelics, withMutations = LuckOdds.relicRows(with, discovered, weight)
		local hugeMult = SkillConfig.hugeChanceMult(skillRank("HugeAttunement"))
		local titanicMult = SkillConfig.titanicChanceMult(skillRank("TitanicAttunement"))

		for index, row in nowTiers do
			local tierColor = UIKit.tierColor(row.Id)
			local open = expanded[row.Id] == true
			local frame = line(ROW_HEIGHT, 0, nil, function()
				expanded[row.Id] = if open then nil else true
				renderFn()
			end)
			labelIn(frame, `{if open then "-" else "+"} {row.Name}`, tierColor, 19, 12)
			if twoColumns then
				cell(frame, 0.34, 0.33, row.Probability, false)
				local p = withTiers[index].Probability
				cell(frame, 0.67, 0.33, p, p > row.Probability * 1.0001)
			else
				cell(frame, 0.34, 0.66, row.Probability, false)
			end
			if open then
				local withById: { [string]: number } = {}
				for _, relic in withRelics[row.Id] or {} do
					withById[relic.Id] = relic.Probability
				end
				for _, relic in nowRelics[row.Id] or {} do
					local sub = line(SUB_HEIGHT, 18, tierColor)
					labelIn(sub, if relic.Found then relic.Name else `{relic.Name} (new)`, bright.Text, 15, 14)
					if twoColumns then
						cell(sub, 0.34, 0.33, relic.Probability, false, true)
						local p = withById[relic.Id] or 0
						cell(sub, 0.67, 0.33, p, p > relic.Probability * 1.0001, true)
					else
						cell(sub, 0.34, 0.66, relic.Probability, false, true)
					end
				end
				local chances = SizeConfig.ChanceByTier[row.Id]
				if SizeConfig.enabled() and chances then
					local huge = math.min(1, (chances.Huge or 0) * hugeMult)
					local titanic = math.min(1, (chances.Titanic or 0) * titanicMult)
					note(
						`Size of a {row.Name} find: Titanic {LuckOdds.percent(titanic)}, Huge {LuckOdds.percent(huge)}, normal {LuckOdds.percent(math.max(0, 1 - huge - titanic))}. A size only drops once the relic (Common to Epic: the whole rarity) is found, and a Titanic needs a Huge of that rarity first. Luck doesn't change sizes.`
					)
				end
			end
		end

		-- Mutations per roll.
		local unlocked = RollMath.unlockedMutations(now)
		if #unlocked == 0 then
			note("Mutations: none unlocked yet (Mutation Resonance upgrade), so every find is plain.")
		else
			local header2 = line(28, 0)
			header2.BackgroundTransparency = 1
			labelIn(header2, "Mutation (per roll)", bright.TextSoft, 17, 4)
			for _, mutation in unlocked do
				local frame = line(SUB_HEIGHT, 0)
				labelIn(frame, (mutation :: any).Name or mutation.Id, UIKit.mutationColor(mutation.Id), 16, 12)
				local before = nowMutations[mutation.Id] or 0
				if twoColumns then
					cell(frame, 0.34, 0.33, before, false, true)
					local after = withMutations[mutation.Id] or 0
					cell(frame, 0.67, 0.33, after, after > before * 1.0001, true)
				else
					cell(frame, 0.34, 0.66, before, false, true)
				end
			end
		end

		local lines = {
			if capture
				then `Captures: every roll from a capture has your luck x{Format.number(huntLuck())}, and relics you haven't found weigh x{weight} inside their rarity.`
				else `Rolls: your normal rolls. Relics you haven't found weigh x{weight} inside their rarity.`,
			`After {Config.CodexFill.RepeatsBeforeMissing} repeats in a rarity that still has relics to find, the next find there is a new one. A relic's first find is never mutated.`,
			"Odds at your luck right now. Probabilities are rounded, so the numbers shown may not add up to exactly 100%.",
		}
		note(table.concat(lines, " "))
	end
	renderFn = render

	local function hide()
		current = nil
		overlay.Visible = false
	end
	hideFn = hide

	local function refresh()
		if overlay.Visible and current and signature() ~= lastSignature then
			render()
		end
	end
	for _, attribute in { "FullLuck", "LuckSources", "MutationRank", "RaritySampler", "RarityFocus" } do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	-- Events and Server Luck start and end on their own.
	task.spawn(function()
		while true do
			task.wait(2)
			refresh()
		end
	end)
	window:GetPropertyChangedSignal("Visible"):Connect(function()
		if not window.Visible then
			hide()
		end
	end)

	return {
		Show = function(name: string, title: string)
			current = name
			titleLabel.Text = `Odds: {title}`
			overlay.Visible = true
			render()
			task.spawn(function()
				local ok, codex = pcall(function()
					return GetCodex:InvokeServer()
				end)
				if ok and type(codex) == "table" and type(codex.Discovered) == "table" then
					discovered = codex.Discovered
					refresh()
				end
			end)
		end,
		Hide = hide,
	}
end

return OddsPopup
