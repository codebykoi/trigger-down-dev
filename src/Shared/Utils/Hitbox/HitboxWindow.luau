local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)
local CombatSpace = require(ReplicatedStorage.Shared.Utils.Combat.CombatSpace)
local HitboxPartPool = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxPartPool)
local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

type HitboxSpec = HitboxTypes.HitboxSpec
type HitboxAnchor = HitboxTypes.HitboxAnchor
type HitboxSampleContext = HitboxTypes.HitboxSampleContext
type HitResult = HitboxTypes.HitResult

export type HitboxWindowContext = {
	SyncPositions: () -> (),
	HurtboxParts: { Part },
	GetEntityFromPart: (Part) -> any?,
	QueryOverlap: ((
		CFrame,
		Vector3,
		HitboxTypes.HitboxShape?,
		{ Part },
		(Part) -> any?,
		{ Exclude: { any }? }?
	) -> { HitResult })?,
	EnableOverlap: boolean?,
	DefaultDebugVisual: boolean?,
	IsDebugVisualEnabled: (() -> boolean)?,
}

local HitboxWindow = {}
HitboxWindow.__index = HitboxWindow

local function getEntityKey(entity: any): string
	if type(entity) == "table" and entity.UID then
		return entity.UID
	end
	return tostring(entity)
end

local function isOwnerValid(owner: any): boolean
	if owner == nil then
		return false
	end
	if owner._destroyed then
		return false
	end
	if owner.Model == nil or owner.Model.Parent == nil then
		return false
	end
	return true
end

local function requiresOwner(anchor: HitboxAnchor): boolean
	return anchor == "FollowOwner" or anchor == "SnapOnStart"
end

local function getVisualSize(shape: string?, size: Vector3): Vector3
	if shape == "Sphere" then
		local diameter = size.X
		return Vector3.new(diameter, diameter, diameter)
	end
	return size
end

function HitboxWindow.new(
	spec: HitboxSpec,
	attackStart: number,
	context: HitboxWindowContext,
	onHit: ((HitResult) -> ())?
)
	local normalizedSpec = HitboxTypes.normalizeSpec(spec)
	local debugVisual = normalizedSpec.DebugVisual
	if debugVisual == nil then
		debugVisual = if context.DefaultDebugVisual ~= nil
			then context.DefaultDebugVisual
			else RunService:IsStudio()
	end

	local self = setmetatable({
		Spec = normalizedSpec,
		AttackStart = attackStart,
		Context = context,
		OnHit = onHit,
		HitCounts = {} :: { [string]: number },
		Cancelled = false,
		Ended = false,
		DebugPart = nil :: Part?,
		DebugVisual = debugVisual,
		EnableOverlap = if context.EnableOverlap ~= nil then context.EnableOverlap else true,
		SnappedCFrame = nil :: CFrame?,
		OnEnded = (Signal() :: any) :: Signal.Signal<>,
	}, HitboxWindow)

	if normalizedSpec.CancelOnOwnerDestroy and self.Spec.Owner and self.Spec.Owner.LocalEvents and self.Spec.Owner.LocalEvents.OnDestroy then
		self.Spec.Owner.LocalEvents.OnDestroy:Connect(function()
			self:Cancel()
		end)
	end

	return self
end

function HitboxWindow:IsActive(): boolean
	return not self.Cancelled and not self.Ended
end

function HitboxWindow:Cancel()
	if self.Ended then
		return
	end
	self.Cancelled = true
	self:_finish()
end

function HitboxWindow:_getCurrentFrame(): number
	return CombatConstants.secondsToFrames(os.clock() - self.AttackStart)
end

function HitboxWindow:_buildSampleContext(currentFrame: number): HitboxSampleContext
	return {
		Frame = currentFrame,
		AttackStart = self.AttackStart,
		Owner = self.Spec.Owner,
		Spec = self.Spec,
		WindowProgress = HitboxTypes.getWindowProgress(self.Spec.StartFrame, self.Spec.EndFrame, currentFrame),
	}
end

function HitboxWindow:_getOwnerRelativeCFrame(): CFrame?
	local owner = self.Spec.Owner
	if not isOwnerValid(owner) then
		return nil
	end

	local rootCFrame = CombatSpace.getRootCFrame(owner.Model)
	if rootCFrame == nil then
		return nil
	end

	return rootCFrame * self.Spec.Offset
end

function HitboxWindow:_getHitboxCFrame(currentFrame: number): CFrame?
	local anchor = self.Spec.Anchor or "FollowOwner"

	if anchor == "Fixed" then
		return self.Spec.CFrame
	end

	if anchor == "Custom" then
		local getCFrame = self.Spec.GetCFrame
		if getCFrame == nil then
			warn("[HitboxWindow] Custom anchor requires GetCFrame")
			return nil
		end
		return getCFrame(self:_buildSampleContext(currentFrame))
	end

	if anchor == "SnapOnStart" then
		if self.SnappedCFrame == nil then
			self.SnappedCFrame = self:_getOwnerRelativeCFrame()
		end
		return self.SnappedCFrame
	end

	return self:_getOwnerRelativeCFrame()
end

function HitboxWindow:_getHitboxSize(currentFrame: number): Vector3
	return HitboxTypes.resolveSize(self.Spec, self:_buildSampleContext(currentFrame))
end

function HitboxWindow:_updateVisual(hitboxCFrame: CFrame, hitboxSize: Vector3)
	local debugVisualEnabled = self.DebugVisual
	if debugVisualEnabled and self.Context.IsDebugVisualEnabled then
		debugVisualEnabled = self.Context.IsDebugVisualEnabled()
	end

	if not debugVisualEnabled then
		self:_releaseVisual()
		return
	end

	local visualSize = getVisualSize(self.Spec.Shape, hitboxSize)

	if self.DebugPart == nil then
		self.DebugPart = HitboxPartPool.Acquire(hitboxCFrame, visualSize)
	else
		HitboxPartPool.Update(self.DebugPart, hitboxCFrame, visualSize)
	end
end

function HitboxWindow:_releaseVisual()
	if self.DebugPart == nil then
		return
	end

	HitboxPartPool.ReleaseImmediate(self.DebugPart)
	self.DebugPart = nil
end

function HitboxWindow:_finish()
	if self.Ended then
		return
	end

	self.Ended = true
	self:_releaseVisual()
	self.OnEnded:Fire()
end

function HitboxWindow:_registerHit(entity: any): boolean
	local maxHits = self.Spec.MaxHitsPerEntity or 1
	local entityKey = getEntityKey(entity)
	local currentHits = self.HitCounts[entityKey] or 0

	if currentHits >= maxHits then
		return false
	end

	self.HitCounts[entityKey] = currentHits + 1
	return true
end

function HitboxWindow:Step()
	if not self:IsActive() then
		return
	end

	local anchor = self.Spec.Anchor or "FollowOwner"
	if requiresOwner(anchor) and not isOwnerValid(self.Spec.Owner) then
		self:Cancel()
		return
	end

	if anchor == "Fixed" and self.Spec.CFrame == nil then
		warn("[HitboxWindow] Fixed anchor requires CFrame")
		self:Cancel()
		return
	end

	local currentFrame = self:_getCurrentFrame()
	if currentFrame < self.Spec.StartFrame then
		return
	end

	if currentFrame > self.Spec.EndFrame then
		self:_finish()
		return
	end

	local hitboxCFrame = self:_getHitboxCFrame(currentFrame)
	if hitboxCFrame == nil then
		self:Cancel()
		return
	end

	local hitboxSize = self:_getHitboxSize(currentFrame)
	if hitboxSize == nil then
		self:Cancel()
		return
	end

	self:_updateVisual(hitboxCFrame, hitboxSize)

	if not self.EnableOverlap or self.OnHit == nil then
		return
	end

	local queryOverlap = self.Context.QueryOverlap
	if queryOverlap == nil then
		warn("[HitboxWindow] EnableOverlap requires QueryOverlap")
		self:Cancel()
		return
	end

	self.Context.SyncPositions()

	local results = queryOverlap(
		hitboxCFrame,
		hitboxSize,
		self.Spec.Shape,
		self.Context.HurtboxParts,
		self.Context.GetEntityFromPart,
		{ Exclude = self.Spec.Exclude }
	)

	for _, result in results do
		if not self:_registerHit(result.Entity) then
			continue
		end

		if self.DebugPart then
			HitboxPartPool.MarkHit(self.DebugPart)
		end

		result.Frame = currentFrame
		result.Size = hitboxSize
		self.OnHit(result)
	end
end

export type HitboxWindow = typeof(HitboxWindow.new(
	{} :: HitboxSpec,
	0,
	{} :: HitboxWindowContext,
	nil :: ((HitResult) -> ())?
))

return HitboxWindow
