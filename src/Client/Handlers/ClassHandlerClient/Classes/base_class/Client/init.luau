local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Skills = require(ReplicatedStorage.Shared.Configs.Registries.Skills)
local SkillContainer = require(ReplicatedStorage.Shared.Utils.Config.SkillContainer)
local janitor = require(ReplicatedStorage.Packages.janitor)

local BaseClassClient = {}
BaseClassClient.__index = BaseClassClient

function BaseClassClient.new(config: {[string]: any})
	local self = {}

	self.Janitor = janitor.new()
	self.Events = {}

	self.Owner = Players.LocalPlayer

	self.Config = config

	self.SkillContainer = SkillContainer.new()

	return setmetatable(self, BaseClassClient)
end

function BaseClassClient.AddSkill(self: BaseClassClient, skillId: string, instanceId: number?)
	local skillEntry = Skills:GetSkill(skillId)
	if skillEntry == nil then
		warn(`Skill {skillId} not found, skipping`)
		return nil
	end

	local clientModule = Skills:GetClientModule(skillId)
	if clientModule == nil then
		warn(`Skill {skillId} client module not found, skipping`)
		return nil
	end

	local skillModule = require(clientModule)
	return self.SkillContainer:AddSkill(skillId, skillModule, self, instanceId, skillEntry.config)
end

function BaseClassClient.RemoveSkillInstance(self: BaseClassClient, instanceId: number): boolean
	return self.SkillContainer:RemoveInstance(instanceId)
end

function BaseClassClient.GetSkillInstance(self: BaseClassClient, instanceId: number)
	return self.SkillContainer:GetInstance(instanceId)
end

function BaseClassClient.GetSkillInstancesById(self: BaseClassClient, skillId: string)
	return self.SkillContainer:GetInstancesById(skillId)
end

function BaseClassClient.OnInit(self: BaseClassClient)
	for _, skillId in self.Config.Skills do
		self:AddSkill(skillId)
	end
end

function BaseClassClient.Destroy(self: BaseClassClient)
	self.SkillContainer:Destroy()
	self.Janitor:Destroy()
end

export type BaseClassClient = typeof(BaseClassClient.new())
return BaseClassClient
