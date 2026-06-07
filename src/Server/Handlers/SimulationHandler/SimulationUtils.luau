local SimulationConstants = require(script.Parent.SimulationConstants)

local SimulationUtils = {}

function SimulationUtils.computeDuration(impulse: number): number
	local scaled = impulse * SimulationConstants.KNOCKBACK_DURATION_PER_IMPULSE
	return math.clamp(scaled, SimulationConstants.MIN_KNOCKBACK_DURATION, SimulationConstants.MAX_KNOCKBACK_DURATION)
end

function SimulationUtils.computeMinWallBounceSpeed(impulse: number): number
	return math.max(
		SimulationConstants.MIN_WALL_BOUNCE_SPEED,
		impulse * SimulationConstants.BOUNCE_MIN_SPEED_RATIO
	)
end

function SimulationUtils.resolveVelocity(direction: Vector3, impulse: number): Vector3
	if direction.Magnitude <= 1e-6 or impulse <= 0 then
		return Vector3.zero
	end
	return direction.Unit * impulse
end

local function flatUnit(vector: Vector3, fallback: Vector3): Vector3
	local flat = Vector3.new(vector.X, 0, vector.Z)
	if flat.Magnitude > 1e-6 then
		return flat.Unit
	end

	local flatFallback = Vector3.new(fallback.X, 0, fallback.Z)
	if flatFallback.Magnitude > 1e-6 then
		return flatFallback.Unit
	end

	return Vector3.new(0, 0, -1)
end

function SimulationUtils.directionAwayFrom(
	sourcePosition: Vector3,
	victimPosition: Vector3,
	lookFallback: Vector3,
	upwardBias: number?
): Vector3
	local away = victimPosition - sourcePosition
	local flat = flatUnit(away, lookFallback)
	local upward = upwardBias or 0.4
	return (flat + Vector3.new(0, upward, 0)).Unit
end

function SimulationUtils.directionRadial(origin: Vector3, victimPosition: Vector3, upwardBias: number?): Vector3
	local away = victimPosition - origin
	if away.Magnitude <= 1e-6 then
		return Vector3.new(0, 1, 0)
	end

	local upward = upwardBias or 0.25
	return (away.Unit + Vector3.new(0, upward, 0)).Unit
end

return SimulationUtils
