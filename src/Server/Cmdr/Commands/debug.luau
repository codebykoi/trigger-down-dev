return {
	Name = "debug",
	Aliases = { "dbg" },
	Description = "Enable or disable debug visuals.",
	Group = "Admin",
	Args = {
		{
			Type = "debugFeature",
			Name = "feature",
			Description = "Debug feature to toggle.",
		},
		{
			Type = "boolean",
			Name = "enabled",
			Description = "Whether the feature should be enabled.",
		},
	},
}
