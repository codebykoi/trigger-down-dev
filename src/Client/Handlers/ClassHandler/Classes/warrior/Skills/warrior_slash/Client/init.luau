local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseSkillClient = require(ReplicatedStorage.Handlers.ClassHandler.Classes.base_class.Skills.base_skill.Client)

local SlashSkillClient = {}
SlashSkillClient.__index = SlashSkillClient
setmetatable(SlashSkillClient, { __index = BaseSkillClient })

function SlashSkillClient.new(classReference, skillId: string, instanceId: number, config: { [string]: any })
	local self = BaseSkillClient.new(classReference, skillId, instanceId, config)
	self._lastUse = 0
	return setmetatable(self, SlashSkillClient)
end

function SlashSkillClient.OnInit(self: SlashSkillClient)
	BaseSkillClient.OnInit(self)
	self._lastUse = os.clock() - (self.Config.Cooldown or 0)
end

function SlashSkillClient.Use(self: SlashSkillClient)
	local cooldown = self.Config.Cooldown or 0
	if os.clock() - self._lastUse < cooldown then
		return
	end

	self._lastUse = os.clock()
	self:FireToServer("Use", {})
end

export type SlashSkillClient = typeof(SlashSkillClient.new(nil :: any, "", 0, {}))
return SlashSkillClient
