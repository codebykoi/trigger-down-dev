local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigMerge = require(ReplicatedStorage.Shared.Utils.ConfigMerge)
local MasterEntityConfig = require(ReplicatedStorage.Shared.Configs.Masters.EntityConfig)

return ConfigMerge.extend(MasterEntityConfig, {
	DisplayName = "Humanoid",
})
