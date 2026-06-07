local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ServerScriptService = game:GetService("ServerScriptService")

local chrono = require(ReplicatedStorage.Packages.chrono)
local _Bus = require(ReplicatedStorage.Shared.Bus)
local Cmdr = require(ReplicatedStorage.Packages.cmdr)
local Crystal = require(ReplicatedStorage.Shared.Utils.Crystal.Crystal)

Cmdr:RegisterHooksIn(ServerScriptService.Cmdr.Hooks)
Cmdr:RegisterTypesIn(ServerScriptService.Cmdr.Types)
Cmdr:RegisterCommandsIn(ServerScriptService.Cmdr.Commands)

for i,v in ServerScriptService.Handlers:GetChildren() do
    Crystal.Register(v)
end

chrono.Start()
Crystal.Run()