-- Zone events on the client (ZoneEventService publishes them on workspace attributes):
--   a banner when it starts and a chat line when it ends; one of each per running event. The buff
--   counts for everyone anywhere (Dec 8), so the tall sky beam over the event's area went too
--   (Dec 11, Denis: "remove this ray from the sky from events, we don't need them anymore").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Sounds = require(script.Parent.Parent.Sounds)
local EventBanner = require(script.Parent.Parent.UI.EventBanner)

local ZoneBeacon = {}

type Event = typeof(Config.ZoneEvents.Events[1])

local function rgb(values: { number }): Color3
	return Color3.fromRGB(values[1], values[2], values[3])
end

local function chat(text: string, color: Color3)
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	if general and general:IsA("TextChannel") then
		general:DisplaySystemMessage(`<font color="#{color:ToHex()}"><b>{text}</b></font>`)
	end
end

function ZoneBeacon.Start()
	-- Bought events stack, so several can run at once (ZoneEventEnds_<Id> is set while it runs).
	local running: { [string]: boolean } = {}

	local function started(event: Event)
		-- The buff counts for everyone, wherever they are (Dec 8), so the banner names no zone.
		local color = rgb(event.Color)
		local icon = nil
		for _, entry in Config.Shop.Events do
			if entry.Event == event.Id then
				icon = entry.Icon
			end
		end
		local minutes = Format.duration(Config.ZoneEvents.Duration)
		EventBanner.Show(event.Name, function(): string?
			local ends = workspace:GetAttribute(`ZoneEventEnds_{event.Id}`)
			local left = if type(ends) == "number" then ends - workspace:GetServerTimeNow() else 0
			if left < 20 then
				return nil
			end
			-- Shown late (a menu was open): what is left of it.
			local time = if left > Config.ZoneEvents.Duration - 10 then minutes else `{Format.duration(left)} left`
			return `{event.Effect} for everyone  \u{00B7}  {time}`
		end, color, icon)
		chat(`{event.Name}! {event.Effect} for everyone in the server, anywhere, for {minutes}.`, color)
		Sounds.Play("EventStart")
	end

	local function refresh()
		for _, event in Config.ZoneEvents.Events do
			local now = type(workspace:GetAttribute(`ZoneEventEnds_{event.Id}`)) == "number"
			if now and not running[event.Id] then
				running[event.Id] = true
				started(event)
			elseif not now and running[event.Id] then
				running[event.Id] = nil
				chat(`The {event.Name} fades.`, rgb(event.Color))
			end
		end
	end

	for _, event in Config.ZoneEvents.Events do
		workspace:GetAttributeChangedSignal(`ZoneEventEnds_{event.Id}`):Connect(refresh)
	end
	refresh()
end

return ZoneBeacon
