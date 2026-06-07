local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local MasterClassConfig = require(ReplicatedStorage.Shared.Configs.Masters.ClassConfig)

return ConfigMerge.extend(MasterClassConfig, {
	Name = "BaseClass",
	Description = "This is the base class",

	Skills = {
		"base_skill",
		"base_skill",
	},
})
