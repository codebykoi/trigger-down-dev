local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseClient = require(ReplicatedStorage.Handlers.EntityHandlerClient.Entities.base_entity.Client)

local HumanoidEntity = {}
HumanoidEntity.__index = HumanoidEntity
setmetatable(HumanoidEntity, { __index = BaseClient })

function HumanoidEntity.new(...): HumanoidEntityClient
	return setmetatable(BaseClient.new(...), HumanoidEntity)
end

function HumanoidEntity.Init(self: HumanoidEntityClient)
	BaseClient.Init(self)
end

export type HumanoidEntityClient = typeof(HumanoidEntity.new(nil :: any, ""))
return HumanoidEntity
