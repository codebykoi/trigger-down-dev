local RunService = game:GetService("RunService")

export type DebugFeature = "hitboxes" | "hurtboxes" | "fsmBillboard"

export type DebugFeatureInfo = {
	Id: DebugFeature,
	Description: string,
	Aliases: { string },
	Default: boolean,
}

local FEATURES: { DebugFeatureInfo } = {
	{
		Id = "hitboxes",
		Description = "Hitbox debug visuals",
		Aliases = { "hitbox", "hitboxes" },
		Default = true,
	},
	{
		Id = "hurtboxes",
		Description = "Hurtbox debug visuals",
		Aliases = { "hurtbox", "hurtboxes" },
		Default = false,
	},
	{
		Id = "fsmBillboard",
		Description = "FSM billboard debug UI",
		Aliases = { "fsm", "fsmBillboard", "fsm-billboard", "billboard", "billboards" },
		Default = false,
	},
}

local FEATURE_BY_ALIAS: { [string]: DebugFeatureInfo } = {}
for _, feature in FEATURES do
	FEATURE_BY_ALIAS[string.lower(feature.Id)] = feature
	for _, alias in feature.Aliases do
		FEATURE_BY_ALIAS[string.lower(alias)] = feature
	end
end

local DebugFlags = {}

local function getAttributeName(featureId: DebugFeature): string
	return `Debug_{featureId}`
end

local function normalizeFeature(feature: string): DebugFeatureInfo?
	return FEATURE_BY_ALIAS[string.lower(feature)]
end

function DebugFlags.ListFeatures(): { DebugFeatureInfo }
	return FEATURES
end

function DebugFlags.ResolveFeature(feature: string): DebugFeature?
	local info = normalizeFeature(feature)
	return if info then info.Id else nil
end

function DebugFlags.GetDescription(feature: DebugFeature): string
	local info = normalizeFeature(feature)
	return if info then info.Description else feature
end

function DebugFlags.IsEnabled(feature: DebugFeature): boolean
	local info = normalizeFeature(feature)
	if info == nil then
		return false
	end

	local value = script:GetAttribute(getAttributeName(info.Id))
	return if typeof(value) == "boolean" then value else info.Default
end

function DebugFlags.SetEnabled(feature: DebugFeature, enabled: boolean)
	if not RunService:IsServer() then
		error("DebugFlags.SetEnabled can only be called from the server")
	end

	script:SetAttribute(getAttributeName(feature), enabled)
end

function DebugFlags.OnChanged(feature: DebugFeature, callback: (boolean) -> ()): RBXScriptConnection
	return script:GetAttributeChangedSignal(getAttributeName(feature)):Connect(function()
		callback(DebugFlags.IsEnabled(feature))
	end)
end

if RunService:IsServer() then
	for _, feature in FEATURES do
		local attributeName = getAttributeName(feature.Id)
		if script:GetAttribute(attributeName) == nil then
			script:SetAttribute(attributeName, feature.Default)
		end
	end
end

return DebugFlags
