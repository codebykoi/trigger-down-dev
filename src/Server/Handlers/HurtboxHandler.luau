local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ServerScriptService.Handlers.EntityHandler.Entities.base_entity.Server)
local Bus = require(ReplicatedStorage.Shared.Bus)
local CombatSpace = require(ReplicatedStorage.Shared.Utils.Combat.CombatSpace)
local DebugFlags = require(ReplicatedStorage.Shared.Utils.Debug.DebugFlags)

local HurtboxHandler = {
	dependencies = {},

	Hurtboxes = {} :: { Hurtbox },
	HurtboxesParts = {} :: { Part },
	PartToEntityMap = {} :: { [Part]: BaseEntityServer.Entity },
}

type Entity = BaseEntityServer.Entity

export type Hurtbox = {
	Owner: Entity,
	RootPart: BasePart,
	Offset: CFrame,
	Part: Part,
}

local VISIBLE_TRANSPARENCY = 0.85
local HIDDEN_TRANSPARENCY = 1

local Hurtbox = {}
Hurtbox.__index = Hurtbox

local function getHurtboxTransparency(): number
	return if DebugFlags.IsEnabled("hurtboxes") then VISIBLE_TRANSPARENCY else HIDDEN_TRANSPARENCY
end

function HurtboxHandler.GetCombatCFrame(_self: HurtboxHandler, entity: Entity): CFrame?
	local model = entity.Model
	if model == nil then
		return nil
	end
	return CombatSpace.getRootCFrame(model)
end

function HurtboxHandler.SyncPositions(self: HurtboxHandler)
	for i = #self.Hurtboxes, 1, -1 do
		local hurtbox = self.Hurtboxes[i]
		local owner = hurtbox.Owner
		if owner._destroyed or owner.Model == nil or not owner.Model:IsDescendantOf(game) then
			continue
		end

		local rootCFrame = self:GetCombatCFrame(owner)
		if rootCFrame then
			hurtbox.Part.CFrame = rootCFrame * hurtbox.Offset
		end
	end
end

function Hurtbox.new(owner: Entity, rootPart: BasePart, offset: CFrame, size: Vector3): Hurtbox
	local self = setmetatable({}, Hurtbox)

	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Massless = true
	part.Transparency = getHurtboxTransparency()
	part.Color = Color3.fromRGB(90, 255, 84)
	part.Size = size
	part.Name = "ServerHurtbox"
	part:AddTag("ServerHurtbox")
	part.Parent = workspace.Temp

	self.Part = part
	self.Owner = owner
	self.RootPart = rootPart
	self.Offset = offset

	return self
end

function HurtboxHandler.Make(self: HurtboxHandler, owner: Entity, rootPart: BasePart, offset: CFrame, size: Vector3): Hurtbox
	local rootCFrame = self:GetCombatCFrame(owner) or rootPart.CFrame
	local hurtbox = Hurtbox.new(owner, rootPart, offset, size)
	hurtbox.Part.CFrame = rootCFrame * offset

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

function HurtboxHandler.ApplyDebugVisibility(self: HurtboxHandler)
	local transparency = getHurtboxTransparency()
	for _, hurtbox in self.Hurtboxes do
		hurtbox.Part.Transparency = transparency
	end
end

function HurtboxHandler.OnInit(self: HurtboxHandler)
	RunService.Heartbeat:Connect(function()
		HurtboxHandler:SyncPositions()
	end)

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

	DebugFlags.OnChanged("hurtboxes", function()
		self:ApplyDebugVisibility()
	end)
end

function HurtboxHandler.OnStart(_self: HurtboxHandler) end

export type HurtboxHandler = typeof(HurtboxHandler)
return HurtboxHandler :: HurtboxHandler
