--!strict

local ConfigMerge = {}

function ConfigMerge.extend(master: { [string]: any }, overrides: { [string]: any }?): { [string]: any }
	local result = table.clone(master)

	if overrides then
		for key, value in overrides do
			result[key] = value
		end
	end

	return result
end

return ConfigMerge
