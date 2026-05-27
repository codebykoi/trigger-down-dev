local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BaseEntityClient = require(ReplicatedStorage.Handlers.EntityHandler.Entities.base_entity.Client)
local Bus = require(ReplicatedStorage.Shared.Bus)
local CombatSpace = require(ReplicatedStorage.Shared.Utils.CombatSpace)
local EntityHandler = require(ReplicatedStorage.Handlers.EntityHandler)
local chrono = require(ReplicatedStorage.Packages.chrono)

local ChronoEntity = chrono.Entity

local function getGameEntityLink(data: any): { entityId: string, uid: string }?
	if type(data) ~= "table" or type(data.entityId) ~= "string" or type(data.uid) ~= "string" then
		return nil
	end
	return data
end

local HurtboxHandler = {
	dependencies = { "EntityHandler" },

	HurtboxesParts = {} :: { Part },
	PartToEntityMap = {} :: { [Part]: BaseEntityClient.Entity },
	PartOffsetMap = {} :: { [Part]: CFrame },
}

type Entity = BaseEntityClient.Entity

function HurtboxHandler.GetEntityFromPart(self: HurtboxHandler, hurtboxPart: Part): Entity?
	return self.PartToEntityMap[hurtboxPart]
end

function HurtboxHandler.SyncPositions(self: HurtboxHandler)
	for _, hurtboxPart in self.HurtboxesParts do
		local entity = self.PartToEntityMap[hurtboxPart]
		local offset = self.PartOffsetMap[hurtboxPart]
		if entity == nil or offset == nil then
			continue
		end

		local model = entity.Model
		if model == nil then
			continue
		end

		local rootCFrame = CombatSpace.getRootCFrame(model)
		if rootCFrame then
			hurtboxPart.CFrame = rootCFrame * offset
		end
	end
end

function HurtboxHandler._trackHurtbox(self: HurtboxHandler, hurtboxPart: Part, entity: Entity)
	table.insert(self.HurtboxesParts, hurtboxPart)
	self.PartToEntityMap[hurtboxPart] = entity
	self.PartOffsetMap[hurtboxPart] = entity.Config.HurtboxOffset or CFrame.new(0, -0.5, 0)
end

function HurtboxHandler._untrackHurtbox(self: HurtboxHandler, hurtboxPart: Part)
	local index = table.find(self.HurtboxesParts, hurtboxPart)
	if index then
		table.remove(self.HurtboxesParts, index)
	end
	self.PartToEntityMap[hurtboxPart] = nil
	self.PartOffsetMap[hurtboxPart] = nil
end

function HurtboxHandler.OnInit(self: HurtboxHandler)
	RunService.Heartbeat:Connect(function()
		task.defer(function()
			self:SyncPositions()
		end)
	end)

	EntityHandler.EntityRegistered:Connect(function(entity: Entity, model: Model)
		self:_registerHurtboxesForEntity(model, entity.UID)
	end)

	chrono.Events.EntityRemoved:Connect(function(chronoEntity: any)
		if getGameEntityLink(ChronoEntity.GetData(chronoEntity)) == nil then
			return
		end

		local model = ChronoEntity.GetModel(chronoEntity)
		if model and model:IsA("Model") then
			self:_cleanupHurtboxesForModel(model)
		end
	end)

	Bus.Hurtbox.RegisterHurtbox.OnClientEvent:Connect(function(hurtboxPart: Instance, entityUID: string)
		if hurtboxPart == nil then
			return
		end

		local entity = EntityHandler:GetEntity(entityUID)
		if entity then
			self:_trackHurtbox(hurtboxPart :: Part, entity)
		end
	end)

	Bus.Hurtbox.RemoveHurtbox.OnClientEvent:Connect(function(hurtboxPart: Instance)
		if hurtboxPart == nil then
			return
		end

		self:_untrackHurtbox(hurtboxPart :: Part)
	end)
end

function HurtboxHandler._registerHurtboxesForEntity(self: HurtboxHandler, model: Model, entityUID: string)
	local entity = EntityHandler:GetEntity(entityUID)
	if not entity then
		warn(`Entity {entityUID} not found during hurtbox registration`)
		return
	end

	local hurtboxesFolder = model:FindFirstChild("Hurtboxes")
	if not hurtboxesFolder then
		return
	end

	for _, hurtboxPart in hurtboxesFolder:GetChildren() do
		if hurtboxPart:IsA("BasePart") and hurtboxPart.Name == "Hurtbox" then
			self:_trackHurtbox(hurtboxPart, entity)
		end
	end

	hurtboxesFolder.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") and child.Name == "Hurtbox" then
			self:_trackHurtbox(child, EntityHandler:GetEntity(entityUID) or entity)
		end
	end)
end

function HurtboxHandler._cleanupHurtboxesForModel(self: HurtboxHandler, model: Model)
	local hurtboxesFolder = model:FindFirstChild("Hurtboxes")
	if not hurtboxesFolder then
		return
	end

	for _, hurtboxPart in hurtboxesFolder:GetChildren() do
		if hurtboxPart:IsA("BasePart") and hurtboxPart.Name == "Hurtbox" then
			self:_untrackHurtbox(hurtboxPart)
		end
	end
end

function HurtboxHandler.OnStart(_self: HurtboxHandler) end

export type HurtboxHandler = typeof(HurtboxHandler)
return HurtboxHandler :: HurtboxHandler
