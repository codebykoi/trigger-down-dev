local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local chrono = require(ReplicatedStorage.Packages.chrono)
local EntityHandler = require(script.Parent.EntityHandler)

local DummyHandler = {
	dependencies = { "EntityHandler" },

	Dummies = {} :: { [Model]: { gameEntity: any, chronoEntity: any } },
}

function DummyHandler.RegisterDummy(self: DummyHandler, model: Model)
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

	entity.LocalEvents.OnDestroy:Connect(function()
		chrono.Entity.Destroy(chronoEntity)
		self.Dummies[model] = nil
	end)

	return entity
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
end

function DummyHandler.OnStart(_self: DummyHandler) end

export type DummyHandler = typeof(DummyHandler)
return DummyHandler :: DummyHandler
