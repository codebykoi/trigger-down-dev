local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClassConfig = require(ReplicatedStorage.Shared.Configs.Masters.ClassConfig)
local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local Registry = require(ReplicatedStorage.Shared.Utils.Config.Registry)

export type ClassEntry = {
	folder: Folder?,
	serverFolder: Folder?,
	config: typeof(ClassConfig)?,
} & { id: string }

local list = {} :: { [string]: ClassEntry }

local function getClientClassesRoot(): Folder?
	return ReplicatedStorage:FindFirstChild("Handlers")
		and (ReplicatedStorage.Handlers :: Folder):FindFirstChild("ClassHandlerClient")
		and (ReplicatedStorage.Handlers.ClassHandlerClient :: Folder):FindFirstChild("Classes")
end

local function getServerClassesRoot(): Folder?
	if not RunService:IsServer() then
		return nil
	end

	local ServerScriptService = game:GetService("ServerScriptService")
	return ServerScriptService:FindFirstChild("Handlers")
		and (ServerScriptService.Handlers :: Folder):FindFirstChild("ClassHandler")
		and (ServerScriptService.Handlers.ClassHandler :: Folder):FindFirstChild("Classes")
end

local function loadClassConfig(clientFolder: Folder?): typeof(ClassConfig)?
	local overrides: { [string]: any }? = nil
	if clientFolder then
		local configModule = clientFolder:FindFirstChild("ClassConfig")
		if configModule and configModule:IsA("ModuleScript") then
			overrides = require(configModule)
		end
	end

	return ConfigMerge.extend(ClassConfig, overrides)
end

local function registerClass(classId: string, clientFolder: Folder?, serverFolder: Folder?)
	local entry = list[classId]
	if entry == nil then
		list[classId] = {
			folder = clientFolder,
			serverFolder = serverFolder,
			config = loadClassConfig(clientFolder),
		}
		return
	end

	entry.folder = entry.folder or clientFolder
	entry.serverFolder = entry.serverFolder or serverFolder
	if entry.config == nil then
		entry.config = loadClassConfig(clientFolder)
	end
end

local clientClassesRoot = getClientClassesRoot()
if clientClassesRoot then
	for _, classFolder in clientClassesRoot:GetChildren() do
		if classFolder:IsA("Folder") then
			registerClass(classFolder.Name, classFolder, nil)
		end
	end
end

if RunService:IsServer() then
	local serverClassesRoot = getServerClassesRoot()
	if serverClassesRoot then
		for _, classFolder in serverClassesRoot:GetChildren() do
			if classFolder:IsA("Folder") then
				registerClass(classFolder.Name, nil, classFolder)
			end
		end
	end
end

local methods = {
	GetClass = function(self: ClassRegistry, classId: string): ClassEntry?
		return self:Get(classId)
	end,

	GetClasses = function(self: ClassRegistry): { ClassEntry }
		return self:Query():ToArray()
	end,

	GetServerFolder = function(self: ClassRegistry, classId: string): Folder?
		if not RunService:IsServer() then
			warn(`[Classes] GetServerFolder can only be called on the server (classId: {classId})`)
			return nil
		end

		local entry = self:Get(classId)
		if entry and entry.serverFolder then
			return entry.serverFolder
		end

		local classesRoot = getServerClassesRoot()
		if classesRoot == nil then
			return nil
		end

		local classFolder = classesRoot:FindFirstChild(classId)
		if classFolder and classFolder:IsA("Folder") then
			return classFolder
		end
		return nil
	end,

	GetClientFolder = function(self: ClassRegistry, classId: string): Folder?
		local entry = self:Get(classId)
		if entry and entry.folder then
			return entry.folder
		end

		local classesRoot = getClientClassesRoot()
		if classesRoot == nil then
			return nil
		end

		local classFolder = classesRoot:FindFirstChild(classId)
		if classFolder and classFolder:IsA("Folder") then
			return classFolder
		end
		return nil
	end,

	GetServerModule = function(self: ClassRegistry, classId: string): ModuleScript?
		local classFolder = self:GetServerFolder(classId)
		if classFolder == nil then
			return nil
		end

		local serverModule = classFolder:FindFirstChild("Server")
		if serverModule and serverModule:IsA("ModuleScript") then
			return serverModule
		end
		return nil
	end,

	GetClientModule = function(self: ClassRegistry, classId: string): ModuleScript?
		local classFolder = self:GetClientFolder(classId)
		if classFolder == nil then
			return nil
		end

		local clientModule = classFolder:FindFirstChild("Client")
		if clientModule and clientModule:IsA("ModuleScript") then
			return clientModule
		end
		return nil
	end,
}

local ClassRegistry = Registry.Build("Classes", list, methods)
export type ClassRegistry = typeof(ClassRegistry)

return ClassRegistry
