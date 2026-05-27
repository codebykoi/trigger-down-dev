--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local chrono = require(ReplicatedStorage.Packages.chrono)
local ChronoEntity = chrono.Entity

local CombatSpace = {}

function CombatSpace.getRootCFrame(model: Model): CFrame?
	local chronoEntity = chrono.Holder.GetEntityFromModel(model)
	if chronoEntity then
		local cf = ChronoEntity.GetCFrame(chronoEntity)
		if cf then
			return cf
		end
	end

	local primaryPart = model.PrimaryPart
	if primaryPart and primaryPart:IsA("BasePart") then
		return primaryPart.CFrame
	end

	return nil
end

return CombatSpace
