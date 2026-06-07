--!strict

local HumanoidStates = {}

local DISABLED_STATES = {
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Physics,
}

local RECOVERY_STATE = Enum.HumanoidStateType.GettingUp

local function isDisabledState(state: Enum.HumanoidStateType): boolean
	for _, disabledState in DISABLED_STATES do
		if state == disabledState then
			return true
		end
	end

	return false
end

function HumanoidStates.DisableFlingStates(humanoid: Humanoid)
	for _, state in DISABLED_STATES do
		humanoid:SetStateEnabled(state, false)
	end

	if isDisabledState(humanoid:GetState()) then
		humanoid:ChangeState(RECOVERY_STATE)
	end
end

function HumanoidStates.DisableFlingStatesIn(root: Instance)
	if root:IsA("Humanoid") then
		HumanoidStates.DisableFlingStates(root)
	end

	for _, descendant in root:GetDescendants() do
		if descendant:IsA("Humanoid") then
			HumanoidStates.DisableFlingStates(descendant)
		end
	end
end

return HumanoidStates
