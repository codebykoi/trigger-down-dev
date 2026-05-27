local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(ReplicatedStorage.Shared.Utils.Config.Registry)

export type ProductType = "gamepass" | "permanent_devproduct" | "devproduct"

export type ProductEntry = {
    productId: number,
    productType: ProductType,
    giftId: number?, -- productId of the gift variant (if this product can be gifted)
    meta: {any}?
} & {id: string} -- autofilled in the build

local list = {
    
} :: {[string]: ProductEntry}

local methods = {
    -- Find product by productId (for ProcessReceipt lookup)
    GetByProductId = function(self: ProductsRegistry, productId: number): ProductEntry?
        return self:Query()
            :Where(function(e: ProductEntry)
                return e.productId == productId
            end)
            :FirstOrDefault()
    end,

    -- Find product by giftId (for gift purchase lookup)
    GetByGiftId = function(self: ProductsRegistry, giftId: number): ProductEntry?
        return self:Query()
            :Where(function(e: ProductEntry)
                return e.giftId == giftId
            end)
            :FirstOrDefault()
    end,
    
    GetRobuxPrice = function(self: ProductsRegistry, entryId: string): number?
        local entry = self:Get(entryId)
        if not entry then
            warn(`[Products] Attempted to get price for unknown product: {entryId}`)
            return nil
        end

        local function getInfoType(type: ProductType)
            if type == "devproduct" or type == "permanent_devproduct" then
                return Enum.InfoType.Product
            elseif type == "gamepass" then
                return Enum.InfoType.GamePass
            end

            --fallback
            return Enum.InfoType.Product
        end

        local success, info = pcall(function()
            return MarketplaceService:GetProductInfoAsync(entry.productId, getInfoType(entry.productType))
        end)

        if not success then
            warn(`[Products] Failed to fetch product info for {entryId}: {info}`)
            return nil
        end

        return info and info.PriceInRobux
    end
}

local ProductsRegistry = Registry.Build("Products", list, methods)
export type ProductsRegistry = typeof(ProductsRegistry)

return ProductsRegistry