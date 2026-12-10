-- Spirit Wardrobe try-on: while the Wardrobe is open, the item the player taps shows on their own
-- character only, on this client (other players keep seeing what is worn). PlayerTitles,
-- SpiritLantern and RebirthWisps ask here before using the replicated attributes.
--   Title    a title text, or false for no title
--   Lantern  a lantern id (the lantern also glows in town while the Wardrobe is open)
--   Look     a rebirth companion look ("Seals" / "Lanterns"); shown with at least one companion

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientSettings = require(ReplicatedStorage.Shared.ClientSettings)

local WardrobePreview = {}

local changed = Instance.new("BindableEvent")
-- Fires with the kind that changed ("Title", "Lantern", "Look" or "All").
WardrobePreview.Changed = changed.Event

local state: { Active: boolean, Title: (string | boolean)?, Lantern: string?, Look: string? } = {
	Active = false,
}

function WardrobePreview.SetActive(active: boolean)
	if state.Active == active then
		return
	end
	state.Active = active
	if not active then
		state.Title, state.Lantern, state.Look = nil, nil, nil
	end
	changed:Fire("All")
end

function WardrobePreview.IsActive(): boolean
	return state.Active
end

-- Try `value` on for `kind`; nil puts back what is worn.
function WardrobePreview.Set(kind: "Title" | "Lantern" | "Look", value: any)
	if not state.Active then
		return
	end
	(state :: any)[kind] = value
	changed:Fire(kind)
end

local function mine(player: Player): boolean
	return state.Active and player == Players.LocalPlayer
end

-- The title to show over `player` (nil for none).
function WardrobePreview.Title(player: Player, actual: string?): string?
	if mine(player) and state.Title ~= nil then
		return if type(state.Title) == "string" then state.Title else nil
	end
	return actual
end

function WardrobePreview.Lantern(player: Player, actual: string): string
	return if mine(player) and state.Lantern then state.Lantern else actual
end

-- True while the local lantern should glow even in town (the Wardrobe shows it off).
function WardrobePreview.ShowLantern(player: Player): boolean
	return mine(player)
end

function WardrobePreview.Look(player: Player, actual: string): string
	return if mine(player) and state.Look then state.Look else actual
end

-- Rebirth count the companions are built from: a look being tried on shows as it would once
-- unlocked (Shrine Lanterns with their Rebirth 5 group), and always at least one companion.
function WardrobePreview.Rebirths(player: Player, actual: number): number
	if mine(player) and state.Look then
		return math.max(actual, 1, ClientSettings.rebirthsFor("RebirthLook", state.Look))
	end
	return actual
end

return WardrobePreview
