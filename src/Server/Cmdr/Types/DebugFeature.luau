local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DebugFlags = require(ReplicatedStorage.Shared.Utils.Debug.DebugFlags)

return function(registry)
	registry:RegisterType("debugFeature", {
		Transform = function(text: string): string
			return text
		end,

		Validate = function(text: string): (boolean, string?)
			local feature = DebugFlags.ResolveFeature(text)
			if feature then
				return true
			end

			return false, "Unknown debug feature."
		end,

		Autocomplete = function(): { string }
			local options = {}
			for _, feature in DebugFlags.ListFeatures() do
				table.insert(options, feature.Id)
			end
			return options
		end,

		Parse = function(text: string): DebugFlags.DebugFeature
			return DebugFlags.ResolveFeature(text) :: DebugFlags.DebugFeature
		end,
	})
end
