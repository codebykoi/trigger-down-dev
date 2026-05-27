local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseEntityServer = require(ReplicatedStorage.Handlers.EntityHandler.Entities.base_entity.Server)
local Bus = require(ReplicatedStorage.Shared.Bus)

local HurtboxHandler = {
	dependencies = {},

	Hurtboxes = {} :: { Hurtbox },
	HurtboxesParts = {} :: { Part },
	PartToEntityMap = {} :: { [Part]: BaseEntityServer.Entity },
}

type Entity = BaseEntityServer.Entity

export type Hurtbox = {
	Owner: Entity,
	WeldPart: Instance,
	Part: Part,
}

local Hurtbox = {}
Hurtbox.__index = Hurtbox

function Hurtbox.new(owner: Entity, weldPart: Instance, cframe: CFrame, size: Vector3): Hurtbox
	local self = setmetatable({}, Hurtbox)

	local part = Instance.new("Part")
	part.Anchored = false
	part.CanCollide = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Massless = true
	part.Transparency = 0.85
	part.Color = Color3.fromRGB(97, 255, 103)
	part.Size = size
	part.CFrame = cframe
	part.Name = "Hurtbox"
	part:AddTag("Hurtbox")
	part.Parent = workspace.Temp

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part
	weld.Part1 = weldPart
	weld.Parent = part

	self.Part = part
	self.Owner = owner
	self.WeldPart = weldPart

	return self
end

function HurtboxHandler.Make(self: HurtboxHandler, owner: Entity, weldPart: Instance, cframe: CFrame, size: Vector3): Hurtbox
	local hurtbox = Hurtbox.new(owner, weldPart, cframe, size)

	if owner.Model:FindFirstChild("Hurtboxes") == nil then
		local folder = Instance.new("Folder")
		folder.Name = "Hurtboxes"
		folder.Parent = owner.Model
	end

	hurtbox.Part.Parent = owner.Model.Hurtboxes

	owner.Janitor:Add(hurtbox.Part)

	table.insert(self.Hurtboxes, hurtbox)
	table.insert(self.HurtboxesParts, hurtbox.Part)
	self.PartToEntityMap[hurtbox.Part] = owner

	Bus.Hurtbox.RegisterHurtbox:Fire(hurtbox.Part, owner.UID)

	hurtbox.Part.Destroying:Connect(function()
		Bus.Hurtbox.RemoveHurtbox:Fire(hurtbox.Part)
		local hurtboxIndex = table.find(self.Hurtboxes, hurtbox)
		if hurtboxIndex then
			table.remove(self.Hurtboxes, hurtboxIndex)
		end
		local partIndex = table.find(self.HurtboxesParts, hurtbox.Part)
		if partIndex then
			table.remove(self.HurtboxesParts, partIndex)
		end
		self.PartToEntityMap[hurtbox.Part] = nil
	end)

	return hurtbox
end

function HurtboxHandler.GetEntityFromPart(self: HurtboxHandler, hurtboxPart: Part): Entity?
	return self.PartToEntityMap[hurtboxPart]
end

function HurtboxHandler.OnInit(_self: HurtboxHandler)
	Players.PlayerAdded:Connect(function(player: Player)
		for _, hurtbox in HurtboxHandler.Hurtboxes do
			Bus.Hurtbox.RegisterHurtbox:FireClient(player, hurtbox.Part, hurtbox.Owner.UID)
		end
	end)

	for _, player in Players:GetPlayers() do
		for _, hurtbox in HurtboxHandler.Hurtboxes do
			Bus.Hurtbox.RegisterHurtbox:FireClient(player, hurtbox.Part, hurtbox.Owner.UID)
		end
	end
end

function HurtboxHandler.OnStart(_self: HurtboxHandler) end

export type HurtboxHandler = typeof(HurtboxHandler)
return HurtboxHandler :: HurtboxHandler
