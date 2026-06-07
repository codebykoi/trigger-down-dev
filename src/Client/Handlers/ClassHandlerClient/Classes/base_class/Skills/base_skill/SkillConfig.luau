local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local MasterSkillConfig = require(ReplicatedStorage.Shared.Configs.Masters.SkillConfig)

return ConfigMerge.extend(MasterSkillConfig, {
	Name = "BaseSkill",
	Description = "This is the base skill",
})
