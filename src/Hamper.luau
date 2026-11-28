--!strict

type Entry = {
	Item: any,
	Method: string?,
	Key: any?,
}

type HamperData = {
	_entries: { Entry },
	_keys: { [any]: Entry },
	_destroyed: boolean,
}

export type Hamper = {
	Add: <T>(self: Hamper, item: T, method: string?, key: any?) -> T,
	AddPromise: <T>(self: Hamper, promise: T) -> T,
	Connect: (self: Hamper, signal: any, callback: (...any) -> (), key: any?) -> any,
	Delay: (self: Hamper, seconds: number, callback: () -> (), key: any?) -> thread,
	Spawn: (self: Hamper, callback: () -> (), key: any?) -> thread,
	Extend: (self: Hamper, key: any?) -> Hamper,
	Get: (self: Hamper, key: any) -> any,
	Has: (self: Hamper, key: any) -> boolean,
	Remove: (self: Hamper, key: any) -> boolean,
	Detach: (self: Hamper, key: any) -> any,
	Clean: (self: Hamper) -> (),
	Destroy: (self: Hamper) -> (),
	LinkToInstance: (self: Hamper, instance: Instance) -> any,
	Count: (self: Hamper) -> number,
	IsDestroyed: (self: Hamper) -> boolean,
}

const methods = { "Destroy", "Disconnect", "Cancel", "Clean" }
const linkkey = {}
--const linkkey = newproxy(true)

const Hamper = {}
Hamper.__index = Hamper

const function findmethod(item: any): string?
	for _, name in methods do
		if typeof(item[name]) == "function" then
			return name
		end
	end

	return nil
end

const function check(item: any, method: string?)
	const kind = typeof(item)

	if kind == "function" or kind == "thread" or kind == "RBXScriptConnection" or kind == "Instance" then
		return
	end

	if kind ~= "table" then
		error(`Hamper cannot clean a {kind}`, 3)
	end

	if method then
		if typeof(item[method]) ~= "function" then
			error(`Hamper item has no {method} method`, 3)
		end
	elseif not findmethod(item) then
		error("Hamper item needs a Destroy, Disconnect, Cancel or Clean method, or pass the method name", 3)
	end
end

const function kill(item: any, method: string?)
	const kind = typeof(item)

	if kind == "function" then
		item()
	elseif kind == "thread" then
		pcall(task.cancel, item)
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	else
		const name = method or findmethod(item)

		if name then
			item[name](item)
		end
	end
end

const function trykill(item: any, method: string?)
	local ok, msg = pcall(kill, item, method)

	if not ok then
		warn(debug.traceback(tostring(msg), 2))
	end
end

const function grab(self: HamperData, key: any): Entry?
	const entry = self._keys[key]

	for i = #self._entries, 1, -1 do
		const found = self._entries[i]
		const match = if entry ~= nil then found == entry else found.Item == key

		if match then
			table.remove(self._entries, i)

			if found.Key ~= nil then
				self._keys[found.Key] = nil
			end

			return found
		end
	end

	return nil
end

function Hamper.New(): Hamper
	return setmetatable({
		_entries = {},
		_keys = {},
		_destroyed = false,
	}, Hamper) :: any
end

function Hamper.Add(self: HamperData, item: any, method: string?, key: any?): any
	check(item, method)
	--print("add", item)

	if self._destroyed then
		trykill(item, method)
		return item
	end

	if key ~= nil then
		Hamper.Remove(self, key)
	end

	const entry: Entry = { Item = item, Method = method, Key = key }
	table.insert(self._entries, entry)

	if key ~= nil then
		self._keys[key] = entry
	end

	return item
end

function Hamper.AddPromise(self: HamperData, promise: any): any
	if promise:GetStatus() ~= "Pending" then
		return promise
	end

	Hamper.Add(self, promise, "Cancel")

	const function drop()
		Hamper.Detach(self, promise)
	end

	promise:Then(drop, drop)
	--promise:Finally(drop)

	return promise
end

function Hamper.Connect(self: HamperData, signal: any, callback: (...any) -> (), key: any?): any
	const conn = signal:Connect(callback)
	return Hamper.Add(self, conn, "Disconnect", key)
end

function Hamper.Delay(self: HamperData, seconds: number, callback: () -> (), key: any?): thread
	const id = if key ~= nil then key else {}

	const thread = task.delay(seconds, function()
		Hamper.Detach(self, id)
		callback()
	end)

	Hamper.Add(self, thread, nil, id)

	return thread
end

function Hamper.Spawn(self: HamperData, callback: () -> (), key: any?): thread
	const id = if key ~= nil then key else {}

	const thread = coroutine.create(function()
		callback()
		Hamper.Detach(self, id)
	end)

	Hamper.Add(self, thread, nil, id)

	--task.defer(thread)
	if coroutine.status(thread) == "suspended" then
		task.spawn(thread)
	end

	return thread
end

function Hamper.Extend(self: HamperData, key: any?): Hamper
	const kid = Hamper.New()
	Hamper.Add(self, kid, "Destroy", key)
	return kid
end

function Hamper.Get(self: HamperData, key: any): any
	const entry = self._keys[key]
	return if entry then entry.Item else nil
end

function Hamper.Has(self: HamperData, key: any): boolean
	if self._keys[key] ~= nil then
		return true
	end

	for _, entry in self._entries do
		if entry.Item == key then
			return true
		end
	end

	return false
end

function Hamper.Remove(self: HamperData, key: any): boolean
	const entry = grab(self, key)

	if entry == nil then
		return false
	end

	trykill(entry.Item, entry.Method)

	return true
end

function Hamper.Detach(self: HamperData, key: any): any
	const entry = grab(self, key)
	return if entry then entry.Item else nil
end

function Hamper.Clean(self: HamperData)
	const entries = self._entries
	self._entries = {}
	self._keys = {}
	--warn(#entries)

	for i = #entries, 1, -1 do
		const entry = entries[i]
		trykill(entry.Item, entry.Method)
	end
end

function Hamper.Destroy(self: HamperData)
	self._destroyed = true
	Hamper.Clean(self)
end

function Hamper.LinkToInstance(self: HamperData, instance: Instance): any
	const conn = instance.Destroying:Connect(function()
		Hamper.Destroy(self)
	end)

	return Hamper.Add(self, conn, nil, linkkey)
end

function Hamper.Count(self: HamperData): number
	return #self._entries
end

function Hamper.IsDestroyed(self: HamperData): boolean
	return self._destroyed
end

return Hamper
