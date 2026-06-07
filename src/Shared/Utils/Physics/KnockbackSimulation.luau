--!strict

local Constants = {
	GRAVITY = 196,
	WALL_RAY_LENGTH = 5,
	WALL_CAST_RADIUS = 2.5,
	WALL_NORMAL_MAX_Y = 0.45,
	DEFAULT_WALL_STUN_SECONDS = 0.1,
	GROUND_RAY_LENGTH = 3,
	WALL_STUN_VELOCITY = Vector3.new(0, 1, 0),
	MIN_WALL_BOUNCE_SPEED = 20,
	WALL_BOUNCE_RETENTION = 0.65,
	GROUND_BOUNCE_VERTICAL_RETENTION = 0.55,
	GROUND_BOUNCE_HORIZONTAL_RETENTION = 0.85,
	GROUND_LANDING_VELOCITY = -4,
	GROUND_SLIDE_FRICTION = 8,
}

export type SimParams = {
	velocity: Vector3,
	knockbackRemaining: number,
	wallStunRemaining: number,
	minWallBounceSpeed: number,
	knockbackSpeed: number,
	tumbleSettled: boolean,
}

export type SimResult = {
	wallHit: boolean,
	groundHit: boolean,
	groundBounce: boolean,
	settled: boolean,
}

local KnockbackSimulation = {}

local function isGrounded(rootPart: BasePart, character: Model): boolean
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }

	return workspace:Raycast(rootPart.CFrame.Position, Vector3.new(0, -Constants.GROUND_RAY_LENGTH, 0), rayParams) ~= nil
end

local function settleEntity(rootPart: BasePart, params: SimParams)
	params.velocity = Vector3.zero
	params.knockbackRemaining = 0
	params.wallStunRemaining = 0
	params.knockbackSpeed = 0
	params.tumbleSettled = true
	rootPart.AssemblyLinearVelocity = Vector3.zero
end

local function applyGroundBounce(velocity: Vector3): Vector3
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	local verticalOut = -velocity.Y * Constants.GROUND_BOUNCE_VERTICAL_RETENTION
	local horizontalOut = horizontal * Constants.GROUND_BOUNCE_HORIZONTAL_RETENTION
	return horizontalOut + Vector3.new(0, verticalOut, 0)
end

local function faceHorizontalVelocity(rootPart: BasePart, velocity: Vector3)
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	if horizontal.Magnitude <= 1e-6 then
		return
	end

	local position = rootPart.Position
	rootPart.CFrame = CFrame.lookAt(position, position + horizontal.Unit)
end

function KnockbackSimulation.faceHorizontalVelocity(rootPart: BasePart?, velocity: Vector3)
	if rootPart == nil then
		return
	end

	faceHorizontalVelocity(rootPart, velocity)
end

local function getWallHit(rootPart: BasePart, direction: Vector3, rayParams: RaycastParams): RaycastResult?
	local result = workspace:Spherecast(
		rootPart.CFrame.Position,
		Constants.WALL_CAST_RADIUS,
		direction * Constants.WALL_RAY_LENGTH,
		rayParams
	)

	if result == nil or result.Normal.Y > Constants.WALL_NORMAL_MAX_Y then
		return nil
	end

	return result
end

function KnockbackSimulation.stepKnockback(
	rootPart: BasePart,
	character: Model,
	params: SimParams,
	dt: number
): SimResult
	local result: SimResult = {
		wallHit = false,
		groundHit = false,
		groundBounce = false,
		settled = false,
	}

	local velocity = params.velocity
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }

	local flatSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	if flatSpeed > 1e-6 and flatSpeed < params.minWallBounceSpeed then
		velocity = Vector3.new(0, velocity.Y, 0)
	end

	if velocity.Magnitude > 1e-6 then
		local speed = velocity.Magnitude
		local unitDirection = velocity.Unit
		local minBounceSpeed = params.minWallBounceSpeed

		if speed >= minBounceSpeed then
			local raycastResult = getWallHit(rootPart, unitDirection, rayParams)
			if raycastResult then
				local normal = raycastResult.Normal
				local reflectedDirection = unitDirection - (2 * unitDirection:Dot(normal)) * normal
				local bouncedSpeed = speed * Constants.WALL_BOUNCE_RETENTION

				if bouncedSpeed >= minBounceSpeed then
					velocity = reflectedDirection * bouncedSpeed
					result.wallHit = true
				else
					velocity = Vector3.new(0, math.min(velocity.Y, 0), 0)
				end
			end
		end
	end

	velocity = Vector3.new(velocity.X, velocity.Y - Constants.GRAVITY * dt, velocity.Z)

	local minBounceSpeed = params.minWallBounceSpeed
	local grounded = velocity.Y <= 0 and isGrounded(rootPart, character)
	local landing = grounded and velocity.Y <= Constants.GROUND_LANDING_VELOCITY

	if landing then
		result.groundHit = true
		if velocity.Magnitude >= minBounceSpeed then
			velocity = applyGroundBounce(velocity)
			result.groundBounce = true
			grounded = false

			if velocity.Magnitude < minBounceSpeed then
				settleEntity(rootPart, params)
				result.settled = true
				return result
			end
		elseif velocity.Magnitude < minBounceSpeed then
			settleEntity(rootPart, params)
			result.settled = true
			return result
		end
	elseif grounded then
		result.groundHit = true
		if velocity.Magnitude < minBounceSpeed then
			settleEntity(rootPart, params)
			result.settled = true
			return result
		end

		if params.knockbackRemaining <= 0 then
			local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
			local friction = Constants.GROUND_SLIDE_FRICTION * dt
			local dampedHorizontal = horizontal * math.max(0, 1 - friction / math.max(horizontal.Magnitude, 1e-6))
			velocity = dampedHorizontal + Vector3.new(0, math.min(velocity.Y, 0), 0)

			if velocity.Magnitude < minBounceSpeed then
				settleEntity(rootPart, params)
				result.settled = true
				return result
			end
		end
	end

	rootPart.AssemblyLinearVelocity = velocity
	params.velocity = velocity
	params.knockbackSpeed = math.max(params.knockbackSpeed, velocity.Magnitude)
	params.knockbackRemaining = math.max(0, params.knockbackRemaining - dt)

	return result
end

function KnockbackSimulation.stepWallStun(rootPart: BasePart, params: SimParams, dt: number)
	local character = rootPart.Parent
	if not character or not character:IsA("Model") then
		return
	end

	params.wallStunRemaining = math.max(0, params.wallStunRemaining - dt)
	if params.wallStunRemaining <= 0 then
		return
	end

	if params.knockbackRemaining <= 0 or params.knockbackSpeed < params.minWallBounceSpeed or isGrounded(rootPart, character) then
		settleEntity(rootPart, params)
		return
	end

	rootPart.AssemblyLinearVelocity = Constants.WALL_STUN_VELOCITY
end

function KnockbackSimulation.zeroVelocity(rootPart: BasePart?)
	if rootPart == nil then
		return
	end

	rootPart.AssemblyLinearVelocity = Vector3.zero
end

KnockbackSimulation.Constants = Constants

return KnockbackSimulation
