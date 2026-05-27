--[[
	String utility functions for formatting.
]]

local StringUtils = {}

local SUFFIXES = { "K", "M", "B", "T", "Q" }

local function formatScaled(scaled: number): string
	if scaled >= 100 then
		return string.format("%.0f", math.floor(scaled + 0.5))
	end
	-- Truncate (don't round up) so e.g. 1999 cash shows as 1.99K not 2K
	local truncated = math.floor(scaled * 100 + 1e-9) / 100
	return string.format("%.2f", truncated)
end

--[[
	Abbreviates large numbers (e.g. 10000 -> "10K", 1500000 -> "1.5M").
	Negative values get a leading "-". NaN/inf -> "0".
]]
function StringUtils.formatNumber(number: number): string
	if number ~= number or number == math.huge or number == -math.huge then
		return "0"
	end

	local sign = ""
	local n = number
	if n < 0 then
		sign = "-"
		n = -n
	end

	n = math.floor(n)
	if n < 1000 then
		return sign .. tostring(n)
	end

	local scaled = n
	local tier = 0
	while scaled >= 1000 and tier < #SUFFIXES do
		scaled = scaled / 1000
		tier += 1
	end

	if scaled >= 1000 then
		return sign .. string.format("%.4g", n)
	end

	return sign .. formatScaled(scaled) .. SUFFIXES[tier]
end

--[[
	Same as formatNumber but with a $ prefix (and "-$" for negatives).
]]
function StringUtils.formatCash(number: number): string
	local s = StringUtils.formatNumber(number)
	if s:sub(1, 1) == "-" then
		return "-$" .. s:sub(2)
	end
	return "$" .. s
end

--[[
	Legacy: full integer string with comma thousands separators (no K/M suffix).
]]
function StringUtils.formatNumberWithCommas(number: number): string
	local formatted = tostring(math.floor(number + 0.5))
	local k
	while true do
		formatted, k = formatted:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			break
		end
	end
	return formatted
end

--[[
	Formats a duration in seconds to a human-readable string.
	Example: formatTime(1825) returns "30m 25s"
	Example: formatTime(65) returns "1m 5s"
	Example: formatTime(45) returns "45s"
]]
function StringUtils.formatTime(seconds: number): string
	if seconds < 0 then
		seconds = 0
	end

	local hours = math.floor(seconds / 3600)
	local minutes = math.floor((seconds % 3600) / 60)
	local secs = math.floor(seconds % 60)

	if hours > 0 then
		return string.format("%dh %dm %ds", hours, minutes, secs)
	elseif minutes > 0 then
		return string.format("%dm %ds", minutes, secs)
	else
		return string.format("%ds", secs)
	end
end

--[[
	Formats a duration in seconds to a short time string (M:SS).
	Example: formatTimeShort(202) returns "3:22"
	Example: formatTimeShort(65) returns "1:05"
	Example: formatTimeShort(5) returns "0:05"
]]
function StringUtils.formatTimeShort(seconds: number): string
	if seconds < 0 then
		seconds = 0
	end

	local minutes = math.floor(seconds / 60)
	local secs = math.floor(seconds % 60)

	return string.format("%d:%02d", minutes, secs)
end

return StringUtils
