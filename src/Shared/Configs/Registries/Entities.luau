local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EntityConfig = require(ReplicatedStorage.Shared.Configs.Masters.EntityConfig)
local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local MasterEntityConfig = require(ReplicatedStorage.Shared.Configs.Masters.EntityConfig)
local Registry = require(ReplicatedStorage.Shared.Utils.Config.Registry)



export type EntityEntry = {
	folder: Folder,
	config: typeof(EntityConfig)?,
} & { id: string }

local list = {} :: { [string]: EntityEntry }

local entitiesRoot = ReplicatedStorage:FindFirstChild("Handlers")
	and (ReplicatedStorage.Handlers :: Folder):FindFirstChild("EntityHandler")
	and (ReplicatedStorage.Handlers.EntityHandler :: Folder):FindFirstChild("Entities")

if entitiesRoot then
	for _, entityFolder in entitiesRoot:GetChildren() do
		if not entityFolder:IsA("Folder") then
			continue
		end

		local overrides: { [string]: any }? = nil
		local configModule = entityFolder:FindFirstChild("EntityConfig")
		if configModule and configModule:IsA("ModuleScript") then
			overrides = require(configModule)
		end

		local entityId = entityFolder.Name
		local config = ConfigMerge.extend(MasterEntityConfig, overrides)

		list[entityId] = {
			folder = entityFolder,
			config = config,
		}
	end
end

local methods = {
	GetEntity = function(self: EntityRegistry, entityId: string): EntityEntry?
		return self:Get(entityId)
	end,

	GetServerModule = function(self: EntityRegistry, entityId: string): ModuleScript?
		local entry = self:Get(entityId)
		if entry == nil then
			return nil
		end
		local serverModule = entry.folder:FindFirstChild("Server")
		if serverModule and serverModule:IsA("ModuleScript") then
			return serverModule
		end
		return nil
	end,

	GetClientModule = function(self: EntityRegistry, entityId: string): ModuleScript?
		local entry = self:Get(entityId)
		if entry == nil then
			return nil
		end
		local clientModule = entry.folder:FindFirstChild("Client")
		if clientModule and clientModule:IsA("ModuleScript") then
			return clientModule
		end
		return nil
	end,
}

local EntityRegistry = Registry.Build("Entities", list, methods)
export type EntityRegistry = typeof(EntityRegistry)

return EntityRegistry
