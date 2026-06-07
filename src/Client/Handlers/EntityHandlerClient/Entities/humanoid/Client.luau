local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseClient = require(ReplicatedStorage.Handlers.EntityHandlerClient.Entities.base_entity.Client)
local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)

local KNOCKBACK_ANIMATION_ID = "rbxassetid://126589537613457"
local KNOCKBACK_UP_FRAME = 0
local KNOCKBACK_HORIZONTAL_FRAME = 20
local KNOCKBACK_DOWN_FRAME = 40
local KNOCKBACK_VERTICAL_EPSILON = 10

local HumanoidEntity = {}
HumanoidEntity.__index = HumanoidEntity
setmetatable(HumanoidEntity, { __index = BaseClient })

function HumanoidEntity.new(...): HumanoidEntityClient
	return setmetatable(BaseClient.new(...), HumanoidEntity)
end

function HumanoidEntity.Init(self: HumanoidEntityClient)
	BaseClient.Init(self)
end

function HumanoidEntity._getKnockbackTrack(self: HumanoidEntityClient): AnimationTrack?
	if self._knockbackTrack then
		return self._knockbackTrack
	end

	local model = self.Model
	if model == nil then
		return nil
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return nil
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = KNOCKBACK_ANIMATION_ID
	self.Janitor:Add(animation)

	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = false
	self._knockbackTrack = track

	return track
end

function HumanoidEntity.SetKnockbackVelocity(self: HumanoidEntityClient, velocity: Vector3)
	local track = self:_getKnockbackTrack()
	if track == nil then
		return
	end

	if not track.IsPlaying then
		track:Play(0, 1, 0)
	end
	track:AdjustSpeed(0)

	local frame = KNOCKBACK_HORIZONTAL_FRAME
	if velocity.Y > KNOCKBACK_VERTICAL_EPSILON then
		frame = KNOCKBACK_UP_FRAME
	elseif velocity.Y < -KNOCKBACK_VERTICAL_EPSILON then
		frame = KNOCKBACK_DOWN_FRAME
	end

	track.TimePosition = CombatConstants.framesToSeconds(frame)
end

function HumanoidEntity.StopKnockbackAnimation(self: HumanoidEntityClient)
	local track = self._knockbackTrack
	if track == nil then
		self._knockbackTrack = nil
		return
	end

	self._knockbackTrack = nil
	if track.IsPlaying then
		track:Stop(0.05)
	end
	task.delay(0.05, function()
		track:Destroy()
	end)
end

export type HumanoidEntityClient = typeof(HumanoidEntity.new(nil :: any, ""))
return HumanoidEntity
