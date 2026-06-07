local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Bus = require(ReplicatedStorage.Shared.Bus)
local Classes = require(ReplicatedStorage.Shared.Configs.Registries.Classes)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

local ClassHandlerClient = {
    dependencies = {},
    Events = {
        ClassLoaded = Signal() :: Signal.Signal<string>,
        ClassRemoved = Signal() :: Signal.Signal<nil>,
    }
}

function ClassHandlerClient.OnInit(self: ClassHandlerClient)
    self.CurrentClass = nil
end

function ClassHandlerClient.OnStart(self: ClassHandlerClient)
    Bus.Class.Loaded.OnClientEvent:Connect(function(classId: string)
        self:LoadClass(classId)
    end)

    Bus.Class.Removed.OnClientEvent:Connect(function()
        self:RemoveClass()
    end)

    Bus.Skill.InstanceAdded.OnClientEvent:Connect(function(instanceId: number, skillId: string)
        if self.CurrentClass == nil then
            return
        end

        self.CurrentClass:AddSkill(skillId, instanceId)
    end)

    Bus.Skill.InstanceRemoved.OnClientEvent:Connect(function(instanceId: number)
        if self.CurrentClass == nil then
            return
        end

        self.CurrentClass:RemoveSkillInstance(instanceId)
    end)
end

function ClassHandlerClient.RequestClassChange(self: ClassHandlerClient, classId: string?)
    Bus.Class.RequestChange:Fire(classId)
end

function ClassHandlerClient.LoadClass(self: ClassHandlerClient, classId: string)
    self:RemoveClass()

    local classEntry = Classes:GetClass(classId)
    if classEntry == nil then
        warn(`Class {classId} not found`)
        return
    end

    local clientModule = Classes:GetClientModule(classId)
    if clientModule == nil then
        warn(`Class {classId} client module not found`)
        return
    end

    local classInstance = require(clientModule)
    
    local instance = classInstance.new(classEntry.config)
    self.CurrentClass = instance
    
    instance:OnInit()

    self.Events.ClassLoaded:Fire(classId)

    print(`Class {classId} loaded`)
end

function ClassHandlerClient.RemoveClass(self: ClassHandlerClient)
    if self.CurrentClass then
        self.CurrentClass:Destroy()
        self.CurrentClass = nil
    end

    self.Events.ClassRemoved:Fire()
end

export type ClassHandlerClient = typeof(ClassHandlerClient)
return ClassHandlerClient :: ClassHandlerClient
