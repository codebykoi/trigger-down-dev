--!strict

export type ActionKind = "Knockback" | "Dash" | "Lunge" | "Freeze" | "Lock"
export type ActionSource = "Server" | "ClientPredicted" | "Skill" | "Combat"
export type CancelPolicy = "ReplaceLowerPriority" | "ReplaceSameKind" | "Queue" | "Ignore"

export type PhysicsAction = {
	Id: string?,
	Kind: ActionKind,
	Source: ActionSource?,
	Priority: number?,
	CancelPolicy: CancelPolicy?,
	Duration: number,
	Elapsed: number?,
	Direction: Vector3?,
	Velocity: Vector3?,
	Impulse: number?,
	MinWallBounceSpeed: number?,
	CanPredict: boolean?,
	LocksMovement: boolean?,
	FreezeVelocity: boolean?,
	OwnerUID: string?,
	TargetUID: string?,
	Tags: { string }?,
	Meta: { [string]: any }?,
}

export type PhysicsSnapshot = {
	EntityUID: string,
	ActionId: string,
	Kind: ActionKind,
	Elapsed: number,
	Duration: number,
	Position: Vector3?,
	Velocity: Vector3,
	Ended: boolean?,
}

local PhysicsActionTypes = {}

PhysicsActionTypes.Priority = {
	Lock = 10,
	Dash = 20,
	Lunge = 30,
	Knockback = 80,
	Freeze = 100,
}

local nextActionId = 0

function PhysicsActionTypes.newActionId(prefix: string?): string
	nextActionId += 1
	return `{prefix or "physics"}_{os.clock()}_{nextActionId}`
end

function PhysicsActionTypes.withDefaults(action: PhysicsAction): PhysicsAction
	local kind = action.Kind
	local priority = action.Priority or PhysicsActionTypes.Priority[kind] or 0

	action.Id = action.Id or PhysicsActionTypes.newActionId(string.lower(kind))
	action.Priority = priority
	action.CancelPolicy = action.CancelPolicy or "ReplaceLowerPriority"
	action.Duration = math.max(0, action.Duration or 0)
	action.Elapsed = action.Elapsed or 0
	action.Source = action.Source or "Server"
	action.LocksMovement = if action.LocksMovement == nil then kind ~= "Dash" else action.LocksMovement
	action.FreezeVelocity = if action.FreezeVelocity == nil then kind == "Freeze" or kind == "Lock" else action.FreezeVelocity
	return action
end

function PhysicsActionTypes.isMotionAction(action: PhysicsAction): boolean
	return action.Kind == "Knockback" or action.Kind == "Dash" or action.Kind == "Lunge"
end

function PhysicsActionTypes.blocksMovement(action: PhysicsAction): boolean
	return action.LocksMovement == true or action.Kind == "Freeze" or action.Kind == "Lock" or action.Kind == "Knockback"
end

function PhysicsActionTypes.shouldReplace(active: PhysicsAction, incoming: PhysicsAction): boolean
	local policy = incoming.CancelPolicy or "ReplaceLowerPriority"
	if policy == "Ignore" then
		return false
	end
	if policy == "ReplaceSameKind" then
		return active.Kind == incoming.Kind
	end
	if policy == "Queue" then
		return false
	end
	return (incoming.Priority or 0) >= (active.Priority or 0)
end

return PhysicsActionTypes
