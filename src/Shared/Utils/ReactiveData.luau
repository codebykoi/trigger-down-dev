local ReactiveData = {}

local function createNestedProxy(tbl: { [string]: any }, onChange: (path: { string }, value: any) -> (), basePath: { string })
	local proxy = {}
	local metatable: any = {
		__originalTable = tbl,
		__nestedProxies = {},
	}

	metatable.__index = function(_, key: string)
		local value = tbl[key]

		if type(value) == "table" and not getmetatable(value) then
			if not metatable.__nestedProxies[key] then
				local newPath = table.clone(basePath)
				table.insert(newPath, key)
				metatable.__nestedProxies[key] = createNestedProxy(value, onChange, newPath)
			end
			return metatable.__nestedProxies[key]
		end

		return value
	end

	metatable.__newindex = function(_, key: string, value: any)
		tbl[key] = value

		if type(value) == "table" and not getmetatable(value) then
			local newPath = table.clone(basePath)
			table.insert(newPath, key)
			metatable.__nestedProxies[key] = createNestedProxy(value, onChange, newPath)
		else
			metatable.__nestedProxies[key] = nil
		end

		local fullPath = table.clone(basePath)
		table.insert(fullPath, key)
		onChange(fullPath, value)
	end

	metatable.__len = function()
		local count = 0
		for _ in tbl do
			count += 1
		end
		return count
	end

	metatable.__iter = function()
		return pairs(tbl)
	end

	return setmetatable(proxy, metatable)
end

function ReactiveData.wrap(initialData: { [string]: any }, onChange: (path: { string }, value: any) -> ()): any
	local data = initialData or {}

	local proxy = {}
	local metatable: any = {
		__originalTable = data,
		__nestedProxies = {},
	}

	metatable.__index = function(_, key: string)
		local value = data[key]

		if type(value) == "table" and not getmetatable(value) then
			if not metatable.__nestedProxies[key] then
				metatable.__nestedProxies[key] = createNestedProxy(value, onChange, { key })
			end
			return metatable.__nestedProxies[key]
		end

		return value
	end

	metatable.__newindex = function(_, key: string, value: any)
		data[key] = value

		if type(value) == "table" and not getmetatable(value) then
			metatable.__nestedProxies[key] = createNestedProxy(value, onChange, { key })
		else
			metatable.__nestedProxies[key] = nil
		end

		onChange({ key }, value)
	end

	metatable.__len = function()
		local count = 0
		for _ in data do
			count += 1
		end
		return count
	end

	metatable.__iter = function()
		return pairs(data)
	end

	return setmetatable(proxy, metatable)
end

function ReactiveData.getOriginalTable(proxy: any): { [string]: any }?
	local meta = getmetatable(proxy) :: any
	if meta and meta.__originalTable then
		return meta.__originalTable
	end
	return nil
end

return ReactiveData
