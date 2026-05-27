export type HitboxShape = "Box" | "Sphere"

export type HitboxAnchor = "FollowOwner" | "Fixed" | "SnapOnStart" | "Custom"

export type HitboxSampleContext = {
	Frame: number,
	AttackStart: number,
	Owner: any?,
	Spec: HitboxSpec,
	WindowProgress: number,
}

export type HitboxSpec = {
	Owner: any?,
	Anchor: HitboxAnchor?,
	CFrame: CFrame?,
	Offset: CFrame?,
	Size: Vector3?,
	StartSize: Vector3?,
	EndSize: Vector3?,
	Shape: HitboxShape?,
	StartFrame: number,
	EndFrame: number?,
	HitId: string?,
	MaxHitsPerEntity: number?,
	Exclude: { any }?,
	DebugVisual: boolean?,
	GetCFrame: ((context: HitboxSampleContext) -> CFrame?)?,
	GetSize: ((context: HitboxSampleContext) -> Vector3?)?,
	CancelOnOwnerDestroy: boolean?,
}

export type HitboxQuerySpec = {
	CFrame: CFrame,
	Size: Vector3,
	Shape: HitboxShape?,
	Exclude: { any }?,
}

export type HitResult = {
	Entity: any,
	HurtboxPart: Part,
	HitPosition: Vector3,
	Shape: HitboxShape,
	Size: Vector3,
	Frame: number,
}

export type HitboxInstance = {
	Cancel: (self: HitboxInstance) -> (),
	IsActive: (self: HitboxInstance) -> boolean,
}

local DEFAULT_SIZE = Vector3.new(8, 8, 8)

local HitboxTypes = {}

function HitboxTypes.resolveStartFrame(entry: { StartFrame: number?, ActiveFrame: number? }): number
	return entry.StartFrame or entry.ActiveFrame or 0
end

function HitboxTypes.resolveEndFrame(entry: { StartFrame: number?, ActiveFrame: number?, EndFrame: number? }): number
	local startFrame = HitboxTypes.resolveStartFrame(entry)
	return entry.EndFrame or startFrame
end

function HitboxTypes.resolveAnchor(entry: { Anchor: HitboxAnchor? }?): HitboxAnchor
	if entry and entry.Anchor then
		return entry.Anchor
	end
	return "FollowOwner"
end

function HitboxTypes.getWindowProgress(startFrame: number, endFrame: number, currentFrame: number): number
	if endFrame <= startFrame then
		return 1
	end
	return math.clamp((currentFrame - startFrame) / (endFrame - startFrame), 0, 1)
end

function HitboxTypes.normalizeSpec(spec: HitboxSpec): HitboxSpec
	local startFrame = spec.StartFrame
	local endFrame = spec.EndFrame
	local anchor = spec.Anchor or "FollowOwner"

	return {
		Owner = spec.Owner,
		Anchor = anchor,
		CFrame = spec.CFrame,
		Offset = spec.Offset or CFrame.new(),
		Size = spec.Size,
		StartSize = spec.StartSize,
		EndSize = spec.EndSize,
		Shape = spec.Shape or "Box",
		StartFrame = startFrame,
		EndFrame = endFrame or startFrame,
		HitId = spec.HitId,
		MaxHitsPerEntity = spec.MaxHitsPerEntity or 1,
		Exclude = spec.Exclude,
		DebugVisual = spec.DebugVisual,
		GetCFrame = spec.GetCFrame,
		GetSize = spec.GetSize,
		CancelOnOwnerDestroy = if spec.CancelOnOwnerDestroy ~= nil
			then spec.CancelOnOwnerDestroy
			else spec.Owner ~= nil,
	}
end

function HitboxTypes.specFromConfig(owner: any?, hitbox: { [string]: any }, hitId: string): HitboxSpec
	local anchor = HitboxTypes.resolveAnchor(hitbox)

	return {
		Owner = if hitbox.Owner ~= nil then hitbox.Owner else owner,
		Anchor = anchor,
		CFrame = hitbox.CFrame,
		Offset = hitbox.Offset,
		StartFrame = HitboxTypes.resolveStartFrame(hitbox),
		EndFrame = HitboxTypes.resolveEndFrame(hitbox),
		Shape = hitbox.Shape or "Box",
		Size = hitbox.Size,
		StartSize = hitbox.StartSize,
		EndSize = hitbox.EndSize,
		HitId = hitId,
		MaxHitsPerEntity = hitbox.MaxHitsPerEntity or 1,
		Exclude = hitbox.Exclude or (if owner then { owner } else nil),
		GetCFrame = hitbox.GetCFrame,
		GetSize = hitbox.GetSize,
		CancelOnOwnerDestroy = hitbox.CancelOnOwnerDestroy,
		DebugVisual = hitbox.DebugVisual,
	}
end

function HitboxTypes.resolveSize(spec: HitboxSpec, context: HitboxSampleContext): Vector3
	if spec.GetSize then
		local customSize = spec.GetSize(context)
		if customSize then
			return customSize
		end
	end

	if spec.StartSize and spec.EndSize then
		return spec.StartSize:Lerp(spec.EndSize, context.WindowProgress)
	end

	return spec.Size or DEFAULT_SIZE
end

HitboxTypes.DEFAULT_SIZE = DEFAULT_SIZE

return HitboxTypes
