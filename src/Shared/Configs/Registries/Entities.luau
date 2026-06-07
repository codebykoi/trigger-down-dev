local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EntityConfig = require(ReplicatedStorage.Shared.Configs.Masters.EntityConfig)
local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local MasterEntityConfig = require(ReplicatedStorage.Shared.Configs.Masters.EntityConfig)
local Registry = require(ReplicatedStorage.Shared.Utils.Config.Registry)

export type EntityEntry = {
	folder: Folder?,
	serverFolder: Folder?,
	config: typeof(EntityConfig)?,
} & { id: string }

local list = {} :: { [string]: EntityEntry }

local function getClientEntitiesRoot(): Folder?
	return ReplicatedStorage:FindFirstChild("Handlers")
		and (ReplicatedStorage.Handlers :: Folder):FindFirstChild("EntityHandlerClient")
		and (ReplicatedStorage.Handlers.EntityHandlerClient :: Folder):FindFirstChild("Entities")
end

local function getServerEntitiesRoot(): Folder?
	if not RunService:IsServer() then
		return nil
	end

	local ServerScriptService = game:GetService("ServerScriptService")
	return ServerScriptService:FindFirstChild("Handlers")
		and (ServerScriptService.Handlers :: Folder):FindFirstChild("EntityHandler")
		and (ServerScriptService.Handlers.EntityHandler :: Folder):FindFirstChild("Entities")
end

local function loadEntityConfig(clientFolder: Folder?): typeof(EntityConfig)?
	local overrides: { [string]: any }? = nil
	if clientFolder then
		local configModule = clientFolder:FindFirstChild("EntityConfig")
		if configModule and configModule:IsA("ModuleScript") then
			overrides = require(configModule)
		end
	end

	return ConfigMerge.extend(MasterEntityConfig, overrides)
end

local function registerEntity(entityId: string, clientFolder: Folder?, serverFolder: Folder?)
	local entry = list[entityId]
	if entry == nil then
		list[entityId] = {
			folder = clientFolder,
			serverFolder = serverFolder,
			config = loadEntityConfig(clientFolder),
		}
		return
	end

	entry.folder = entry.folder or clientFolder
	entry.serverFolder = entry.serverFolder or serverFolder
	if entry.config == nil then
		entry.config = loadEntityConfig(clientFolder)
	end
end

local clientEntitiesRoot = getClientEntitiesRoot()
if clientEntitiesRoot then
	for _, entityFolder in clientEntitiesRoot:GetChildren() do
		if entityFolder:IsA("Folder") then
			registerEntity(entityFolder.Name, entityFolder, nil)
		end
	end
end

if RunService:IsServer() then
	local serverEntitiesRoot = getServerEntitiesRoot()
	if serverEntitiesRoot then
		for _, entityFolder in serverEntitiesRoot:GetChildren() do
			if entityFolder:IsA("Folder") then
				registerEntity(entityFolder.Name, nil, entityFolder)
			end
		end
	end
end

local methods = {
	GetEntity = function(self: EntityRegistry, entityId: string): EntityEntry?
		return self:Get(entityId)
	end,

	GetServerFolder = function(self: EntityRegistry, entityId: string): Folder?
		if not RunService:IsServer() then
			warn(`[Entities] GetServerFolder can only be called on the server (entityId: {entityId})`)
			return nil
		end

		local entry = self:Get(entityId)
		if entry and entry.serverFolder then
			return entry.serverFolder
		end

		local entitiesRoot = getServerEntitiesRoot()
		if entitiesRoot == nil then
			return nil
		end

		local entityFolder = entitiesRoot:FindFirstChild(entityId)
		if entityFolder and entityFolder:IsA("Folder") then
			return entityFolder
		end
		return nil
	end,

	GetClientFolder = function(self: EntityRegistry, entityId: string): Folder?
		local entry = self:Get(entityId)
		if entry and entry.folder then
			return entry.folder
		end

		local entitiesRoot = getClientEntitiesRoot()
		if entitiesRoot == nil then
			return nil
		end

		local entityFolder = entitiesRoot:FindFirstChild(entityId)
		if entityFolder and entityFolder:IsA("Folder") then
			return entityFolder
		end
		return nil
	end,

	GetServerModule = function(self: EntityRegistry, entityId: string): ModuleScript?
		local entityFolder = self:GetServerFolder(entityId)
		if entityFolder == nil then
			return nil
		end

		local serverModule = entityFolder:FindFirstChild("Server")
		if serverModule and serverModule:IsA("ModuleScript") then
			return serverModule
		end
		return nil
	end,

	GetClientModule = function(self: EntityRegistry, entityId: string): ModuleScript?
		local entityFolder = self:GetClientFolder(entityId)
		if entityFolder == nil then
			return nil
		end

		local clientModule = entityFolder:FindFirstChild("Client")
		if clientModule and clientModule:IsA("ModuleScript") then
			return clientModule
		end
		return nil
	end,
}

local EntityRegistry = Registry.Build("Entities", list, methods)
export type EntityRegistry = typeof(EntityRegistry)

return EntityRegistry
