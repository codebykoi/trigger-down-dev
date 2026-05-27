--[[
Crystal.luau Framework
Version 1.2.0

Created by koi_code <3
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LoggerUtil = require(ReplicatedStorage.Shared.Utils.Logger)
local Promise = require(ReplicatedStorage.Packages["typed-promise"])

local Logger = LoggerUtil.new({name = "Crystal"})

local Crystal = {}
Crystal.__index = Crystal

-- HandlerDefinition type is now defined above with proper typing

local HANDLERS = {}
local INSTANCES = {}
local TOPOLOGICAL_ORDER : any = {}
local MIDDLEWARE = {}

--[[ Private Methods ]]
local function buildDependencyGraph()
	local graph = {}
	local inDegree = {}
	
	-- Initialize graph and in-degree counts
	for name in pairs(HANDLERS) do
		graph[name] = {}
		inDegree[name] = 0
	end
	
	-- Build edges and calculate in-degrees
	for name, handler in pairs(HANDLERS) do
		local deps = handler.dependencies or {}
		for _, depName in ipairs(deps) do
			if not HANDLERS[depName] then
				error(`Missing dependency: '{depName}' required by handler '{name}'`)
			end
			table.insert(graph[depName], name)
			inDegree[name] += 1
		end
	end
	
	return graph, inDegree
end

local function getTableSize(table) : number
	local k = 0

	for i,v in table do
		k += 1		
	end

	return k
end

-- Helper function to insert into queue sorted by priority (highest first)
local function insertByPriority(queue: {string}, name: string)
	local priority = HANDLERS[name].priority or 0
	local inserted = false
	
	for i, queueName in ipairs(queue) do
		local queuePriority = HANDLERS[queueName].priority or 0
		if priority > queuePriority then
			table.insert(queue, i, name)
			inserted = true
			break
		end
	end
	
	if not inserted then
		table.insert(queue, name)
	end
end

local function topologicalSort()
	local graph, inDegree = buildDependencyGraph()
	local queue = {}
	local result = {}
	local count = 0
	
	-- Seed queue with handlers without dependencies (sorted by priority)
	for name, degree in pairs(inDegree) do
		if degree == 0 then
			insertByPriority(queue, name)
		end
	end
	
	-- Process the queue
	while #queue > 0 do
		local name = table.remove(queue, 1)
		table.insert(result, HANDLERS[name])
		count += 1
		
		-- Collect dependents that become ready
		local newReady = {}
		for _, dependent in ipairs(graph[name]) do
			inDegree[dependent] -= 1
			if inDegree[dependent] == 0 then
				table.insert(newReady, dependent)
			end
		end
		
		-- Insert newly ready handlers by priority
		for _, dependent in ipairs(newReady) do
			insertByPriority(queue, dependent)
		end
	end
	
	if count < getTableSize(HANDLERS) then
		error("Circular dependency detected in handlers")
	end
	
	return result
end

--[[ Public API ]]
--- Registers a new handler module
--- @param handlerDef HandlerDefinition Handler configuration table
function Crystal.Register(module: ModuleScript)

	local handlerDef = require(module)

	handlerDef.name = handlerDef.name or module.Name 

	if HANDLERS[handlerDef.name] then
		error(`Handler '{handlerDef.name}' already registered`)
	end

	if handlerDef.disabled then
		return
	end

	if handlerDef.studioOnly then
		if not RunService:IsStudio() then
			return
		end
	end

	if handlerDef.OnInit then
		assert(typeof(handlerDef.OnInit) == "function", "OnInit must be function")
	end
	if handlerDef.OnStart then
		assert(typeof(handlerDef.OnStart) == "function", "OnStart must be function")
	end

	-- Set default handler type
	if handlerDef.type == nil then
		handlerDef.type = if RunService:IsClient() then "Client" else "Server"
	end

	-- proxify methods with middleware support
	
	for methodName, func in handlerDef do
		if typeof(func) == "function" then
			-- Skip if already wrapped
			local isProxy = pcall(function()
				return debug.getmetatable(func) and debug.getmetatable(func).__isCrystalProxy
			end)
			
			if not isProxy then
				local originalMethod = func
				
				local proxy = newproxy(true)
				local proxyMeta = getmetatable(proxy)
				
				proxyMeta.__call = function(_, ...)
					local currentIndex = 0
					
					local function runNext(...)
						currentIndex += 1
						
						if currentIndex <= #MIDDLEWARE then
							return MIDDLEWARE[currentIndex](runNext, handlerDef.name, methodName, ...)
						else
							local results = table.pack(pcall(originalMethod, ...))
							if not results[1] then
								error(results[2])
							end
							return table.unpack(results, 2, results.n)
						end
					end
					
					return runNext(...)
				end
				
				proxyMeta.__index = {
					__isCrystalProxy = true,
					__original = originalMethod
				}
				
				handlerDef[methodName] = proxy
			end
		end
	end

	HANDLERS[handlerDef.name] = handlerDef
	Logger:Info(`Registered handler: {handlerDef.name} (Type: {handlerDef.type})`)
	
	-- Invalidate cached topological sort
	TOPOLOGICAL_ORDER = nil
end


--- Initializes all handlers in dependency order
--- Calls OnInit hooks after dependency resolution
local function initAll()
	-- Build dependency graph once
	if not TOPOLOGICAL_ORDER then
		TOPOLOGICAL_ORDER = topologicalSort()
	end

	Logger:Debug("Initializing handlers in topological order")
	
	for _, handler in TOPOLOGICAL_ORDER do
		if not INSTANCES[handler.name] then
			INSTANCES[handler.name] = handler
			
			if handler.OnInit then
				Logger:Debug(`Initializing {handler.name}`)
				local success, err = pcall(handler.OnInit, handler)
				if not success then
					Logger:Error(`Failed initializing {handler.name}: {err}`)
				end
			end
		end
	end
end

--- Starts all handlers after initialization
--- Calls OnStart hooks in dependency order
--- [Must call initAll() first]
local function startAll()
	if not TOPOLOGICAL_ORDER then
		error("Handlers not initialized. Call Crystal.InitAll() first")
	end

	Logger:Debug("Starting handlers in topological order")
	
	for _, handler in TOPOLOGICAL_ORDER do
		if handler.OnStart then
			Logger:Debug(`Starting {handler.name}`)
			local instance = INSTANCES[handler.name]

			-- its safe to async the OnStart methods.
			task.spawn(function()				
				local success, err = pcall(handler.OnStart, instance)
				if not success then
					Logger:Error(`Failed starting {handler.name}: {err}`)
				end
			end)
		end
	end
end

--- Registers a framework level middleware that intercepts ALL handler method calls
--- @param middleware function(next: function, handlerName: string, methodName: string, ...: any)
function Crystal.AddMiddleware(middleware: (next: (...any) -> (...any), handlerName: string, methodName: string, ...any) -> (...any))
	assert(typeof(middleware) == "function", "Middleware must be a function")
	table.insert(MIDDLEWARE, middleware)
end

Crystal.Run = Promise.promisify(function()
	initAll()
	startAll()
end)

return Crystal
