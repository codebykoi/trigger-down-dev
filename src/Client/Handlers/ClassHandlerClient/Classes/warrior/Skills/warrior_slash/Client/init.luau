local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(ReplicatedStorage.Shared.Bus)
local BaseSkillClient = require(ReplicatedStorage.Handlers.ClassHandlerClient.Classes.base_class.Skills.base_skill.Client)
local EntityHandler = require(ReplicatedStorage.Handlers.EntityHandlerClient)
local HitboxHandler = require(ReplicatedStorage.Handlers.HitboxHandlerClient)
local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)

local SlashSkillClient = {}
SlashSkillClient.__index = SlashSkillClient
setmetatable(SlashSkillClient, { __index = BaseSkillClient })

function SlashSkillClient.new(classReference, skillId: string, instanceId: number, config: { [string]: any })
	local self = BaseSkillClient.new(classReference, skillId, instanceId, config)
	self._lastUse = 0
	return setmetatable(self, SlashSkillClient)
end

function SlashSkillClient.OnInit(self: SlashSkillClient)
	BaseSkillClient.OnInit(self)
	self._lastUse = os.clock() - (self.Config.Cooldown or 0)
end

function SlashSkillClient.Use(self: SlashSkillClient)
	local cooldown = self.Config.Cooldown or 0
	if os.clock() - self._lastUse < cooldown then
		return
	end

	self._lastUse = os.clock()

	self:FireToServer("Use", {})

	local attackStart = os.clock()
	local character = Players.LocalPlayer.Character
	local localEntity = if character then EntityHandler.ModelToEntity[character] else nil
	local hitboxes = self.Config.Hitboxes
	if localEntity and hitboxes then
		for index, hitbox in hitboxes do
			local hitId = `{self.InstanceId}_{index}`
			local spec = HitboxTypes.specFromConfig(localEntity, hitbox, hitId)
			HitboxHandler:Spawn(spec, attackStart, function(result)
				local victim = result.Entity
				if victim == nil or victim.UID == nil then
					return
				end

				Bus.Hitbox.Claim:Fire({
					SkillId = self.SkillId,
					InstanceId = self.InstanceId,
					HitId = hitId,
					VictimUID = victim.UID,
					Frame = result.Frame,
					HitPosition = result.HitPosition,
				})
			end)
		end
	end
end

export type SlashSkillClient = typeof(SlashSkillClient.new(nil :: any, "", 0, {}))
return SlashSkillClient
