local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ReplicatedStorage.Handlers.EntityHandler.Entities.base_entity.Server)
local HitboxPartPool = require(ReplicatedStorage.Shared.Utils.HitboxPartPool)
local HurtboxHandler = require(ServerScriptService.Handlers.HurtboxHandler)

local HitboxHandler = {
	dependencies = { "HurtboxHandler" },
}

export type Hitbox = {
	Size: Vector3,
	CFrame: CFrame,
	Part: Part,
}

type Entity = BaseEntityServer.Entity

function HitboxHandler.Hitbox(_self: HitboxHandler, cframe: CFrame, size: Vector3): { Entity }
	local part = HitboxPartPool.Acquire(cframe, size)

	HurtboxHandler:SyncPositions()

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = HurtboxHandler.HurtboxesParts

	local hits = workspace:GetPartBoundsInBox(cframe, size, params)

	local debounce: { [Entity]: boolean } = {}
	local returnEntities: { Entity } = {}

	for _, hitPart in hits do
		local entity = HurtboxHandler:GetEntityFromPart(hitPart)
		if entity == nil or debounce[entity] then
			continue
		end

		debounce[entity] = true
		HitboxPartPool.MarkHit(part)
		table.insert(returnEntities, entity)
	end

	HitboxPartPool.Release(part)

	return returnEntities
end

function HitboxHandler.OnInit(_self: HitboxHandler)
	HitboxPartPool.Init()
end

function HitboxHandler.OnStart(_self: HitboxHandler) end

export type HitboxHandler = typeof(HitboxHandler)
return HitboxHandler :: HitboxHandler
