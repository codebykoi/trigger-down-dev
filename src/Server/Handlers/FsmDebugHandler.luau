local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ServerScriptService.Handlers.EntityHandler.Entities.base_entity.Server)
local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)
local CombatHandler = require(ServerScriptService.Handlers.CombatHandler)
local DebugFlags = require(ReplicatedStorage.Shared.Utils.Debug.DebugFlags)
local EntityHandler = require(script.Parent.EntityHandler)

type Entity = BaseEntityServer.Entity

type BillboardEntry = {
	Billboard: BillboardGui,
	Label: TextLabel,
	DestroyConnection: RBXScriptConnection?,
}

local STATE_COLORS: { [string]: Color3 } = {
	Idle = Color3.fromRGB(120, 220, 120),
	Attacking = Color3.fromRGB(255, 170, 80),
	Stunned = Color3.fromRGB(255, 220, 80),
	IFrame = Color3.fromRGB(80, 200, 255),
	Dead = Color3.fromRGB(220, 80, 80),
	Knockback = Color3.fromRGB(255, 120, 180),
	WallStun = Color3.fromRGB(255, 140, 60),
	Recovering = Color3.fromRGB(220, 220, 255),
}

local FsmDebugHandler = {
	dependencies = { "EntityHandler", "CombatHandler" },
	studioOnly = false,

	_billboards = {} :: { [string]: BillboardEntry },
	_lastRefresh = 0,
}

local REFRESH_INTERVAL = 0.1

local function getAdornee(model: Model): BasePart?
	local humanoidRootPart = model:FindFirstChild("HumanoidRootPart")
	if humanoidRootPart and humanoidRootPart:IsA("BasePart") then
		return humanoidRootPart
	end

	return nil
end

local function formatSeconds(seconds: number): string
	if seconds <= 0 then
		return "-"
	end
	return string.format("%.2fs (%df)", seconds, CombatConstants.secondsToFrames(seconds))
end

local function buildFsmText(entity: Entity, session: any?): string
	local state = CombatHandler:GetState(entity)
	local lines = {
		`State: {state}`,
		`HP: {entity.Data.Health}`,
	}

	if session then
		local params = session.Params
		table.insert(lines, `Stun: {formatSeconds(params.stunRemaining)}`)
		table.insert(lines, `IFrame: {formatSeconds(params.iFrameRemaining)}`)
		table.insert(lines, `Attack: {formatSeconds(params.attackRemaining)}`)
		table.insert(lines, `KB: {formatSeconds(params.knockbackRemaining)}`)
		table.insert(lines, `Wall: {formatSeconds(params.wallStunRemaining)}`)
		table.insert(lines, `Rec: {formatSeconds(params.recoveringRemaining)}`)
		table.insert(lines, `Hitlag: {formatSeconds(params.hitlagRemaining)}`)
		table.insert(lines, `Juggle: {params.juggleCount}`)
		table.insert(lines, `Vel: {string.format("%.1f", params.velocity.Magnitude)}`)
		table.insert(lines, `CanHit: {session:CanBeHit()}`)
		table.insert(lines, `CanAct: {session:CanAct()}`)

		local history = session.FSM:GetStateHistory()
		if #history > 0 then
			table.insert(lines, `Hist: {table.concat(history, " > ")}`)
		end
	else
		table.insert(lines, `DataState: {entity.Data.CombatState}`)
	end

	return table.concat(lines, "\n")
end

local function createBillboard(model: Model): BillboardEntry?
	local adornee = getAdornee(model)
	if adornee == nil then
		return nil
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FsmDebug"
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(150, 100)
	billboard.StudsOffset = Vector3.new(0, 0, 0)
	billboard.MaxDistance = 0
	billboard.Parent = adornee

	local label = Instance.new("TextLabel")
	label.Name = "FsmLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = Color3.fromRGB(235, 235, 235)
	label.Font = Enum.Font.Code
	label.TextSize = 13
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Parent = billboard

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = label

	return {
		Billboard = billboard,
		Label = label,
		DestroyConnection = nil,
	}
end

function FsmDebugHandler._refreshEntity(self: FsmDebugHandler, entity: Entity)
	if not DebugFlags.IsEnabled("fsmBillboard") then
		return
	end

	local entry = self._billboards[entity.UID]
	if entry == nil then
		return
	end

	local session = CombatHandler.Sessions[entity.UID]
	local state = CombatHandler:GetState(entity)
	local text = buildFsmText(entity, session)

	entry.Label.Text = text
	entry.Label.TextColor3 = STATE_COLORS[state] or Color3.fromRGB(235, 235, 235)
end

function FsmDebugHandler._removeEntity(self: FsmDebugHandler, entityUID: string)
	local entry = self._billboards[entityUID]
	if entry == nil then
		return
	end

	if entry.DestroyConnection then
		entry.DestroyConnection:Disconnect()
	end
	entry.Billboard:Destroy()
	self._billboards[entityUID] = nil
end

function FsmDebugHandler._attachEntity(self: FsmDebugHandler, entity: Entity)
	if not DebugFlags.IsEnabled("fsmBillboard") then
		return
	end

	if self._billboards[entity.UID] then
		return
	end

	local entry = createBillboard(entity.Model)
	if entry == nil then
		return
	end

	self._billboards[entity.UID] = entry
	self:_refreshEntity(entity)

	entry.DestroyConnection = entity.LocalEvents.OnDestroy:Connect(function()
		self:_removeEntity(entity.UID)
	end)
end

function FsmDebugHandler._refreshAll(self: FsmDebugHandler)
	if not DebugFlags.IsEnabled("fsmBillboard") then
		return
	end

	for entityUID in self._billboards do
		local entity = EntityHandler:GetEntity(entityUID)
		if entity then
			self:_refreshEntity(entity)
		end
	end
end

function FsmDebugHandler._removeAll(self: FsmDebugHandler)
	local entityUIDs = {}
	for entityUID in self._billboards do
		table.insert(entityUIDs, entityUID)
	end
	for _, entityUID in entityUIDs do
		self:_removeEntity(entityUID)
	end
end

function FsmDebugHandler._applyDebugEnabled(self: FsmDebugHandler)
	if DebugFlags.IsEnabled("fsmBillboard") then
		for _, entity in EntityHandler.Entities do
			self:_attachEntity(entity)
		end
		self:_refreshAll()
	else
		self:_removeAll()
	end
end

function FsmDebugHandler.OnInit(self: FsmDebugHandler)
	EntityHandler.Events.EntityRegistered:Connect(function(entity: Entity)
		self:_attachEntity(entity)
	end)

	CombatHandler.Events.OnStateChanged:Connect(function(entity: Entity)
		self:_refreshEntity(entity)
	end)

	self:_applyDebugEnabled()

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - self._lastRefresh < REFRESH_INTERVAL then
			return
		end
		self._lastRefresh = now
		self:_refreshAll()
	end)

	DebugFlags.OnChanged("fsmBillboard", function()
		self:_applyDebugEnabled()
	end)
end

function FsmDebugHandler.OnStart(self: FsmDebugHandler)
	self:_applyDebugEnabled()
end

export type FsmDebugHandler = typeof(FsmDebugHandler)
return FsmDebugHandler :: FsmDebugHandler
