local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local chrono = require(ReplicatedStorage.Packages.chrono)
local EntityHandler = require(script.Parent.EntityHandler)

local PlayerHandler = {
	dependencies = { "EntityHandler" },

	PlayerEntity = {} :: { [Player]: any },
}

function PlayerHandler.OnInit(self: PlayerHandler)
	local function characterAdded(player: Player, character: Model?)
		if not character then
			return
		end

		local humanoidRootPart = character:WaitForChild("HumanoidRootPart", 10)
		if humanoidRootPart and humanoidRootPart:IsA("BasePart") then
			character.PrimaryPart = humanoidRootPart
		end

		local entity = EntityHandler:Register(character, "humanoid")
		if entity == nil then
			return
		end

		entity.Data.Owner = player
		self.PlayerEntity[player] = entity

		task.spawn(function()
			for _ = 1, 50 do
				local chronoEntity = chrono.Holder.GetEntityFromPlayer(player)
				if chronoEntity then
					chrono.Entity.SetData(chronoEntity, {
						entityId = "humanoid",
						uid = entity.UID,
					})
					break
				end
				task.wait(0.1)
			end
		end)

		entity.LocalEvents.OnDestroy:Connect(function()
			self.PlayerEntity[player] = nil
		end)
	end

	local function playerAdded(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			characterAdded(player, character)
		end)

		if player.Character then
			characterAdded(player, player.Character)
		end
	end

	Players.PlayerAdded:Connect(playerAdded)
	for _, player in Players:GetPlayers() do
		playerAdded(player)
	end
end

function PlayerHandler.OnStart(_self: PlayerHandler) end

function PlayerHandler.GetEntity(self: PlayerHandler, player: Player)
	return self.PlayerEntity[player]
end

export type PlayerHandler = typeof(PlayerHandler)
return PlayerHandler :: PlayerHandler
