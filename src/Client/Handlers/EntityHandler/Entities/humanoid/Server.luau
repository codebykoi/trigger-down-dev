local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseServer = require(ReplicatedStorage.Handlers.EntityHandler.Entities.base_entity.Server)
local HurtboxHandler = require(ServerScriptService.Handlers.HurtboxHandler)

local HumanoidEntity = {}
HumanoidEntity.__index = HumanoidEntity
setmetatable(HumanoidEntity, { __index = BaseServer })

function HumanoidEntity.new(...): HumanoidEntityServer
	return setmetatable(BaseServer.new(...), HumanoidEntity)
end

function HumanoidEntity.Init(self: HumanoidEntityServer)
	BaseServer.Init(self)

	local primaryPart = self.Model.PrimaryPart
	if primaryPart == nil then
		return
	end

	local offset = self.Config.HurtboxOffset or CFrame.new(0, -0.5, 0)
	local size = self.Config.HurtboxSize or Vector3.new(5, 6, 1.5)

	HurtboxHandler:Make(self, primaryPart, primaryPart.CFrame * offset, size)
end

export type HumanoidEntityServer = typeof(HumanoidEntity.new(nil :: any, nil :: any, ""))
return HumanoidEntity
