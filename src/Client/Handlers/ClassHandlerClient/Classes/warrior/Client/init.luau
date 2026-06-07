local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BaseClassClient = require(ReplicatedStorage.Handlers.ClassHandlerClient.Classes.base_class.Client)

local WarriorClient = {}
WarriorClient.__index = WarriorClient
setmetatable(WarriorClient, { __index = BaseClassClient })

function WarriorClient.new(config: {[string]: any})
	local self = BaseClassClient.new(config)
	return setmetatable(self, WarriorClient)
end

function WarriorClient.OnInit(self: WarriorClient)
	BaseClassClient.OnInit(self)
end

function WarriorClient.Destroy(self: WarriorClient)
	BaseClassClient.Destroy(self)
end

export type WarriorClient = typeof(WarriorClient.new())
return WarriorClient :: WarriorClient