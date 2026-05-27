local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigMerge = require(ReplicatedStorage.Shared.Utils.ConfigMerge)
local MasterSkillConfig = require(ReplicatedStorage.Shared.Configs.Masters.SkillConfig)

return ConfigMerge.extend(MasterSkillConfig, {
	Name = "Slash",
	Description = "A forward slash attack",

	Passive = false,
	Cooldown = 0.5,
	Damage = 1,
})
