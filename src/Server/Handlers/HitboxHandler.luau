local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ReplicatedStorage.Handlers.EntityHandler.Entities.base_entity.Server)
local HurtboxHandler = require(ServerScriptService.Handlers.HurtboxHandler)

local HitboxHandler = {
	dependencies = { "HurtboxHandler" },
}

export type Hitbox = {
	Size: Vector3,
	CFrame: CFrame,
	Part: Part,
}

type Entity = BaseEntityServer.Entity

function HitboxHandler.Hitbox(_self: HitboxHandler, cframe: CFrame, size: Vector3): { Entity }
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = Color3.fromRGB(84, 178, 255)
	part.Transparency = 0.85
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CastShadow = false
	part.Massless = true
	part.Name = "Hitbox"
	part:AddTag("Hitbox")
	part.Parent = workspace.Temp

	task.delay(0.15, function()
		part:Destroy()
	end)

	HurtboxHandler:SyncPositions()

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = HurtboxHandler.HurtboxesParts

	local hits = workspace:GetPartBoundsInBox(cframe, size, params)

	local debounce: { [Entity]: boolean } = {}
	local returnEntities: { Entity } = {}

	for _, hitPart in hits do
		local entity = HurtboxHandler:GetEntityFromPart(hitPart)
		if entity == nil or debounce[entity] then
			continue
		end
		
		debounce[entity] = true
		part.Color = Color3.fromRGB(255, 121, 121)
		table.insert(returnEntities, entity)
	end

	return returnEntities
end

function HitboxHandler.OnInit(_self: HitboxHandler) end
function HitboxHandler.OnStart(_self: HitboxHandler) end

export type HitboxHandler = typeof(HitboxHandler)
return HitboxHandler :: HitboxHandler
