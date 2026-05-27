local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Signal = require(ReplicatedStorage.Shared.Libs.Signal)
local Products = require(ReplicatedStorage.Shared.Configs.Registries.Products)
local DataHandler = require(ServerScriptService.Handlers.DataHandler)
local Bus = require(ReplicatedStorage.Shared.Bus)

export type PurchasePromise = {
    andThen: (self: PurchasePromise, callback: () -> ()) -> PurchasePromise,
    catch: (self: PurchasePromise, callback: (err: string) -> ()) -> PurchasePromise,
    finally: (self: PurchasePromise, callback: () -> ()) -> PurchasePromise,
}

local PurchaseHandler = {
    dependencies = {"DataHandler"},
}

-- Signal fired when any purchase completes successfully
PurchaseHandler.PurchaseCompleted = Signal() :: Signal.Signal<Player, number, boolean> -- player, productId, isGift

-- Pending gifts: [sender.UserId] = recipient.UserId
local pendingGifts: {[number]: number} = {}

-- Pending purchases for Promise API: [player.UserId_productId] = {resolve, reject}
local pendingPromises: {[string]: {resolve: () -> (), reject: (string) -> ()}} = {}

-- Processed receipts for deduplication (in-memory cache, also stored in CloudData._productCache)
local processedReceipts: {[string]: boolean} = {}

-- Helper to create a promise-like object
local function createPurchasePromise(key: string): PurchasePromise
    local promise = {
        _key = key,
        _resolveCallback = nil,
        _rejectCallback = nil,
        _finallyCallback = nil,
    }

    function promise:andThen(callback: () -> ())
        promise._resolveCallback = callback
        return promise
    end

    function promise:catch(callback: (err: string) -> ())
        promise._rejectCallback = callback
        return promise
    end

    function promise:finally(callback: () -> ())
        promise._finallyCallback = callback
        return promise
    end

    -- Store the promise for later resolution
    pendingPromises[key] = {
        resolve = function()
            if promise._resolveCallback then
                promise._resolveCallback()
            end
            if promise._finallyCallback then
                promise._finallyCallback()
            end
        end,
        reject = function(err: string)
            if promise._rejectCallback then
                promise._rejectCallback(err)
            end
            if promise._finallyCallback then
                promise._finallyCallback()
            end
        end,
    }

    return promise
end

-- Resolve a pending promise
local function resolvePromise(player: Player, productId: number)
    local key = `{player.UserId}_{productId}`
    local promiseData = pendingPromises[key]
    if promiseData then
        promiseData.resolve()
        pendingPromises[key] = nil
    end
end

-- Reject a pending promise
local function rejectPromise(player: Player, productId: number, err: string)
    local key = `{player.UserId}_{productId}`
    local promiseData = pendingPromises[key]
    if promiseData then
        promiseData.reject(err)
        pendingPromises[key] = nil
    end
end

-- Check if receipt was already processed
local function isReceiptProcessed(receiptId: string): boolean
    if processedReceipts[receiptId] then
        return true
    end
    return false
end

-- Mark receipt as processed
local function markReceiptProcessed(player: Player, receiptId: string)
    processedReceipts[receiptId] = true
    
    -- Also store in player's CloudData for persistence
    local data = DataHandler:GetData(player)
    if data and data.Cloud._productCache then
        data.Cloud._productCache[receiptId] = true
    end
end

-- Load already processed receipts from player data
local function loadProcessedReceipts(player: Player)
    local data = DataHandler:GetData(player)
    if data and data.Cloud._productCache then
        for receiptId, _ in pairs(data.Cloud._productCache) do
            processedReceipts[receiptId] = true
        end
    end
end

-- Grant product to player
local function grantProduct(player: Player, productId: number, isGift: boolean): boolean
    -- Fire the signal for external handling
    PurchaseHandler.PurchaseCompleted:Fire(player, productId, isGift)
    
    -- Resolve any pending promises
    resolvePromise(player, productId)
    
    -- Notify client
    Bus.Purchase.Completed:FireClient(player, productId, isGift)
    
    return true
end

function PurchaseHandler.OnInit(self: PurchaseHandler)
    -- ProcessReceipt callback for DevProducts
    MarketplaceService.ProcessReceipt = function(receiptInfo)
        local playerId = receiptInfo.PlayerId
        local productId = receiptInfo.ProductId
        local receiptId = receiptInfo.PurchaseId

        -- Check for duplicate processing
        if isReceiptProcessed(receiptId) then
            return Enum.ProductPurchaseDecision.PurchaseGranted
        end

        -- Get the player
        local player = Players:GetPlayerByUserId(playerId)
        if not player then
            return Enum.ProductPurchaseDecision.NotProcessedYet
        end

        -- Check if this is a gift purchase
        local isGift = false
        local recipient = player
        local product = Products:GetByProductId(productId)

        if not product then
            -- Check if it's a gift product ID
            product = Products:GetByGiftId(productId)
            if product then
                isGift = true
                -- Get recipient from pending gifts
                local recipientId = pendingGifts[playerId]
                if recipientId then
                    recipient = Players:GetPlayerByUserId(recipientId)
                    pendingGifts[playerId] = nil -- Clear pending gift
                end
            end
        end

        if not product then
            -- Unknown product, just grant it and let external systems handle via signal
            markReceiptProcessed(player, receiptId)
            grantProduct(player, productId, false)
            return Enum.ProductPurchaseDecision.PurchaseGranted
        end

        -- Handle based on product type
        if product.productType == "permanent_devproduct" then
            -- Check if already owned
            local data = DataHandler:GetData(recipient)
            if data and data.Cloud._productCache then
                local ownedKey = `owned_{product.id}`
                if data.Cloud._productCache[ownedKey] then
                    -- Already owned, still mark receipt as processed
                    markReceiptProcessed(player, receiptId)
                    return Enum.ProductPurchaseDecision.PurchaseGranted
                end
                -- Mark as owned
                data.Cloud._productCache[ownedKey] = true
            end
        end

        -- Mark receipt as processed
        markReceiptProcessed(player, receiptId)

        -- Grant the product
        grantProduct(recipient, product.productId, isGift)

        -- Track robux spent
        local data = DataHandler:GetData(player)
        if data then
            data.Cloud.Stats.RobuxSpent += receiptInfo.CurrencySpent or 0
        end

        return Enum.ProductPurchaseDecision.PurchaseGranted
    end

    -- Load processed receipts for players already in game
    for _, player in Players:GetPlayers() do
        loadProcessedReceipts(player)
    end

    -- Load processed receipts for new players
    Players.PlayerAdded:Connect(function(player: Player)
        loadProcessedReceipts(player)
    end)

    -- Clean up pending promises when player leaves
    Players.PlayerRemoving:Connect(function(player: Player)
        for key, _ in pairs(pendingPromises) do
            if string.find(key, `{player.UserId}_`) then
                pendingPromises[key] = nil
            end
        end
        pendingGifts[player.UserId] = nil
    end)
end

-- Prompt a product purchase with Promise API
function PurchaseHandler.PurchaseProduct(self: PurchaseHandler, player: Player, productId: number): PurchasePromise
    local key = `{player.UserId}_{productId}`
    local promise = createPurchasePromise(key)

    -- Find the product
    local product = Products:GetByProductId(productId)
    if not product then
        -- Unknown product, prompt anyway (let ProcessReceipt handle it)
        MarketplaceService:PromptProductPurchase(player, productId)
        return promise
    end

    -- For gamepasses, use different prompt
    if product.productType == "gamepass" then
        MarketplaceService:PromptGamePassPurchase(player, productId)
        return promise
    end

    -- For permanent products, check if already owned
    if product.productType == "permanent_devproduct" then
        local data = DataHandler:GetData(player)
        if data and data.Cloud._productCache then
            local ownedKey = `owned_{product.id}`
            if data.Cloud._productCache[ownedKey] then
                -- Already owned, reject immediately
                task.defer(function()
                    pendingPromises[key].reject("Already owned")
                    pendingPromises[key] = nil
                end)
                return promise
            end
        end
    end

    -- Prompt the purchase
    MarketplaceService:PromptProductPurchase(player, productId)

    return promise
end

-- Gift a product to another player
function PurchaseHandler.GiftProduct(self: PurchaseHandler, sender: Player, recipient: Player, productId: number): PurchasePromise
    -- Find the product
    local product = Products:GetByProductId(productId)
    if not product then
        local key = `{sender.UserId}_{productId}`
        local promise = createPurchasePromise(key)
        task.defer(function()
            pendingPromises[key].reject("Product not found")
            pendingPromises[key] = nil
        end)
        return promise
    end

    -- Check if product supports gifting
    if not product.giftId then
        local key = `{sender.UserId}_{productId}`
        local promise = createPurchasePromise(key)
        task.defer(function()
            pendingPromises[key].reject("This product cannot be gifted")
            pendingPromises[key] = nil
        end)
        return promise
    end

    -- Store the pending gift recipient
    pendingGifts[sender.UserId] = recipient.UserId

    -- Create promise for the gift product ID
    local key = `{sender.UserId}_{product.productId}`
    local promise = createPurchasePromise(key)

    -- Prompt purchase of the gift variant
    MarketplaceService:PromptProductPurchase(sender, product.giftId)

    return promise
end

-- Check if player owns a product (for gamepasses/permanent products)
function PurchaseHandler.OwnsProduct(self: PurchaseHandler, player: Player, productId: number): boolean
    local product = Products:GetByProductId(productId)
    if not product then
        return false
    end

    if product.productType == "gamepass" then
        return MarketplaceService:UserOwnsGamePassAsync(player.UserId, productId)
    end

    if product.productType == "permanent_devproduct" then
        local data = DataHandler:GetData(player)
        if data and data.Cloud._productCache then
            local ownedKey = `owned_{product.id}`
            return data.Cloud._productCache[ownedKey] == true
        end
    end

    return false
end

-- Get product entry by productId
function PurchaseHandler.GetProductById(self: PurchaseHandler, productId: number)
    return Products:GetByProductId(productId)
end

function PurchaseHandler.OnStart(self: PurchaseHandler)
    -- Handle client purchase requests
    Bus.Purchase.RequestPurchase.OnServerEvent:Connect(function(player: Player, productId: number)
        self:PurchaseProduct(player, productId)
    end)
 
    -- Handle client gift requests
    Bus.Purchase.RequestGift.OnServerEvent:Connect(function(sender: Player, productId: number, recipientUserId: number)
        local recipient = Players:GetPlayerByUserId(recipientUserId)
        if not recipient then
            Bus.Purchase.Failed:FireClient(sender, productId, "Recipient not found")
            return
        end
        
        self:GiftProduct(sender, recipient, productId)
    end)
end

export type PurchaseHandler = typeof(PurchaseHandler)
return PurchaseHandler :: PurchaseHandler