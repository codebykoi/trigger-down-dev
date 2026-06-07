local ReplicatedStorage = game:GetService("ReplicatedStorage")

local janitor = require(ReplicatedStorage.Packages.janitor)
local Signal = require(ReplicatedStorage.Shared.Libs.Signal)

local BaseEntity = {}
BaseEntity.__index = BaseEntity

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

local function setValueByPath(tbl: { [string]: any }, path: { string }, value: any)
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

function BaseEntity.new(model: Model, entityId: string, entityConfig: { [string]: any }?): Entity
	local self = setmetatable({}, BaseEntity)

	local config = entityConfig or {}

	self.Id = entityId
	self.Config = config
	self._destroyed = false
	self.Data = {
		Health = config.Health or 100,
		CombatState = "Idle",
	}

	self.LocalEvents = {
		OnDestroy = (Signal() :: any) :: Signal.Signal<>,
		OnDataChanged = (Signal() :: any) :: Signal.Signal<{ string }, any>,
	}

	self.GlobalEvents = {
		OnDamage = (Signal() :: any) :: Signal.Signal<number>,
		OnHeal = (Signal() :: any) :: Signal.Signal<number>,
		OnDeath = (Signal() :: any) :: Signal.Signal<>,
		OnCombatStateChanged = (Signal() :: any) :: Signal.Signal<string?, string>,
	}

	self.Model = model

	self.Janitor = janitor.new()
	if self.Model ~= nil then
		bindModelLifecycle(self, model)
	end

	self.UID = ""

	return self
end

function BaseEntity.Init(_self: Entity) end

function BaseEntity._handleDataUpdate(self: Entity, updates: { any })
	for _, update in updates do
		if update.path and #update.path >= 0 then
			if #update.path == 0 then
				self.Data = update.value
			else
				setValueByPath(self.Data, update.path, update.value)
			end

			self.LocalEvents.OnDataChanged:Fire(update.path, update.value)
		end
	end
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

export type Entity = typeof(BaseEntity.new(nil :: any, ""))

return BaseEntity :: Entity
