local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)
local janitor = require(ReplicatedStorage.Packages.janitor)
local StateMachine = require(ReplicatedStorage.Shared.Libs.StateMachine)

export type CombatStateName =
	"Idle"
	| "Attacking"
	| "Stunned"
	| "IFrame"
	| "Dead"

local CombatSession = {}
CombatSession.__index = CombatSession

function CombatSession.new(entity: any, onStateChanged: (CombatSession, CombatStateName?, CombatStateName) -> ())
	local params = {
		stunRemaining = 0,
		iFrameRemaining = 0,
		attackRemaining = 0,
		hitlagRemaining = 0,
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
				onUpdate = function(dt: number)
					params.stunRemaining = math.max(0, params.stunRemaining - dt)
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

function CombatSession:IsHitlag(): boolean
	return self.Params.hitlagRemaining > 0
end

function CombatSession:CanAct(): boolean
	if self:IsDead() then
		return false
	end
	if self:IsHitlag() then
		return false
	end
	if self:IsStunned() then
		return false
	end
	return true
end

function CombatSession:CanBeHit(): boolean
	return not self:HasIFrames() and not self:IsDead()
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

	self:ForceState("Stunned")
end

function CombatSession:ApplyIFrames(frames: number)
	self.Params.iFrameRemaining = CombatConstants.framesToSeconds(frames)
	self:ForceState("IFrame")
end

function CombatSession:EnterAttacking(frames: number)
	self.Params.attackRemaining = CombatConstants.framesToSeconds(frames)
	self:ForceState("Attacking")
end

function CombatSession:ApplyHitlag(frames: number)
	self.Params.hitlagRemaining += CombatConstants.framesToSeconds(frames)
end

function CombatSession:ClearStun()
	self.Params.stunRemaining = 0
	if self:IsInState("Stunned") then
		self:ForceState("Idle")
	end
end

export type CombatSession = typeof(CombatSession.new(nil :: any, function() end))

return CombatSession
