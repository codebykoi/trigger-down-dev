--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PartCache = require(ReplicatedStorage.Shared.Libs.PartCache)
local RobuxDisplay = require(ReplicatedStorage.Shared.Utils.Display.RobuxDisplay)

local PRECREATE_COUNT = 48
local MAX_ACTIVE_PARTICLES = 64
local MIN_MOVE_SPEED = 3
local RAYCAST_DISTANCE = 7
local BASE_SPAWN_INTERVAL = 0.05
local MIN_SPAWN_INTERVAL = 0.02
local DUST_LIFETIME_MIN = 0.45
local DUST_LIFETIME_MAX = 0.7
local DUST_TINT = Color3.fromRGB(255, 255, 255)
local START_TRANSPARENCY = 0.2

local DustTrailHandlerClient = {
	disabled = false
}

type DustParticle = {
	Part: Part,
	Age: number,
	Lifetime: number,
	StartCFrame: CFrame,
	EndCFrame: CFrame,
	StartRotation: CFrame,
	EndRotation: CFrame,
	StartSize: Vector3,
	EndSize: Vector3,
}

local localPlayer = Players.LocalPlayer
local rng = Random.new()
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = true

local cache: any = nil
local cacheParent: Folder? = nil
local character: Model? = nil
local humanoid: Humanoid? = nil
local rootPart: BasePart? = nil
local spawnClock = 0
local activeParticles = {} :: { DustParticle }
local bulkParts = {} :: { BasePart }
local bulkCFrames = {} :: { CFrame }

local function getCacheParent(): Folder
	if cacheParent then
		return cacheParent
	end

	local tempInstance = Workspace:FindFirstChild("Temp")
	local tempFolder: Folder
	if tempInstance and tempInstance:IsA("Folder") then
		tempFolder = tempInstance
	else
		tempFolder = Instance.new("Folder")
		tempFolder.Name = "Temp"
		tempFolder.Parent = Workspace
	end

	local folderInstance = tempFolder:FindFirstChild("MovementDust")
	local folder: Folder
	if folderInstance and folderInstance:IsA("Folder") then
		folder = folderInstance
	else
		folder = Instance.new("Folder")
		folder.Name = "MovementDust"
		folder.Parent = tempFolder
	end

	cacheParent = folder
	return folder
end

local function getCache(): any
	if cache then
		return cache
	end

	local template = Instance.new("Part")
	template.Name = "MovementDust"
	template.Shape = Enum.PartType.Block
	template.Anchored = true
	template.CanCollide = false
	template.CanQuery = false
	template.CanTouch = false
	template.CastShadow = false
	template.Massless = true
	template.Material = Enum.Material.SmoothPlastic
	template.Size = Vector3.new(1.25, 1.25, 1.25)
	template.Transparency = START_TRANSPARENCY
	template.Color = DUST_TINT

	local newCache = PartCache.new(template, PRECREATE_COUNT, getCacheParent())
	cache = newCache
	template:Destroy()

	return newCache
end

local function bindCharacter(nextCharacter: Model)
	character = nextCharacter
	humanoid = nextCharacter:FindFirstChildOfClass("Humanoid")

	local foundRoot = nextCharacter:FindFirstChild("HumanoidRootPart")
	rootPart = if foundRoot and foundRoot:IsA("BasePart") then foundRoot else nil
	raycastParams.FilterDescendantsInstances = { nextCharacter }
	spawnClock = 0
end

local function clearCharacter()
	character = nil
	humanoid = nil
	rootPart = nil
	raycastParams.FilterDescendantsInstances = {}
	spawnClock = 0
end

local function refreshCharacterParts(): boolean
	local currentCharacter = character or localPlayer.Character
	if currentCharacter == nil then
		return false
	end

	character = currentCharacter

	if humanoid == nil or humanoid.Parent ~= currentCharacter then
		humanoid = currentCharacter:FindFirstChildOfClass("Humanoid")
	end

	if rootPart == nil or rootPart.Parent ~= currentCharacter then
		local foundRoot = currentCharacter:FindFirstChild("HumanoidRootPart")
		rootPart = if foundRoot and foundRoot:IsA("BasePart") then foundRoot else nil
	end

	raycastParams.FilterDescendantsInstances = { currentCharacter }
	return humanoid ~= nil and rootPart ~= nil
end

local function getFlatVelocity(part: BasePart): Vector3
	local velocity = part.AssemblyLinearVelocity
	return Vector3.new(velocity.X, 0, velocity.Z)
end

local function getMoveDirection(flatVelocity: Vector3): Vector3
	local currentHumanoid = humanoid
	if currentHumanoid and currentHumanoid.MoveDirection.Magnitude > 0.05 then
		return currentHumanoid.MoveDirection
	end

	if flatVelocity.Magnitude > MIN_MOVE_SPEED then
		return flatVelocity.Unit
	end

	return Vector3.zero
end

local function getGroundHit(origin: Vector3): RaycastResult?
	return Workspace:Raycast(origin + Vector3.new(0, 2, 0), Vector3.new(0, -RAYCAST_DISTANCE, 0), raycastParams)
end

local function releaseParticle(index: number)
	local particle = activeParticles[index]
	local currentCache = cache
	if currentCache then
		currentCache:ReturnPart(particle.Part)
	else
		particle.Part:Destroy()
	end
	table.remove(activeParticles, index)
end

local function spawnDust(flatVelocity: Vector3)
	local currentRoot = rootPart
	local currentHumanoid = humanoid
	if currentRoot == nil or currentHumanoid == nil or currentHumanoid.Health <= 0 then
		return
	end

	while #activeParticles >= MAX_ACTIVE_PARTICLES do
		releaseParticle(1)
	end

	local moveDirection = getMoveDirection(flatVelocity)
	if moveDirection.Magnitude <= 0 then
		return
	end

	local flatMoveDirection = Vector3.new(moveDirection.X, 0, moveDirection.Z).Unit
	local rightVector = currentRoot.CFrame.RightVector
	local offset = (-flatMoveDirection * rng:NextNumber(0.35, 1.15)) + (rightVector * rng:NextNumber(-0.75, 0.75))
	local groundHit = getGroundHit(currentRoot.Position + offset)
	if groundHit == nil then
		return
	end

	local startPosition = groundHit.Position + Vector3.new(0, 0.25, 0)
	local flyDirection = (-flatMoveDirection * rng:NextNumber(0.85, 1.8)) + (rightVector * rng:NextNumber(-0.65, 0.65))
	local drift = flyDirection + Vector3.new(0, rng:NextNumber(0.25, 0.7), 0)
	local startCFrame = CFrame.new(startPosition)
	local endCFrame = CFrame.new(startPosition + drift)
	local startRotation = CFrame.Angles(
		rng:NextNumber(-math.pi, math.pi),
		rng:NextNumber(-math.pi, math.pi),
		rng:NextNumber(-math.pi, math.pi)
	)
	local endRotation = startRotation * CFrame.Angles(
		rng:NextNumber(-math.pi * 1.25, math.pi * 1.25),
		rng:NextNumber(-math.pi * 1.25, math.pi * 1.25),
		rng:NextNumber(-math.pi * 1.25, math.pi * 1.25)
	)
	local startScale = rng:NextNumber(0.45, 0.85)
	local endScale = startScale + rng:NextNumber(0.45, 1.0)
	local part = getCache():GetPart() :: Part

	part.Size = Vector3.new(startScale, startScale, startScale)
	part.Transparency = START_TRANSPARENCY
	part.Color = DUST_TINT
	part.Parent = getCacheParent()

	table.insert(activeParticles, {
		Part = part,
		Age = 0,
		Lifetime = rng:NextNumber(DUST_LIFETIME_MIN, DUST_LIFETIME_MAX),
		StartCFrame = startCFrame,
		EndCFrame = endCFrame,
		StartRotation = startRotation,
		EndRotation = endRotation,
		StartSize = part.Size,
		EndSize = Vector3.new(endScale, endScale, endScale),
	})
end

local function updateSpawner(dt: number)
	local currentRoot: BasePart? = rootPart
	local currentHumanoid: Humanoid? = humanoid
	if currentRoot == nil or currentHumanoid == nil then
		if not refreshCharacterParts() then
			spawnClock = 0
			return
		end

		local refreshedRoot = rootPart
		local refreshedHumanoid = humanoid
		if refreshedRoot == nil or refreshedHumanoid == nil then
			spawnClock = 0
			return
		end

		currentRoot = refreshedRoot
		currentHumanoid = refreshedHumanoid
	end

	local readyRoot = currentRoot :: BasePart
	local readyHumanoid = currentHumanoid :: Humanoid
	local flatVelocity = getFlatVelocity(readyRoot)
	if flatVelocity.Magnitude < MIN_MOVE_SPEED and readyHumanoid.MoveDirection.Magnitude < 0.05 then
		spawnClock = 0
		return
	end

	local interval = math.max(MIN_SPAWN_INTERVAL, BASE_SPAWN_INTERVAL - (flatVelocity.Magnitude * 0.00075))
	spawnClock += dt

	local spawned = 0
	while spawnClock >= interval and spawned < 1 do
		spawnClock -= interval
		spawnDust(flatVelocity)
		spawned += 1
	end
end

local function updateParticles(dt: number)
	table.clear(bulkParts)
	table.clear(bulkCFrames)

	for index = #activeParticles, 1, -1 do
		local particle = activeParticles[index]
		particle.Age += dt

		local alpha = particle.Age / particle.Lifetime
		if alpha >= 1 then
			releaseParticle(index)
			continue
		end

		local eased = 1 - ((1 - alpha) * (1 - alpha))
		local part = particle.Part
		part.Size = particle.StartSize:Lerp(particle.EndSize, eased)
		part.Transparency = START_TRANSPARENCY + ((1 - START_TRANSPARENCY) * (alpha ^ 1.35))

		table.insert(bulkParts, part)
		table.insert(
			bulkCFrames,
			particle.StartCFrame:Lerp(particle.EndCFrame, eased) * particle.StartRotation:Lerp(particle.EndRotation, eased)
		)
	end

	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function update(dt: number)
	updateSpawner(dt)
	updateParticles(dt)
end

function DustTrailHandlerClient.OnInit(_self: typeof(DustTrailHandlerClient))
	getCache()

	localPlayer.CharacterAdded:Connect(bindCharacter)
	localPlayer.CharacterRemoving:Connect(clearCharacter)

	if localPlayer.Character then
		bindCharacter(localPlayer.Character)
	end

	RunService:BindToRenderStep("MovementDust", Enum.RenderPriority.Last.Value, update)
end

function DustTrailHandlerClient.OnStart(_self: typeof(DustTrailHandlerClient)) end

return DustTrailHandlerClient
