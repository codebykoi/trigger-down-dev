local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Bus = require(ReplicatedStorage.Shared.Bus)
local Classes = require(ReplicatedStorage.Shared.Configs.Registries.Classes)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

local ClassHandlerServer = {
    dependencies = {},
    Events = {
        ClassLoaded = Signal() :: Signal.Signal<Player, string>,
        ClassRemoved = Signal() :: Signal.Signal<Player, nil>,
    }
}

function ClassHandlerServer.OnInit(self: ClassHandlerServer)
    self.Classes = {}
end

function ClassHandlerServer.RouteSkillInvoke(
    self: ClassHandlerServer,
    player: Player,
    skillId: string,
    instanceId: number,
    action: string,
    payload: any
)
    local classInstance = self.Classes[player]
    if classInstance == nil then
        return
    end

    local skillInstance = classInstance:GetSkillInstance(instanceId)
    if skillInstance == nil then
        return
    end

    if skillInstance.SkillId ~= skillId then
        return
    end

    local onClientRequest = skillInstance.OnClientRequest
    if onClientRequest then
        onClientRequest(skillInstance, action, payload)
    end
end

function ClassHandlerServer.OnStart(self: ClassHandlerServer)
    Bus.Skill.Invoke.OnServerEvent:Connect(function(player: Player, skillId: string, instanceId: number, action: string, payload: any)
        self:RouteSkillInvoke(player, skillId, instanceId, action, payload)
    end)

    Bus.Class.RequestChange.OnServerEvent:Connect(function(player: Player, classId: string?)
        if not classId then
            self:RemoveClass(player)
            return
        end

        self:LoadClass(player, classId)
    end)

    Players.PlayerAdded:Connect(function(plr: Player)
        plr.CharacterAdded:Connect(function()
            self:LoadClass(plr, "warrior")
        end)
    end)

    Players.PlayerRemoving:Connect(function(plr: Player)
        self:RemoveClass(plr)
    end)
end

function ClassHandlerServer.LoadClass(self: ClassHandlerServer, player: Player, classId: string)
    local classEntry = Classes:GetClass(classId)
    if classEntry == nil then
        warn(`Class {classId} not found`)
        return
    end

    self:RemoveClass(player)

    local serverModule = Classes:GetServerModule(classId)
    if serverModule == nil then
        warn(`Class {classId} server module not found`)
        return
    end

    local classInstance = require(serverModule)
    local config = classEntry.config
    if config == nil then
        warn(`Class {classId} config not found`)
        return
    end

    self.Classes[player] = classInstance.new(player, config)
    self.Classes[player]:OnInit()
    player.Character.Humanoid.WalkSpeed = config.WalkSpeed
    
    self.Events.ClassLoaded:Fire(player, classId)
    Bus.Class.Loaded:FireClient(player, classId)

    print(`Class {classId} loaded for player {player.Name}`)
    
    return self.Classes[player]
end

function ClassHandlerServer.RemoveClass(self: ClassHandlerServer, player: Player)
    if not self.Classes[player] then
        warn(`Class not found for player {player.Name}`)
        return
    end

    self.Classes[player]:Destroy()
    self.Classes[player] = nil

    self.Events.ClassRemoved:Fire(player)
    Bus.Class.Removed:FireClient(player)
end

export type ClassHandlerServer = typeof(ClassHandlerServer)
return ClassHandlerServer :: ClassHandlerServer
