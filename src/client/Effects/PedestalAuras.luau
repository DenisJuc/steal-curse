-- Premade auras (RelicAura) on relics shown on pedestals. The server tags each RelicDisplay part
-- with RelicId, Size and DisplayScale (PedestalVisuals); this puts on the relic's approved effect
-- from RelicVfxPicks (with its Style tweaks), boosts it for Huge / Titanic and layers the Titanic
-- extra. Relics without a pick fall back to the older RelicVfx recipe / tier aura. An exclusive
-- variant (MutationConfig.Exclusive with an Aura, e.g. the Starter Pack's Moonlit) wears that aura
-- instead of the relic's pick, read from the part's Mutation attribute. Only the nearest MAX_ACTIVE displays (fewer on Low effects) within RANGE studs
-- of the camera carry an aura, so a crowded server stays cheap. Visual only. A player's floating
-- relic (CosmeticEquipService "FloatingRelic") gets its aura the same way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MutationConfig = require(ReplicatedStorage.Shared.MutationConfig)
local RelicConfig = require(ReplicatedStorage.Shared.RelicConfig)
local RelicModels = require(ReplicatedStorage.Shared.RelicModels)
local RelicVfx = require(ReplicatedStorage.Shared.RelicVfx)
local RelicVfxPicks = require(ReplicatedStorage.Shared.RelicVfxPicks)
local SizeConfig = require(ReplicatedStorage.Shared.SizeConfig)
local Settings = require(script.Parent.Parent.Settings)
local RelicAura = require(script.Parent.RelicAura)

local PedestalAuras = {}

-- Template names in ReplicatedStorage.VFX.Auras (assets/VFX/Auras). Common / Uncommon: none.
PedestalAuras.ByTier = {
	Rare = "Aura_Rare",
	Epic = "Aura_Epic",
	Legendary = "Aura_Legendary",
	Mythic = "Aura_Mythic",
	Ethereal = "Aura_Mythic",
	Celestial = "Aura_Celestial",
	Cosmic = "Aura_Cosmic",
} :: { [string]: string }
PedestalAuras.TitanicExtra = "Aura_TitanicExtra"
-- Common / Uncommon Titanic and Huge relics still get a glow: the Rare aura.
local SIZED_FALLBACK = "Rare"
local BOOST = { Huge = 1.25, Titanic = 1.5 }

local RANGE = 140
-- Auras at once, nearest first. Measured Dec 4 (review M5): 12 Titanic Cosmic / Celestial auras
-- are about 395 emitters and 3,900 live particles; Low effects (phones by default) keep 6 and
-- drop the Titanic extra layer.
local MAX_ACTIVE = { Full = 12, Low = 6 }
local REFRESH_SECONDS = 0.5

type Entry = { Part: BasePart, Handles: { RelicAura.Handle } }
type Pick = {
	Template: Instance,
	Boost: number,
	Scale: number?,
	Tint: Color3?,
	TintStrength: number?,
	Density: number?,
	Upright: boolean?,
	Lift: number?,
}

-- Position of each modelled relic within its tier (roster order), so a tier walks its aura pool.
local tierIndex: { [string]: number }? = nil
local function indexOf(relicId: string): number?
	if not tierIndex then
		local built, counts = {}, {}
		for _, relic in RelicConfig.Relics do
			if RelicModels.has(relic.Id) then
				counts[relic.Tier] = (counts[relic.Tier] or 0) + 1
				built[relic.Id] = counts[relic.Tier] - 1
			end
		end
		tierIndex = built
	end
	return (tierIndex :: any)[relicId]
end

-- Modelled relics get their own recipe (RelicVfx); placeholders keep the shared tier aura.
local function recipeFor(relic: RelicConfig.Relic, size: string?): { Pick }?
	if not RelicModels.has(relic.Id) then
		return nil
	end
	local list = {}
	for _, layer in RelicVfx.layers(relic :: any, size, indexOf(relic.Id)) do
		local template = RelicAura.template(layer.Template)
		if template then
			table.insert(list, {
				Template = template,
				Boost = layer.Boost,
				Tint = if layer.Tint then Color3.fromHex(layer.Tint) else nil,
				TintStrength = layer.TintStrength,
				Density = layer.Density,
			})
		end
	end
	return list
end

local displays: { [BasePart]: true } = {}
local active: { [BasePart]: Entry } = {}

-- The approved per-relic effect (RelicVfxPicks). Style values were tuned on 1x review models, so the
-- absolute ones (Scale, Lift) follow the display's own scale; size-derived scaling already does.
local function pickFor(relic: RelicConfig.Relic, part: BasePart, size: string?): { Pick }?
	local effect = RelicVfxPicks.effectFor(relic.Id)
	local template = effect and RelicAura.template(effect)
	if not (effect and template) then
		return nil
	end
	local style = RelicVfxPicks.styleFor(relic.Id, effect) or {}
	local displayScale = part:GetAttribute("DisplayScale")
	local k = if type(displayScale) == "number" and displayScale > 0 then displayScale else 1
	local list: { Pick } = {
		{
			Template = template,
			Boost = (style.Boost or 1) * (BOOST[size :: any] or 1),
			Scale = if style.Scale then style.Scale * k else nil,
			Density = style.Density,
			Tint = style.Tint,
			TintStrength = style.TintStrength,
			Upright = style.Upright,
			Lift = if style.Lift then style.Lift * k else nil,
		},
	}
	if size == "Titanic" and not Settings.LowEffects() then
		local extra = RelicAura.template(PedestalAuras.TitanicExtra)
		if extra then
			table.insert(list, { Template = extra, Boost = 1 })
		end
	end
	return list
end

-- An exclusive variant's own aura (MutationConfig.auraFor), sized like a pick, or nil.
local function exclusiveFor(part: BasePart, size: string?): { Pick }?
	local layers = MutationConfig.auraFor(part:GetAttribute("Mutation") :: any)
	if not layers then
		return nil
	end
	local displayScale = part:GetAttribute("DisplayScale")
	local k = if type(displayScale) == "number" and displayScale > 0 then displayScale else 1
	local list: { Pick } = {}
	for _, layer in layers do
		local template = RelicAura.template(layer.Effect)
		if template then
			table.insert(list, {
				Template = template,
				Boost = (layer.Boost or 1) * (BOOST[size :: any] or 1),
				Scale = if layer.Scale then layer.Scale * k else nil,
				Density = layer.Density,
				Tint = if layer.Tint then Color3.fromHex(layer.Tint) else nil,
				TintStrength = layer.TintStrength,
				Lift = if layer.Lift then layer.Lift * k else nil,
			})
		end
	end
	if #list == 0 then
		return nil
	end
	if size == "Titanic" and not Settings.LowEffects() then
		local extra = RelicAura.template(PedestalAuras.TitanicExtra)
		if extra then
			table.insert(list, { Template = extra, Boost = 1 })
		end
	end
	return list
end

local function templatesFor(part: BasePart): { Pick }
	local relic = RelicConfig.ById[part:GetAttribute("RelicId") :: any]
	if not relic then
		return {}
	end
	local size = part:GetAttribute("Size")
	local exclusive = exclusiveFor(part, size :: any)
	if exclusive then
		return exclusive
	end
	local picked = pickFor(relic, part, size :: any)
	if picked then
		return picked
	end
	-- Deliberately bare relics stay bare unless they rolled Huge / Titanic (the sized glow below).
	if RelicVfxPicks.isNone(relic.Id) and size ~= "Huge" and size ~= "Titanic" then
		return {}
	end
	local recipe = if RelicVfxPicks.isNone(relic.Id) then nil else recipeFor(relic, size :: any)
	if recipe then
		return recipe
	end
	local tier = relic.Tier
	if not PedestalAuras.ByTier[tier] and (size == "Huge" or size == "Titanic") then
		tier = SIZED_FALLBACK
	end
	local list = {}
	local name = PedestalAuras.ByTier[tier]
	local main = name and RelicAura.template(name)
	-- The relic part is already scaled for its size, so the boost only adds extra presence.
	local boost = BOOST[size :: any] or 1
	if main then
		table.insert(list, { Template = main, Boost = boost })
	end
	if size == "Titanic" and not Settings.LowEffects() then
		local extra = RelicAura.template(PedestalAuras.TitanicExtra)
		if extra then
			table.insert(list, { Template = extra, Boost = 1 })
		end
	end
	return list
end

local function activate(part: BasePart)
	local handles = {}
	local low = Settings.LowEffects()
	-- AuraBoost: an extra size factor (the hub's giant champion relic tones its aura down with it).
	local auraBoost = part:GetAttribute("AuraBoost")
	local extra = if type(auraBoost) == "number" and auraBoost > 0 then auraBoost else 1
	-- A Huge / Titanic model is already SizeConfig.Scale bigger, and every aura path grows with
	-- the model (size-derived scale, or Scale x DisplayScale) and THEN takes the size boost on top:
	-- x2 for a Huge and x3.3 for a Titanic (x4 on the Great Altar). The wide burst effects then
	-- filled the whole base with white (Dec 13). Undo the model growth here so a sized aura is the
	-- normal one times its size boost only (x1.25 / x1.5).
	extra /= SizeConfig.scaleOf(part:GetAttribute("Size") :: any)
	for _, item in templatesFor(part) do
		table.insert(
			handles,
			RelicAura.attach(part, item.Template, {
				Boost = item.Boost * extra,
				Scale = item.Scale,
				Low = low,
				Tint = item.Tint,
				TintStrength = item.TintStrength,
				Density = item.Density,
				Upright = item.Upright,
				Lift = item.Lift,
			})
		)
	end
	active[part] = { Part = part, Handles = handles }
end

local function deactivate(part: BasePart)
	local entry = active[part]
	if entry then
		for _, handle in entry.Handles do
			handle:Destroy()
		end
		active[part] = nil
	end
end

local function track(item: Instance)
	if item:IsA("BasePart") and (item.Name == "RelicDisplay" or item.Name == "FloatingRelic") then
		displays[item] = true
		item.AncestryChanged:Connect(function()
			if not item:IsDescendantOf(workspace) then
				displays[item] = nil
				deactivate(item)
			end
		end)
	end
end

local function hasAura(part: BasePart): boolean
	local relic = RelicConfig.ById[part:GetAttribute("RelicId") :: any]
	if not relic then
		return false
	end
	local size = part:GetAttribute("Size")
	if size == "Huge" or size == "Titanic" or RelicVfxPicks.effectFor(relic.Id) ~= nil then
		return true
	end
	if MutationConfig.auraFor(part:GetAttribute("Mutation") :: any) then
		return true
	end
	if RelicVfxPicks.isNone(relic.Id) then
		return false
	end
	return RelicModels.has(relic.Id) or PedestalAuras.ByTier[relic.Tier] ~= nil
end

local function refresh()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local from = camera.CFrame.Position
	local nearby = {}
	for part in displays do
		local distance = (part.Position - from).Magnitude
		if distance <= RANGE and hasAura(part) then
			table.insert(nearby, { Part = part, Distance = distance })
		end
	end
	table.sort(nearby, function(a, b)
		return a.Distance < b.Distance
	end)
	local want: { [BasePart]: true } = {}
	local cap = if Settings.LowEffects() then MAX_ACTIVE.Low else MAX_ACTIVE.Full
	for i = 1, math.min(#nearby, cap) do
		want[nearby[i].Part] = true
	end
	for part in active do
		if not want[part] then
			deactivate(part)
		end
	end
	for part in want do
		if not active[part] then
			activate(part)
		end
	end
end

function PedestalAuras.Start()
	if not Config.RelicAuras then
		return
	end
	for _, item in workspace:GetDescendants() do
		track(item)
	end
	workspace.DescendantAdded:Connect(track)
	-- "Effects" is the setting key (LowEffects() reads it): watching "LowEffects" never fired.
	Settings.Watch("Effects", function()
		for part in active do
			deactivate(part)
		end
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(REFRESH_SECONDS)
		end
	end)
end

return PedestalAuras
