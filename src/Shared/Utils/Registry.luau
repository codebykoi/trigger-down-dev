local RegistryFactory = {}

--[[
	Query API (read top to bottom):

	1) Start with `registry:Query()` — you get a description of what you want, but nothing
	   has been scanned yet.

	2) Add steps with `Where` (keep some entries) and `Select` (turn each entry into
	   another value). Each step returns a new object so you can keep chaining:
	   `Query():Where(...):Select(...)` — same idea as C# / JavaScript "LINQ" style, but
	   the names are optional to know: `Where` = "filter", `Select` = "map/transform".

	3) Finish with a "terminal" method: `FirstOrDefault`, `ToArray`, `Count`, `Any`, or
	   `All`. That is when the registry is actually looped and the result is returned.

	Shorthands: `Find` and `Values` on the registry skip writing `Query():...` for the
	one common case (first match, or all entries in a list).
]]
export type RegistryQuery<T> = {
	Where: (self: RegistryQuery<T>, f: (T) -> boolean) -> RegistryQuery<T>,
	Select: (self: RegistryQuery<T>, f: (T) -> any) -> RegistryQuery<any>,
	First: (self: RegistryQuery<T>) -> T?,
	FirstOrDefault: (self: RegistryQuery<T>) -> T?,
	ToArray: (self: RegistryQuery<T>) -> { T },
	Count: (self: RegistryQuery<T>, p: ((T) -> boolean)?) -> number,
	Any: (self: RegistryQuery<T>, p: ((T) -> boolean)?) -> boolean,
	All: (self: RegistryQuery<T>, p: (T) -> boolean) -> boolean,
}

export type Registry<L> = {
	Name: string,
	Content: { [string]: L & { id: string } },
	Get: (self: Registry<L>, id: string) -> L?,
	GetAll: (self: Registry<L>) -> { [string]: L },
	Has: (self: Registry<L>, id: string) -> boolean,
	Query: (self: Registry<L>) -> RegistryQuery<L & { id: string }>,
	Find: (self: Registry<L>, f: (L) -> boolean) -> L?,
	Values: (self: Registry<L>) -> { L },
}

type Oper = { kind: "where" | "map", f: any }

-- Run one entry through a Where/Select pipeline in order; returns (false) if a Where test fails.
local function applyValue<T>(v: T, ops: { Oper }): (boolean, T?)
	local x: any = v
	for i = 1, #ops do
		local op = ops[i]
		if op.kind == "where" then
			if not op.f(x) then
				return false, nil
			end
		else
			x = op.f(x)
		end
	end
	return true, (x :: any) :: T?
end

-- Copy-on-write: each chain step gets a new op list so past queries are not mutated.
local function appendOp(ops: { Oper }, op: Oper): { Oper }
	local n: { Oper } = table.create(#ops + 1)
	for j = 1, #ops do
		n[j] = ops[j]
	end
	n[#n] = op
	return n
end

-- Must be a table before `function queryProto:Name()` (cannot assign members on nil).
local queryProto: RegistryQuery<any> = {} :: RegistryQuery<any>

-- Only keep items where the callback returns true. You can call Where several times; each
-- narrows the set further. Does not run the search yet; chain then end with a terminal.
function queryProto:Where(f)
	local state = self :: { _reg: any, _ops: { Oper } }
	return setmetatable(
		{ _reg = state._reg, _ops = appendOp(state._ops, { kind = "where", f = f }) },
		{ __index = queryProto }
	) :: any
end

-- Turn each remaining item into something else (same as "map" on an array). After Select,
-- later Where/All/etc. act on the new value type. Defer actual work to a terminal.
function queryProto:Select(f: (any) -> any)
	local state = self :: { _reg: any, _ops: { Oper } }
	return setmetatable(
		{ _reg = state._reg, _ops = appendOp(state._ops, { kind = "map", f = f }) },
		{ __index = queryProto }
	) :: any
end

-- Terminal: first item that made it through the Where/Select steps, or nil if there
-- is no match. Name matches C# "FirstOrDefault" (get first, or a default of nil); no
-- error is thrown for an empty result.
function queryProto:FirstOrDefault<T>(): T?
	local state = self :: { _reg: any, _ops: { Oper } }
	for _, e in state._reg.Content do
		local ok, y = applyValue(e, state._ops)
		if ok then
			return y
		end
	end
	return nil
end

-- Same as FirstOrDefault. Here "First" = "first matching item" (or nil if none), not
-- "must exist or throw" like in some C# code.
function queryProto:First<T>(): T?
	return (self :: RegistryQuery<T>):FirstOrDefault()
end

-- Terminal: all items that made it through the steps, in a list. Order matches the
-- underlying `Content` iteration order (hash map order, not a sorted guarantee).
function queryProto:ToArray<T>(): { T }
	local state = self :: { _reg: any, _ops: { Oper } }
	local t: { T } = table.create(8)
	for _, e in state._reg.Content do
		local ok, y = applyValue(e, state._ops)
		if ok then
			table.insert(t, (y :: any) :: T)
		end
	end
	return t
end

-- Terminal: how many items passed the current Where/Select. If you pass a second
-- callback, only items for which *that* returns true are counted (extra filter at the end).
function queryProto:Count<T>(pred: ((T) -> boolean)?): number
	local state = self :: { _reg: any, _ops: { Oper } }
	local c = 0
	for _, e in state._reg.Content do
		local ok, y = applyValue(e, state._ops)
		if not ok then
		elseif pred == nil or pred((y :: any) :: T) then
			c += 1
		end
	end
	return c
end

-- Terminal: is there at least one match? No extra callback: true if any item survives
-- the current chain. With a callback, true if any surviving item also passes the callback
-- (same idea as adding another Where, but without building a new chain).
function queryProto:Any<T>(pred: ((T) -> boolean)?): boolean
	local state = self :: { _reg: any, _ops: { Oper } }
	for _, e in state._reg.Content do
		local ok, y = applyValue(e, state._ops)
		if not ok then
		elseif pred == nil then
			return true
		else
			if pred((y :: any) :: T) then
				return true
			end
		end
	end
	return false
end

-- Terminal: for every item that the chain keeps (after Where/Select), does the
-- callback return true? If there is nothing in the set (empty list), this returns true.
-- Items removed by a previous Where are ignored, not "failed" by All.
function queryProto:All<T>(pred: (T) -> boolean): boolean
	local state = self :: { _reg: any, _ops: { Oper } }
	for _, e in state._reg.Content do
		local ok, y = applyValue(e, state._ops)
		if not ok then
		elseif not pred((y :: any) :: T) then
			return false
		end
	end
	return true
end

-- Build a named table-of-entries: each value gets a string `id` for its key. `methods`
-- can add or override custom functions on the returned object.
function RegistryFactory.Build<L, F>(name: string, content: { [string]: L }, methods: F?)
	local registry: any = {
		Name = name,
		Content = content,
	}

	for id, entry in registry.Content do
		entry.id = id
	end

	-- O(1) item by map key; key is the same as `entry.id` for built entries.
	registry.Get = function(self, id: string)
		return self.Content[id]
	end

	-- The raw map: `[string] = entry`. Useful when the key is what you have.
	registry.GetAll = function(self)
		return self.Content
	end

	-- True if this id exists in the map.
	registry.Has = function(self, id: string)
		return self.Content[id] ~= nil
	end

	-- Start a filter/transform chain; see the module block comment above.
	registry.Query = function(self)
		return setmetatable(
			{ _reg = self, _ops = ({} :: { Oper }) },
			{ __index = queryProto }
		)
	end

	-- Shorthand: first item matching the test (same as `Query():Where(f):FirstOrDefault()`).
	registry.Find = function(self, f: (L) -> boolean)
		return self:Query():Where(f):FirstOrDefault()
	end

	-- Shorthand: every entry in a list (same as `Query():ToArray()`; order = Content iteration).
	registry.Values = function(self)
		return self:Query():ToArray()
	end

	if methods ~= nil and typeof(methods) == "table" then
		for key, method in methods do
			registry[key] = method
		end
	end

	return registry :: Registry<L & { id: string }> & F
end

return RegistryFactory
