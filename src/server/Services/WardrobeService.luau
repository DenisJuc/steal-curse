-- Who has the Spirit Wardrobe open, so everyone sees the wardrobe rise behind them (Denis, Dec 10).
-- The client says open/closed through WardrobeOpen; the server mirrors it as the replicated player
-- attribute "InWardrobe" (true or nil). Other clients build the wardrobe from it
-- (DressingRoom.ShowFor); the owner's camera and try-on stay on their own client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteGuard = require(script.Parent.RemoteGuard)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local WardrobeOpen = Remotes:WaitForChild("WardrobeOpen") :: RemoteEvent

local WardrobeService = {}

-- At most one open/close change per player this often: every change rebuilds the wardrobe on
-- every nearby client, so spam must not reach them.
local MIN_CHANGE_SECONDS = 0.8
local lastChange: { [Player]: number } = {}
local wanted: { [Player]: boolean } = {}
local pending: { [Player]: boolean } = {}

local function onOpen(player: Player, open: any)
	if type(open) ~= "boolean" then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if open and (not humanoid or humanoid.Health <= 0) then
		return
	end
	-- Recorded first: a close that arrives while an open is still waiting cancels it.
	wanted[player] = open
	local value = if open then true else nil
	if player:GetAttribute("InWardrobe") == value then
		return
	end
	-- Opening is throttled (applied once the wait is over, if still wanted); closing always goes
	-- through so a wardrobe never sticks open.
	local wait = MIN_CHANGE_SECONDS - (os.clock() - (lastChange[player] or -math.huge))
	if open and wait > 0 then
		if not pending[player] then
			pending[player] = true
			task.delay(wait, function()
				pending[player] = nil
				local alive = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if wanted[player] == true and player.Parent and alive and alive.Health > 0 then
					lastChange[player] = os.clock()
					player:SetAttribute("InWardrobe", true)
				end
			end)
		end
		return
	end
	lastChange[player] = os.clock()
	player:SetAttribute("InWardrobe", value)
end

local function onPlayer(player: Player)
	-- A new life starts with the wardrobe shut (the client closes its menu when the character goes).
	player.CharacterAdded:Connect(function(character)
		wanted[player] = false
		player:SetAttribute("InWardrobe", nil)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid then
			-- Dying shuts it at once (the client's close may never arrive).
			humanoid.Died:Connect(function()
				wanted[player] = false
				player:SetAttribute("InWardrobe", nil)
			end)
		end
	end)
end

function WardrobeService.Init()
	RemoteGuard.Event(WardrobeOpen, onOpen, "Settings")
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lastChange[player] = nil
		wanted[player] = nil
		pending[player] = nil
	end)
end

return WardrobeService
