local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BaseEntityServer = require(ServerScriptService.Handlers.EntityHandler.Entities.base_entity.Server)
local Bus = require(ReplicatedStorage.Shared.Bus)
local CombatConstants = require(ReplicatedStorage.Shared.Utils.Combat.CombatConstants)
local CombatSpace = require(ReplicatedStorage.Shared.Utils.Combat.CombatSpace)
local DebugFlags = require(ReplicatedStorage.Shared.Utils.Debug.DebugFlags)
local EntityHandler = require(ServerScriptService.Handlers.EntityHandler)
local HitboxOverlap = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxOverlap)
local HitboxPartPool = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxPartPool)
local HitboxTypes = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxTypes)
local HitboxWindow = require(ReplicatedStorage.Shared.Utils.Hitbox.HitboxWindow)
local HurtboxHandler = require(ServerScriptService.Handlers.HurtboxHandler)
local PlayerHandler = require(ServerScriptService.Handlers.PlayerHandler)

local HitboxHandler = {
	dependencies = { "HurtboxHandler", "EntityHandler", "PlayerHandler" },

	_activeWindows = {} :: { HitboxWindow.HitboxWindow },
	_clientWindows = {} :: { [string]: ClientHitboxWindow },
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

type ClientHitboxWindow = {
	Player: Player,
	Owner: Entity,
	Spec: HitboxSpec,
	AttackStart: number,
	OnHit: (HitResult) -> (),
	HitCounts: { [string]: number },
	Ended: boolean,
}

local FRAME_GRACE = 8
local VALIDATION_PADDING = Vector3.new(6, 6, 6)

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

local function getEntityKey(entity: any): string
	if type(entity) == "table" and entity.UID then
		return entity.UID
	end
	return tostring(entity)
end

local function getClientWindowKey(player: Player, hitId: string): string
	return `{player.UserId}:{hitId}`
end

local function getPlayerFromOwner(owner: Entity): Player?
	local ownerValue = owner.Data.Owner
	if typeof(ownerValue) == "Instance" and ownerValue:IsA("Player") then
		return ownerValue
	end
	return nil
end

local function isOwnerValid(owner: Entity): boolean
	return owner ~= nil and not owner._destroyed and owner.Model ~= nil and owner.Model:IsDescendantOf(game)
end

local function getHitboxCFrame(spec: HitboxSpec, attackStart: number, frame: number): CFrame?
	local anchor = spec.Anchor or "FollowOwner"
	if anchor == "Fixed" then
		return spec.CFrame
	end
	if anchor == "Custom" then
		if spec.GetCFrame == nil then
			return nil
		end
		return spec.GetCFrame({
			Frame = frame,
			AttackStart = attackStart,
			Owner = spec.Owner,
			Spec = spec,
			WindowProgress = HitboxTypes.getWindowProgress(spec.StartFrame, spec.EndFrame or spec.StartFrame, frame),
		})
	end

	local owner = spec.Owner
	if owner == nil or not isOwnerValid(owner) then
		return nil
	end

	local rootCFrame = CombatSpace.getRootCFrame(owner.Model)
	if rootCFrame == nil then
		return nil
	end

	return rootCFrame * (spec.Offset or CFrame.new())
end

local function getHitboxSize(spec: HitboxSpec, attackStart: number, frame: number): Vector3
	return HitboxTypes.resolveSize(spec, {
		Frame = frame,
		AttackStart = attackStart,
		Owner = spec.Owner,
		Spec = spec,
		WindowProgress = HitboxTypes.getWindowProgress(spec.StartFrame, spec.EndFrame or spec.StartFrame, frame),
	})
end

local function registerClaimHit(window: ClientHitboxWindow, victim: Entity): boolean
	local maxHits = window.Spec.MaxHitsPerEntity or 1
	local entityKey = getEntityKey(victim)
	local currentHits = window.HitCounts[entityKey] or 0
	if currentHits >= maxHits then
		return false
	end
	window.HitCounts[entityKey] = currentHits + 1
	return true
end

local function claimFrameIsValid(window: ClientHitboxWindow, claimedFrame: number): boolean
	local currentFrame = CombatConstants.secondsToFrames(os.clock() - window.AttackStart)
	local startFrame = window.Spec.StartFrame
	local endFrame = window.Spec.EndFrame or startFrame

	if currentFrame < startFrame - FRAME_GRACE or currentFrame > endFrame + FRAME_GRACE then
		return false
	end

	return claimedFrame >= startFrame - FRAME_GRACE and claimedFrame <= endFrame + FRAME_GRACE
end

local function claimOverlapIsValid(window: ClientHitboxWindow, victim: Entity, frame: number): HitResult?
	local hitboxCFrame = getHitboxCFrame(window.Spec, window.AttackStart, frame)
	if hitboxCFrame == nil then
		return nil
	end

	HurtboxHandler:SyncPositions()
	local hitboxSize = getHitboxSize(window.Spec, window.AttackStart, frame) + VALIDATION_PADDING
	local results = HitboxOverlap.query(
		hitboxCFrame,
		hitboxSize,
		window.Spec.Shape,
		HurtboxHandler.HurtboxesParts,
		function(part)
			return HurtboxHandler:GetEntityFromPart(part)
		end,
		{ Exclude = window.Spec.Exclude }
	)

	for _, result in results do
		if result.Entity == victim then
			result.Frame = frame
			result.Size = hitboxSize
			return result
		end
	end

	return nil
end

function HitboxHandler.Query(_self: HitboxHandler, querySpec: HitboxQuerySpec): { HitResult }
	local shape = querySpec.Shape or "Box"
	local debugPart: Part? = nil

	if DebugFlags.IsEnabled("hitboxes") then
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

function HitboxHandler.RegisterClientWindow(
	self: HitboxHandler,
	spec: HitboxSpec,
	attackStart: number,
	onHit: (HitResult) -> ()
): HitboxInstance
	local normalizedSpec = HitboxTypes.normalizeSpec(spec)
	local owner = normalizedSpec.Owner
	local player = owner and getPlayerFromOwner(owner)
	if owner == nil or player == nil or normalizedSpec.HitId == nil then
		return {
			Cancel = function() end,
			IsActive = function()
				return false
			end,
		}
	end

	local key = getClientWindowKey(player, normalizedSpec.HitId)
	local record: ClientHitboxWindow = {
		Player = player,
		Owner = owner,
		Spec = normalizedSpec,
		AttackStart = attackStart,
		OnHit = onHit,
		HitCounts = {},
		Ended = false,
	}

	self._clientWindows[key] = record

	return {
		Cancel = function()
			record.Ended = true
			self._clientWindows[key] = nil
		end,
		IsActive = function()
			return not record.Ended and self._clientWindows[key] == record
		end,
	}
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

	for key, window in self._clientWindows do
		local endFrame = window.Spec.EndFrame or window.Spec.StartFrame
		local currentFrame = CombatConstants.secondsToFrames(os.clock() - window.AttackStart)
		if window.Ended or currentFrame > endFrame + FRAME_GRACE then
			window.Ended = true
			self._clientWindows[key] = nil
		end
	end
end

function HitboxHandler.HandleClaim(self: HitboxHandler, player: Player, claim: any)
	if type(claim) ~= "table" or type(claim.HitId) ~= "string" or type(claim.VictimUID) ~= "string" then
		return
	end

	local owner = PlayerHandler:GetEntity(player)
	local victim = EntityHandler:GetEntity(claim.VictimUID)
	if owner == nil or victim == nil or owner == victim then
		return
	end

	local key = getClientWindowKey(player, claim.HitId)
	local window = self._clientWindows[key]
	if window == nil or window.Ended or window.Owner ~= owner then
		return
	end

	local claimedFrame = if type(claim.Frame) == "number"
		then math.floor(claim.Frame)
		else CombatConstants.secondsToFrames(os.clock() - window.AttackStart)

	if not claimFrameIsValid(window, claimedFrame) then
		return
	end

	local result = claimOverlapIsValid(window, victim, claimedFrame)
	if result == nil or not registerClaimHit(window, victim) then
		return
	end

	window.OnHit(result)
end

function HitboxHandler.OnInit(self: HitboxHandler)
	HitboxPartPool.Init()
	RunService.Heartbeat:Connect(function(dt)
		self:Update(dt)
	end)
end

function HitboxHandler.OnStart(self: HitboxHandler)
	Bus.Hitbox.Claim.OnServerEvent:Connect(function(player: Player, claim: any)
		self:HandleClaim(player, claim)
	end)
end

export type HitboxHandler = typeof(HitboxHandler)
return HitboxHandler :: HitboxHandler
