--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)
local PhysicsActionTypes = require(script.Parent.PhysicsActionTypes)

type PhysicsAction = PhysicsActionTypes.PhysicsAction

local MIN_KNOCKBACK_DURATION = 0.25
local MAX_KNOCKBACK_DURATION = 3
local KNOCKBACK_DURATION_PER_IMPULSE = 1 / 60
local MIN_WALL_BOUNCE_SPEED = 20
local BOUNCE_MIN_SPEED_RATIO = 0.15

local PhysicsProfiles = {}

function PhysicsProfiles.frames(frames: number): number
	return CombatConstants.framesToSeconds(frames)
end

function PhysicsProfiles.computeKnockbackDuration(impulse: number): number
	return math.clamp(impulse * KNOCKBACK_DURATION_PER_IMPULSE, MIN_KNOCKBACK_DURATION, MAX_KNOCKBACK_DURATION)
end

function PhysicsProfiles.computeMinWallBounceSpeed(impulse: number): number
	return math.max(MIN_WALL_BOUNCE_SPEED, impulse * BOUNCE_MIN_SPEED_RATIO)
end

function PhysicsProfiles.flatUnit(vector: Vector3, fallback: Vector3?): Vector3
	local flat = Vector3.new(vector.X, 0, vector.Z)
	if flat.Magnitude > 1e-6 then
		return flat.Unit
	end

	if fallback then
		local flatFallback = Vector3.new(fallback.X, 0, fallback.Z)
		if flatFallback.Magnitude > 1e-6 then
			return flatFallback.Unit
		end
	end

	return Vector3.new(0, 0, -1)
end

function PhysicsProfiles.directionAwayFrom(sourcePosition: Vector3, targetPosition: Vector3, fallback: Vector3?, upwardBias: number?): Vector3
	local flat = PhysicsProfiles.flatUnit(targetPosition - sourcePosition, fallback)
	return (flat + Vector3.new(0, upwardBias or 0.4, 0)).Unit
end

function PhysicsProfiles.directionWithUp(direction: Vector3, upwardBias: number?): Vector3
	local flat = PhysicsProfiles.flatUnit(direction, Vector3.new(0, 0, -1))
	local biased = flat + Vector3.new(0, upwardBias or 0, 0)
	if biased.Magnitude <= 1e-6 then
		return flat
	end
	return biased.Unit
end

function PhysicsProfiles.knockback(options: {
	id: string?,
	direction: Vector3,
	impulse: number,
	duration: number?,
	minWallBounceSpeed: number?,
	source: PhysicsActionTypes.ActionSource?,
	ownerUID: string?,
	targetUID: string?,
	tags: { string }?,
}): PhysicsAction
	local impulse = math.max(0, options.impulse)
	return PhysicsActionTypes.withDefaults({
		Id = options.id,
		Kind = "Knockback",
		Source = options.source or "Combat",
		Priority = PhysicsActionTypes.Priority.Knockback,
		CancelPolicy = "ReplaceLowerPriority",
		Duration = options.duration or PhysicsProfiles.computeKnockbackDuration(impulse),
		Direction = options.direction,
		Impulse = impulse,
		MinWallBounceSpeed = options.minWallBounceSpeed or PhysicsProfiles.computeMinWallBounceSpeed(impulse),
		LocksMovement = true,
		CanPredict = false,
		OwnerUID = options.ownerUID,
		TargetUID = options.targetUID,
		Tags = options.tags,
	})
end

function PhysicsProfiles.dash(options: {
	id: string?,
	direction: Vector3,
	speed: number?,
	distance: number?,
	frames: number?,
	duration: number?,
	source: PhysicsActionTypes.ActionSource?,
	ownerUID: string?,
	tags: { string }?,
}): PhysicsAction
	local duration = options.duration or (if options.frames then PhysicsProfiles.frames(options.frames) else 0.16)
	local speed = options.speed or ((options.distance or 16) / math.max(duration, 1 / 240))
	local direction = PhysicsProfiles.flatUnit(options.direction, Vector3.new(0, 0, -1))
	return PhysicsActionTypes.withDefaults({
		Id = options.id,
		Kind = "Dash",
		Source = options.source or "ClientPredicted",
		Priority = PhysicsActionTypes.Priority.Dash,
		CancelPolicy = "ReplaceSameKind",
		Duration = duration,
		Direction = direction,
		Velocity = direction * speed,
		CanPredict = true,
		LocksMovement = true,
		OwnerUID = options.ownerUID,
		Tags = options.tags,
	})
end

function PhysicsProfiles.lunge(options: {
	id: string?,
	direction: Vector3,
	speed: number?,
	distance: number?,
	frames: number?,
	duration: number?,
	source: PhysicsActionTypes.ActionSource?,
	ownerUID: string?,
	tags: { string }?,
}): PhysicsAction
	local duration = options.duration or (if options.frames then PhysicsProfiles.frames(options.frames) else 0.1)
	local speed = options.speed or ((options.distance or 8) / math.max(duration, 1 / 240))
	local direction = PhysicsProfiles.flatUnit(options.direction, Vector3.new(0, 0, -1))
	return PhysicsActionTypes.withDefaults({
		Id = options.id,
		Kind = "Lunge",
		Source = options.source or "Skill",
		Priority = PhysicsActionTypes.Priority.Lunge,
		CancelPolicy = "ReplaceLowerPriority",
		Duration = duration,
		Direction = direction,
		Velocity = direction * speed,
		CanPredict = true,
		LocksMovement = true,
		OwnerUID = options.ownerUID,
		Tags = options.tags,
	})
end

function PhysicsProfiles.freeze(options: {
	id: string?,
	frames: number?,
	duration: number?,
	source: PhysicsActionTypes.ActionSource?,
	ownerUID: string?,
	targetUID: string?,
	tags: { string }?,
}): PhysicsAction
	return PhysicsActionTypes.withDefaults({
		Id = options.id,
		Kind = "Freeze",
		Source = options.source or "Combat",
		Priority = PhysicsActionTypes.Priority.Freeze,
		CancelPolicy = "ReplaceLowerPriority",
		Duration = options.duration or PhysicsProfiles.frames(options.frames or 0),
		Velocity = Vector3.zero,
		CanPredict = false,
		LocksMovement = true,
		FreezeVelocity = true,
		OwnerUID = options.ownerUID,
		TargetUID = options.targetUID,
		Tags = options.tags,
	})
end

function PhysicsProfiles.lock(options: {
	id: string?,
	frames: number?,
	duration: number?,
	source: PhysicsActionTypes.ActionSource?,
	ownerUID: string?,
	targetUID: string?,
	tags: { string }?,
}): PhysicsAction
	return PhysicsActionTypes.withDefaults({
		Id = options.id,
		Kind = "Lock",
		Source = options.source or "Combat",
		Priority = PhysicsActionTypes.Priority.Lock,
		CancelPolicy = "ReplaceLowerPriority",
		Duration = options.duration or PhysicsProfiles.frames(options.frames or 0),
		CanPredict = false,
		LocksMovement = true,
		FreezeVelocity = true,
		OwnerUID = options.ownerUID,
		TargetUID = options.targetUID,
		Tags = options.tags,
	})
end

return PhysicsProfiles
