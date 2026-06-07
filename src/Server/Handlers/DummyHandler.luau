local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Classes = require(ReplicatedStorage.Shared.Configs.Registries.Classes)
local chrono = require(ReplicatedStorage.Packages.chrono)
local EntityHandler = require(script.Parent.EntityHandler)

local ATTACKING_DUMMY_NAME = "AttackingDummy"
local ATTACK_INTERVAL_SECONDS = 3

local DummyHandler = {
	dependencies = { "EntityHandler", "CombatHandler", "HitboxHandler", "SimulationHandler" },

	Dummies = {} :: { [Model]: { gameEntity: any, chronoEntity: any, classInstance: any? } },
}

local function getDummiesFolder(): Folder?
	local folder = Workspace:FindFirstChild("Dummies")
	if folder and folder:IsA("Folder") then
		return folder
	end

	return nil
end

function DummyHandler.LoadDummyClass(_self: DummyHandler, model: Model, entity: any, classId: string)
	local classEntry = Classes:GetClass(classId)
	if classEntry == nil then
		warn(`Class {classId} not found for dummy {model.Name}`)
		return nil
	end

	local serverModule = Classes:GetServerModule(classId)
	if serverModule == nil then
		warn(`Class {classId} server module not found for dummy {model.Name}`)
		return nil
	end

	local config = classEntry.config
	if config == nil then
		warn(`Class {classId} config not found for dummy {model.Name}`)
		return nil
	end

	local classInstance = require(serverModule).new(model, config)
	classInstance.OwnerEntity = entity
	classInstance:OnInit()

	return classInstance
end

function DummyHandler.StartAttackingDummy(self: DummyHandler, model: Model, entity: any)
	local classInstance = self:LoadDummyClass(model, entity, "warrior")
	if classInstance == nil then
		return nil
	end

	local slashSkill = classInstance:GetSkillInstancesById("warrior_slash")[1]
	if slashSkill == nil then
		classInstance:Destroy()
		warn(`warrior_slash skill not found for dummy {model.Name}`)
		return nil
	end

	task.spawn(function()
		while self.Dummies[model] ~= nil and not entity._destroyed and model:IsDescendantOf(game) do
			slashSkill:Use()
			task.wait(ATTACK_INTERVAL_SECONDS)
		end
	end)

	return classInstance
end

function DummyHandler.RegisterDummy(self: DummyHandler, model: Model)
	local existing = self.Dummies[model]
	if existing then
		return existing.gameEntity
	end

	local humanoidRootPart = model:FindFirstChild("HumanoidRootPart")
	if humanoidRootPart and humanoidRootPart:IsA("BasePart") then
		model.PrimaryPart = humanoidRootPart
	end

	local entity = EntityHandler:Register(model, "humanoid")
	if entity == nil then
		return nil
	end

	local pivot = model:GetPivot()
	model:RemoveTag("Dummy")

	-- Might in future use "CUSTOM" for entities, but it will requrie a major refactor of the codebase.
	-- "NATIVE" is Chrono + Roblox Replication, so extra bandwidth in exchange for ease of use.
	local chronoEntity = chrono.Entity.new("DEFAULT", model, "NATIVE", pivot)
	chrono.Entity.SetData(chronoEntity, {
		entityId = "humanoid",
		uid = entity.UID,
	})

	self.Dummies[model] = {
		gameEntity = entity,
		chronoEntity = chronoEntity,
	}

	if model.Name == ATTACKING_DUMMY_NAME then
		self.Dummies[model].classInstance = self:StartAttackingDummy(model, entity)
	end

	entity.LocalEvents.OnDestroy:Connect(function()
		local dummyState = self.Dummies[model]
		if dummyState and dummyState.classInstance then
			dummyState.classInstance:Destroy()
		end
		chrono.Entity.Destroy(chronoEntity)
		self.Dummies[model] = nil
	end)

	return entity
end

function DummyHandler.BindAttackingDummiesFolder(self: DummyHandler)
	local dummiesFolder = getDummiesFolder()
	if dummiesFolder == nil then
		return
	end

	dummiesFolder.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Model") and child.Name == ATTACKING_DUMMY_NAME then
			self:RegisterDummy(child)
		end
	end)

	for _, child in dummiesFolder:GetChildren() do
		if child:IsA("Model") and child.Name == ATTACKING_DUMMY_NAME then
			self:RegisterDummy(child)
		end
	end
end

function DummyHandler.OnInit(self: DummyHandler)
	CollectionService:GetInstanceAddedSignal("Dummy"):Connect(function(dummy: Instance)
		if dummy:IsA("Model") then
			self:RegisterDummy(dummy)
		end
	end)

	for _, dummy in CollectionService:GetTagged("Dummy") do
		if dummy:IsA("Model") then
			self:RegisterDummy(dummy)
		end
	end

	self:BindAttackingDummiesFolder()
end

function DummyHandler.OnStart(_self: DummyHandler) end

export type DummyHandler = typeof(DummyHandler)
return DummyHandler :: DummyHandler
