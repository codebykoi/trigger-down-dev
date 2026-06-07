local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseSkillServer = require(ServerScriptService.Handlers.ClassHandler.Classes.base_class.Skills.base_skill.Server)
local CombatHandler = require(ServerScriptService.Handlers.CombatHandler)
local EntityHandler = require(ServerScriptService.Handlers.EntityHandler)
local HitboxHandler = require(ServerScriptService.Handlers.HitboxHandler)
local SimulationHandler = require(ServerScriptService.Handlers.SimulationHandler)
local PhysicsProfiles = require(ReplicatedStorage.Shared.Utils.Physics.PhysicsProfiles)
local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)
local PlayerHandler = require(ServerScriptService.Handlers.PlayerHandler)

local function computeSlashKnockbackDirection(attackerRoot: BasePart, victim: any, victimRoot: BasePart): Vector3
	if CombatHandler:IsKnockback(victim) or CombatHandler:IsWallStun(victim) then
		return attackerRoot.CFrame.LookVector
	end

	return attackerRoot.CFrame.LookVector + Vector3.new(0, 1, 0)
end

local function getOwnerEntity(classReference: any)
	if classReference.OwnerEntity then
		return classReference.OwnerEntity
	end

	local owner = classReference.Owner
	if typeof(owner) == "Instance" and owner:IsA("Player") then
		return PlayerHandler:GetEntity(owner)
	end

	if typeof(owner) == "Instance" and owner:IsA("Model") then
		return EntityHandler:GetEntityByModel(owner)
	end

	return nil
end

local function getOwnerPlayer(ownerEntity: any): Player?
	local owner = ownerEntity.Data and ownerEntity.Data.Owner
	if typeof(owner) == "Instance" and owner:IsA("Player") then
		return owner
	end

	return nil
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
	local ownerEntity = getOwnerEntity(self.ClassReference)
	if ownerEntity == nil or CombatHandler:IsDead(ownerEntity) then
		return
	end

	if not CombatHandler:CanAct(ownerEntity) then
		return
	end

	if CombatHandler:IsAttacking(ownerEntity) then
		return
	end

	local config = self.Config
	local attackFrames = config.AttackFrames or 30
	local hitlagFrames = config.HitlagFrames or 6
	local juggleCap = config.JuggleCap or 4
	local knockbackImpulse = config.KnockbackImpulse or 30

	local attackStart = os.clock()
	CombatHandler:EnterAttacking(ownerEntity, attackFrames)

	local ownerRoot = ownerEntity.Model.PrimaryPart
	local attackLunge = config.AttackLunge
	if ownerRoot and type(attackLunge) == "table" then
		SimulationHandler:ApplyAction(ownerEntity, PhysicsProfiles.lunge({
			direction = ownerRoot.CFrame.LookVector,
			distance = attackLunge.Distance,
			frames = attackLunge.Frames,
			ownerUID = ownerEntity.UID,
			source = "Skill",
			tags = { "AttackLunge", self.SkillId },
		}))
	end

	local hitboxes = config.Hitboxes
	if hitboxes == nil then
		hitboxes = {
			{
				Anchor = "FollowOwner",
				StartFrame = 8,
				EndFrame = 12,
				Offset = CFrame.new(0, 0, -4),
				Size = Vector3.new(8, 8, 8),
				Damage = config.Damage or 1,
				StunFrames = 18,
			},
		}
	end

	for index, hitbox in hitboxes do
		local hitId = `{self.InstanceId}_{index}`
		local spec = HitboxTypes.specFromConfig(ownerEntity, hitbox, hitId)

		local damage = hitbox.Damage or config.Damage or 1
		local stunFrames = hitbox.StunFrames or 0

		local function onHit(result)
			local victim = result.Entity
			if ownerEntity and victim == ownerEntity then
				return
			end
			if not CombatHandler:CanBeHit(victim) then
				return
			end

			CombatHandler:ApplyHit(ownerEntity, victim, damage)

			if stunFrames > 0 then
				CombatHandler:ApplyStun(victim, stunFrames, true)
			end

			if not CombatHandler:TryJuggleHit(victim, juggleCap) then
				CombatHandler:ForceRecovering(victim)
				return
			end

			local attackerRoot = ownerEntity.Model.PrimaryPart
			local victimRoot = victim.Model.PrimaryPart
			if attackerRoot and victimRoot then
				local direction = computeSlashKnockbackDirection(attackerRoot, victim, victimRoot)
				SimulationHandler:ApplyAction(victim, PhysicsProfiles.knockback({
					direction = direction,
					impulse = knockbackImpulse,
					ownerUID = ownerEntity.UID,
					targetUID = victim.UID,
					source = "Skill",
					tags = { "Hit", self.SkillId },
				}))
			end

			CombatHandler:ApplyHitlag({ ownerEntity, victim }, hitlagFrames)
		end

		local hitboxInstance
		if getOwnerPlayer(ownerEntity) then
			hitboxInstance = HitboxHandler:RegisterClientWindow(spec, attackStart, onHit)
		else
			hitboxInstance = HitboxHandler:Spawn(spec, attackStart, onHit)
		end

		table.insert(self._activeHitboxes, hitboxInstance)
		task.spawn(function()
			while hitboxInstance:IsActive() do
				task.wait(0.1)
			end

			local activeIndex = table.find(self._activeHitboxes, hitboxInstance)
			if activeIndex then
				table.remove(self._activeHitboxes, activeIndex)
			end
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
