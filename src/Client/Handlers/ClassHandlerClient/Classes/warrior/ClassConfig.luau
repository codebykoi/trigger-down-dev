local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local MasterClassConfig = require(ReplicatedStorage.Shared.Configs.Masters.ClassConfig)

return ConfigMerge.extend(MasterClassConfig, {
	Name = "Warrior",
	Description = "This is the warrior class",

	Skills = {
		"warrior_slash",
		"base_skill",
	},
})
