--!strict

const Tables = {}

const function copy(value: any, seen: { [any]: any }): any
	if type(value) ~= "table" then
		return value
	end

	if seen[value] ~= nil then
		return seen[value]
	end

	const result = {}
	seen[value] = result

	for key, child in value do
		result[key] = copy(child, seen)
	end

	return result
end

const function freeze(value: any, seen: { [any]: boolean })
	if type(value) ~= "table" or seen[value] then
		return
	end

	seen[value] = true

	for _, child in value do
		freeze(child, seen)
	end

	if not table.isfrozen(value) then
		table.freeze(value)
	end
end

const function equals(a: any, b: any): boolean
	if a == b then
		return true
	end

	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end

	for key, value in a do
		if not equals(value, b[key]) then
			return false
		end
	end

	for key in b do
		if a[key] == nil then
			return false
		end
	end

	return true
end

const function isplain(value: any): boolean
	return type(value) == "table" and getmetatable(value) == nil
end

const function merge(base: any, override: any): any
	const result = copy(base, {})

	for key, value in override do
		if isplain(value) and isplain(result[key]) then
			result[key] = merge(result[key], value)
		else
			result[key] = copy(value, {})
		end
	end

	return result
end

function Tables.DeepCopy<T>(value: T): T
	return copy(value, {})
end

function Tables.DeepFreeze<T>(value: T): T
	freeze(value, {})
	return value
end

function Tables.DeepEquals(a: any, b: any): boolean
	return equals(a, b)
end

function Tables.Merge(...: { [any]: any }): { [any]: any }
	const result = {}

	for _, source in { ... } do
		for key, value in source do
			result[key] = value
		end
	end

	return result
end

function Tables.DeepMerge(base: { [any]: any }, override: { [any]: any }): { [any]: any }
	return merge(base, override)
end

function Tables.Keys(source: { [any]: any }): { any }
	const result = {}

	for key in source do
		table.insert(result, key)
	end

	return result
end

function Tables.Values(source: { [any]: any }): { any }
	const result = {}

	for _, value in source do
		table.insert(result, value)
	end

	return result
end

function Tables.Count(source: { [any]: any }): number
	local count = 0

	for _ in source do
		count += 1
	end

	return count
end

function Tables.Map(list: { any }, mapper: (value: any, index: number) -> any): { any }
	const result = table.create(#list)

	for index, value in list do
		result[index] = mapper(value, index)
	end

	return result
end

function Tables.Filter(list: { any }, predicate: (value: any, index: number) -> boolean): { any }
	const result = {}

	for index, value in list do
		if predicate(value, index) then
			table.insert(result, value)
		end
	end

	return result
end

function Tables.Reduce(list: { any }, reducer: (accumulator: any, value: any, index: number) -> any, initial: any): any
	local accumulator = initial

	for index, value in list do
		accumulator = reducer(accumulator, value, index)
	end

	return accumulator
end

function Tables.Find(list: { any }, predicate: (value: any, index: number) -> boolean): (any, number?)
	for index, value in list do
		if predicate(value, index) then
			return value, index
		end
	end

	return nil, nil
end

function Tables.Reverse(list: { any }): { any }
	const count = #list
	const result = table.create(count)

	for index = count, 1, -1 do
		table.insert(result, list[index])
	end

	return result
end

function Tables.Shuffle(list: { any }, rng: Random?): { any }
	--math.randomseed(os.time())
	const result = table.clone(list)

	for index = #result, 2, -1 do
		const swap = if rng then rng:NextInteger(1, index) else math.random(1, index)
		result[index], result[swap] = result[swap], result[index]
	end

	return result
end

function Tables.Sample(list: { any }, rng: Random?): any
	const count = #list

	if count == 0 then
		return nil
	end

	return list[if rng then rng:NextInteger(1, count) else math.random(1, count)]
end

function Tables.Chunk(list: { any }, size: number): { { any } }
	const result = {}

	for start = 1, #list, size do
		table.insert(result, table.move(list, start, math.min(start + size - 1, #list), 1, {}))
	end

	return result
end

function Tables.Flatten(list: { any }): { any }
	const result = {}

	for _, value in list do
		if type(value) == "table" then
			for _, inner in value do
				table.insert(result, inner)
			end
		else
			table.insert(result, value)
		end
	end

	return result
end

return Tables
