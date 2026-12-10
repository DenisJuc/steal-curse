-- Players walk through each other (Denis, Dec 10: no pushing). Every character part goes into the
-- "Players" collision group, which does not collide with itself; the world still collides.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

local GROUP = "Players"

local CharacterCollisionService = {}

local function setGroup(instance: Instance)
	-- Tools keep their group: a dropped tool's handle must still collide with players.
	if instance:IsA("BasePart") and not instance:FindFirstAncestorWhichIsA("Tool") then
		instance.CollisionGroup = GROUP
	end
end

local function onCharacter(character: Model)
	for _, descendant in character:GetDescendants() do
		setGroup(descendant)
	end
	-- Accessories and tools arrive after the character.
	character.DescendantAdded:Connect(setGroup)
end

local function onPlayer(player: Player)
	if player.Character then
		onCharacter(player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)
end

function CharacterCollisionService.Init()
	if not PhysicsService:IsCollisionGroupRegistered(GROUP) then
		PhysicsService:RegisterCollisionGroup(GROUP)
	end
	PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
end

return CharacterCollisionService
