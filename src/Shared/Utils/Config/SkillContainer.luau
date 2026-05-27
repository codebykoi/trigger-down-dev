--!strict

local SkillContainer = {}
SkillContainer.__index = SkillContainer

export type SkillInstance = {
	SkillId: string,
	InstanceId: number,
	OnInit: (self: SkillInstance) -> (),
	Destroy: (self: SkillInstance) -> (),
}

function SkillContainer.new()
	local self = {
		NextInstanceId = 0,
		Instances = {} :: { [number]: SkillInstance },
		InstancesById = {} :: { [string]: { number } },
	}

	return setmetatable(self, SkillContainer)
end

function SkillContainer.AllocateInstanceId(self: typeof(SkillContainer.new())): number
	self.NextInstanceId += 1
	return self.NextInstanceId
end

function SkillContainer.AddSkill(
	self: typeof(SkillContainer.new()),
	skillId: string,
	skillModule: { new: (any, string, number, {[string]: any}) -> SkillInstance },
	classReference: any,
	instanceId: number?,
	config: {[string]: any}
): (SkillInstance, number)
	local id = instanceId or self:AllocateInstanceId()

	if instanceId then
		self.NextInstanceId = math.max(self.NextInstanceId, instanceId)
	end

	if self.Instances[id] then
		warn(`Skill instance id {id} already exists, skipping`)
		return self.Instances[id], id
	end

	local instance = skillModule.new(classReference, skillId, id, config)
	self.Instances[id] = instance

	local byId = self.InstancesById[skillId]
	if byId == nil then
		byId = {}
		self.InstancesById[skillId] = byId
	end
	table.insert(byId, id)

	instance:OnInit()

	return instance, id
end

function SkillContainer.GetInstance(self: typeof(SkillContainer.new()), instanceId: number): SkillInstance?
	return self.Instances[instanceId]
end

function SkillContainer.GetInstancesById(self: typeof(SkillContainer.new()), skillId: string): { SkillInstance }
	local ids = self.InstancesById[skillId]
	if ids == nil then
		return {}
	end

	local instances: { SkillInstance } = {}
	for _, id in ids do
		local instance = self.Instances[id]
		if instance then
			table.insert(instances, instance)
		end
	end

	return instances
end

function SkillContainer.RemoveInstance(self: typeof(SkillContainer.new()), instanceId: number): boolean
	local instance = self.Instances[instanceId]
	if instance == nil then
		return false
	end

	instance:Destroy()
	self.Instances[instanceId] = nil

	local ids = self.InstancesById[instance.SkillId]
	if ids then
		for index, id in ids do
			if id == instanceId then
				table.remove(ids, index)
				break
			end
		end
	end

	return true
end

function SkillContainer.Destroy(self: typeof(SkillContainer.new()))
	for _, instance in self.Instances do
		instance:Destroy()
	end

	table.clear(self.Instances)
	table.clear(self.InstancesById)
	self.NextInstanceId = 0
end

export type SkillContainer = typeof(SkillContainer.new())
return SkillContainer
