local ReplicatedStorage = game:GetService("ReplicatedStorage")

local chrono = require(ReplicatedStorage.Packages.chrono)
local Bus = require(ReplicatedStorage.Shared.Bus)
local Crystal = require(ReplicatedStorage.Shared.Utils.Crystal.Crystal)

for i,v in ReplicatedStorage.Handlers:GetChildren() do
    Crystal.Register(v)
end

chrono.Start() 
Crystal.Run()