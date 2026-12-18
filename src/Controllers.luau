--!strict

type Entry = {
	name: string,
	path: string,
	module: ModuleScript,
	value: any,
	state: "idle" | "loading" | "loaded" | "failed",
	err: string?,
}

const entries: { Entry } = {}
const bymodule: { [ModuleScript]: Entry } = {}
const bykey: { [string]: any } = {}
const aliases: { [string]: string } = {}

-- marks a key that more than one controller answers to
const clash = {}

const Controllers = {}

local function pathOf(inst: Instance): { string }
	const parts = {}
	local cur: Instance? = inst

	while cur and cur ~= game do
		table.insert(parts, 1, cur.Name)
		cur = cur.Parent
	end

	return parts
end

local function gather(list: { Instance }, out: { ModuleScript })
	for _, inst in list do
		if inst:IsA("ModuleScript") then
			table.insert(out, inst)
		else
			gather(inst:GetChildren(), out)
		end
	end
end

local function register(module: ModuleScript): Entry?
	if bymodule[module] then
		return nil
	end

	const parts = pathOf(module)
	const entry: Entry = {
		name = module.Name,
		path = table.concat(parts, "/"),
		module = module,
		value = nil,
		state = "idle",
	}

	bymodule[module] = entry
	table.insert(entries, entry)
	--print("registered", entry.path)

	-- every tail of the path points at it: Sword, Combat/Sword, Game/Combat/Sword...
	for i = 1, #parts do
		const key = table.concat(parts, "/", i)
		bykey[key] = if bykey[key] == nil then entry else clash
	end

	return entry
end

local function load(entry: Entry)
	entry.state = "loading"

	const ok, result = pcall(require, entry.module)
	if ok then
		entry.value = result
		entry.state = "loaded"
	else
		entry.state = "failed"
		entry.err = tostring(result)
		warn(`controller {entry.path} failed to load: {result}`)
	end
end

local function find(query: string): Entry
	local key = query

	if string.sub(query, 1, 1) == "@" then
		const slash = string.find(query, "/", 1, true)
		const name = if slash then string.sub(query, 2, slash - 1) else string.sub(query, 2)
		const base = aliases[name]

		if not base then
			error(`no alias called @{name}`, 3)
		end

		key = if slash then base .. string.sub(query, slash) else base
	end

	const found = bykey[key]

	if found == nil then
		error(`no controller found for "{query}"`, 3)
	end

	if found == clash then
		error(`more than one controller matches "{query}", use a longer path`, 3)
	end

	return found :: Entry
end

local function ready(entry: Entry): any
	if entry.state ~= "loaded" then
		error(`controller {entry.path} hasn't finished loading yet`, 3)
	end

	return entry.value
end

function Controllers.New(instances: { Instance })
	const modules: { ModuleScript } = {}
	const fresh: { Entry } = {}

	gather(instances, modules)

	-- register everything first so siblings can find each other whatever the order
	for _, module in modules do
		const entry = register(module)
		if entry then
			table.insert(fresh, entry)
		end
	end

	for _, entry in fresh do
		if entry.state == "idle" then
			load(entry)
		end
	end
end

function Controllers.Alias(map: { [string]: string })
	for name, path in map do
		aliases[name] = (string.gsub(path, "/+$", ""))
	end
end

function Controllers:GetController(query: string): any
	const entry = find(query)

	if entry.state == "idle" then
		load(entry)
	end

	if entry.state == "loading" then
		error(`controller {entry.path} is still loading, use Controllers:Use if two controllers need each other`, 2)
	end

	if entry.state == "failed" then
		error(`controller {entry.path} failed to load: {entry.err}`, 2)
	end

	return entry.value
end

function Controllers:Use(query: string): any
	const entry = find(query)

	if entry.state == "idle" then
		load(entry)
	end

	if entry.state == "failed" then
		error(`controller {entry.path} failed to load: {entry.err}`, 2)
	end

	if entry.state == "loaded" then
		return entry.value
	end

	-- still loading (circular), so hand back a stand in that forwards once it's done
	return setmetatable({}, {
		__index = function(_, key)
			return ready(entry)[key]
		end,
		__newindex = function(_, key, value)
			ready(entry)[key] = value
		end,
		__call = function(_, ...)
			return ready(entry)(...)
		end,
	})
end

function Controllers:CallMethod(name: string, ...: any)
	for _, entry in table.clone(entries) do
		if entry.state ~= "loaded" then
			continue
		end

		const value = entry.value

		if type(value) == "table" and type(value[name]) == "function" then
			value[name](value, ...)
		end
	end
end

function Controllers:SpawnMethod(name: string, ...: any)
	for _, entry in table.clone(entries) do
		if entry.state ~= "loaded" then
			continue
		end

		const value = entry.value

		if type(value) == "table" and type(value[name]) == "function" then
			task.spawn(value[name], value, ...)
		end
	end
end

return Controllers
