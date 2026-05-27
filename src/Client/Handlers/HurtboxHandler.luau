local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseEntityClient = require(ReplicatedStorage.Handlers.EntityHandler.Entities.base_entity.Client)
local Bus = require(ReplicatedStorage.Shared.Bus)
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
}

type Entity = BaseEntityClient.Entity

function HurtboxHandler.GetEntityFromPart(self: HurtboxHandler, hurtboxPart: Part): Entity?
	return self.PartToEntityMap[hurtboxPart]
end

function HurtboxHandler.OnInit(self: HurtboxHandler)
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
			table.insert(self.HurtboxesParts, hurtboxPart :: Part)
			self.PartToEntityMap[hurtboxPart :: Part] = entity
		end
	end)

	Bus.Hurtbox.RemoveHurtbox.OnClientEvent:Connect(function(hurtboxPart: Instance)
		if hurtboxPart == nil then
			return
		end

		local index = table.find(self.HurtboxesParts, hurtboxPart)
		if index then
			table.remove(self.HurtboxesParts, index)
		end
		self.PartToEntityMap[hurtboxPart :: Part] = nil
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
			table.insert(self.HurtboxesParts, hurtboxPart)
			self.PartToEntityMap[hurtboxPart] = entity
		end
	end

	hurtboxesFolder.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") and child.Name == "Hurtbox" then
			table.insert(self.HurtboxesParts, child)
			self.PartToEntityMap[child] = EntityHandler:GetEntity(entityUID) or entity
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
			local index = table.find(self.HurtboxesParts, hurtboxPart)
			if index then
				table.remove(self.HurtboxesParts, index)
			end
			self.PartToEntityMap[hurtboxPart] = nil
		end
	end
end

function HurtboxHandler.OnStart(_self: HurtboxHandler) end

export type HurtboxHandler = typeof(HurtboxHandler)
return HurtboxHandler :: HurtboxHandler
