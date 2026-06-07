local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BaseEntityClient = require(ReplicatedStorage.Handlers.EntityHandlerClient.Entities.base_entity.Client)
local DebugFlags = require(ReplicatedStorage.Shared.Utils.Debug.DebugFlags)
local HitboxOverlap = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxOverlap)
local HitboxPartPool = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxPartPool)
local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)
local HitboxWindow = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxWindow)
local HurtboxHandler = require(ReplicatedStorage.Handlers.HurtboxHandlerClient)

local HitboxHandler = {
	dependencies = { "HurtboxHandlerClient" },

	_activeWindows = {} :: { HitboxWindow.HitboxWindow },
}

export type Hitbox = {
	Size: Vector3,
	CFrame: CFrame,
	Part: Part,
}

type Entity = BaseEntityClient.Entity
type HitboxSpec = HitboxTypes.HitboxSpec
type HitResult = HitboxTypes.HitResult

local windowContext: HitboxWindow.HitboxWindowContext = {
	SyncPositions = function()
		HurtboxHandler:SyncPositions()
	end,
	HurtboxParts = HurtboxHandler.HurtboxesParts,
	GetEntityFromPart = function(part: Part)
		return HurtboxHandler:GetEntityFromPart(part)
	end,
	QueryOverlap = HitboxOverlap.query,
	EnableOverlap = true,
	DefaultDebugVisual = true,
	IsDebugVisualEnabled = function()
		return DebugFlags.IsEnabled("hitboxes")
	end,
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

function HitboxHandler.Spawn(
	self: HitboxHandler,
	spec: HitboxSpec,
	attackStart: number,
	onHit: ((HitResult) -> ())?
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

function HitboxHandler.Hitbox(_self: HitboxHandler, cframe: CFrame, size: Vector3): { Entity }
	return {}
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
