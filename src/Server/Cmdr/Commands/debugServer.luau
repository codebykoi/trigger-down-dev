local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DebugFlags = require(ReplicatedStorage.Shared.Utils.Debug.DebugFlags)

return function(_context, feature: DebugFlags.DebugFeature, enabled: boolean): string
	DebugFlags.SetEnabled(feature, enabled)

	local state = if enabled then "enabled" else "disabled"
	return `{DebugFlags.GetDescription(feature)} {state}.`
end
