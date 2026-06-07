local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ServerScriptService.Handlers.EntityHandler.Entities.base_entity.Server)
local Bus = require(ReplicatedStorage.Shared.Bus)
local CombatSession = require(script.CombatSession)
local EntityHandler = require(script.Parent.EntityHandler)
local PhysicsProfiles = require(ReplicatedStorage.Shared.Utils.Physics.PhysicsProfiles)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

type Entity = BaseEntityServer.Entity
type CombatStateName = CombatSession.CombatStateName

local CombatHandler = {
	dependencies = { "EntityHandler" },

	Sessions = {} :: { [string]: CombatSession.CombatSession },

	Events = {
		OnStateChanged = (Signal() :: any) :: Signal.Signal<Entity, CombatStateName?, CombatStateName>,
		OnDamage = (Signal() :: any) :: Signal.Signal<Entity, number>,
	},
}

local function getSession(self: CombatHandler, entity: Entity): CombatSession.CombatSession?
	return self.Sessions[entity.UID]
end

local function firePhysicsStart(entityUID: string, action: any)
	for _, player in Players:GetPlayers() do
		Bus.Physics.StartAction:FireClient(player, entityUID, action)
	end
end

function CombatHandler._syncCombatState(self: CombatHandler, entity: Entity, session: CombatSession.CombatSession)
	local state = session:GetState()
	if entity.Data.CombatState ~= state then
		entity.Data.CombatState = state
	end
end

function CombatHandler._onSessionStateChanged(
	self: CombatHandler,
	session: CombatSession.CombatSession,
	fromState: CombatStateName?,
	toState: CombatStateName
)
	local entity = session.Entity
	self:_syncCombatState(entity, session)

	if entity.GlobalEvents.OnCombatStateChanged then
		entity.GlobalEvents.OnCombatStateChanged:Fire(fromState, toState)
	end

	self.Events.OnStateChanged:Fire(entity, fromState, toState)
end

function CombatHandler.Register(self: CombatHandler, entity: Entity)
	if self.Sessions[entity.UID] then
		return
	end

	local session = CombatSession.new(entity, function(combatSession, fromState, toState)
		self:_onSessionStateChanged(combatSession, fromState, toState)
	end)

	self.Sessions[entity.UID] = session
	self:_syncCombatState(entity, session)

	entity.LocalEvents.OnDestroy:Connect(function()
		self:Unregister(entity.UID)
	end)
end

function CombatHandler.Unregister(self: CombatHandler, entityUID: string)
	local session = self.Sessions[entityUID]
	if session == nil then
		return
	end

	session:Destroy()
	self.Sessions[entityUID] = nil
end

function CombatHandler.GetState(_self: CombatHandler, entity: Entity): CombatStateName
	local session = getSession(_self, entity)
	if session == nil then
		return (entity.Data.CombatState or "Idle") :: CombatStateName
	end
	return session:GetState()
end

function CombatHandler.IsInState(_self: CombatHandler, entity: Entity, state: CombatStateName): boolean
	local session = getSession(_self, entity)
	if session == nil then
		return entity.Data.CombatState == state
	end
	return session:IsInState(state)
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

function CombatHandler.IsRecovering(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Recovering")
end

function CombatHandler.IsKnockback(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Knockback")
end

function CombatHandler.IsWallStun(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "WallStun")
end

function CombatHandler.CanAct(self: CombatHandler, entity: Entity): boolean
	local session = getSession(self, entity)
	if session == nil then
		return true
	end
	return session:CanAct()
end

function CombatHandler.IsDead(self: CombatHandler, entity: Entity): boolean
	return self:IsInState(entity, "Dead")
end

function CombatHandler.CanBeHit(self: CombatHandler, entity: Entity): boolean
	local session = getSession(self, entity)
	if session == nil then
		return entity.Data.CombatState ~= "IFrame" and entity.Data.CombatState ~= "Dead" and entity.Data.CombatState ~= "Recovering"
	end
	return session:CanBeHit()
end

function CombatHandler.GetStunRemainingFrames(self: CombatHandler, entity: Entity): number
	local session = getSession(self, entity)
	if session == nil then
		return 0
	end
	return session:GetStunRemainingFrames()
end

function CombatHandler.GetIFramesRemainingFrames(self: CombatHandler, entity: Entity): number
	local session = getSession(self, entity)
	if session == nil then
		return 0
	end
	return session:GetIFramesRemainingFrames()
end

function CombatHandler.GetAttackRemainingFrames(self: CombatHandler, entity: Entity): number
	local session = getSession(self, entity)
	if session == nil then
		return 0
	end
	return session:GetAttackRemainingFrames()
end

function CombatHandler.DealDamage(self: CombatHandler, _attacker: Entity, victim: Entity, amount: number): boolean
	if not self:CanBeHit(victim) then
		return false
	end

	if victim.Data.Health <= 0 then
		return false
	end

	if amount <= 0 then
		return false
	end

	victim:_applyDamage(amount)
	self.Events.OnDamage:Fire(victim, amount)

	if victim.Data.Health <= 0 then
		local session = getSession(self, victim)
		if session then
			session:ResetJuggle()
			session:ForceState("Dead")
			self:_syncCombatState(victim, session)
		end
	end

	return true
end

function CombatHandler.ApplyStun(self: CombatHandler, entity: Entity, frames: number, refresh: boolean?)
	if self:IsDead(entity) then
		return
	end
	local session = getSession(self, entity)
	if session == nil then
		return
	end
	session:ApplyStun(frames, refresh)
end

function CombatHandler.ApplyIFrames(self: CombatHandler, entity: Entity, frames: number)
	if self:IsDead(entity) then
		return
	end
	local session = getSession(self, entity)
	if session == nil then
		return
	end
	session:ApplyIFrames(frames)
end

function CombatHandler.EnterAttacking(self: CombatHandler, entity: Entity, frames: number)
	if self:IsDead(entity) then
		return
	end
	local session = getSession(self, entity)
	if session == nil then
		return
	end
	session:EnterAttacking(frames)
end

function CombatHandler.ClearStun(self: CombatHandler, entity: Entity)
	local session = getSession(self, entity)
	if session == nil then
		return
	end
	session:ClearStun()
end

function CombatHandler.ApplyHit(self: CombatHandler, attacker: Entity, victim: Entity, damage: number)
	self:DealDamage(attacker, victim, damage)
end

function CombatHandler.ApplyHitlag(self: CombatHandler, entities: { Entity }, frames: number)
	if frames <= 0 then
		return
	end

	local affectedUIDs = {} :: { string }
	for _, entity in entities do
		local session = getSession(self, entity)
		if session then
			session:ApplyHitlag(frames)
			table.insert(affectedUIDs, entity.UID)
			firePhysicsStart(entity.UID, PhysicsProfiles.freeze({
				frames = frames,
				targetUID = entity.UID,
			}))
		end
	end

	if #affectedUIDs > 0 then
		Bus.Combat.Hitlag:Fire(affectedUIDs, frames)
	end
end

function CombatHandler.TryJuggleHit(self: CombatHandler, victim: Entity, maxJuggle: number): boolean
	local session = getSession(self, victim)
	if session == nil then
		return true
	end
	return session:TryJuggleHit(maxJuggle)
end

function CombatHandler.ForceRecovering(self: CombatHandler, victim: Entity)
	if self:IsDead(victim) then
		return
	end
	local session = getSession(self, victim)
	if session == nil then
		return
	end
	session:ForceRecovering()
end

function CombatHandler.ForceState(self: CombatHandler, entity: Entity, state: CombatStateName)
	local session = getSession(self, entity)
	if session == nil then
		return
	end
	session:ForceState(state)
end

function CombatHandler.Update(self: CombatHandler, dt: number)
	for entityUID, session in self.Sessions do
		local entity = session.Entity
		if entity._destroyed or entity.Model == nil or not entity.Model:IsDescendantOf(game) then
			self:Unregister(entityUID)
			continue
		end

		session:Update(dt)
	end
end

function CombatHandler.OnInit(self: CombatHandler)
	if EntityHandler.Events and EntityHandler.Events.EntityRegistered then
		EntityHandler.Events.EntityRegistered:Connect(function(entity: Entity)
			self:Register(entity)
		end)
	end

	for _, entity in EntityHandler.Entities do
		self:Register(entity)
	end

	RunService.Heartbeat:Connect(function(dt)
		self:Update(dt)
	end)
end

function CombatHandler.OnStart(_self: CombatHandler) end

export type CombatHandler = typeof(CombatHandler)
return CombatHandler :: CombatHandler
