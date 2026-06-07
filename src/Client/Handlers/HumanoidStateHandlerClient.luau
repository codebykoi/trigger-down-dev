--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HumanoidStates = require(ReplicatedStorage.Shared.Utils.HumanoidStates)

local HumanoidStateHandlerClient = {
	dependencies = {},
	priority = 100,
}

local function disableHumanoidStates(instance: Instance)
	if instance:IsA("Humanoid") then
		HumanoidStates.DisableFlingStates(instance)
	end
end

function HumanoidStateHandlerClient.OnInit(_self: HumanoidStateHandlerClient)
	HumanoidStates.DisableFlingStatesIn(Workspace)
	Workspace.DescendantAdded:Connect(disableHumanoidStates)
end

function HumanoidStateHandlerClient.OnStart(_self: HumanoidStateHandlerClient) end

export type HumanoidStateHandlerClient = typeof(HumanoidStateHandlerClient)
return HumanoidStateHandlerClient :: HumanoidStateHandlerClient
