local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(ReplicatedStorage.Shared.Bus)
local Entities = require(ReplicatedStorage.Shared.Configs.Registries.Entities)
local BaseEntityClient = require(ReplicatedStorage.Handlers.EntityHandlerClient.Entities.base_entity.Client)
local chrono = require(ReplicatedStorage.Packages.chrono)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

local ChronoEntity = chrono.Entity
local getChronoEvent = (ChronoEntity :: any).GetEvent

local function getGameEntityLink(data: any): { entityId: string, uid: string }?
	if type(data) ~= "table" or type(data.entityId) ~= "string" or type(data.uid) ~= "string" then
		return nil
	end
	return data
end

local EntityRegisteredSignal = (Signal() :: any) :: Signal.Signal<BaseEntityClient.Entity, Model>

local EntityHandler = {
	dependencies = {},

	Entities = {} :: { [string]: BaseEntityClient.Entity },
	ModelToEntity = {} :: { [Model]: BaseEntityClient.Entity },

	EntityRegistered = EntityRegisteredSignal,
}

type Entity = BaseEntityClient.Entity

function EntityHandler.Register(self: EntityHandler, model: Instance, entityId: string, uid: string)
	if model == nil or not model:IsA("Model") then
		return
	end

	if not model:IsDescendantOf(game) then
		return
	end

	local existing = self.ModelToEntity[model]
	if existing then
		existing:Destroy()
	end

	local entry = Entities:GetEntity(entityId)
	local clientModule = entry and Entities:GetClientModule(entityId)
	if clientModule == nil or entry == nil then
		warn(`[EntityHandler] Cannot register unknown entity id on client: {entityId}`)
		return
	end

	local entity = (require(clientModule) :: any).new(model, entityId, entry.config) :: Entity
	entity.UID = uid

	entity.LocalEvents.OnDestroy:Connect(function()
		self.Entities[uid] = nil
		self.ModelToEntity[model :: Model] = nil
	end)

	self.Entities[uid] = entity
	self.ModelToEntity[model :: Model] = entity
	entity:Init()

	EntityRegisteredSignal:Fire(entity, model :: Model)
end

function EntityHandler.OnInit(self: EntityHandler)
	Bus.Entity.Register.OnClientEvent:Connect(function(model: Instance, entityId: string, serverUID: string)
		self:Register(model, entityId, serverUID)
	end)

	local function tryRegisterFromChrono(chronoEntity: any)
		local link = getGameEntityLink(ChronoEntity.GetData(chronoEntity))
		if link == nil then
			return
		end

		local model = ChronoEntity.GetModel(chronoEntity)
		if model == nil or not model:IsA("Model") then
			return
		end

		if self:GetEntity(link.uid) == nil then
			self:Register(model, link.entityId, link.uid)
		end
	end

	chrono.Events.EntityAdded:Connect(function(chronoEntity: any)
		tryRegisterFromChrono(chronoEntity)

		getChronoEvent(chronoEntity, "DataChanged"):Connect(function()
			tryRegisterFromChrono(chronoEntity)
		end)

		getChronoEvent(chronoEntity, "ModelChanged"):Connect(function()
			tryRegisterFromChrono(chronoEntity)
		end)
	end)

	Bus.Entity.Update.OnClientEvent:Connect(function(updatePacket)
		self:_handleEntityUpdate(updatePacket)
	end)

	Bus.Entity.Events.OnClientEvent:Connect(function(eventPacket)
		self:_handleEntityEvent(eventPacket)
	end)
end

function EntityHandler._handleEntityUpdate(self: EntityHandler, updatePacket: { EntityUID: string, Updates: { any } })
	local entity = self.Entities[updatePacket.EntityUID]
	if entity then
		entity:_handleDataUpdate(updatePacket.Updates)
	end
end

function EntityHandler._handleEntityEvent(
	self: EntityHandler,
	eventPacket: { EntityUID: string, EventName: string, Args: { any } }
)
	local entity = self.Entities[eventPacket.EntityUID]
	if entity and entity.GlobalEvents[eventPacket.EventName] then
		entity.GlobalEvents[eventPacket.EventName]:Fire(table.unpack(eventPacket.Args))
	end
end

function EntityHandler.GetEntity(self: EntityHandler, entityUID: string): Entity?
	return self.Entities[entityUID]
end

function EntityHandler.GetEntityByModel(self: EntityHandler, model: Instance): Entity?
	return self.ModelToEntity[model :: Model]
end

function EntityHandler.OnStart(_self: EntityHandler) end

export type EntityHandler = typeof(EntityHandler)
return EntityHandler :: EntityHandler
