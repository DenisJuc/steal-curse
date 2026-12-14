-- Low-key tips in the chat now and then (Config.ChatTips): a quiet italic line in the general
-- channel, no "TIP:" and no repeats until every line was said. Off with Beginner hints off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Settings = require(script.Parent.Settings)

local ChatTips = {}

local COLOR = "#B9A8D6"

local function say(text: string)
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	if general and general:IsA("TextChannel") then
		general:DisplaySystemMessage(`<font color="{COLOR}"><i>{text}</i></font>`)
	end
end

function ChatTips.Start()
	local tips = Config.ChatTips
	if not tips or #tips.Lines == 0 then
		return
	end
	task.spawn(function()
		local random = Random.new()
		local order: { string } = {}
		task.wait(tips.FirstAfter)
		while true do
			if #order == 0 then
				order = table.clone(tips.Lines)
				random:Shuffle(order)
			end
			if Settings.Get("Hints") ~= "Off" then
				say(table.remove(order) :: string)
			end
			task.wait(random:NextNumber(tips.Every[1], tips.Every[2]))
		end
	end)
end

return ChatTips
