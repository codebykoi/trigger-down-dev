local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)
local Simulation = require(ServerScriptService.Handlers.SimulationHandler.Simulation)
local SimulationConstants = require(ServerScriptService.Handlers.SimulationHandler.SimulationConstants)
local janitor = require(ReplicatedStorage.Packages.janitor)
local StateMachine = require(ReplicatedStorage.Shared.Libs.StateMachine)

export type CombatStateName =
	"Idle"
	| "Attacking"
	| "Stunned"
	| "IFrame"
	| "Dead"
	| "Knockback"
	| "WallStun"
	| "Recovering"

local CombatSession = {}
CombatSession.__index = CombatSession

local function getRootPart(entity: any): BasePart?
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

function CombatSession.new(entity: any, onStateChanged: (CombatSession, CombatStateName?, CombatStateName) -> ())
	local params = {
		stunRemaining = 0,
		iFrameRemaining = 0,
		attackRemaining = 0,
		velocity = Vector3.zero,
		knockbackRemaining = 0,
		recoveringRemaining = 0,
		wallStunRemaining = 0,
		hitlagRemaining = 0,
		juggleCount = 0,
		minWallBounceSpeed = SimulationConstants.MIN_WALL_BOUNCE_SPEED,
		knockbackSpeed = 0,
		tumbleSettled = false,
		pendingKnockbackDirection = Vector3.zero,
		pendingKnockbackImpulse = 0,
		pendingKnockbackDuration = 0,
		pendingKnockbackMinWallBounceSpeed = SimulationConstants.MIN_WALL_BOUNCE_SPEED,
	}

	local self: any
	self = setmetatable({
		Entity = entity,
		FSM = nil :: any,
		Params = params,
		Janitor = janitor.new(),
	}, CombatSession)

	local fsm = StateMachine.new({
		initialState = "Idle",
		params = params,
		states = {
			Idle = {
				onUpdate = function(_dt: number) end,
			},
			Attacking = {
				onUpdate = function(dt: number)
					params.attackRemaining = math.max(0, params.attackRemaining - dt)
				end,
			},
			Stunned = {
				onEnter = function(fromState)
					if fromState and (fromState.name == "Knockback" or fromState.name == "WallStun") then
						params.knockbackRemaining = 0
						params.wallStunRemaining = 0
						params.velocity = Vector3.zero
						params.knockbackSpeed = 0
						Simulation.zeroVelocity(getRootPart(self.Entity))
					end
				end,
				onUpdate = function(dt: number)
					params.stunRemaining = math.max(0, params.stunRemaining - dt)
					Simulation.zeroVelocity(getRootPart(self.Entity))
					if params.stunRemaining <= 0 then
						self:ApplyPendingKnockback()
					end
				end,
			},
			IFrame = {
				onUpdate = function(dt: number)
					params.iFrameRemaining = math.max(0, params.iFrameRemaining - dt)
				end,
			},
			Dead = {
				onUpdate = function(_dt: number) end,
			},
			Knockback = {
				onUpdate = function(_dt: number) end,
			},
			WallStun = {
				onUpdate = function(_dt: number) end,
			},
			Recovering = {
				onEnter = function()
					params.recoveringRemaining = SimulationConstants.RECOVERING_SECONDS
					params.knockbackRemaining = 0
					params.wallStunRemaining = 0
					params.velocity = Vector3.zero
					params.minWallBounceSpeed = SimulationConstants.MIN_WALL_BOUNCE_SPEED
					params.knockbackSpeed = 0
					params.tumbleSettled = false
					self:ResetJuggle()
					Simulation.zeroVelocity(getRootPart(self.Entity))
				end,
				onUpdate = function(dt: number)
					params.recoveringRemaining = math.max(0, params.recoveringRemaining - dt)
				end,
			},
		},
		transitions = {
			{
				from = "Attacking",
				to = "Idle",
				condition = function()
					return params.attackRemaining <= 0
				end,
				priority = 1,
			},
			{
				from = "Stunned",
				to = "Idle",
				condition = function()
					return params.stunRemaining <= 0
				end,
				priority = 1,
			},
			{
				from = "IFrame",
				to = "Idle",
				condition = function()
					return params.iFrameRemaining <= 0
				end,
				priority = 1,
			},
			{
				from = { "Knockback", "WallStun" },
				to = "Stunned",
				condition = function()
					return params.stunRemaining > 0
				end,
				priority = 4,
			},
			{
				from = "*",
				to = "WallStun",
				condition = function()
					return params.wallStunRemaining > 0
				end,
				priority = 3,
			},
			{
				from = "*",
				to = "Knockback",
				condition = function()
					return params.knockbackRemaining > 0 and params.stunRemaining <= 0
				end,
				priority = 2,
			},
			{
				from = "Knockback",
				to = "Recovering",
				condition = function()
					return params.tumbleSettled
				end,
				priority = 1,
			},
			{
				from = "WallStun",
				to = "Knockback",
				condition = function()
					return params.wallStunRemaining <= 0 and params.knockbackRemaining > 0
				end,
				priority = 1,
			},
			{
				from = "WallStun",
				to = "Recovering",
				condition = function()
					return params.wallStunRemaining <= 0 and params.tumbleSettled
				end,
				priority = 1,
			},
			{
				from = "Recovering",
				to = "Stunned",
				condition = function()
					return params.recoveringRemaining <= 0 and params.stunRemaining > 0
				end,
				priority = 2,
			},
			{
				from = "Recovering",
				to = "Idle",
				condition = function()
					return params.recoveringRemaining <= 0
				end,
				priority = 1,
			},
		},
	})

	self.FSM = fsm

	self.Janitor:Add(fsm.onStateChange:Connect(function(newState, oldState)
		onStateChanged(
			self,
			if oldState then oldState.name :: CombatStateName else nil,
			newState.name :: CombatStateName
		)
	end), "Disconnect")

	return self
end

function CombatSession:Destroy()
	self.Janitor:Destroy()
end

function CombatSession:GetState(): CombatStateName
	return (self.FSM:GetCurrentState() or "Idle") :: CombatStateName
end

function CombatSession:IsInState(state: CombatStateName): boolean
	return self:GetState() == state
end

function CombatSession:IsStunned(): boolean
	return self:IsInState("Stunned")
end

function CombatSession:IsAttacking(): boolean
	return self:IsInState("Attacking")
end

function CombatSession:HasIFrames(): boolean
	return self:IsInState("IFrame")
end

function CombatSession:IsDead(): boolean
	return self:IsInState("Dead")
end

function CombatSession:IsKnockback(): boolean
	return self:IsInState("Knockback")
end

function CombatSession:IsWallStun(): boolean
	return self:IsInState("WallStun")
end

function CombatSession:IsRecovering(): boolean
	return self:IsInState("Recovering")
end

function CombatSession:IsHitlag(): boolean
	return self.Params.hitlagRemaining > 0
end

function CombatSession:IsAirborne(): boolean
	return self:IsKnockback() or self:IsWallStun()
end

function CombatSession:CanAct(): boolean
	if self:IsDead() then
		return false
	end
	if self:IsHitlag() then
		return false
	end
	if self:IsStunned() or self:IsKnockback() or self:IsWallStun() or self:IsRecovering() then
		return false
	end
	return true
end

function CombatSession:CanBeHit(): boolean
	return not self:HasIFrames() and not self:IsRecovering() and not self:IsDead()
end

function CombatSession:GetStunRemainingFrames(): number
	return CombatConstants.secondsToFrames(self.Params.stunRemaining)
end

function CombatSession:GetIFramesRemainingFrames(): number
	return CombatConstants.secondsToFrames(self.Params.iFrameRemaining)
end

function CombatSession:GetAttackRemainingFrames(): number
	return CombatConstants.secondsToFrames(self.Params.attackRemaining)
end

function CombatSession:GetJuggleCount(): number
	return self.Params.juggleCount
end

function CombatSession:Update(dt: number)
	if self.Params.hitlagRemaining > 0 then
		self.Params.hitlagRemaining = math.max(0, self.Params.hitlagRemaining - dt)
		return
	end

	self.FSM:Update(dt)
end

function CombatSession:ForceState(state: CombatStateName)
	self.FSM:SetState(state)
end

function CombatSession:ApplyStun(frames: number, refresh: boolean?)
	local seconds = CombatConstants.framesToSeconds(frames)
	if refresh == false then
		self.Params.stunRemaining = math.max(self.Params.stunRemaining, seconds)
	else
		self.Params.stunRemaining = seconds
	end

	if self:IsRecovering() then
		return
	end

	if self:IsAirborne() then
		self.Params.knockbackRemaining = 0
		self.Params.wallStunRemaining = 0
		self.Params.velocity = Vector3.zero
		self.Params.knockbackSpeed = 0
	end

	self:ForceState("Stunned")
	Simulation.zeroVelocity(getRootPart(self.Entity))
end

function CombatSession:ApplyIFrames(frames: number)
	self.Params.iFrameRemaining = CombatConstants.framesToSeconds(frames)
	self:ForceState("IFrame")
end

function CombatSession:EnterAttacking(frames: number)
	self.Params.attackRemaining = CombatConstants.framesToSeconds(frames)
	self:ForceState("Attacking")
end

function CombatSession:ClearPendingKnockback()
	self.Params.pendingKnockbackDirection = Vector3.zero
	self.Params.pendingKnockbackImpulse = 0
	self.Params.pendingKnockbackDuration = 0
	self.Params.pendingKnockbackMinWallBounceSpeed = SimulationConstants.MIN_WALL_BOUNCE_SPEED
end

function CombatSession:QueueKnockback(
	direction: Vector3,
	impulse: number,
	durationSeconds: number,
	minWallBounceSpeed: number
)
	if direction.Magnitude <= 1e-6 or impulse <= 0 then
		return
	end

	self.Params.pendingKnockbackDirection = direction.Unit
	self.Params.pendingKnockbackImpulse += impulse
	self.Params.pendingKnockbackDuration = durationSeconds
	self.Params.pendingKnockbackMinWallBounceSpeed =
		math.max(self.Params.pendingKnockbackMinWallBounceSpeed, minWallBounceSpeed)
end

function CombatSession:ApplyPendingKnockback()
	local impulse = self.Params.pendingKnockbackImpulse
	if impulse <= 0 then
		return
	end

	local direction = self.Params.pendingKnockbackDirection
	local durationSeconds = self.Params.pendingKnockbackDuration
	local minWallBounceSpeed = self.Params.pendingKnockbackMinWallBounceSpeed
	self:ClearPendingKnockback()
	self:ApplyKnockback(direction, impulse, durationSeconds, minWallBounceSpeed, true)
end

function CombatSession:ApplyKnockback(
	direction: Vector3,
	impulse: number,
	durationSeconds: number,
	minWallBounceSpeed: number,
	forceImmediate: boolean?
)
	local rootPart = getRootPart(self.Entity)

	if forceImmediate ~= true and self.Params.stunRemaining > 0 then
		self:QueueKnockback(direction, impulse, durationSeconds, minWallBounceSpeed)
		if rootPart then
			Simulation.zeroVelocity(rootPart)
		end
		return
	end

	if self:IsAirborne() and direction.Magnitude > 1e-6 then
		local speed = math.max(self.Params.velocity.Magnitude, self.Params.knockbackSpeed)
		if speed > 1e-3 then
			self.Params.velocity = direction.Unit * speed
			self.Params.knockbackSpeed = speed
			self.Params.wallStunRemaining = 0
		end
	elseif direction.Magnitude > 1e-6 and impulse > 0 then
		self.Params.velocity += direction.Unit * impulse
		self.Params.knockbackSpeed = math.max(self.Params.knockbackSpeed, self.Params.velocity.Magnitude)
	end

	self.Params.knockbackRemaining += durationSeconds
	self.Params.minWallBounceSpeed = minWallBounceSpeed
	self.Params.tumbleSettled = false
	if self.Params.knockbackRemaining > 0 then
		self:ForceState("Knockback")
	end

	if rootPart then
		rootPart.AssemblyLinearVelocity = self.Params.velocity
	end
end

function CombatSession:ApplyWallStun(seconds: number)
	self.Params.wallStunRemaining += seconds
	self:ForceState("WallStun")
end

function CombatSession:ApplyHitlag(frames: number)
	self.Params.hitlagRemaining += CombatConstants.framesToSeconds(frames)
end

function CombatSession:ForceRecovering()
	self:ClearPendingKnockback()
	self.Params.knockbackRemaining = 0
	self.Params.wallStunRemaining = 0
	self.Params.velocity = Vector3.zero
	self.Params.minWallBounceSpeed = SimulationConstants.MIN_WALL_BOUNCE_SPEED
	self.Params.knockbackSpeed = 0
	self.Params.tumbleSettled = true
	self.Params.recoveringRemaining = SimulationConstants.RECOVERING_SECONDS
	Simulation.zeroVelocity(getRootPart(self.Entity))
	self:ForceState("Recovering")
end

function CombatSession:TryJuggleHit(maxJuggle: number): boolean
	if not self:IsAirborne() then
		return true
	end

	if self.Params.juggleCount >= maxJuggle then
		return false
	end

	self.Params.juggleCount += 1
	return true
end

function CombatSession:ResetJuggle()
	self.Params.juggleCount = 0
end

function CombatSession:ClearStun()
	self.Params.stunRemaining = 0
	if self:IsInState("Stunned") then
		self:ForceState("Idle")
	end
end

export type CombatSession = typeof(CombatSession.new(nil :: any, function() end))

return CombatSession
