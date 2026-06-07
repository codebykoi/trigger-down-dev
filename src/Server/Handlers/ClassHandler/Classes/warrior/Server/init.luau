local ServerScriptService = game:GetService("ServerScriptService")
local BaseClassServer = require(ServerScriptService.Handlers.ClassHandler.Classes.base_class.Server)

local WarriorServer = {}
WarriorServer.__index = WarriorServer
setmetatable(WarriorServer, { __index = BaseClassServer })

function WarriorServer.new(owner: Player, config: {[string]: any})
	local self = BaseClassServer.new(owner, config)
	return setmetatable(self, WarriorServer)
end

function WarriorServer.OnInit(self: WarriorServer)
	BaseClassServer.OnInit(self)
end

function WarriorServer.Destroy(self: WarriorServer)
	BaseClassServer.Destroy(self)
end

export type WarriorServer = typeof(WarriorServer.new())
return WarriorServer :: WarriorServer