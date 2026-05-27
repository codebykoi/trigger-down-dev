local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseSkillServer = require(ReplicatedStorage.Handlers.ClassHandler.Classes.base_class.Skills.base_skill.Server)
local CombatHandler = require(ServerScriptService.Handlers.CombatHandler)
local HitboxHandler = require(ServerScriptService.Handlers.HitboxHandler)
local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)
local PlayerHandler = require(ServerScriptService.Handlers.PlayerHandler)

local function applyKnockback(entity: any)
	local primaryPart = entity.Model.PrimaryPart
	if primaryPart == nil then
		return
	end

	local rootAttachment = primaryPart:FindFirstChild("RootAttachment")
	if rootAttachment == nil or not rootAttachment:IsA("Attachment") then
		return
	end

	local linearVelocity = Instance.new("LinearVelocity")
	linearVelocity.VectorVelocity = Vector3.new(0, 60, 0)
	linearVelocity.MaxForce = math.huge
	linearVelocity.Attachment0 = rootAttachment
	linearVelocity.Parent = primaryPart

	task.delay(0.15, linearVelocity.Destroy, linearVelocity)
end

local SlashSkillServer = {}
SlashSkillServer.__index = SlashSkillServer
setmetatable(SlashSkillServer, { __index = BaseSkillServer })

function SlashSkillServer.new(classReference, skillId: string, instanceId: number, config: { [string]: any })
	local self = BaseSkillServer.new(classReference, skillId, instanceId, config)
	self._activeHitboxes = {} :: { any }
	return setmetatable(self, SlashSkillServer)
end

function SlashSkillServer.Use(self: SlashSkillServer)
	local owner = self.ClassReference.Owner
	local ownerEntity = PlayerHandler:GetEntity(owner)
	if ownerEntity == nil or CombatHandler:IsDead(ownerEntity) then
		return
	end

	if CombatHandler:IsStunned(ownerEntity) then
		return
	end
	if CombatHandler:IsAttacking(ownerEntity) then
		return
	end

	local attackFrames = self.Config.AttackFrames or 30
	local attackStart = os.clock()
	CombatHandler:EnterAttacking(ownerEntity, attackFrames)

	local hitboxes = self.Config.Hitboxes
	if hitboxes == nil then
		local fallbackDamage = self.Config.Damage or 1
		hitboxes = {
			{
				Anchor = "FollowOwner",
				StartFrame = 8,
				EndFrame = 12,
				Offset = CFrame.new(0, 0, -4),
				Size = Vector3.new(8, 8, 8),
				Damage = fallbackDamage,
				StunFrames = 18,
			},
		}
	end

	for index, hitbox in hitboxes do
		local hitId = `{self.InstanceId}_{index}`
		local spec = HitboxTypes.specFromConfig(ownerEntity, hitbox, hitId)

		HitboxHandler:Spawn(spec, attackStart, function(result)
			local victim = result.Entity
			if ownerEntity and victim == ownerEntity then
				return
			end
			if not CombatHandler:CanBeHit(victim) then
				return
			end

			local damage = hitbox.Damage
			if damage and damage > 0 then
				CombatHandler:DealDamage(victim, damage)
			end

			local stunFrames = hitbox.StunFrames
			if stunFrames and stunFrames > 0 then
				CombatHandler:ApplyStun(victim, stunFrames, true)
			end

			applyKnockback(victim)
		end)
	end
end

function SlashSkillServer.Destroy(self: SlashSkillServer)
	for _, instance in self._activeHitboxes do
		HitboxHandler:Cancel(instance)
	end
	self._activeHitboxes = {}
	BaseSkillServer.Destroy(self)
end

function SlashSkillServer.OnClientRequest(self: SlashSkillServer, action: string, _payload: any)
	if action == "Use" then
		self:Use()
	end
end

export type SlashSkillServer = typeof(SlashSkillServer.new(nil :: any, "", 0, {}))
return SlashSkillServer
