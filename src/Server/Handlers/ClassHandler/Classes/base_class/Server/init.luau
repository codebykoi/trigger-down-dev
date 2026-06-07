local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Bus = require(ReplicatedStorage.Shared.Bus)
local Skills = require(ReplicatedStorage.Shared.Configs.Registries.Skills)
local SkillContainer = require(ReplicatedStorage.Shared.Utils.Config.SkillContainer)
local janitor = require(ReplicatedStorage.Packages.janitor)

local BaseClassServer = {}
BaseClassServer.__index = BaseClassServer

function BaseClassServer.new(owner: Player, config: {[string]: any})
	local self = {}

	self.Janitor = janitor.new()
	self.Events = {}

	self.Owner = owner

	self.Config = config

	self.SkillContainer = SkillContainer.new()

	return setmetatable(self, BaseClassServer)
end

function BaseClassServer.AddSkill(self: BaseClassServer, skillId: string, instanceId: number?, syncToClient: boolean?)
	local skillEntry = Skills:GetSkill(skillId)
	if skillEntry == nil then
		warn(`Skill {skillId} not found, skipping`)
		return nil
	end

	local serverModule = Skills:GetServerModule(skillId)
	if serverModule == nil then
		warn(`Skill {skillId} server module not found, skipping`)
		return nil
	end

	local skillModule = require(serverModule)
	local instance, id = self.SkillContainer:AddSkill(skillId, skillModule, self, instanceId, skillEntry.config)

	if syncToClient ~= false then
		Bus.Skill.InstanceAdded:FireClient(self.Owner, id, skillId)
	end

	return instance, id
end

function BaseClassServer.RemoveSkillInstance(self: BaseClassServer, instanceId: number, syncToClient: boolean?): boolean
	local removed = self.SkillContainer:RemoveInstance(instanceId)
	if removed and syncToClient ~= false then
		Bus.Skill.InstanceRemoved:FireClient(self.Owner, instanceId)
	end

	return removed
end

function BaseClassServer.GetSkillInstance(self: BaseClassServer, instanceId: number)
	return self.SkillContainer:GetInstance(instanceId)
end

function BaseClassServer.GetSkillInstancesById(self: BaseClassServer, skillId: string)
	return self.SkillContainer:GetInstancesById(skillId)
end

function BaseClassServer.OnInit(self: BaseClassServer)
	for _, skillId in self.Config.Skills do
		self:AddSkill(skillId, nil, false)
	end
end

function BaseClassServer.Destroy(self: BaseClassServer)
	self.SkillContainer:Destroy()
	self.Janitor:Destroy()
end

export type BaseClassServer = typeof(BaseClassServer.new(nil :: any))
return BaseClassServer
