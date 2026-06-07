--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ClassHandler = require(script.Parent.ClassHandlerClient)
local EntityHandler = require(script.Parent.EntityHandlerClient)
local PhysicsHandlerClient = require(script.Parent.PhysicsHandlerClient)
local Skills = require(ReplicatedStorage.Shared.Configs.Registries.Skills)

local INPUT_SLOTS: { Enum.KeyCode | Enum.UserInputType } = {
	Enum.UserInputType.MouseButton1,
	Enum.KeyCode.Q,
	Enum.KeyCode.E,
	Enum.KeyCode.R,
	Enum.KeyCode.F,
}

type InputBinding = Enum.KeyCode | Enum.UserInputType

local InputHandler = {
	dependencies = { "ClassHandlerClient", "EntityHandlerClient", "PhysicsHandlerClient" },
}

function InputHandler.OnInit(self: InputHandler)
	self._bindings = {} :: { [InputBinding]: number }
end

function InputHandler.OnStart(self: InputHandler)

	ClassHandler.Events.ClassLoaded:Connect(function()
		self:RebuildBindings()
	end)

	ClassHandler.Events.ClassRemoved:Connect(function()
		self:ClearBindings()
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		self:OnInputBegan(input, gameProcessed)
	end)

	if ClassHandler.CurrentClass then
		self:RebuildBindings()
	end
end

function InputHandler.ClearBindings(self: InputHandler)
	table.clear(self._bindings)
end

function InputHandler.RebuildBindings(self: InputHandler)
	self:ClearBindings()

	local classInstance = ClassHandler.CurrentClass
	if classInstance == nil then
		return
	end

	local skillIds = classInstance.Config.Skills
	if skillIds == nil then
		return
	end

	local occurrenceCount: { [string]: number } = {}

	for slotIndex, skillId in skillIds do
		local inputKey = INPUT_SLOTS[slotIndex]
		local skillEntry = Skills:GetSkill(skillId)
		if skillEntry == nil then
			warn(`Skill {skillId} not found while building input bindings`)
			continue
		end

		local config = skillEntry.config
		if config == nil then
			warn(`Skill {skillId} config not found while building input bindings`)
			continue
		end

		local isPassive = config.Passive

		occurrenceCount[skillId] = (occurrenceCount[skillId] or 0) + 1
		local instances = classInstance:GetSkillInstancesById(skillId)
		local instance = instances[occurrenceCount[skillId]]

		if instance == nil then
			warn(`Skill instance missing for {skillId} (#{occurrenceCount[skillId]})`)
			continue
		end

		if isPassive then
			continue
		end

		if inputKey == nil then
			warn(`No input slot for skill {skillId} at index {slotIndex} (instance {instance.InstanceId})`)
			continue
		end

		self._bindings[inputKey] = instance.InstanceId
	end
end

function InputHandler.OnInputBegan(self: InputHandler, input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	local classInstance = ClassHandler.CurrentClass
	if classInstance == nil then
		return
	end

	local localPlayer = Players.LocalPlayer
	local character = localPlayer.Character
	if character then
		local localEntity = EntityHandler.ModelToEntity[character]
		if localEntity and not PhysicsHandlerClient:CanDriveMovement(localEntity) then
			return
		end
	end

	local bindingKey: InputBinding? = nil
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		bindingKey = Enum.UserInputType.MouseButton1
	elseif input.KeyCode ~= Enum.KeyCode.Unknown then
		bindingKey = input.KeyCode
	end

	if bindingKey == nil then
		return
	end

	local instanceId = self._bindings[bindingKey]
	if instanceId == nil then
		return
	end

	local skillInstance = classInstance:GetSkillInstance(instanceId)
	if skillInstance == nil then
		return
	end

	local usableSkill = skillInstance :: { Use: (self: unknown) -> () }
	usableSkill:Use()
end

export type InputHandler = typeof(InputHandler)
return InputHandler
