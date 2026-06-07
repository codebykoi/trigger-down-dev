local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local janitor = require(ReplicatedStorage.Packages.janitor)
local ReactiveData = require(script.Parent.Parent.Parent.ReactiveData)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

local BaseEntity = {}
BaseEntity.__index = BaseEntity

local function getModelRootPart(model: Model): BasePart?
	local primaryPart = model.PrimaryPart
	if primaryPart and primaryPart:IsA("BasePart") and primaryPart:IsDescendantOf(model) then
		return primaryPart
	end

	local humanoidRootPart = model:FindFirstChild("HumanoidRootPart")
	if humanoidRootPart and humanoidRootPart:IsA("BasePart") then
		return humanoidRootPart
	end

	return nil
end

local function bindModelLifecycle(self: Entity, model: Model)
	local function onModelGone()
		if not self._destroyed then
			self:Destroy()
		end
	end

	self.Janitor:Add(model.Destroying:Connect(onModelGone), "Disconnect")

	self.Janitor:Add(model.AncestryChanged:Connect(function(_, parent)
		if self._destroyed then
			return
		end
		if parent == nil and not model:IsDescendantOf(game) then
			onModelGone()
		end
	end), "Disconnect")
end

local function bindRootPartLifecycle(self: Entity, model: Model)
	local function onRootLost()
		if self._destroyed then
			return
		end

		if getModelRootPart(model) ~= nil then
			return
		end

		self:Destroy()

		if model.Parent then
			model:Destroy()
		end
	end

	self.Janitor:Add(model.DescendantRemoving:Connect(function(descendant)
		if not descendant:IsA("BasePart") then
			return
		end

		if descendant.Name == "HumanoidRootPart" or descendant == model.PrimaryPart then
			task.defer(onRootLost)
		end
	end), "Disconnect")

	self.Janitor:Add(model:GetPropertyChangedSignal("PrimaryPart"):Connect(onRootLost), "Disconnect")
end

function BaseEntity.new(
	model: Model,
	entityHandler: any,
	entityId: string,
	entityConfig: { [string]: any }?
): Entity
	local self = setmetatable({}, BaseEntity)

	local config = entityConfig or {}

	self.Id = entityId
	self.Config = config
	self._entityHandler = entityHandler
	self._destroyed = false

	self.Data = ReactiveData.wrap({
		Health = config.Health or 100,
		CombatState = "Idle",
	}, function(path, value)
		self:_flagDataUpdate(path, value)
	end)

	self.LocalEvents = {
		OnDestroy = (Signal() :: any) :: Signal.Signal<>,
	}

	self.GlobalEvents = {
		OnDamage = (Signal() :: any) :: Signal.Signal<number>,
		OnHeal = (Signal() :: any) :: Signal.Signal<number>,
		OnDeath = (Signal() :: any) :: Signal.Signal<>,
		OnCombatStateChanged = (Signal() :: any) :: Signal.Signal<string?, string>,
	}

	self.Model = model
	model:AddTag("Entity")

	self.Janitor = janitor.new()
	if self.Model ~= nil then
		bindModelLifecycle(self, model)
		bindRootPartLifecycle(self, model)
	end

	self.UID = HttpService:GenerateGUID(false)
	self._pendingUpdates = {}
	self._lastUpdateFlush = 0

	self:_setupEventForwarding()

	return self
end

function BaseEntity.Init(self: Entity)
	if self._destroyed or self.Model == nil or not self.Model:IsDescendantOf(game) then
		return
	end

	self.Model:SetAttribute("EntityId", self.Id)

	local collisionGroup = self.Config.CollisionGroup or "Entity"
	for _, descendant in self.Model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = collisionGroup
		end
	end
end

function BaseEntity._setupEventForwarding(self: Entity)
	if not self._entityHandler then
		return
	end

	local originalGlobalEvents = {}
	for eventName, originalEvent in self.GlobalEvents do
		originalGlobalEvents[eventName] = originalEvent
	end

	for eventName, originalEvent in originalGlobalEvents do
		local wrappedEvent = {
			Connect = function(_, callback)
				return originalEvent:Connect(callback)
			end,
			Fire = function(_, ...)
				self._entityHandler:_forwardEntityEvent(self.UID, eventName, { ... })
				return originalEvent:Fire(...)
			end,
			Wait = originalEvent.Wait,
			Destroy = originalEvent.Destroy,
		}

		self.GlobalEvents[eventName] = wrappedEvent
	end
end

function BaseEntity._flagDataUpdate(self: Entity, path: { string }, value: any)
	local existingIndex = nil
	for i, update in self._pendingUpdates do
		if #update.path == #path then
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

	local valueToStore = value
	if type(value) == "table" then
		valueToStore = table.clone(value)
	end

	if existingIndex then
		self._pendingUpdates[existingIndex] = {
			path = path,
			value = valueToStore,
			timestamp = os.clock(),
		}
	else
		table.insert(self._pendingUpdates, {
			path = path,
			value = valueToStore,
			timestamp = os.clock(),
		})
	end

	if self._entityHandler then
		self._entityHandler:_queueEntityUpdates(self)
	end
end

function BaseEntity._flushUpdates(self: Entity): { any }
	if #self._pendingUpdates == 0 then
		return {}
	end

	local updates = table.clone(self._pendingUpdates)
	self._pendingUpdates = {}
	self._lastUpdateFlush = os.clock()

	return updates
end

function BaseEntity._applyDamage(self: Entity, damage: number)
	if self.Data.Health <= 0 then
		return
	end

	self.Data.Health -= damage

	if self.Data.Health <= 0 then
		self.GlobalEvents.OnDeath:Fire()
	end

	self.GlobalEvents.OnDamage:Fire(damage)
end

function BaseEntity.TakeDamage(self: Entity, damage: number)
	self:_applyDamage(damage)
end

function BaseEntity.Destroy(self: Entity)
	if self._destroyed then
		return
	end
	self._destroyed = true

	self.Janitor:Destroy()
	self.Model = nil :: any
	self.LocalEvents.OnDestroy:Fire()
end

export type Entity = typeof(BaseEntity.new(nil :: any, nil :: any, ""))

return BaseEntity :: Entity
