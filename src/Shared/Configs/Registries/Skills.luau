local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SkillConfig = require(ReplicatedStorage.Shared.Configs.Masters.SkillConfig)
local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local Registry = require(ReplicatedStorage.Shared.Utils.Config.Registry)

export type SkillEntry = {
	folder: Folder?,
	serverFolder: Folder?,
	config: typeof(SkillConfig)?,
} & { id: string }

local list = {} :: { [string]: SkillEntry }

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

local function loadSkillConfig(clientFolder: Folder?): typeof(SkillConfig)?
	local overrides: { [string]: any }? = nil
	if clientFolder then
		local configModule = clientFolder:FindFirstChild("SkillConfig")
		if configModule and configModule:IsA("ModuleScript") then
			overrides = require(configModule)
		end
	end

	return ConfigMerge.extend(SkillConfig, overrides)
end

local function getSkillClassId(skillFolder: Folder): string?
	local skillsFolder = skillFolder.Parent
	local classFolder = skillsFolder and skillsFolder.Parent
	if classFolder and classFolder:IsA("Folder") then
		return classFolder.Name
	end
	return nil
end

local function registerSkill(skillId: string, clientFolder: Folder?, serverFolder: Folder?)
	local entry = list[skillId]
	if entry == nil then
		list[skillId] = {
			folder = clientFolder,
			serverFolder = serverFolder,
			config = loadSkillConfig(clientFolder),
		}
		return
	end

	entry.folder = entry.folder or clientFolder
	entry.serverFolder = entry.serverFolder or serverFolder
	if entry.config == nil then
		entry.config = loadSkillConfig(clientFolder)
	end
end

local function populateServerSkills(classesRoot: Folder)
	for _, classFolder in classesRoot:GetChildren() do
		if not classFolder:IsA("Folder") then
			continue
		end

		local skillsRoot = classFolder:FindFirstChild("Skills")
		if skillsRoot == nil then
			continue
		end

		for _, skillFolder in skillsRoot:GetChildren() do
			if skillFolder:IsA("Folder") then
				registerSkill(skillFolder.Name, nil, skillFolder)
			end
		end
	end
end

local function populateClientSkills(classesRoot: Folder)
	for _, classFolder in classesRoot:GetChildren() do
		if not classFolder:IsA("Folder") then
			continue
		end

		local skillsRoot = classFolder:FindFirstChild("Skills")
		if skillsRoot == nil then
			continue
		end

		for _, skillFolder in skillsRoot:GetChildren() do
			if skillFolder:IsA("Folder") then
				registerSkill(skillFolder.Name, skillFolder, nil)
			end
		end
	end
end

local clientClassesRoot = getClientClassesRoot()
if clientClassesRoot then
	populateClientSkills(clientClassesRoot)
end

if RunService:IsServer() then
	local serverClassesRoot = getServerClassesRoot()
	if serverClassesRoot then
		populateServerSkills(serverClassesRoot)
	end
end

local methods = {
	GetSkill = function(self: SkillRegistry, skillId: string): SkillEntry?
		return self:Get(skillId)
	end,

	GetSkills = function(self: SkillRegistry): { SkillEntry }
		return self:Query():ToArray()
	end,

	GetSkillsByClass = function(self: SkillRegistry, classId: string): { SkillEntry }
		return self:Query()
			:Where(function(e: SkillEntry)
				if e.folder then
					local classIdFromClient = getSkillClassId(e.folder)
					if classIdFromClient == classId then
						return true
					end
				end

				if e.serverFolder then
					local classIdFromServer = getSkillClassId(e.serverFolder)
					if classIdFromServer == classId then
						return true
					end
				end

				return false
			end)
			:ToArray()
	end,

	GetServerFolder = function(self: SkillRegistry, skillId: string): Folder?
		if not RunService:IsServer() then
			warn(`[Skills] GetServerFolder can only be called on the server (skillId: {skillId})`)
			return nil
		end

		local entry = self:Get(skillId)
		if entry and entry.serverFolder then
			return entry.serverFolder
		end

		local classId = entry and entry.folder and getSkillClassId(entry.folder)
		if classId == nil and entry and entry.serverFolder then
			classId = getSkillClassId(entry.serverFolder)
		end
		if classId == nil then
			return nil
		end

		local classesRoot = getServerClassesRoot()
		if classesRoot == nil then
			return nil
		end

		local serverClassFolder = classesRoot:FindFirstChild(classId)
		local skillsRoot = serverClassFolder and serverClassFolder:FindFirstChild("Skills")
		local skillFolder = skillsRoot and skillsRoot:FindFirstChild(skillId)
		if skillFolder and skillFolder:IsA("Folder") then
			return skillFolder
		end
		return nil
	end,

	GetClientFolder = function(self: SkillRegistry, skillId: string): Folder?
		local entry = self:Get(skillId)
		if entry and entry.folder then
			return entry.folder
		end

		local classId = entry and entry.serverFolder and getSkillClassId(entry.serverFolder)
		if classId == nil then
			return nil
		end

		local classesRoot = getClientClassesRoot()
		if classesRoot == nil then
			return nil
		end

		local clientClassFolder = classesRoot:FindFirstChild(classId)
		local skillsRoot = clientClassFolder and clientClassFolder:FindFirstChild("Skills")
		local skillFolder = skillsRoot and skillsRoot:FindFirstChild(skillId)
		if skillFolder and skillFolder:IsA("Folder") then
			return skillFolder
		end
		return nil
	end,

	GetServerModule = function(self: SkillRegistry, skillId: string): ModuleScript?
		local skillFolder = self:GetServerFolder(skillId)
		if skillFolder == nil then
			return nil
		end

		local serverModule = skillFolder:FindFirstChild("Server")
		if serverModule and serverModule:IsA("ModuleScript") then
			return serverModule
		end
		return nil
	end,

	GetClientModule = function(self: SkillRegistry, skillId: string): ModuleScript?
		local skillFolder = self:GetClientFolder(skillId)
		if skillFolder == nil then
			return nil
		end

		local clientModule = skillFolder:FindFirstChild("Client")
		if clientModule and clientModule:IsA("ModuleScript") then
			return clientModule
		end
		return nil
	end,
}

local SkillRegistry = Registry.Build("Skills", list, methods)
export type SkillRegistry = typeof(SkillRegistry)

return SkillRegistry
