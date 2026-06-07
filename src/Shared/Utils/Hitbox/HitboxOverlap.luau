local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)

type HitboxShape = HitboxTypes.HitboxShape
type HitResult = HitboxTypes.HitResult

local HitboxOverlap = {}

local function isExcluded(entity: any, excludeList: { any }?): boolean
	if excludeList == nil then
		return false
	end

	for _, excluded in excludeList do
		if excluded == entity then
			return true
		end
	end

	return false
end

local function buildHurtboxSet(hurtboxParts: { Part }): { [Part]: boolean }
	local hurtboxSet: { [Part]: boolean } = {}
	for _, hurtboxPart in hurtboxParts do
		hurtboxSet[hurtboxPart] = true
	end
	return hurtboxSet
end

local function tryCreateOverlapParams(hurtboxParts: { Part }): OverlapParams?
	local ok, params = pcall(function()
		return OverlapParams.new()
	end)

	if not ok or params == nil then
		return nil
	end

	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = hurtboxParts
	return params
end

local function queryHitParts(
	cframe: CFrame,
	size: Vector3,
	shape: HitboxShape,
	hurtboxParts: { Part }
): { BasePart }
	if #hurtboxParts == 0 then
		return {}
	end

	local overlapParams = tryCreateOverlapParams(hurtboxParts)
	if overlapParams ~= nil then
		if shape == "Sphere" then
			return workspace:GetPartBoundsInRadius(cframe.Position, size.X / 2, overlapParams)
		end
		return workspace:GetPartBoundsInBox(cframe, size, overlapParams)
	end

	local hurtboxSet = buildHurtboxSet(hurtboxParts)
	local candidates: { BasePart }
	if shape == "Sphere" then
		candidates = workspace:GetPartBoundsInRadius(cframe.Position, size.X / 2)
	else
		candidates = workspace:GetPartBoundsInBox(cframe, size)
	end

	local filtered: { BasePart } = {}
	for _, part in candidates do
		if hurtboxSet[part] then
			table.insert(filtered, part)
		end
	end

	return filtered
end

function HitboxOverlap.query(
	cframe: CFrame,
	size: Vector3,
	shape: HitboxShape?,
	hurtboxParts: { Part },
	getEntityFromPart: (Part) -> any?,
	options: {
		Exclude: { any }?,
	}?
): { HitResult }
	local resolvedShape = shape or "Box"
	local hitParts = queryHitParts(cframe, size, resolvedShape, hurtboxParts)

	local exclude = options and options.Exclude
	local results: { HitResult } = {}
	local seenEntities: { [any]: boolean } = {}

	for _, hurtboxPart in hitParts do
		local entity = getEntityFromPart(hurtboxPart)
		if entity == nil or seenEntities[entity] or isExcluded(entity, exclude) then
			continue
		end

		seenEntities[entity] = true
		table.insert(results, {
			Entity = entity,
			HurtboxPart = hurtboxPart,
			HitPosition = hurtboxPart.Position,
			Shape = resolvedShape,
			Size = size,
			Frame = 0,
		})
	end

	return results
end

return HitboxOverlap
