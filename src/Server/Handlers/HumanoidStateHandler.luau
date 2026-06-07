--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HumanoidStates = require(ReplicatedStorage.Shared.Utils.HumanoidStates)

local HumanoidStateHandler = {
	dependencies = {},
	priority = 100,
}

local function disableHumanoidStates(instance: Instance)
	if instance:IsA("Humanoid") then
		HumanoidStates.DisableFlingStates(instance)
	end
end

function HumanoidStateHandler.OnInit(_self: HumanoidStateHandler)
	HumanoidStates.DisableFlingStatesIn(Workspace)
	Workspace.DescendantAdded:Connect(disableHumanoidStates)
end

function HumanoidStateHandler.OnStart(_self: HumanoidStateHandler) end

export type HumanoidStateHandler = typeof(HumanoidStateHandler)
return HumanoidStateHandler :: HumanoidStateHandler
