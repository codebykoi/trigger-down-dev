local CombatConstants = {}

CombatConstants.FRAMES_PER_SECOND = 60

function CombatConstants.framesToSeconds(frames: number): number
	return frames / CombatConstants.FRAMES_PER_SECOND
end

function CombatConstants.secondsToFrames(seconds: number): number
	return seconds * CombatConstants.FRAMES_PER_SECOND
end

return CombatConstants
