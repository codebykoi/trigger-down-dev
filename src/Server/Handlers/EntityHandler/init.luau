local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Bus = require(ReplicatedStorage.Shared.Bus)
local Entities = require(ReplicatedStorage.Shared.Configs.Registries.Entities)
local ReactiveData = require(script.ReactiveData)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)
local BaseEntityServer = require(ServerScriptService.Handlers.EntityHandler.Entities.base_entity.Server)

local EntityHandler = {
	dependencies = {},

	Entities = {} :: { [string]: BaseEntityServer.Entity },
	ModelToEntity = {} :: { [Model]: BaseEntityServer.Entity },

	Events = {
		EntityRegistered = (Signal() :: any) :: Signal.Signal<BaseEntityServer.Entity>,
	},
}

type Entity = BaseEntityServer.Entity

local UPDATE_THROTTLE = 1 / 30
local PENDING_ENTITY_UPDATES: {
	[string]: {
		updates: { any },
		lastFlush: number,
	},
} = {}

local EntityUpdatePacket
local EntityEventsPacket

local function flagEntityUpdate(entityUID: string, updates: { any })
	if not PENDING_ENTITY_UPDATES[entityUID] then
		PENDING_ENTITY_UPDATES[entityUID] = {
			updates = {},
			lastFlush = 0,
		}
	end

	local entityUpdates = PENDING_ENTITY_UPDATES[entityUID]
	for _, update in updates do
		table.insert(entityUpdates.updates, update)
	end
end

local function flushEntityUpdates(entityUID: string)
	local entityUpdates = PENDING_ENTITY_UPDATES[entityUID]
	if not entityUpdates or #entityUpdates.updates == 0 then
		return
	end

	local currentTime = os.clock()
	if currentTime - entityUpdates.lastFlush < UPDATE_THROTTLE then
		return
	end

	EntityUpdatePacket:Fire({
		EntityUID = entityUID,
		Updates = entityUpdates.updates,
	})

	entityUpdates.updates = {}
	entityUpdates.lastFlush = currentTime
end

local function processEntityUpdateQueue()
	for entityUID in PENDING_ENTITY_UPDATES do
		flushEntityUpdates(entityUID)
	end
end

function EntityHandler.Register(self: EntityHandler, model: Model, entityId: string): Entity?
	if not model:IsDescendantOf(game) then
		warn(`[EntityHandler] Cannot register entity on detached model: {entityId}`)
		return nil
	end

	local existing = self.ModelToEntity[model]
	if existing then
		existing:Destroy()
	end

	local entry = Entities:GetEntity(entityId)
	local serverModule = entry and Entities:GetServerModule(entityId)
	if serverModule == nil or entry == nil then
		warn(`[EntityHandler] Cannot register unknown entity id: {entityId}`)
		return nil
	end

	local entity = (require(serverModule) :: any).new(model, self, entityId, entry.config) :: Entity

	self.Entities[entity.UID] = entity
	self.ModelToEntity[model] = entity

	entity.LocalEvents.OnDestroy:Connect(function()
		self.Entities[entity.UID] = nil
		PENDING_ENTITY_UPDATES[entity.UID] = nil
		self.ModelToEntity[model] = nil
	end)

	entity:Init()

	Bus.Entity.Register:Fire(model, entityId, entity.UID)
	self.Events.EntityRegistered:Fire(entity)

	return entity
end

function EntityHandler.OnInit(self: EntityHandler)
	EntityUpdatePacket = Bus.Entity.Update
	EntityEventsPacket = Bus.Entity.Events

	Players.PlayerAdded:Connect(function(player: Player)
		for entityUID, entity in self.Entities do
			Bus.Entity.Register:FireClient(player, entity.Model, entity.Id, entity.UID)

			local originalData = ReactiveData.getOriginalTable(entity.Data)
			if originalData then
				EntityUpdatePacket:FireClient(player, {
					EntityUID = entityUID,
					Updates = { { path = {}, value = originalData } },
				})
			end
		end
	end)

	RunService.Heartbeat:Connect(processEntityUpdateQueue)
end

function EntityHandler.OnStart(_self: EntityHandler) end

function EntityHandler.FlushEntityUpdates(_self: EntityHandler, entityUID: string)
	flushEntityUpdates(entityUID)
end

function EntityHandler.GetEntity(self: EntityHandler, entityUID: string): Entity?
	return self.Entities[entityUID]
end

function EntityHandler.GetAllEntities(self: EntityHandler): { [string]: Entity }
	return self.Entities
end

function EntityHandler.GetEntityByModel(self: EntityHandler, model: Instance): Entity?
	return self.ModelToEntity[model :: Model]
end

function EntityHandler._queueEntityUpdates(_self: EntityHandler, entity: Entity)
	local updates = entity:_flushUpdates()
	if #updates > 0 then
		flagEntityUpdate(entity.UID, updates)
	end
end

function EntityHandler._forwardEntityEvent(_self: EntityHandler, entityUID: string, eventName: string, args: { any })
	if EntityEventsPacket then
		EntityEventsPacket:Fire({
			EntityUID = entityUID,
			EventName = eventName,
			Args = args,
		})
	end
end

export type EntityHandler = typeof(EntityHandler)
return EntityHandler :: EntityHandler
