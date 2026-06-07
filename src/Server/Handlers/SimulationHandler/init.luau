local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ServerScriptService.Handlers.EntityHandler.Entities.base_entity.Server)
local Bus = require(ReplicatedStorage.Shared.Bus)
local CombatHandler = require(ServerScriptService.Handlers.CombatHandler)
local PhysicsActionTypes = require(ReplicatedStorage.Shared.Utils.Physics.PhysicsActionTypes)
local PhysicsProfiles = require(ReplicatedStorage.Shared.Utils.Physics.PhysicsProfiles)
local PlayerHandler = require(ServerScriptService.Handlers.PlayerHandler)
local Simulation = require(script.Simulation)
local SimulationConstants = require(script.SimulationConstants)

type Entity = BaseEntityServer.Entity
type PhysicsAction = PhysicsActionTypes.PhysicsAction

--[[
	Applies and steps combat physics actions: knockback, dash, lunge, freeze, lock.

	Server stays authoritative. Client-owned dash/lunge may be predicted locally,
	then confirmed/corrected by Physics.StartAction/Snapshot/EndAction packets.
]]

local SimulationHandler = {
	dependencies = { "CombatHandler" },

	_actions = {} :: { [string]: { [string]: PhysicsAction } },
	_lastDash = {} :: { [string]: number },
}

local DASH_COOLDOWN = 0.35
local MAX_DASH_SPEED = 110
local MIN_DASH_DURATION = 0.08
local MAX_DASH_DURATION = 0.3

local function getRootPart(entity: Entity): BasePart?
	local model = entity.Model
	if model == nil then
		return nil
	end

	local primaryPart = model.PrimaryPart
	if primaryPart and primaryPart:IsA("BasePart") then
		return primaryPart
	end

	return nil
end

local function getPlayer(entity: Entity): Player?
	local owner = entity.Data.Owner
	if typeof(owner) == "Instance" and owner:IsA("Player") then
		return owner
	end
	return nil
end

local function fireWallHit(entity: Entity)
	local player = getPlayer(entity)
	if player then
		Bus.Knockback.WallHit:FireClient(player, entity.UID)
	end

	for _, target in Players:GetPlayers() do
		Bus.Physics.Event:FireClient(target, entity.UID, "WallHit", {})
	end
end

local function fireToAll(packet: any, ...)
	for _, player in Players:GetPlayers() do
		packet:FireClient(player, ...)
	end
end

local function getActionId(action: PhysicsAction): string
	return action.Id or PhysicsActionTypes.newActionId(string.lower(action.Kind))
end

local function getActionBucket(self: SimulationHandler, entityUID: string): { [string]: PhysicsAction }
	local bucket = self._actions[entityUID]
	if bucket == nil then
		bucket = {}
		self._actions[entityUID] = bucket
	end
	return bucket
end

local function getRootPartFromActionEntity(entity: Entity): BasePart?
	return getRootPart(entity)
end

function SimulationHandler.ApplyKnockback(_self: SimulationHandler, victim: Entity, direction: Vector3, impulse: number)
	if CombatHandler:IsDead(victim) or impulse <= 0 then
		return
	end

	if direction.Magnitude <= 1e-6 then
		return
	end

	local session = CombatHandler.Sessions[victim.UID]
	if session == nil then
		return
	end

	local action = PhysicsProfiles.knockback({
		direction = direction,
		impulse = impulse,
		targetUID = victim.UID,
	})

	_self:ApplyAction(victim, action)
end

function SimulationHandler.GetActiveActions(self: SimulationHandler, entity: Entity): { [string]: PhysicsAction }
	return getActionBucket(self, entity.UID)
end

function SimulationHandler.HasActiveKind(self: SimulationHandler, entity: Entity, kind: PhysicsActionTypes.ActionKind): boolean
	local bucket = self._actions[entity.UID]
	if bucket == nil then
		return false
	end
	for _, action in bucket do
		if action.Kind == kind then
			return true
		end
	end
	return false
end

function SimulationHandler.CanDriveMovement(self: SimulationHandler, entity: Entity): boolean
	local bucket = self._actions[entity.UID]
	if bucket then
		for _, action in bucket do
			if PhysicsActionTypes.blocksMovement(action) then
				return false
			end
		end
	end
	return CombatHandler:CanAct(entity)
end

function SimulationHandler._removeAction(self: SimulationHandler, entityUID: string, actionId: string, reason: string)
	local bucket = self._actions[entityUID]
	if bucket == nil or bucket[actionId] == nil then
		return
	end

	bucket[actionId] = nil
	fireToAll(Bus.Physics.EndAction, entityUID, actionId, reason)
end

function SimulationHandler._replaceConflicts(self: SimulationHandler, entityUID: string, action: PhysicsAction)
	local bucket = getActionBucket(self, entityUID)
	if action.Kind == "Freeze" then
		return
	end
	for actionId, active in bucket do
		if active.Kind ~= "Freeze" and PhysicsActionTypes.shouldReplace(active, action) then
			bucket[actionId] = nil
			fireToAll(Bus.Physics.EndAction, entityUID, actionId, "Replaced")
		end
	end
end

function SimulationHandler._removeActionsByKind(self: SimulationHandler, entityUID: string, kind: PhysicsActionTypes.ActionKind, reason: string)
	local bucket = self._actions[entityUID]
	if bucket == nil then
		return
	end

	for actionId, action in bucket do
		if action.Kind == kind then
			bucket[actionId] = nil
			fireToAll(Bus.Physics.EndAction, entityUID, actionId, reason)
		end
	end
end

function SimulationHandler._applyKnockbackAction(_self: SimulationHandler, entity: Entity, action: PhysicsAction): boolean
	local session = CombatHandler.Sessions[entity.UID]
	if session == nil then
		return false
	end

	local direction = action.Direction
	local impulse = action.Impulse or 0
	if direction == nil or direction.Magnitude <= 1e-6 or impulse <= 0 then
		return false
	end

	session:ApplyKnockback(
		direction,
		impulse,
		action.Duration,
		action.MinWallBounceSpeed or PhysicsProfiles.computeMinWallBounceSpeed(impulse)
	)

	local rootPart = getRootPart(entity)
	if rootPart then
		Simulation.faceHorizontalVelocity(rootPart, direction.Unit * impulse)
	end
	return true
end

function SimulationHandler.ApplyAction(self: SimulationHandler, entity: Entity, action: PhysicsAction): string?
	if CombatHandler:IsDead(entity) then
		return nil
	end

	action = PhysicsActionTypes.withDefaults(action)
	action.TargetUID = action.TargetUID or entity.UID
	action.Id = getActionId(action)

	if action.Kind == "Knockback" and not self:_applyKnockbackAction(entity, action) then
		return nil
	end

	self:_replaceConflicts(entity.UID, action)

	if action.Duration > 0 or PhysicsActionTypes.isMotionAction(action) then
		getActionBucket(self, entity.UID)[action.Id] = action
	end

	fireToAll(Bus.Physics.StartAction, entity.UID, action)
	return action.Id
end

function SimulationHandler.ApplyDash(self: SimulationHandler, entity: Entity, direction: Vector3, speed: number?, duration: number?): string?
	if not CombatHandler:CanAct(entity) then
		return nil
	end

	return self:ApplyAction(entity, PhysicsProfiles.dash({
		direction = direction,
		speed = speed,
		duration = duration,
		ownerUID = entity.UID,
		source = "Server",
	}))
end

function SimulationHandler.ApplyLunge(self: SimulationHandler, entity: Entity, direction: Vector3, distance: number?, frames: number?): string?
	if CombatHandler:IsDead(entity) then
		return nil
	end

	return self:ApplyAction(entity, PhysicsProfiles.lunge({
		direction = direction,
		distance = distance,
		frames = frames,
		ownerUID = entity.UID,
		source = "Skill",
	}))
end

function SimulationHandler.ApplyFreeze(self: SimulationHandler, entities: { Entity }, frames: number)
	for _, entity in entities do
		self:ApplyAction(entity, PhysicsProfiles.freeze({
			frames = frames,
			targetUID = entity.UID,
		}))
	end
end

function SimulationHandler._stepTimedActions(self: SimulationHandler, entity: Entity, dt: number): boolean
	local bucket = self._actions[entity.UID]
	if bucket == nil then
		return false
	end

	local frozen = false
	for actionId, action in bucket do
		if action.Kind == "Freeze" or action.Kind == "Lock" then
			action.Elapsed = (action.Elapsed or 0) + dt
			if action.FreezeVelocity then
				local rootPart = getRootPartFromActionEntity(entity)
				Simulation.zeroVelocity(rootPart)
			end
			frozen = frozen or action.Kind == "Freeze"
			if (action.Elapsed or 0) >= action.Duration then
				self:_removeAction(entity.UID, actionId, "Completed")
			end
		end
	end

	return frozen
end

function SimulationHandler._stepMotionActions(self: SimulationHandler, entity: Entity, dt: number)
	local bucket = self._actions[entity.UID]
	if bucket == nil then
		return
	end

	local rootPart = getRootPartFromActionEntity(entity)
	if rootPart == nil then
		return
	end

	for actionId, action in bucket do
		if action.Kind == "Dash" or action.Kind == "Lunge" then
			action.Elapsed = (action.Elapsed or 0) + dt
			local velocity = action.Velocity
			if velocity == nil then
				local direction = action.Direction or rootPart.CFrame.LookVector
				velocity = direction.Unit * ((action.Impulse or 0) / math.max(action.Duration, 1 / 240))
			end

			rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, rootPart.AssemblyLinearVelocity.Y, velocity.Z)

			fireToAll(Bus.Physics.Snapshot, {
				EntityUID = entity.UID,
				ActionId = actionId,
				Kind = action.Kind,
				Elapsed = action.Elapsed or 0,
				Duration = action.Duration,
				Position = rootPart.Position,
				Velocity = rootPart.AssemblyLinearVelocity,
				Ended = false,
			})

			if (action.Elapsed or 0) >= action.Duration then
				self:_removeAction(entity.UID, actionId, "Completed")
			end
		elseif action.Kind == "Knockback" then
			action.Elapsed = (action.Elapsed or 0) + dt
			fireToAll(Bus.Physics.Snapshot, {
				EntityUID = entity.UID,
				ActionId = actionId,
				Kind = action.Kind,
				Elapsed = action.Elapsed or 0,
				Duration = action.Duration,
				Position = rootPart.Position,
				Velocity = rootPart.AssemblyLinearVelocity,
				Ended = false,
			})
		end
	end
end

function SimulationHandler._handleRequestAction(self: SimulationHandler, player: Player, action: PhysicsAction)
	if type(action) ~= "table" then
		return
	end

	local entity = PlayerHandler:GetEntity(player)
	if entity == nil or CombatHandler:IsDead(entity) then
		return
	end

	if action.Kind ~= "Dash" and action.Kind ~= "Lunge" then
		return
	end

	if not CombatHandler:CanAct(entity) then
		fireToAll(Bus.Physics.EndAction, entity.UID, action.Id or "", "Rejected")
		return
	end

	if action.Kind == "Dash" then
		local now = os.clock()
		if now - (self._lastDash[entity.UID] or 0) < DASH_COOLDOWN then
			fireToAll(Bus.Physics.EndAction, entity.UID, action.Id or "", "Rejected")
			return
		end

		self._lastDash[entity.UID] = now
		action.Duration = math.clamp(action.Duration or 0.14, MIN_DASH_DURATION, MAX_DASH_DURATION)
		local direction = action.Direction or Vector3.new(0, 0, -1)
		if direction.Magnitude <= 1e-6 then
			direction = Vector3.new(0, 0, -1)
		end
		local speed = if action.Velocity then action.Velocity.Magnitude else 0
		local flatDirection = Vector3.new(direction.X, 0, direction.Z)
		if flatDirection.Magnitude <= 1e-6 then
			flatDirection = Vector3.new(0, 0, -1)
		end
		action.Direction = flatDirection.Unit
		action.Velocity = action.Direction * math.clamp(speed, 0, MAX_DASH_SPEED)
	end

	action.OwnerUID = entity.UID
	action.TargetUID = entity.UID
	action.Source = "ClientPredicted"
	action.CanPredict = true
	self:ApplyAction(entity, action)
end

function SimulationHandler._stepSession(_self: SimulationHandler, session: any, dt: number)
	local entity = session.Entity
	if entity._destroyed then
		return
	end

	local model = entity.Model
	if model == nil or not model:IsDescendantOf(game) then
		return
	end

	local rootPart = getRootPart(entity)
	if rootPart == nil then
		return
	end

	if _self:_stepTimedActions(entity, dt) then
		return
	end

	if session:IsHitlag() then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		return
	end

	local params = session.Params

	if session:IsKnockback() then
		local result = Simulation.stepKnockback(rootPart, model, params, dt)
		if result.wallHit and params.velocity.Magnitude >= params.minWallBounceSpeed then
			session:ApplyWallStun(SimulationConstants.DEFAULT_WALL_STUN_SECONDS)
			fireWallHit(entity)
		end
		if result.groundHit then
			if result.groundBounce or result.settled then
				session:ResetJuggle()
			end
		end
		if result.settled then
			_self:_removeActionsByKind(entity.UID, "Knockback", "Settled")
		end
	elseif session:IsWallStun() then
		Simulation.stepWallStun(rootPart, params, dt)
	end

	_self:_stepMotionActions(entity, dt)
end

function SimulationHandler.StepAll(self: SimulationHandler, dt: number)
	for _, session in CombatHandler.Sessions do
		self:_stepSession(session, dt)
	end
end

function SimulationHandler.OnInit(self: SimulationHandler)
	RunService.Heartbeat:Connect(function(dt)
		self:StepAll(dt)
	end)
end

function SimulationHandler.OnStart(self: SimulationHandler)
	Bus.Physics.RequestAction.OnServerEvent:Connect(function(player: Player, action: PhysicsAction)
		self:_handleRequestAction(player, action)
	end)
end

export type SimulationHandler = typeof(SimulationHandler)
return SimulationHandler :: SimulationHandler
