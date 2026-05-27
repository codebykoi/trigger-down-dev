local Crystal = require(script.Parent.Crystal)
-- Performance Metrics storage
local methodTimes = {}

-- Register framework middleware - this will intercept EVERY handler method call
Crystal.AddMiddleware(function(next, handlerName, methodName, ...)
    local start = os.clock()
    
    -- Call the original method
    local results = table.pack(next(...))
    
    -- Calculate execution duration
    local duration = os.clock() - start
    
    -- Store metrics
    if not methodTimes[handlerName] then
        methodTimes[handlerName] = {}
    end
    
    if not methodTimes[handlerName][methodName] then
        methodTimes[handlerName][methodName] = {
            total = 0,
            count = 0,
            average = 0,
            last = 0,
            max = 0
        }
    end
    
    local stats = methodTimes[handlerName][methodName]
    stats.last = duration
    stats.total += duration
    stats.count += 1
    stats.average = stats.total / stats.count
    stats.max = math.max(stats.max, duration)
    
    -- Return original results unchanged
    return table.unpack(results)
end)

return methodTimes