--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local EntityHandler = require(ReplicatedStorage.Handlers.EntityHandlerClient)
local PhysicsHandlerClient = require(ReplicatedStorage.Handlers.PhysicsHandlerClient)

local ACTION_MOVE = "CharacterControllerMove"
local RENDER_BIND = "CharacterControllerMove"
local BIND_PRIORITY = Enum.ContextActionPriority.High.Value + 10
local WALK_SPEED = 32
local DASH_DOUBLE_TAP_WINDOW = 0.25
local DASH_SPEED = 95
local DASH_DURATION = 0.14
local DASH_COOLDOWN = 0.45
local STOP_EPSILON = 0.05
local CHARACTER_BIND_TIMEOUT = 5

local MOVE_KEYS = {
	Enum.KeyCode.W,
	Enum.KeyCode.A,
	Enum.KeyCode.S,
	Enum.KeyCode.D,
}

type KeyState = { [Enum.KeyCode]: boolean }

local localPlayer = Players.LocalPlayer

local CharacterControllerClient = {
	dependencies = { "EntityHandlerClient", "PhysicsHandlerClient" },

	_character = nil :: Model?,
	_humanoid = nil :: Humanoid?,
	_rootPart = nil :: BasePart?,
	_keys = {} :: KeyState,
	_lastMovePress = {} :: { [Enum.KeyCode]: number },
	_lastDash = 0,
}

local function getFlatUnit(vector: Vector3, fallback: Vector3): Vector3
	local flat = Vector3.new(vector.X, 0, vector.Z)
	if flat.Magnitude <= 1e-4 then
		return fallback
	end
	return flat.Unit
end

local function getCameraRelativeDirection(keys: KeyState): Vector3
	local x = 0
	local z = 0

	if keys[Enum.KeyCode.W] then
		z += 1
	end
	if keys[Enum.KeyCode.S] then
		z -= 1
	end
	if keys[Enum.KeyCode.D] then
		x += 1
	end
	if keys[Enum.KeyCode.A] then
		x -= 1
	end

	if x == 0 and z == 0 then
		return Vector3.zero
	end

	local camera = Workspace.CurrentCamera
	if camera == nil then
		local fallbackDirection = Vector3.new(x, 0, -z)
		return fallbackDirection.Unit
	end

	local forward = getFlatUnit(camera.CFrame.LookVector, Vector3.new(0, 0, -1))
	local right = getFlatUnit(camera.CFrame.RightVector, Vector3.new(1, 0, 0))
	local direction = (right * x) + (forward * z)

	if direction.Magnitude <= 1e-4 then
		return Vector3.zero
	end

	return direction.Unit
end

local function stopHorizontalVelocity(rootPart: BasePart)
	local velocity = rootPart.AssemblyLinearVelocity
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
	if horizontal.Magnitude <= STOP_EPSILON then
		return
	end

	rootPart.AssemblyLinearVelocity = Vector3.new(0, velocity.Y, 0)
end

local function canDriveMovement(character: Model?): boolean
	if character == nil then
		return false
	end

	local entity = EntityHandler.ModelToEntity[character]
	if entity == nil then
		return true
	end

	return PhysicsHandlerClient:CanDriveMovement(entity)
end

function CharacterControllerClient.ClearInput(self: CharacterControllerClient)
	for _, keyCode in MOVE_KEYS do
		self._keys[keyCode] = false
	end
	table.clear(self._lastMovePress)
end

function CharacterControllerClient.BindCharacter(self: CharacterControllerClient, character: Model)
	self._character = character
	self:ClearInput()

	local humanoidInstance = character:FindFirstChildOfClass("Humanoid")
	if humanoidInstance == nil then
		local found = character:WaitForChild("Humanoid", CHARACTER_BIND_TIMEOUT)
		if found and found:IsA("Humanoid") then
			humanoidInstance = found
		end
	end

	local rootInstance = character:FindFirstChild("HumanoidRootPart")
	if rootInstance == nil then
		rootInstance = character:WaitForChild("HumanoidRootPart", CHARACTER_BIND_TIMEOUT)
	end

	self._humanoid = humanoidInstance
	self._rootPart = if rootInstance and rootInstance:IsA("BasePart") then rootInstance else nil

	if self._humanoid then
		self._humanoid.AutoRotate = true
		self._humanoid.WalkSpeed = WALK_SPEED
	end
end

function CharacterControllerClient.ClearCharacter(self: CharacterControllerClient)
	self:ClearInput()
	self._character = nil
	self._humanoid = nil
	self._rootPart = nil
end

function CharacterControllerClient.OnMoveAction(
	self: CharacterControllerClient,
	_name: string,
	inputState: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	local keyState = self._keys[input.KeyCode]
	if keyState == nil then
		return Enum.ContextActionResult.Pass
	end

	if UserInputService:GetFocusedTextBox() then
		self:ClearInput()
		return Enum.ContextActionResult.Sink
	end

	if inputState == Enum.UserInputState.Begin then
		local wasPressed = self._keys[input.KeyCode]
		self._keys[input.KeyCode] = true

		if not wasPressed then
			local now = os.clock()
			local lastPress = self._lastMovePress[input.KeyCode]
			self._lastMovePress[input.KeyCode] = now

			if lastPress ~= nil and now - lastPress <= DASH_DOUBLE_TAP_WINDOW then
				self:TryDash()
			end
		end
	elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
		self._keys[input.KeyCode] = false
	end

	return Enum.ContextActionResult.Sink
end

function CharacterControllerClient.Update(self: CharacterControllerClient, _dt: number)
	local character = self._character
	local humanoid = self._humanoid
	local rootPart = self._rootPart

	if character == nil or humanoid == nil or rootPart == nil or humanoid.Health <= 0 then
		return
	end

	if not canDriveMovement(character) then
		humanoid:Move(Vector3.zero, false)
		return
	end

	humanoid.WalkSpeed = WALK_SPEED

	local direction = getCameraRelativeDirection(self._keys)
	if direction.Magnitude <= 1e-4 then
		humanoid:Move(Vector3.zero, false)
		stopHorizontalVelocity(rootPart)
		return
	end

	humanoid:Move(direction, false)
end

function CharacterControllerClient.TryDash(self: CharacterControllerClient)
	if os.clock() - self._lastDash < DASH_COOLDOWN then
		return
	end

	local character = self._character
	local rootPart = self._rootPart
	if character == nil or rootPart == nil or not canDriveMovement(character) then
		return
	end

	local direction = getCameraRelativeDirection(self._keys)
	if direction.Magnitude <= 1e-4 then
		direction = getFlatUnit(rootPart.CFrame.LookVector, Vector3.new(0, 0, -1))
	end

	local actionId = PhysicsHandlerClient:PredictDash(direction, DASH_SPEED, DASH_DURATION)
	if actionId then
		self._lastDash = os.clock()
	end
end

function CharacterControllerClient.OnInit(self: CharacterControllerClient)
	for _, keyCode in MOVE_KEYS do
		self._keys[keyCode] = false
	end

	ContextActionService:BindActionAtPriority(ACTION_MOVE, function(name, inputState, input)
		return self:OnMoveAction(name, inputState, input)
	end, false, BIND_PRIORITY, table.unpack(MOVE_KEYS))

	localPlayer.CharacterAdded:Connect(function(character)
		task.spawn(function()
			self:BindCharacter(character)
		end)
	end)

	localPlayer.CharacterRemoving:Connect(function()
		self:ClearCharacter()
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		self:ClearInput()
	end)

	UserInputService.TextBoxFocused:Connect(function()
		self:ClearInput()
	end)

	if localPlayer.Character then
		task.spawn(function()
			self:BindCharacter(localPlayer.Character :: Model)
		end)
	end

	RunService:BindToRenderStep(RENDER_BIND, Enum.RenderPriority.Character.Value + 2, function(dt)
		self:Update(dt)
	end)
end

function CharacterControllerClient.OnStart(_self: CharacterControllerClient) end

export type CharacterControllerClient = typeof(CharacterControllerClient)
return CharacterControllerClient :: CharacterControllerClient
