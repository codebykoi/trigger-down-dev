--[[
    ⚠️ WARNING: PROXIED DATA TABLES ⚠️
    
    This DataHandler uses a metatable proxy pattern to automatically track changes
    and sync data to clients. This has some important quirks you MUST be aware of:
    
    ❌ DO NOT USE:
    - table.insert(proxyTable, value)  -- Bypasses metatable, NO sync triggered!
    - table.remove(proxyTable, index)  -- Bypasses metatable, NO sync triggered!
    - table.clone(proxyTable)          -- Clones proxy itself, NOT the actual data!
    
    ✅ INSTEAD USE:
    - Direct assignment: data.Cloud.Inventory.Items[key] = value
    - For insert: data.Cloud.Inventory.Items[#data.Cloud.Inventory.Items + 1] = value
    - For remove: data.Cloud.Inventory.Items[key] = nil
    - For clone: Use DataHandler:GetOriginalTable with Shared.Configs.Data.Kinds (e.g. K.Cloud), then table.clone
    
    The proxy intercepts __newindex and __index to track changes, but Lua's built-in
    table functions bypass these metamethods and operate on the proxy table directly,
    which is EMPTY - the actual data is stored in the __originalTable metatable field.
    
    NOTE: Luau is based on Lua 5.1, which lacks the metamethods needed to make
    table.insert/table.remove work with proxies. Lua 5.2+ resolves this, but Roblox
    cannot simply update the language as it would introduce breaking changes.
    Luau does implement __len and __iter (replacing __pairs/__ipairs), but these
    don't help with table.insert/table.remove which use raw access internally.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local DataConfig = ReplicatedStorage.Handlers.DataHandlerClient.Config

local Bus = require(ReplicatedStorage.Shared.Bus)
local K = require(DataConfig.Kinds)
local ProfileStore = require(ServerStorage.ServerPackages.profilestore)
local LoggerUtil = require(ReplicatedStorage.Shared.Libs.Logger)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

local IS_STUDIO = RunService:IsStudio()

type DataPath = {string | number}
type DataKind = "Cloud" | "Session"
type SubscribeChannel = DataKind | "Any"

export type PendingUpdate = {
    dataType: DataKind,
    path: DataPath,
    value: any,
    timestamp: number,
}

export type PlayerUpdates = {
    updates: {PendingUpdate},
    lastFlush: number,
}

local DataHandler = {
    remotes = {};
    dependencies = {};
    priority = math.huge;
    
    StoreName = "dev_0";
    StudioSavingEnabled = true;

    ForceMockData = false;
}

-- Signals will be stored per player in self.Data[player]

local Logger = LoggerUtil.new({name = "DataHandler"}) :: any

local cloudDataTemplate = require(DataConfig.CloudData)
local sessionDataTemplate = require(DataConfig.SessionData)

export type PlayerSignals = {
    CloudDataUpdated: Signal.Signal<typeof(cloudDataTemplate)>,
    SessionDataUpdated: Signal.Signal<typeof(sessionDataTemplate)>,
    DataUpdated: Signal.Signal<PlayerData>,
    SpecificPathUpdated: Signal.Signal<DataPath, any, DataKind>,
}

export type PlayerData = {
    Cloud: typeof(cloudDataTemplate), -- Will be typed as proxy
    Session: typeof(sessionDataTemplate), -- Will be typed as proxy
} & PlayerSignals

local PlayerStore = ProfileStore.New(DataHandler.StoreName, cloudDataTemplate)

if (IS_STUDIO and not DataHandler.StudioSavingEnabled) or DataHandler.ForceMockData then
    PlayerStore = PlayerStore.Mock
end

local Profiles: {[Player]: typeof(PlayerStore:StartSessionAsync())} = {}

-- Data synchronization system
local PENDING_UPDATES: {[Player]: PlayerUpdates} = {} -- [player] = {updates = {}, lastFlush = time()}
local UPDATE_THROTTLE: number = 1/30 -- 30 FPS by default
local UPDATE_QUEUE: {[Player]: boolean} = {} -- Queue for frame-based processing

-- Remote events for data synchronization
local DataUpdateRemote: any

local initialSent: {[Player]: {Session: boolean, Cloud: boolean}} = {}

-- Reactive table system to detect changes automatically
local function getValueByPath(tbl: any, path: DataPath): any
    local current = tbl
    for i = 1, #path do
        local key = path[i]
        if type(current) == "table" and current[key] ~= nil then
            current = current[key]
        else
            return nil
        end
    end
    return current
end

-- Helper function to set value by path in nested table
local function setValueByPath(tbl: any, path: DataPath, value: any)
    local current = tbl
    for i = 1, #path - 1 do
        local key = path[i]
        if current[key] == nil then
            current[key] = {}
        elseif type(current[key]) ~= "table" then
            error("Cannot create path: intermediate value is not a table")
        end
        current = current[key]
    end
    current[path[#path]] = value
end

-- Flag data for synchronization

--[[

    We basically flag the variables that got changed, and then send at the fixed framerate
    If like 2-5 got changed in a frame, it sends in a bunch to client

]]

local function flagDataForSync(player: Player, dataType: DataKind, path: DataPath, value: any)
    if not PENDING_UPDATES[player] then
        PENDING_UPDATES[player] = {
            updates = {},
            lastFlush = 0
        }
    end
    
    local playerUpdates = PENDING_UPDATES[player]
    
    -- Deep clone tables to prevent reference issues
    local valueToStore = value
    if type(value) == "table" then
        valueToStore = table.clone(value)
    end
    
    -- Check if we already have an update for this path and replace it
    local existingIndex = nil
    for i, update in playerUpdates.updates do
        if update.dataType == dataType and #update.path == #path then
            local match = true
            for j = 1, #path do
                if update.path[j] ~= path[j] then
                    match = false
                    break
                end
            end
            if match then
                existingIndex = i
                break
            end
        end
    end
    
    if existingIndex then
        -- Replace existing update
        playerUpdates.updates[existingIndex] = {
            dataType = dataType,
            path = path,
            value = valueToStore,
            timestamp = os.clock()
        }
    else
        -- Add new update
        table.insert(playerUpdates.updates, {
            dataType = dataType,
            path = path,
            value = valueToStore,
            timestamp = os.clock()
        })
    end
    
    -- Add to frame processing queue if not already there
    if not UPDATE_QUEUE[player] then
        UPDATE_QUEUE[player] = true
    end
end

local function tableEquals(a: any, b: any): boolean
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    
    local visited = {}
    for k, v in a do
        if not tableEquals(v, b[k]) then return false end
        visited[k] = true
    end
    for k, v in b do
        if not visited[k] then return false end
    end
    return true
end

-- Process and send flagged updates for a player
local function flushPlayerUpdates(player: Player)
    local playerUpdates = PENDING_UPDATES[player]
    if not playerUpdates or #playerUpdates.updates == 0 then
        UPDATE_QUEUE[player] = nil
        return
    end
    
    local currentTime = os.clock()
    
    -- Throttle check
    if currentTime - playerUpdates.lastFlush < UPDATE_THROTTLE then
        return -- Skip this flush due to throttle
    end
    
    -- Group updates by data type
    local cloudUpdates = {}
    local sessionUpdates = {}
    
    for _, update in playerUpdates.updates do
        if update.dataType == K.Cloud then
            table.insert(cloudUpdates, {
                path = update.path,
                value = update.value
            })
        else
            table.insert(sessionUpdates, {
                path = update.path,
                value = update.value
            })
        end
    end
    
    -- Send updates to client

    --[[
    
        I sepperate data by Session and Cloud
        Cloud - its our DataStore, ProfileStore is the one who responsible for it.
        Session - its per play-session, stays when only player on the server, no saves, nothing

    ]]
        
    local updatePacket = {
        Cloud = cloudUpdates,
        Session = sessionUpdates
    }
    
    -- Only send if there are actual updates
    if #cloudUpdates > 0 or #sessionUpdates > 0 then
        DataUpdateRemote:FireClient(player, updatePacket)
        -- Logger:Debug(`Sent {#cloudUpdates} cloud and {#sessionUpdates} session updates to {player.Name}`)
    end
    
    -- Clear processed updates
    playerUpdates.updates = {}
    playerUpdates.lastFlush = currentTime
    UPDATE_QUEUE[player] = nil
end

-- Frame-based update processor
local function processUpdateQueue()
    for player in UPDATE_QUEUE do
        if player and player.Parent == Players then
            flushPlayerUpdates(player)
        else
            -- Clean up disconnected players
            UPDATE_QUEUE[player] = nil
            PENDING_UPDATES[player] = nil
        end
    end
end

function DataHandler.OnInit(self: DataHandler)
    -- Create remote event for data updates
    DataUpdateRemote = Bus.Data.Update

    self.Data = {} :: {Player : PlayerData}
    
    --[[

        Okay, basically, Its a "wrapper" for the ProfileStore.Data table
        I put it in the metatable, and then that metatable tracks all the changes
        Including the nested tables

    ]]

    local function createProxy(t: any, player: Player, dataType: DataKind, basePath: DataPath, handler: any): any
        basePath = basePath or {}

        local proxy = {}
        local metatable = {}

        -- Store the original table and tracking information
        metatable.__originalTable = t
        metatable.__player = player
        metatable.__dataType = dataType
        metatable.__basePath = basePath
        metatable.__nestedProxies = {} -- Cache for nested table proxies
        metatable.__handler = handler -- Reference to DataHandler for signal firing

        metatable.__index = function(_, key)
            local value = t[key]

            -- If it's a table and not already proxied, create a proxy for it
            if type(value) == "table" and not getmetatable(value) then
                if not metatable.__nestedProxies[key] then
                    local newPath = {unpack(basePath)}
                    table.insert(newPath, key)
                    metatable.__nestedProxies[key] = createProxy(value, player, dataType, newPath, handler)
                end
                return metatable.__nestedProxies[key]
            end

            return value
        end

        metatable.__newindex = function(_, key, value)
            local oldValue = t[key]
            t[key] = value

            -- Build the full path for this change
            local fullPath = {unpack(basePath)}
            table.insert(fullPath, key)

            -- If setting to a table, create a proxy for it
            if type(value) == "table" and not getmetatable(value) then
                local newPath = {unpack(basePath)}
                table.insert(newPath, key)
                metatable.__nestedProxies[key] = createProxy(value, player, dataType, newPath, handler)
            else
                -- Clear cached proxy if we're overwriting a table with non-table
                metatable.__nestedProxies[key] = nil
            end

            -- Flag the change for synchronization
            flagDataForSync(player, dataType, fullPath, value)

            -- Fire server-side signals for data changes
            local playerData = handler.Data[player]
            if playerData then
                -- Fire specific path update
                playerData.SpecificPathUpdated:Fire(fullPath, value, dataType)

                -- Fire data type specific signal
                if dataType == K.Cloud then
                    playerData.CloudDataUpdated:Fire(playerData.Cloud)
                elseif dataType == K.Session then
                    playerData.SessionDataUpdated:Fire(playerData.Session)
                end

                -- Fire general data updated signal
                playerData.DataUpdated:Fire(playerData)
            end
        
        end

        metatable.__len = function()
            local count = 0
            for _ in metatable.__originalTable do
                count = count + 1
            end
            return count
        end

        metatable.__iter = function()
            return metatable.__originalTable
        end

        return setmetatable(proxy, metatable)
    end

    local function PlayerAdded(player: Player)
        initialSent[player] = {
            Session = false;
            Cloud = false;
        }

        -- Start a profile session for this player's data:
        local profile = PlayerStore:StartSessionAsync(`{player.UserId}`, {
            Cancel = function()
                return player.Parent ~= Players
            end,
        })

        if profile ~= nil then
            profile:AddUserId(player.UserId)
            profile:Reconcile()
            
            -- Initialize session data
            profile.SessionData = table.clone(sessionDataTemplate)
            
            -- Create proxies for both cloud and session data and signals
            self.Data[player] = {
                Cloud = createProxy(profile.Data, player, K.Cloud, {}, self),
                Session = createProxy(profile.SessionData, player, K.Session, {}, self),
                CloudDataUpdated = Signal() :: Signal.Signal<typeof(cloudDataTemplate)>,
                SessionDataUpdated = Signal() :: Signal.Signal<typeof(sessionDataTemplate)>,
                DataUpdated = Signal() :: Signal.Signal<PlayerData>,
                SpecificPathUpdated = Signal() :: Signal.Signal<DataPath, any, DataKind>,
            }
            
            profile.OnSessionEnd:Connect(function()
                Profiles[player] = nil
                PENDING_UPDATES[player] = nil
                UPDATE_QUEUE[player] = nil
                self.Data[player] = nil
                player:Kick(`Profile session end - Please rejoin`)
            end)

            if player.Parent == Players then
                Profiles[player] = profile
                Logger:Info(`Profile loaded for {player.DisplayName}!`)
                
                -- Send initial data snapshot
                task.defer(function()
                    -- Use the original tables (not proxies) for initial send
                    local originalData = getmetatable(self.Data[player].Cloud).__originalTable
                    local originalSessionData = getmetatable(self.Data[player].Session).__originalTable
                    
                    DataUpdateRemote:FireClient(player, {
                        Cloud = {{path = {}, value = originalData}},
                        Session = {{path = {}, value = originalSessionData}}
                    })
                end)
            else
                profile:EndSession()
            end
        else
            Logger:Warn(`Profile load fail for {player.DisplayName}`)
            player:Kick(`Profile load fail - Please rejoin`)
        end
    end

    -- In case Players have joined the server earlier than this script ran:
    for _, player in Players:GetPlayers() do
        task.spawn(PlayerAdded, player)
    end

    Players.PlayerAdded:Connect(PlayerAdded)

    Players.PlayerRemoving:Connect(function(player)
        local profile = Profiles[player]
        if profile ~= nil then
            profile:EndSession()
        end
        PENDING_UPDATES[player] = nil
        UPDATE_QUEUE[player] = nil
        initialSent[player] = nil
        self.Data[player] = nil
    end)

    local getCloud = Bus.Data.GetCloud
    local getSession = Bus.Data.GetSession

    getSession.OnServerInvoke = function(plr)
        local profile = self:GetData(plr)
        if profile then
            -- Mark as sent for tracking purposes
            initialSent[plr].Session = true
            return getmetatable(profile.Session).__originalTable
        end
        return nil
    end

    getCloud.OnServerInvoke = function(plr)
        local profile = self:GetData(plr)
        if profile then
            -- Mark as sent for tracking purposes
            initialSent[plr].Cloud = true
            return getmetatable(profile.Cloud).__originalTable
        end
        return nil
    end
    
    -- Start the frame-based update processor
    RunService.Heartbeat:Connect(processUpdateQueue)
end

function DataHandler.OnStart(self: DataHandler)
    -- Additional startup logic if needed
end

--- Returns the live proxy + signals for `player`, or nil if the profile never attached.
--- May yield up to ~2s the first time while the ProfileStore session starts; use only when the player is expected to be in-game and loading.
function DataHandler.GetData(self: DataHandler, player: Player): PlayerData?
    if Profiles[player] == nil then
        local waitCount = 0
        local maxWaitCount = 20
        
        repeat
            task.wait(1/10)
            waitCount += 1
        until Profiles[player] ~= nil or waitCount >= maxWaitCount

        if Profiles[player] == nil then
            Logger:Warn(`Error getting data from {player}`)
            return nil
        end
    end

    return self.Data[player]
end

--- Apply many `path` writes at once on the **backing** table (not the proxy) and batch-replicate. Fires :SpecificPathUpdated for each path, then the aggregate store signals.
function DataHandler.BulkUpdate(
    self: DataHandler,
    player: Player,
    dataType: DataKind,
    updates: {{ path: DataPath, value: any }}
): boolean
    local profile = self:GetData(player)
    if not profile then
        return false
    end
    if dataType ~= K.Cloud and dataType ~= K.Session then
        return false
    end

    local targetTable = if dataType == K.Cloud
        then getmetatable(profile.Cloud).__originalTable
        else getmetatable(profile.Session).__originalTable

    local updateLen = 0
    for _, entry in updates do
        updateLen += 1
        setValueByPath(targetTable, entry.path, entry.value)
        flagDataForSync(player, dataType, entry.path, entry.value)
        profile.SpecificPathUpdated:Fire(entry.path, entry.value, dataType)
    end

    if updateLen > 0 then
        if dataType == K.Cloud then
            profile.CloudDataUpdated:Fire(profile.Cloud)
        else
            profile.SessionDataUpdated:Fire(profile.Session)
        end
        profile.DataUpdated:Fire(profile)
    end

    return true
end

--- Raw data table behind the proxy (e.g. pass this to `table.clone`, not the proxy).
function DataHandler.GetOriginalTable(self: DataHandler, player: Player, dataType: DataKind): any
    local profile = self:GetData(player)
    if not profile then
        return nil
    end

    if dataType == K.Cloud then
        return getmetatable(profile.Cloud).__originalTable
    else
        return getmetatable(profile.Session).__originalTable
    end
end

function DataHandler.WipeData(self: DataHandler, player: Player)
    local profile_key = `{player.UserId}`
    Profiles[player]:EndSession()
    PlayerStore:RemoveAsync(profile_key)
    PENDING_UPDATES[player] = nil
    UPDATE_QUEUE[player] = nil
    self.Data[player] = nil
end

-- Configuration methods
function DataHandler:SetUpdateThrottle(throttle: number): ()
    UPDATE_THROTTLE = throttle
    Logger:Info(`Update throttle set to {throttle} seconds`)
end

function DataHandler.ForceSync(self: DataHandler, player: Player?): ()
    if player then
        flushPlayerUpdates(player)
    else
        -- Sync all players
        for playerKey in UPDATE_QUEUE do
            if playerKey and playerKey.Parent == Players then
                flushPlayerUpdates(playerKey)
            end
        end
    end
end

-- Get synchronization stats (for debugging/monitoring)
function DataHandler.GetSyncStats(self: DataHandler)
    local stats = {
        totalPlayers = 0,
        playersWithUpdates = 0,
        totalPendingUpdates = 0
    }

    for player, data in PENDING_UPDATES do
        if player and player.Parent == Players then
            stats.totalPlayers += 1
            if #data.updates > 0 then
                stats.playersWithUpdates += 1
                stats.totalPendingUpdates += #data.updates
            end
        end
    end

    return stats
end

-- Subscription methods (mirroring client API)

function DataHandler.SubscribeToDataType(
    self: DataHandler,
    player: Player,
    channel: DataKind,
    callback: (any) -> ()
): Signal.Connection<typeof(cloudDataTemplate)>? | Signal.Connection<typeof(sessionDataTemplate)>?
    local playerData = self:GetData(player)
    if not playerData then
        return nil
    end

    if channel == K.Cloud then
        return playerData.CloudDataUpdated:Connect(callback)
    elseif channel == K.Session then
        return playerData.SessionDataUpdated:Connect(callback)
    else
        error(`Data type must be '{K.Cloud}' or '{K.Session}'`)
    end
end

function DataHandler.SubscribeToAll(
    self: DataHandler,
    player: Player,
    callback: (PlayerData) -> ()
): Signal.Connection<PlayerData>?
    local playerData = self:GetData(player)
    if not playerData then
        return nil
    end

    return playerData.DataUpdated:Connect(callback)
end

--- @param dataType `K.Any` (default), `K.Cloud`, or `K.Session` — which store to match.
function DataHandler.SubscribeToPath(
    self: DataHandler,
    player: Player,
    path: DataPath,
    callback: (any, DataKind) -> (),
    dataType: SubscribeChannel?,
    matchPrefix: boolean?
): Signal.Connection<DataPath, any, DataKind>?
    local channel: SubscribeChannel = dataType or K.Any
    matchPrefix = matchPrefix or false

    local playerData = self:GetData(player)
    if not playerData then
        return nil
    end

    return playerData.SpecificPathUpdated:Connect(function(updatedPath, value, updatedDataType)
        if channel ~= K.Any and channel ~= updatedDataType then
            return
        end
        
        if matchPrefix then
            -- Prefix matching: check if updatedPath starts with path
            if #updatedPath < #path then
                return
            end

            local match = true
            for i = 1, #path do
                if path[i] ~= updatedPath[i] then
                    match = false
                    break
                end
            end

            if match then
                callback(value, updatedDataType)
            end
        else
            -- Exact matching: paths must have same length
            if #path ~= #updatedPath then
                return
            end

            local match = true
            for i = 1, #path do
                if path[i] ~= updatedPath[i] then
                    match = false
                    break
                end
            end

            if match then
                callback(value, updatedDataType)
            end
        end
    end)
end

export type DataHandler = typeof(DataHandler)
return DataHandler :: DataHandler
