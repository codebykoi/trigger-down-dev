local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local MasterSkillConfig = require(ReplicatedStorage.Shared.Configs.Masters.SkillConfig)

return ConfigMerge.extend(MasterSkillConfig, {
	Name = "Slash",
	Description = "A forward slash attack",

	Passive = false,
	Cooldown = 0.05,
	Damage = 1,

	AttackFrames = 5,
	HitlagFrames = 6,
	JuggleCap = 4,
	KnockbackImpulse = 130,
	AttackLunge = {
		Distance = 5,
		Frames = 5,
	},
	Hitboxes = {
		{
			Anchor = "FollowOwner",
			StartFrame = 0,
			EndFrame = 5,
			Shape = "Box",
			Offset = CFrame.new(0, 0, -4),
			Size = Vector3.new(8, 8, 8),
			Damage = 1,
			StunFrames = 15,
			MaxHitsPerEntity = 1,
		},
	},
})
