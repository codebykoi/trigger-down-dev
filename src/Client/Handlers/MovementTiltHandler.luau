--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatHandlerClient = require(ReplicatedStorage.Handlers.CombatHandlerClient)
local EntityHandler = require(ReplicatedStorage.Handlers.EntityHandlerClient)

local TILT_LERP_SPEED = 15
local VELOCITY_THRESHOLD = 0.1
local CHARACTER_BIND_TIMEOUT = 5

local REST_TILT = CFrame.identity

local MovementTiltHandler = {
	dependencies = { "EntityHandlerClient", "CombatHandlerClient" },
}

type CharacterState = {
	Model: Model,
	Humanoid: Humanoid,
	RootJoint: Motor6D,
	BaseC0: CFrame,
	CurrentTilt: CFrame,
}

local localPlayer = Players.LocalPlayer
local state: CharacterState? = nil
local bindToken = 0

local function getRootJoint(rootPart: Instance): Motor6D?
	local rootJoint = rootPart:FindFirstChild("RootJoint")
	if rootJoint == nil then
		rootJoint = rootPart:FindFirstChildWhichIsA("Motor6D")
	end

	if rootJoint and rootJoint:IsA("Motor6D") then
		return rootJoint
	end

	return nil
end

local function waitForRootJoint(character: Model): (Humanoid?, BasePart?, Motor6D?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		local found = character:WaitForChild("Humanoid", CHARACTER_BIND_TIMEOUT)
		if found and found:IsA("Humanoid") then
			humanoid = found
		end
	end

	local rootPart: BasePart? = nil
	local rootPartInstance = character:FindFirstChild("HumanoidRootPart")
	if rootPartInstance and rootPartInstance:IsA("BasePart") then
		rootPart = rootPartInstance
	end

	if rootPart == nil then
		local found = character:WaitForChild("HumanoidRootPart", CHARACTER_BIND_TIMEOUT)
		if found and found:IsA("BasePart") then
			rootPart = found
		end
	end

	if humanoid == nil or rootPart == nil then
		return nil, nil, nil
	end

	local boundRootPart = rootPart :: BasePart
	local rootJoint = getRootJoint(boundRootPart)
	if rootJoint == nil then
		local timeoutAt = os.clock() + CHARACTER_BIND_TIMEOUT
		while character.Parent ~= nil and os.clock() < timeoutAt do
			rootJoint = getRootJoint(boundRootPart)
			if rootJoint ~= nil then
				break
			end
			task.wait()
		end
	end

	return humanoid, boundRootPart, rootJoint
end

local function getMoveDirection(humanoid: Humanoid, rootPart: BasePart): Vector3
	local moveDir = humanoid.MoveDirection
	if moveDir.Magnitude > 0.01 then
		return moveDir
	end

	local velocity = rootPart.AssemblyLinearVelocity
	local flatVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	if flatVelocity.Magnitude >= VELOCITY_THRESHOLD then
		return flatVelocity.Unit
	end

	return Vector3.zero
end

local function computeTargetTilt(rootPart: BasePart, direction: Vector3): CFrame
	if direction.Magnitude < 1e-4 then
		return REST_TILT
	end

	local moveDirection = rootPart.CFrame:VectorToObjectSpace(direction)
	return CFrame.Angles(
		-math.rad(moveDirection.Z) * 10,
		-math.rad(moveDirection.X) * 20,
		0
	)
end

local function clearCharacter()
	if state == nil then
		return
	end

	state.RootJoint.C0 = state.BaseC0
	state = nil
end
 
local function bindCharacter(character: Model)
	bindToken += 1
	local token = bindToken
	clearCharacter()

	local humanoid, _rootPart, rootJoint = waitForRootJoint(character)
	if token ~= bindToken or character ~= localPlayer.Character then
		return
	end

	if humanoid == nil or rootJoint == nil then
		return
	end

	state = {
		Model = character,
		Humanoid = humanoid,
		RootJoint = rootJoint,
		BaseC0 = rootJoint.C0,
		CurrentTilt = REST_TILT,
	}
end

local function shouldSkipTilt(): boolean
	local character = localPlayer.Character
	if character == nil then
		return false
	end

	local entity = EntityHandler.ModelToEntity[character]
	if entity == nil then
		return false
	end

	return CombatHandlerClient:IsStunned(entity)
		or CombatHandlerClient:IsKnockback(entity)
		or CombatHandlerClient:IsWallStun(entity)
		or CombatHandlerClient:IsRecovering(entity)
end

local function applyTilt(dt: number)
	if state == nil or not state.Model.Parent then
		clearCharacter()
		return
	end

	if shouldSkipTilt() then
		state.RootJoint.C0 = state.BaseC0
		state.CurrentTilt = REST_TILT
		return
	end

	local humanoid = state.Humanoid
	local rootPart = humanoid.RootPart
	if rootPart == nil then
		return
	end

	local targetTilt = REST_TILT
	if humanoid.Health > 0 and not humanoid.Sit then
		targetTilt = computeTargetTilt(rootPart, getMoveDirection(humanoid, rootPart))
	end

	local alpha = math.clamp(dt * TILT_LERP_SPEED, 0, 1)
	state.CurrentTilt = state.CurrentTilt:Lerp(targetTilt, alpha)
	state.RootJoint.C0 = state.BaseC0 * state.CurrentTilt
end

function MovementTiltHandler.OnInit(_self: MovementTiltHandler)
	localPlayer.CharacterAdded:Connect(function(character)
		task.spawn(bindCharacter, character)
	end)
	localPlayer.CharacterRemoving:Connect(clearCharacter)

	if localPlayer.Character then
		task.spawn(bindCharacter, localPlayer.Character)
	end

	RunService:BindToRenderStep("MovementTilt", Enum.RenderPriority.Last.Value, applyTilt)
end

function MovementTiltHandler.OnStart(_self: MovementTiltHandler) end

export type MovementTiltHandler = typeof(MovementTiltHandler)
return MovementTiltHandler :: MovementTiltHandler
