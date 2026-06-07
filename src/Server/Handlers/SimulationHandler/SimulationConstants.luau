local SimulationConstants = {}

SimulationConstants.GRAVITY = 196
SimulationConstants.WALL_RAY_LENGTH = 5
SimulationConstants.WALL_CAST_RADIUS = 2.5
SimulationConstants.WALL_NORMAL_MAX_Y = 0.45
SimulationConstants.DEFAULT_WALL_STUN_SECONDS = 0.1
SimulationConstants.RECOVERING_SECONDS = 0.5
SimulationConstants.GROUND_RAY_LENGTH = 3
SimulationConstants.WALL_STUN_VELOCITY = Vector3.new(0, 1, 0)
SimulationConstants.MIN_WALL_BOUNCE_SPEED = 20
SimulationConstants.WALL_BOUNCE_RETENTION = 0.65
SimulationConstants.GROUND_BOUNCE_VERTICAL_RETENTION = 0.55
SimulationConstants.GROUND_BOUNCE_HORIZONTAL_RETENTION = 0.85
SimulationConstants.KNOCKBACK_DURATION_PER_IMPULSE = 1 / 60
SimulationConstants.MIN_KNOCKBACK_DURATION = 0.25
SimulationConstants.MAX_KNOCKBACK_DURATION = 3
SimulationConstants.BOUNCE_MIN_SPEED_RATIO = 0.15
SimulationConstants.GROUND_LANDING_VELOCITY = -4
SimulationConstants.GROUND_SLIDE_FRICTION = 8

-- Deprecated alias
SimulationConstants.DEFAULT_RECOVERING_SECONDS = SimulationConstants.RECOVERING_SECONDS

return SimulationConstants
