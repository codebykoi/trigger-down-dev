local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseSkillServer = require(ReplicatedStorage.Handlers.ClassHandler.Classes.base_class.Skills.base_skill.Server)
local HitboxHandler = require(ServerScriptService.Handlers.HitboxHandler)
local PlayerHandler = require(ServerScriptService.Handlers.PlayerHandler)
local chrono = require(ReplicatedStorage.Packages.chrono)

local function getPlayerCFrame(player: Player): CFrame
	local chronoEntity = chrono.Holder.GetEntityFromPlayer(player)
	if chronoEntity then
		local cf = chrono.Entity.GetCFrame(chronoEntity)
		if cf then
			return cf
		end
	end

	local character = player.Character
	if character then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			return hrp.CFrame
		end
	end

	return CFrame.new()
end

local SlashSkillServer = {}
SlashSkillServer.__index = SlashSkillServer
setmetatable(SlashSkillServer, { __index = BaseSkillServer })

function SlashSkillServer.new(classReference, skillId: string, instanceId: number, config: { [string]: any })
	local self = BaseSkillServer.new(classReference, skillId, instanceId, config)
	return setmetatable(self, SlashSkillServer)
end

function SlashSkillServer.Use(self: SlashSkillServer)
	local owner = self.ClassReference.Owner
	local ownerEntity = PlayerHandler:GetEntity(owner)
	local ownerCFrame = getPlayerCFrame(owner)

	local hits = HitboxHandler:Hitbox(ownerCFrame * CFrame.new(0, 0, -4), Vector3.new(8, 8, 8))
	local damage = self.Config.Damage or 1

	for _, entity in hits do
		if ownerEntity and entity == ownerEntity then
			continue
		end

		entity:TakeDamage(damage)

		local primaryPart = entity.Model.PrimaryPart
		if primaryPart == nil then
			continue
		end

		local rootAttachment = primaryPart:FindFirstChild("RootAttachment")
		if rootAttachment == nil or not rootAttachment:IsA("Attachment") then
			continue
		end

		local linearVelocity = Instance.new("LinearVelocity")
		linearVelocity.VectorVelocity = Vector3.new(0, 60, 0)
		linearVelocity.MaxForce = math.huge
		linearVelocity.Attachment0 = rootAttachment
		linearVelocity.Parent = primaryPart

		task.delay(0.15, linearVelocity.Destroy, linearVelocity)
	end
end

function SlashSkillServer.OnClientRequest(self: SlashSkillServer, action: string, _payload: any)
	if action == "Use" then
		self:Use()
	end
end

export type SlashSkillServer = typeof(SlashSkillServer.new(nil :: any, "", 0, {}))
return SlashSkillServer
