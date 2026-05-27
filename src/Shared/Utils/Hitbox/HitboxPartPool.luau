local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartCache = require(ReplicatedStorage.Shared.Libs.PartCache)

local DEFAULT_COLOR = Color3.fromRGB(84, 178, 255)
local HIT_COLOR = Color3.fromRGB(255, 121, 121)
local VISUAL_LIFETIME = 0.15
local PRECREATE_COUNT = 16

local HitboxPartPool = {}

local pool: PartCache.PartCache? = nil

local function getCacheParent(): Instance
	local temp = workspace:FindFirstChild("Temp")
	if temp and temp:IsA("Folder") then
		return temp
	end
	return workspace
end

local function getPool(): PartCache.PartCache
	if pool then
		return pool
	end

	local template = Instance.new("Part")
	template.Name = "Hitbox"
	template.Anchored = true
	template.CanCollide = false
	template.CanQuery = false
	template.CastShadow = false
	template.Massless = true
	template.Transparency = 0.85
	template.Material = Enum.Material.SmoothPlastic
	template.Color = DEFAULT_COLOR
	template:AddTag("Hitbox")

	pool = PartCache.new(template, PRECREATE_COUNT, getCacheParent())
	template:Destroy()

	return pool
end

function HitboxPartPool.Init()
	getPool()
end

function HitboxPartPool.Acquire(cframe: CFrame, size: Vector3): Part
	local part = getPool():GetPart() :: Part
	part.Size = size
	part.CFrame = cframe
	part.Color = DEFAULT_COLOR
	part.Transparency = 0.85
	part.Parent = getCacheParent()
	return part
end

function HitboxPartPool.Update(part: Part, cframe: CFrame, size: Vector3)
	part.Size = size
	part.CFrame = cframe
end

function HitboxPartPool.MarkHit(part: Part)
	part.Color = HIT_COLOR
end

function HitboxPartPool.ReleaseImmediate(part: Part)
	if pool == nil then
		part:Destroy()
		return
	end

	local index = table.find(pool.InUse, part)
	if index == nil then
		return
	end

	part.Color = DEFAULT_COLOR
	pool:ReturnPart(part)
end

function HitboxPartPool.Release(part: Part, delaySeconds: number?)
	local delay = delaySeconds or VISUAL_LIFETIME

	if delay <= 0 then
		HitboxPartPool.ReleaseImmediate(part)
		return
	end

	task.delay(delay, function()
		HitboxPartPool.ReleaseImmediate(part)
	end)
end

function HitboxPartPool.Dispose()
	if pool then
		pool:Dispose()
		pool = nil
	end
end

return HitboxPartPool
