local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Bus = require(ReplicatedStorage.Shared.Bus)
local janitor = require(ReplicatedStorage.Packages.janitor)

local BaseSkillClient = {}
BaseSkillClient.__index = BaseSkillClient

function BaseSkillClient.new(classReference, skillId: string, instanceId: number, config: {[string]: any})
	local self = {}

	self.ClassReference = classReference
	self.SkillId = skillId
	self.InstanceId = instanceId
	self.Config = config
	self.Janitor = janitor.new()

	return setmetatable(self, BaseSkillClient)
end

-- Short alias for firing to server
function BaseSkillClient.FireToServer(self: BaseSkillClient, action: string, payload: any?)
	Bus.Skill.Invoke:Fire(self.SkillId, self.InstanceId, action, payload or {})
end

-- Main function, used when player provides input to use the skill (usually bound to a key)
function BaseSkillClient.Use(self: BaseSkillClient)
	self:FireToServer("Use", {})
end

-- Logic for when the skill is initialized
function BaseSkillClient.OnInit(self: BaseSkillClient)

end

-- Logic for when the skill is destroyed
function BaseSkillClient.Destroy(self: BaseSkillClient)
	self.Janitor:Destroy()
end

export type BaseSkillClient = typeof(BaseSkillClient.new(nil :: any, "", 0))
return BaseSkillClient
