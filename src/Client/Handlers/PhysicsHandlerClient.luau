--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bus = require(ReplicatedStorage.Shared.Bus)
local CombatHandlerClient = require(ReplicatedStorage.Handlers.CombatHandlerClient)
local EntityHandler = require(ReplicatedStorage.Handlers.EntityHandlerClient)
local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)
local KnockbackSimulation = require(ReplicatedStorage.Shared.Utils.Physics.KnockbackSimulation)
local PhysicsActionTypes = require(ReplicatedStorage.Shared.Utils.Physics.PhysicsActionTypes)
local PhysicsProfiles = require(ReplicatedStorage.Shared.Utils.Physics.PhysicsProfiles)

type Entity = any
type PhysicsAction = PhysicsActionTypes.PhysicsAction
type PhysicsSnapshot = PhysicsActionTypes.PhysicsSnapshot

local localPlayer = Players.LocalPlayer
local PhysicsHandlerClient = {
	dependencies = { "EntityHandlerClient", "CombatHandlerClient" },

	_actions = {} :: { [string]: { [string]: PhysicsAction } },
	_predicted = {} :: { [string]: boolean },
}

local function getRootPart(entity: Entity): BasePart?
	local model = entity and entity.Model
	if model == nil then
		return nil
	end

	local primaryPart = model.PrimaryPart
	if primaryPart and primaryPart:IsA("BasePart") then
		return primaryPart
	end

	return nil
end

local function getLocalEntity(): Entity?
	local character = localPlayer.Character
	if character == nil then
		return nil
	end
	return EntityHandler.ModelToEntity[character]
end

local function getActionBucket(self: PhysicsHandlerClient, entityUID: string): { [string]: PhysicsAction }
	local bucket = self._actions[entityUID]
	if bucket == nil then
		bucket = {}
		self._actions[entityUID] = bucket
	end
	return bucket
end

local function actionHasKind(bucket: { [string]: PhysicsAction }?, kind: PhysicsActionTypes.ActionKind): boolean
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

local function createKnockbackParams(action: PhysicsAction): KnockbackSimulation.SimParams?
	local direction = action.Direction
	local impulse = action.Impulse or 0
	if direction == nil or direction.Magnitude <= 1e-6 or impulse <= 0 then
		return nil
	end

	return {
		velocity = direction.Unit * impulse,
		knockbackRemaining = action.Duration,
		wallStunRemaining = 0,
		minWallBounceSpeed = action.MinWallBounceSpeed or PhysicsProfiles.computeMinWallBounceSpeed(impulse),
		knockbackSpeed = impulse,
		tumbleSettled = false,
	}
end

local function pauseEntityAnimations(entity: Entity, duration: number)
	local model = entity and entity.Model
	if model == nil then
		return
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		return
	end

	for _, track in animator:GetPlayingAnimationTracks() do
		local timePosition = track.TimePosition
		track:AdjustSpeed(0)
		task.delay(duration, function()
			if track.IsPlaying then
				track.TimePosition = timePosition
				track:AdjustSpeed(1)
			end
		end)
	end
end

local function setEntityKnockbackVelocity(entity: Entity, velocity: Vector3)
	local typedEntity = entity :: any
	local method = typedEntity and typedEntity.SetKnockbackVelocity
	if type(method) ~= "function" then
		return
	end

	(method :: any)(typedEntity, velocity)
end

local function stopEntityKnockbackAnimation(entity: Entity?)
	local typedEntity = entity :: any
	local method = typedEntity and typedEntity.StopKnockbackAnimation
	if type(method) ~= "function" then
		return
	end

	(method :: any)(typedEntity)
end

function PhysicsHandlerClient.GetLocalEntity(_self: PhysicsHandlerClient): Entity?
	return getLocalEntity()
end

function PhysicsHandlerClient.StartLocalAction(self: PhysicsHandlerClient, entityUID: string, action: PhysicsAction, predicted: boolean?)
	action = PhysicsActionTypes.withDefaults(action)
	if action.Id == nil then
		return
	end

	local bucket = getActionBucket(self, entityUID)
	if action.Kind ~= "Freeze" then
		for activeId, active in bucket do
			if active.Kind ~= "Freeze" and PhysicsActionTypes.shouldReplace(active, action) then
				if active.Kind == "Knockback" then
					stopEntityKnockbackAnimation(EntityHandler.Entities[entityUID])
				end
				bucket[activeId] = nil
				self._predicted[activeId] = nil
			end
		end
	end

	if action.Kind == "Knockback" then
		local params = createKnockbackParams(action)
		if params == nil then
			return
		end
		local entity = EntityHandler.Entities[entityUID]
		local rootPart = if entity then getRootPart(entity) else nil
		KnockbackSimulation.faceHorizontalVelocity(rootPart, params.velocity)

		local meta = action.Meta or {}
		meta.KnockbackParams = params
		action.Meta = meta
	end

	bucket[action.Id] = action
	self._predicted[action.Id] = predicted == true
end

function PhysicsHandlerClient.EndLocalAction(self: PhysicsHandlerClient, entityUID: string, actionId: string)
	local bucket = self._actions[entityUID]
	if bucket == nil then
		return
	end

	local action = bucket[actionId]
	if action and action.Kind == "Knockback" then
		stopEntityKnockbackAnimation(EntityHandler.Entities[entityUID])
	end

	bucket[actionId] = nil
	self._predicted[actionId] = nil
end

function PhysicsHandlerClient.PredictAction(self: PhysicsHandlerClient, action: PhysicsAction, sendRequest: boolean?): string?
	local entity = getLocalEntity()
	if entity == nil or not self:CanDriveMovement(entity) then
		return nil
	end

	action = PhysicsActionTypes.withDefaults(action)
	action.OwnerUID = entity.UID
	action.TargetUID = entity.UID
	action.Source = "ClientPredicted"
	action.CanPredict = true

	if action.Id == nil then
		return nil
	end

	self:StartLocalAction(entity.UID, action, true)
	if sendRequest ~= false then
		Bus.Physics.RequestAction:Fire(action)
	end
	return action.Id
end

function PhysicsHandlerClient.PredictDash(self: PhysicsHandlerClient, direction: Vector3, speed: number?, duration: number?): string?
	return self:PredictAction(PhysicsProfiles.dash({
		direction = direction,
		speed = speed,
		duration = duration,
	}))
end

function PhysicsHandlerClient.PredictLunge(
	self: PhysicsHandlerClient,
	direction: Vector3,
	distance: number?,
	frames: number?,
	sendRequest: boolean?
): string?
	return self:PredictAction(PhysicsProfiles.lunge({
		direction = direction,
		distance = distance,
		frames = frames,
	}), sendRequest)
end

function PhysicsHandlerClient.CanDriveMovement(self: PhysicsHandlerClient, entity: Entity): boolean
	local bucket = self._actions[entity.UID]
	if bucket then
		for _, action in bucket do
			if PhysicsActionTypes.blocksMovement(action) then
				return false
			end
		end
	end

	return CombatHandlerClient:CanAct(entity)
end

function PhysicsHandlerClient._applySnapshot(self: PhysicsHandlerClient, snapshot: PhysicsSnapshot)
	if type(snapshot) ~= "table" then
		return
	end

	local entity = EntityHandler.Entities[snapshot.EntityUID]
	if entity == nil then
		return
	end

	local bucket = self._actions[snapshot.EntityUID]
	local action = bucket and bucket[snapshot.ActionId]
	if action then
		action.Elapsed = snapshot.Elapsed
		if action.Kind == "Knockback" and snapshot.Velocity and entity ~= getLocalEntity() then
			local params = action.Meta and action.Meta.KnockbackParams
			if type(params) == "table" then
				params.velocity = snapshot.Velocity
			end
		end
	end

	if snapshot.Ended then
		self:EndLocalAction(snapshot.EntityUID, snapshot.ActionId)
		return
	end

	if entity ~= getLocalEntity() then
		return
	end

	-- Keep authoritative timing, but avoid hard CFrame snaps during short predicted moves.
	-- Server still owns validation and can end/reject the action.
end

function PhysicsHandlerClient._stepKnockbackAnimations(self: PhysicsHandlerClient)
	for entityUID, bucket in self._actions do
		local knockbackParams = nil
		for _, action in bucket do
			if action.Kind == "Knockback" then
				knockbackParams = action.Meta and action.Meta.KnockbackParams
				break
			end
		end
		if type(knockbackParams) ~= "table" then
			continue
		end

		local entity = EntityHandler.Entities[entityUID]
		if entity == nil then
			continue
		end

		setEntityKnockbackVelocity(entity, knockbackParams.velocity)
	end
end

function PhysicsHandlerClient._stepLocalActions(self: PhysicsHandlerClient, dt: number)
	local entity = getLocalEntity()
	if entity == nil then
		return
	end

	local rootPart = getRootPart(entity)
	if rootPart == nil then
		return
	end

	local bucket = self._actions[entity.UID]
	if bucket == nil then
		return
	end

	if actionHasKind(bucket, "Freeze") then
		for actionId, action in bucket do
			if action.Kind == "Freeze" or action.Kind == "Lock" then
				action.Elapsed = (action.Elapsed or 0) + dt
				if action.FreezeVelocity then
					rootPart.AssemblyLinearVelocity = Vector3.zero
				end
				if (action.Elapsed or 0) >= action.Duration then
					self:EndLocalAction(entity.UID, actionId)
				end
			end
		end
		return
	end

	for actionId, action in bucket do
		action.Elapsed = (action.Elapsed or 0) + dt

		if action.Kind == "Freeze" or action.Kind == "Lock" then
			if action.FreezeVelocity then
				rootPart.AssemblyLinearVelocity = Vector3.zero
			end
		elseif action.Kind == "Dash" or action.Kind == "Lunge" then
			local velocity = action.Velocity
			if velocity then
				rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, rootPart.AssemblyLinearVelocity.Y, velocity.Z)
			end
		elseif action.Kind == "Knockback" then
			local params = action.Meta and action.Meta.KnockbackParams
			if type(params) == "table" then
				if params.wallStunRemaining > 0 then
					KnockbackSimulation.stepWallStun(rootPart, params, dt)
				else
					local result = KnockbackSimulation.stepKnockback(rootPart, entity.Model, params, dt)
					if result.wallHit and params.velocity.Magnitude >= params.minWallBounceSpeed then
						params.wallStunRemaining += KnockbackSimulation.Constants.DEFAULT_WALL_STUN_SECONDS
					end
				end

				if params.tumbleSettled then
					self:EndLocalAction(entity.UID, actionId)
					continue
				end
			end
		end

		if (action.Elapsed or 0) >= action.Duration then
			if action.Kind ~= "Knockback" then
				self:EndLocalAction(entity.UID, actionId)
			end
		end
	end
end

function PhysicsHandlerClient.OnInit(self: PhysicsHandlerClient)
	Bus.Physics.StartAction.OnClientEvent:Connect(function(entityUID: string, action: PhysicsAction)
		if type(action) ~= "table" then
			return
		end
		self:StartLocalAction(entityUID, action, false)
	end)

	Bus.Physics.Snapshot.OnClientEvent:Connect(function(snapshot: PhysicsSnapshot)
		self:_applySnapshot(snapshot)
	end)

	Bus.Physics.EndAction.OnClientEvent:Connect(function(entityUID: string, actionId: string, _reason: string)
		self:EndLocalAction(entityUID, actionId)
	end)

	Bus.Combat.Hitlag.OnClientEvent:Connect(function(entityUIDs: { string }, frames: number)
		local hitlagFrames = if type(frames) == "number" then frames else 6
		local duration = CombatConstants.framesToSeconds(hitlagFrames)

		for _, entityUID in entityUIDs do
			local entity = EntityHandler.Entities[entityUID]
			if entity then
				pauseEntityAnimations(entity, duration)
			end

			local hasFreeze = false
			local bucket = self._actions[entityUID]
			if bucket then
				for _, action in bucket do
					if action.Kind == "Freeze" then
						hasFreeze = true
						break
					end
				end
			end
			if hasFreeze then
				continue
			end

			self:StartLocalAction(entityUID, PhysicsProfiles.freeze({
				id = PhysicsActionTypes.newActionId("hitlag"),
				frames = hitlagFrames,
				targetUID = entityUID,
			}), false)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		self:_stepLocalActions(dt)
		self:_stepKnockbackAnimations()
	end)
end

function PhysicsHandlerClient.OnStart(_self: PhysicsHandlerClient) end

export type PhysicsHandlerClient = typeof(PhysicsHandlerClient)
return PhysicsHandlerClient :: PhysicsHandlerClient
