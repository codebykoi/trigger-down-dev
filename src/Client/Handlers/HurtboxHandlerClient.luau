local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BaseEntityClient = require(ReplicatedStorage.Handlers.EntityHandlerClient.Entities.base_entity.Client)
local Bus = require(ReplicatedStorage.Shared.Bus)
local CombatSpace = require(ReplicatedStorage.Shared.Utils.Combat.CombatSpace)
local DebugFlags = require(ReplicatedStorage.Shared.Utils.Debug.DebugFlags)
local EntityHandler = require(ReplicatedStorage.Handlers.EntityHandlerClient)
local chrono = require(ReplicatedStorage.Packages.chrono)

local ChronoEntity = chrono.Entity

local CLIENT_HURTBOX_COLOR = Color3.fromRGB(97, 184, 255)
local VISIBLE_TRANSPARENCY = 0.85
local HIDDEN_TRANSPARENCY = 1

local function getGameEntityLink(data: any): { entityId: string, uid: string }?
	if type(data) ~= "table" or type(data.entityId) ~= "string" or type(data.uid) ~= "string" then
		return nil
	end
	return data
end

local function getClientHurtboxFolder(): Folder
	local temp = workspace:FindFirstChild("Temp")
	if temp == nil then
		temp = Instance.new("Folder")
		temp.Name = "Temp"
		temp.Parent = workspace
	end

	local folder = temp:FindFirstChild("ClientHurtboxes")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "ClientHurtboxes"
		folder.Parent = temp
	end

	return folder :: Folder
end

local HurtboxHandler = {
	dependencies = { "EntityHandlerClient" },

	ClientHurtboxes = {} :: { ClientHurtbox },
	HurtboxesParts = {} :: { Part },
	PartToEntityMap = {} :: { [Part]: BaseEntityClient.Entity },
	ServerPartToClient = {} :: { [Part]: Part },
}

type Entity = BaseEntityClient.Entity

export type ClientHurtbox = {
	Part: Part,
	Entity: Entity,
	Offset: CFrame,
	Size: Vector3,
	ServerPart: Part?,
}

function HurtboxHandler.GetEntityFromPart(self: HurtboxHandler, hurtboxPart: Part): Entity?
	return self.PartToEntityMap[hurtboxPart]
end

function HurtboxHandler._applyDebugVisibility(self: HurtboxHandler)
	local transparency = if DebugFlags.IsEnabled("hurtboxes") then VISIBLE_TRANSPARENCY else HIDDEN_TRANSPARENCY
	for _, hurtbox in self.ClientHurtboxes do
		hurtbox.Part.Transparency = transparency
	end
end

function HurtboxHandler.SyncPositions(self: HurtboxHandler)
	for _, hurtbox in self.ClientHurtboxes do
		local model = hurtbox.Entity.Model
		if model == nil then
			continue
		end

		local rootCFrame = CombatSpace.getRootCFrame(model)
		if rootCFrame then
			hurtbox.Part.CFrame = rootCFrame * hurtbox.Offset
		end
	end
end

function HurtboxHandler._createClientMirror(
	self: HurtboxHandler,
	entity: Entity,
	size: Vector3,
	offset: CFrame,
	serverPart: Part?
): ClientHurtbox
	local part = Instance.new("Part")
	part.Name = "ClientHurtbox"
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = if DebugFlags.IsEnabled("hurtboxes") then VISIBLE_TRANSPARENCY else HIDDEN_TRANSPARENCY
	part.Color = CLIENT_HURTBOX_COLOR
	part:AddTag("ClientHurtbox")
	part.Parent = getClientHurtboxFolder()

	local model = entity.Model
	if model then
		local rootCFrame = CombatSpace.getRootCFrame(model)
		if rootCFrame then
			part.CFrame = rootCFrame * offset
		end
	end

	local hurtbox: ClientHurtbox = {
		Part = part,
		Entity = entity,
		Offset = offset,
		Size = size,
		ServerPart = serverPart,
	}

	table.insert(self.ClientHurtboxes, hurtbox)
	table.insert(self.HurtboxesParts, part)
	self.PartToEntityMap[part] = entity

	if serverPart then
		self.ServerPartToClient[serverPart] = part
		-- serverPart.LocalTransparencyModifier = 1
		serverPart.Destroying:Connect(function()
			self:_destroyClientMirror(hurtbox)
		end)
	end

	part.Destroying:Connect(function()
		self:_destroyClientMirror(hurtbox)
	end)

	return hurtbox
end

function HurtboxHandler._destroyClientMirror(self: HurtboxHandler, hurtbox: ClientHurtbox)
	local clientIndex = table.find(self.ClientHurtboxes, hurtbox)
	if clientIndex then
		table.remove(self.ClientHurtboxes, clientIndex)
	end

	local partIndex = table.find(self.HurtboxesParts, hurtbox.Part)
	if partIndex then
		table.remove(self.HurtboxesParts, partIndex)
	end

	self.PartToEntityMap[hurtbox.Part] = nil

	if hurtbox.ServerPart then
		self.ServerPartToClient[hurtbox.ServerPart] = nil
	end

	if hurtbox.Part.Parent then
		hurtbox.Part:Destroy()
	end
end

function HurtboxHandler._registerFromServerPart(self: HurtboxHandler, serverPart: Part, entity: Entity)
	if self.ServerPartToClient[serverPart] then
		return
	end

	local offset = entity.Config.HurtboxOffset or CFrame.new(0, -0.5, 0)
	local size = entity.Config.HurtboxSize or serverPart.Size

	self:_createClientMirror(entity, size, offset, serverPart)
end

function HurtboxHandler._unregisterFromServerPart(self: HurtboxHandler, serverPart: Part)
	local clientPart = self.ServerPartToClient[serverPart]
	if clientPart == nil then
		return
	end

	for _, hurtbox in self.ClientHurtboxes do
		if hurtbox.Part == clientPart then
			self:_destroyClientMirror(hurtbox)
			break
		end
	end
end

function HurtboxHandler.OnInit(self: HurtboxHandler)
	getClientHurtboxFolder()

	RunService.Heartbeat:Connect(function()
		self:SyncPositions()
	end)

	EntityHandler.EntityRegistered:Connect(function(entity: Entity, model: Model)
		self:_registerHurtboxesForEntity(model, entity.UID)
	end)

	chrono.Events.EntityRemoved:Connect(function(chronoEntity: any)
		if getGameEntityLink(ChronoEntity.GetData(chronoEntity)) == nil then
			return
		end

		local model = ChronoEntity.GetModel(chronoEntity)
		if model and model:IsA("Model") then
			self:_cleanupHurtboxesForModel(model)
		end
	end)

	Bus.Hurtbox.RegisterHurtbox.OnClientEvent:Connect(function(hurtboxPart: Instance, entityUID: string)
		if hurtboxPart == nil or not hurtboxPart:IsA("BasePart") then
			return
		end

		local entity = EntityHandler:GetEntity(entityUID)
		if entity then
			self:_registerFromServerPart(hurtboxPart, entity)
		end
	end)

	Bus.Hurtbox.RemoveHurtbox.OnClientEvent:Connect(function(hurtboxPart: Instance)
		if hurtboxPart == nil or not hurtboxPart:IsA("BasePart") then
			return
		end

		self:_unregisterFromServerPart(hurtboxPart)
	end)

	DebugFlags.OnChanged("hurtboxes", function()
		self:_applyDebugVisibility()
	end)
end

function HurtboxHandler._registerHurtboxesForEntity(self: HurtboxHandler, model: Model, entityUID: string)
	local entity = EntityHandler:GetEntity(entityUID)
	if not entity then
		warn(`Entity {entityUID} not found during hurtbox registration`)
		return
	end

	local hurtboxesFolder = model:FindFirstChild("Hurtboxes")
	if not hurtboxesFolder then
		return
	end

	for _, hurtboxPart in hurtboxesFolder:GetChildren() do
		if hurtboxPart:IsA("BasePart") and (hurtboxPart.Name == "ServerHurtbox" or hurtboxPart.Name == "Hurtbox") then
			self:_registerFromServerPart(hurtboxPart, entity)
		end
	end

	hurtboxesFolder.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") and (child.Name == "ServerHurtbox" or child.Name == "Hurtbox") then
			local resolvedEntity = EntityHandler:GetEntity(entityUID) or entity
			self:_registerFromServerPart(child, resolvedEntity)
		end
	end)
end

function HurtboxHandler._cleanupHurtboxesForModel(self: HurtboxHandler, model: Model)
	local hurtboxesFolder = model:FindFirstChild("Hurtboxes")
	if not hurtboxesFolder then
		return
	end

	for _, hurtboxPart in hurtboxesFolder:GetChildren() do
		if hurtboxPart:IsA("BasePart") then
			self:_unregisterFromServerPart(hurtboxPart)
		end
	end
end

function HurtboxHandler.OnStart(_self: HurtboxHandler) end

export type HurtboxHandler = typeof(HurtboxHandler)
return HurtboxHandler :: HurtboxHandler
