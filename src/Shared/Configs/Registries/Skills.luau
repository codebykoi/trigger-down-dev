local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillConfig = require(ReplicatedStorage.Shared.Configs.Masters.SkillConfig)
local ConfigMerge = require(ReplicatedStorage.Shared.Utils.Config.ConfigMerge)
local Registry = require(ReplicatedStorage.Shared.Utils.Config.Registry)


export type SkillEntry = {
    folder: Folder,
    config: typeof(SkillConfig)?,
} & {id: string}

local list = {
    -- auto filled in the build
} :: {[string]: SkillEntry}

for _, classFolder in ReplicatedStorage.Handlers.ClassHandler.Classes:GetChildren() do
    if classFolder:FindFirstChild("Skills") == nil then
        continue
    end

    for _, skillFolder in classFolder.Skills:GetChildren() do
        if skillFolder:IsA("Folder") then
            local skillConfigModule = skillFolder:FindFirstChild("SkillConfig")
            local skillConfig: typeof(SkillConfig)? = nil
            if skillConfigModule and skillConfigModule:IsA("ModuleScript") then
                local overrides = require(skillConfigModule)
                skillConfig = ConfigMerge.extend(SkillConfig, overrides)
            end

            list[skillFolder.Name] = {
                folder = skillFolder,
                config = skillConfig,
            }
        end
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
                return e.folder.Parent.Name == classId
            end)
            :ToArray()
    end,
}

local SkillRegistry = Registry.Build("Skills", list, methods)
export type SkillRegistry = typeof(SkillRegistry)

return SkillRegistry
