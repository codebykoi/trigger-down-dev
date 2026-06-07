local ReplicatedStorage = game:GetService("ReplicatedStorage")
local janitor = require(ReplicatedStorage.Packages.janitor)

local BaseSkillServer = {}
BaseSkillServer.__index = BaseSkillServer

function BaseSkillServer.new(classReference, skillId: string, instanceId: number, config: {[string]: any})
	local self = {}

	self.ClassReference = classReference
	self.SkillId = skillId
	self.InstanceId = instanceId
	self.Config = config
	self.Janitor = janitor.new()

	return setmetatable(self, BaseSkillServer)
end

-- Built-in function for handling client requests
function BaseSkillServer.OnClientRequest(self: BaseSkillServer, action: string, _payload: any)
    if action == "Use" then
        self:Use()
    end
end

-- Main function, used either by AI or by player input
function BaseSkillServer.Use(self: BaseSkillServer)
	local owner = self.ClassReference.Owner
	print(`[BaseSkill] {owner.Name} used instance {self.InstanceId} ({self.SkillId})`)
end

-- Logic for when the skill is initialized
function BaseSkillServer.OnInit(self: BaseSkillServer) end

-- Logic for when the skill is destroyed
function BaseSkillServer.Destroy(self: BaseSkillServer)
	self.Janitor:Destroy()
end

export type BaseSkillServer = typeof(BaseSkillServer.new(nil :: any, "", 0))
return BaseSkillServer
