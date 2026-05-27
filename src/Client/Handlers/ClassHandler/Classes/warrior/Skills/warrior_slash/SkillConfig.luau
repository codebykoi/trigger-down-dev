local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local MasterSkillConfig = require(ReplicatedStorage.Shared.Configs.Masters.SkillConfig)

return ConfigMerge.extend(MasterSkillConfig, {
	Name = "Slash",
	Description = "A forward slash attack",

	Passive = false,
	Cooldown = 0.5,
	Damage = 1,

	AttackFrames = 30,
	Hitboxes = {
		{
			Anchor = "FollowOwner",
			StartFrame = 8,
			EndFrame = 12,
			Shape = "Box",
			Offset = CFrame.new(0, 0, -4),
			Size = Vector3.new(8, 8, 8),
			Damage = 1,
			StunFrames = 18,
			MaxHitsPerEntity = 1,
		},
	},
})
