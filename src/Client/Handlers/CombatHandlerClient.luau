local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseEntityClient = require(ReplicatedStorage.Handlers.EntityHandlerClient.Entities.base_entity.Client)
local EntityHandler = require(ReplicatedStorage.Handlers.EntityHandlerClient)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

type Entity = BaseEntityClient.Entity
type CombatStateName =
	"Idle"
	| "Attacking"
	| "Stunned"
	| "IFrame"
	| "Dead"
	| "Knockback"
	| "WallStun"
	| "Recovering"

local CombatHandler = {
	dependencies = { "EntityHandlerClient" },

	Events = {
		OnStateChanged = (Signal() :: any) :: Signal.Signal<Entity, CombatStateName?, CombatStateName>,
	},

	_lastStates = {} :: { [string]: CombatStateName },
}

local function trackEntity(self: CombatHandler, entity: Entity)
	self._lastStates[entity.UID] = self:GetState(entity)

	entity.LocalEvents.OnDataChanged:Connect(function(path: { string }, value: any)
		if #path == 1 and path[1] == "CombatState" and type(value) == "string" then
			local fromState = self._lastStates[entity.UID]
			local toState = value :: CombatStateName
			if fromState ~= toState then
				self._lastStates[entity.UID] = toState
				self.Events.OnStateChanged:Fire(entity, fromState, toState)
			end
		end
	end)

	entity.LocalEvents.OnDestroy:Connect(function()
		self._lastStates[entity.UID] = nil
	end)
end

function CombatHandler.GetState(_self: CombatHandler, entity: Entity): CombatStateName
	return (entity.Data.CombatState or "Idle") :: CombatStateName
end

function CombatHandler.IsInState(_self: CombatHandler, entity: Entity, state: CombatStateName): boolean
	return _self:GetState(entity) == state
end

function CombatHandler.IsStunned(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Stunned")
end

function CombatHandler.IsAttacking(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Attacking")
end

function CombatHandler.HasIFrames(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "IFrame")
end

function CombatHandler.IsDead(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Dead")
end

function CombatHandler.IsKnockback(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Knockback")
end

function CombatHandler.IsWallStun(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "WallStun")
end

function CombatHandler.IsRecovering(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Recovering")
end

function CombatHandler.CanAct(self: CombatHandler, entity: Entity): boolean
	local state = self:GetState(entity)
	if state == "Dead" or state == "Stunned" or state == "Knockback" or state == "WallStun" or state == "Recovering" then
		return false
	end
	return true
end

function CombatHandler.CanBeHit(self: CombatHandler, entity: Entity): boolean
	local state = self:GetState(entity)
	return state ~= "IFrame" and state ~= "Dead" and state ~= "Recovering"
end

function CombatHandler.OnInit(_self: CombatHandler)
	EntityHandler.EntityRegistered:Connect(function(entity: Entity)
		trackEntity(_self, entity)
	end)

	for _, entity in EntityHandler.Entities do
		trackEntity(_self, entity)
	end
end

function CombatHandler.OnStart(_self: CombatHandler) end

export type CombatHandler = typeof(CombatHandler)
return CombatHandler :: CombatHandler
