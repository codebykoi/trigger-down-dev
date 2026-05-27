local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Configs.Masters.ClassConfig)
local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local Registry = require(ReplicatedStorage.Shared.Utils.Config.Registry)

export type ClassEntry = {
    folder: Folder,
    config: typeof(ClassConfig)?,
} & {id: string}

local list = {
    -- auto filled in the build
} :: {[string]: ClassEntry}

for _, classFolder in ReplicatedStorage.Handlers.ClassHandler.Classes:GetChildren() do
    local config: typeof(ClassConfig)? = nil
    
    local configModule = classFolder:FindFirstChild("ClassConfig")
    if configModule and configModule:IsA("ModuleScript") then
        local overrides = require(configModule)
        config = ConfigMerge.extend(ClassConfig, overrides)
    end

    list[classFolder.Name] = {
        folder = classFolder,
        config = config,
    }
end

local methods = {
    GetClass = function(self: ClassRegistry, classId: string): ClassEntry?
        return self:Get(classId)
    end,

    GetClasses = function(self: ClassRegistry): { ClassEntry }
        return self:Query():ToArray()
    end,
}

local ClassRegistry = Registry.Build("Classes", list, methods)
export type ClassRegistry = typeof(ClassRegistry)

return ClassRegistry
