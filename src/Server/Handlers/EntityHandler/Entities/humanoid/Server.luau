local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseServer = require(ServerScriptService.Handlers.EntityHandler.Entities.base_entity.Server)
local HurtboxHandler = require(ServerScriptService.Handlers.HurtboxHandler)

local HumanoidEntity = {}
HumanoidEntity.__index = HumanoidEntity
setmetatable(HumanoidEntity, { __index = BaseServer })

function HumanoidEntity.new(...): HumanoidEntityServer
	return setmetatable(BaseServer.new(...), HumanoidEntity)
end

function HumanoidEntity.Init(self: HumanoidEntityServer)
	BaseServer.Init(self)

	local humanoidRootPart = self.Model:FindFirstChild("HumanoidRootPart")
	if humanoidRootPart and humanoidRootPart:IsA("BasePart") and self.Model.PrimaryPart == nil then
		self.Model.PrimaryPart = humanoidRootPart
	end

	local primaryPart = self.Model.PrimaryPart
	if primaryPart == nil then
		return
	end

	if Players:GetPlayerFromCharacter(self.Model) == nil then
		pcall(function()
			primaryPart:SetNetworkOwner(nil)
		end)
	end

	local offset = self.Config.HurtboxOffset or CFrame.new(0, -0.5, 0)
	local size = self.Config.HurtboxSize or Vector3.new(5, 6, 1.5)

	HurtboxHandler:Make(self, primaryPart, offset, size)
end

export type HumanoidEntityServer = typeof(HumanoidEntity.new(nil :: any, nil :: any, ""))
return HumanoidEntity
