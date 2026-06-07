local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Shared.Libs.Packet)

return {
    -- CORE
    Data = {
        GetCloud = Packet("DataGetCloud", Packet.Nil):Response(Packet.Any),
        GetSession = Packet("DataGetSession", Packet.Nil):Response(Packet.Any),
        Update = Packet("DataUpdate", {Cloud = {Packet.Any}, Session = {Packet.Any}})
    },

    Purchase = {
        -- Client -> Server: Request purchase prompt
        RequestPurchase = Packet("PurchaseRequest", Packet.NumberU32), -- productId
        -- Client -> Server: Request gift purchase
        RequestGift = Packet("PurchaseRequestGift", Packet.NumberU32, Packet.NumberU32), -- productId, recipientUserId
        -- Server -> Client: Purchase completed notification
        Completed = Packet("PurchaseCompleted", Packet.NumberU32, Packet.Boolean8), -- productId, isGift
        -- Server -> Client: Purchase failed notification
        Failed = Packet("PurchaseFailed", Packet.NumberU32, Packet.String), -- productId, errorMessage
    },

    EffectsHandler = {
        FX = Packet("EffectsHandlerFX", Packet.String, Packet.Any),
    },

    Sound = {
        -- Server -> Client: Play a sound from registry or raw SoundId
        Play = Packet("SoundPlay", Packet.String, Packet.Any), -- soundId/registryId, options
        -- Server -> Client: Play sound at world position (3D)
        PlayAtPosition = Packet("SoundPlayAtPosition", Packet.String, Packet.Vector3, Packet.Any), -- soundId, position, options
        -- Server -> Client: Stop a playing sound
        Stop = Packet("SoundStop", Packet.String), -- soundId
    },

    Notifications = {
        Notify = Packet("Notify", Packet.String, Packet.Any :: Color3?, Packet.Any :: number?), -- message, color (optional), duration (optional, in seconds)
    },

    Class = {
        -- Client -> Server: Request class change
        RequestChange = Packet("ClassRequestChange", Packet.Any :: string?), -- classId
        -- Server -> Client: Class selected/loaded
        Loaded = Packet("ClassLoaded", Packet.String), -- classId
        -- Server -> Client: Class removed
        Removed = Packet("ClassRemoved", Packet.Nil),
    },

    Skill = {
        -- Client -> Server: Skill action from a specific instance
        Invoke = Packet("SkillInvoke", Packet.String, Packet.NumberU32, Packet.String, Packet.Any), -- skillId, instanceId, action, payload
        -- Server -> Client: Server created a skill instance (dynamic equip)
        InstanceAdded = Packet("SkillInstanceAdded", Packet.NumberU32, Packet.String), -- instanceId, skillId
        -- Server -> Client: Server removed a skill instance
        InstanceRemoved = Packet("SkillInstanceRemoved", Packet.NumberU32), -- instanceId
    },

    Entity = {
        Register = Packet("EntityRegister", Packet.Instance, Packet.String, Packet.String),
        Update = Packet("EntityUpdate", { EntityUID = Packet.String, Updates = { Packet.Any } }),
        Events = Packet("EntityEvents", { EntityUID = Packet.String, EventName = Packet.String, Args = { Packet.Any } }),
    },

    Hurtbox = {
        RegisterHurtbox = Packet("HurtboxRegisterHurtbox", Packet.Instance, Packet.String),
        RemoveHurtbox = Packet("HurtboxRemoveHurtbox", Packet.Instance),
    },

    Hitbox = {
        Claim = Packet("HitboxClaim", Packet.Any),
    },

    Combat = {
        Hitlag = Packet("CombatHitlag", { Packet.String }, Packet.NumberU16),
    },

    Physics = {
        RequestAction = Packet("PhysicsRequestAction", Packet.Any),
        StartAction = Packet("PhysicsStartAction", Packet.String, Packet.Any),
        Snapshot = Packet("PhysicsSnapshot", Packet.Any),
        EndAction = Packet("PhysicsEndAction", Packet.String, Packet.String, Packet.String),
        Event = Packet("PhysicsEvent", Packet.String, Packet.String, Packet.Any),
    },

    Knockback = {
        WallHit = Packet("KnockbackWallHit", Packet.String),
    },
}
