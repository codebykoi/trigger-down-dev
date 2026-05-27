local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ReplicatedStorage.Handlers.EntityHandler.Entities.base_entity.Server)
local HitboxOverlap = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxOverlap)
local HitboxPartPool = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxPartPool)
local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)
local HitboxWindow = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxWindow)
local HurtboxHandler = require(ServerScriptService.Handlers.HurtboxHandler)

local HitboxHandler = {
	dependencies = { "HurtboxHandler" },

	_activeWindows = {} :: { HitboxWindow.HitboxWindow },
}

export type Hitbox = {
	Size: Vector3,
	CFrame: CFrame,
	Part: Part,
}

type Entity = BaseEntityServer.Entity
type HitboxSpec = HitboxTypes.HitboxSpec
type HitboxQuerySpec = HitboxTypes.HitboxQuerySpec
type HitResult = HitboxTypes.HitResult
type HitboxInstance = HitboxTypes.HitboxInstance

local windowContext: HitboxWindow.HitboxWindowContext = {
	SyncPositions = function()
		HurtboxHandler:SyncPositions()
	end,
	HurtboxParts = HurtboxHandler.HurtboxesParts,
	GetEntityFromPart = function(part: Part)
		return HurtboxHandler:GetEntityFromPart(part)
	end,
	EnableOverlap = true,
	DefaultDebugVisual = RunService:IsStudio(),
}

local function removeWindow(self: HitboxHandler, window: HitboxWindow.HitboxWindow)
	local index = table.find(self._activeWindows, window)
	if index then
		table.remove(self._activeWindows, index)
	end
end

local function trackWindow(self: HitboxHandler, window: HitboxWindow.HitboxWindow)
	table.insert(self._activeWindows, window)
	window.OnEnded:Connect(function()
		removeWindow(self, window)
	end)
end

function HitboxHandler.Query(_self: HitboxHandler, querySpec: HitboxQuerySpec): { HitResult }
	local shape = querySpec.Shape or "Box"
	local debugPart: Part? = nil

	if RunService:IsStudio() then
		debugPart = HitboxPartPool.Acquire(querySpec.CFrame, querySpec.Size)
	end

	HurtboxHandler:SyncPositions()

	local results = HitboxOverlap.query(
		querySpec.CFrame,
		querySpec.Size,
		shape,
		HurtboxHandler.HurtboxesParts,
		function(part)
			return HurtboxHandler:GetEntityFromPart(part)
		end,
		{ Exclude = querySpec.Exclude }
	)

	if debugPart then
		for _, result in results do
			HitboxPartPool.MarkHit(debugPart)
			break
		end
		HitboxPartPool.Release(debugPart)
	end

	return results
end

function HitboxHandler.Spawn(
	self: HitboxHandler,
	spec: HitboxSpec,
	attackStart: number,
	onHit: (HitResult) -> ()
): HitboxWindow.HitboxWindow
	local window = HitboxWindow.new(spec, attackStart, windowContext, onHit)
	trackWindow(self, window)
	return window
end

function HitboxHandler.Cancel(_self: HitboxHandler, instance: HitboxWindow.HitboxWindow)
	instance:Cancel()
end

function HitboxHandler.CancelAllForOwner(self: HitboxHandler, owner: Entity)
	for index = #self._activeWindows, 1, -1 do
		local window = self._activeWindows[index]
		if window.Spec.Owner == owner then
			window:Cancel()
		end
	end
end

function HitboxHandler.Update(self: HitboxHandler, _dt: number)
	for index = #self._activeWindows, 1, -1 do
		self._activeWindows[index]:Step()
	end
end

function HitboxHandler.OnInit(self: HitboxHandler)
	HitboxPartPool.Init()
	RunService.Heartbeat:Connect(function(dt)
		self:Update(dt)
	end)
end

function HitboxHandler.OnStart(_self: HitboxHandler) end

export type HitboxHandler = typeof(HitboxHandler)
return HitboxHandler :: HitboxHandler
