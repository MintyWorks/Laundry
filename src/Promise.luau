--!strict

export type Status = "Pending" | "Resolved" | "Rejected" | "Cancelled"

export type Resolver = (...any) -> ()
export type CancelRegister = (hook: () -> ()) -> boolean
export type Executor = (resolve: Resolver, reject: Resolver, onCancel: CancelRegister) -> ()

type Packed = { n: number, [number]: any }

type Consumer = {
	Child: PromiseData,
	Run: (parent: PromiseData) -> (),
}

type PromiseData = {
	_status: Status,
	_values: Packed,
	_consumers: number,
	_pending: { Consumer },
	_waiters: { thread },
	_cancelHooks: { () -> () },
	_parent: PromiseData?,
	_handled: boolean,
	_locked: boolean,
}

export type Promise<T = any> = {
	Then: (self: Promise<T>, onResolved: ((T) -> any)?, onRejected: ((any) -> any)?) -> Promise<any>,
	Catch: (self: Promise<T>, onRejected: (any) -> any) -> Promise<any>,
	Finally: (self: Promise<T>, callback: (status: Status, ...any) -> ()) -> Promise<T>,
	Tap: (self: Promise<T>, callback: (T) -> ()) -> Promise<T>,
	Timeout: (self: Promise<T>, seconds: number, rejection: any?) -> Promise<T>,
	Await: (self: Promise<T>) -> (boolean, ...any),
	AwaitStatus: (self: Promise<T>) -> ...any,
	Expect: (self: Promise<T>) -> T,
	Cancel: (self: Promise<T>) -> (),
	GetStatus: (self: Promise<T>) -> Status,
}

const Promise = {}
Promise.__index = Promise

const function geterr(message: any): any
	if type(message) == "string" then
		return debug.traceback(message, 2)
	end

	return message
end

const function make(): PromiseData
	return setmetatable({
		_status = "Pending",
		_values = table.pack(),
		_consumers = 0,
		_pending = {},
		_waiters = {},
		_cancelHooks = {},
		_handled = false,
		_locked = false,
	}, Promise) :: any
end

const function ispromise(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Promise
end

const function wrap(value: any): any
	if ispromise(value) then
		return value
	end

	return Promise.Resolve(value)
end

const function complain(self: PromiseData)
	if self._handled or self._status ~= "Rejected" then
		return
	end

	warn("Unhandled Promise rejection:\n" .. tostring(self._values[1]))
end

const function settle(self: PromiseData, status: Status, ...: any)
	if self._status ~= "Pending" then
		return
	end

	self._status = status
	self._values = table.pack(...)
	--self._values = { ... }
	self._cancelHooks = {}

	const consumers = self._pending
	const waiters = self._waiters
	self._pending = {}
	self._waiters = {}

	for _, consumer in consumers do
		task.defer(consumer.Run, self)
	end

	for _, thread in waiters do
		task.defer(thread, status, ...)
	end

	if status == "Rejected" and not self._handled then
		task.defer(complain, self)
	end
end

const function push(parent: PromiseData, consumer: Consumer)
	if parent._status == "Pending" then
		table.insert(parent._pending, consumer)
	elseif parent._status == "Cancelled" then
		task.defer(Promise.Cancel, consumer.Child)
	else
		task.defer(consumer.Run, parent)
	end
end

const function doresolve(self: PromiseData, ...: any)
	if self._status ~= "Pending" or self._locked then
		return
	end

	const first = ...

	if select("#", ...) == 1 and ispromise(first) then
		self._locked = true

		const link: any = Promise.Then(
			first,
			function(...)
				settle(self, "Resolved", ...)
			end,
			function(...)
				settle(self, "Rejected", ...)
			end
		)

		table.insert(self._cancelHooks, function()
			Promise.Cancel(link)
		end)

		return
	end

	settle(self, "Resolved", ...)
end

const function doreject(self: PromiseData, ...: any)
	if self._status ~= "Pending" or self._locked then
		return
	end

	settle(self, "Rejected", ...)
end

function Promise.New(executor: Executor): Promise
	--print("new promise")
	const self = make()

	const function resolve(...: any)
		doresolve(self, ...)
	end

	const function reject(...: any)
		doreject(self, ...)
	end

	const function onCancel(hook: () -> ()): boolean
		if self._status == "Cancelled" then
			return true
		end

		if self._status == "Pending" then
			table.insert(self._cancelHooks, hook)
		end

		return false
	end

	task.spawn(function()
		local results = table.pack(xpcall(executor, geterr, resolve, reject, onCancel))

		if not results[1] then
			reject(results[2])
		end
	end)

	return self :: any
end

function Promise.Is(value: any): boolean
	return ispromise(value)
end

function Promise.Resolve(...: any): Promise
	const first = ...

	if select("#", ...) == 1 and ispromise(first) then
		return first
	end

	const self = make()
	settle(self, "Resolved", ...)
	return self :: any
end

function Promise.Reject(...: any): Promise
	const self = make()
	settle(self, "Rejected", ...)
	return self :: any
end

function Promise.Try(callback: (...any) -> ...any, ...: any): Promise
	const args = table.pack(...)

	return Promise.New(function(resolve)
		resolve(callback(table.unpack(args, 1, args.n)))
	end)
end

function Promise.Promisify(callback: (...any) -> ...any): (...any) -> Promise
	return function(...: any): Promise
		return Promise.Try(callback, ...)
	end
end

function Promise.Delay(seconds: number): Promise
	return Promise.New(function(resolve, _, onCancel)
		const start = os.clock()

		const thread = task.delay(seconds, function()
			resolve(os.clock() - start)
		end)

		onCancel(function()
			pcall(task.cancel, thread)
		end)
	end)
end

function Promise.FromEvent(signal: any, predicate: ((...any) -> boolean)?): Promise
	return Promise.New(function(resolve, _, onCancel)
		local connection: any = nil
		local done = false

		connection = signal:Connect(function(...)
			if done or (predicate and not predicate(...)) then
				return
			end

			done = true

			if connection then
				connection:Disconnect()
			end

			resolve(...)
		end)

		if done then
			connection:Disconnect()
		end

		onCancel(function()
			done = true
			connection:Disconnect()
		end)
	end)
end

function Promise.All(promises: { any }): Promise
	return Promise.New(function(resolve, reject, onCancel)
		const total = #promises

		if total == 0 then
			resolve({})
			return
		end

		const results = table.create(total)
		const subs: { any } = {}
		local todo = total

		const function killall()
			for _, link in subs do
				link:Cancel()
			end
		end

		onCancel(killall)

		for index, item in promises do
			subs[index] = wrap(item):Then(function(value)
				results[index] = value
				todo -= 1

				if todo == 0 then
					resolve(results)
				end
			end, function(...)
				killall()
				reject(...)
			end)
		end
	end)
end

function Promise.AllSettled(promises: { any }): Promise
	return Promise.New(function(resolve)
		const total = #promises

		if total == 0 then
			resolve({})
			return
		end

		const results = table.create(total)
		local todo = total

		for index, item in promises do
			const link: any = wrap(item):Finally(function(status, value)
				results[index] = { Status = status, Value = value }
				todo -= 1

				if todo == 0 then
					resolve(results)
				end
			end)

			link._handled = true
		end
	end)
end

function Promise.Race(promises: { any }): Promise
	return Promise.New(function(resolve, reject, onCancel)
		if #promises == 0 then
			reject("Promise.Race needs at least one promise")
			return
		end

		const subs: { any } = {}

		const function killall()
			for _, link in subs do
				link:Cancel()
			end
		end

		onCancel(killall)

		for index, item in promises do
			subs[index] = wrap(item):Then(function(...)
				killall()
				resolve(...)
			end, function(...)
				killall()
				reject(...)
			end)
		end
	end)
end

function Promise.Any(promises: { any }): Promise
	return Promise.New(function(resolve, reject, onCancel)
		const total = #promises

		if total == 0 then
			reject("Promise.Any needs at least one promise")
			return
		end

		const errors = table.create(total)
		const subs: { any } = {}
		local todo = total

		const function killall()
			for _, link in subs do
				link:Cancel()
			end
		end

		onCancel(killall)

		for index, item in promises do
			subs[index] = wrap(item):Then(function(...)
				killall()
				resolve(...)
			end, function(reason)
				errors[index] = reason
				todo -= 1

				if todo == 0 then
					reject(errors)
				end
			end)
		end
	end)
end

function Promise.Retry(callback: (attempt: number) -> any, times: number, delay: number?): Promise
	return Promise.New(function(resolve, reject, onCancel)
		local attempt = 0
		local current: any = nil
		local timer: thread? = nil
		local run: () -> () = function() end

		const function fail(reason: any)
			if attempt > times then
				reject(reason)
			elseif delay and delay > 0 then
				timer = task.delay(delay, run)
			else
				run()
			end
		end

		run = function()
			attempt += 1
			current = Promise.Try(callback :: any, attempt)
			current:Then(resolve, fail)
		end

		onCancel(function()
			if current then
				current:Cancel()
			end

			if timer then
				pcall(task.cancel, timer)
			end
		end)

		run()
	end)
end

function Promise.Then(
	self: PromiseData,
	onResolved: ((...any) -> ...any)?,
	onRejected: ((...any) -> ...any)?
): Promise
	self._handled = true

	const child = make()
	child._parent = self
	self._consumers += 1

	push(self, {
		Child = child,
		Run = function(parent: PromiseData)
			if child._status ~= "Pending" then
				return
			end

			const resolved = parent._status == "Resolved"
			const handler = if resolved then onResolved else onRejected
			const values = parent._values

			if handler == nil then
				if resolved then
					doresolve(child, table.unpack(values, 1, values.n))
				else
					doreject(child, table.unpack(values, 1, values.n))
				end

				return
			end

			local results = table.pack(xpcall(handler, geterr, table.unpack(values, 1, values.n)))

			if results[1] then
				doresolve(child, table.unpack(results, 2, results.n))
			else
				doreject(child, results[2])
			end
		end,
	})

	return child :: any
end

function Promise.Catch(self: PromiseData, onRejected: (...any) -> ...any): Promise
	return Promise.Then(self, nil, onRejected)
end

function Promise.Finally(self: PromiseData, callback: (status: Status, ...any) -> ()): Promise
	self._handled = true

	const child = make()
	child._parent = self
	self._consumers += 1

	table.insert(child._cancelHooks, function()
		callback("Cancelled")
	end)

	push(self, {
		Child = child,
		Run = function(parent: PromiseData)
			if child._status ~= "Pending" then
				return
			end

			const values = parent._values
			local ok, err = xpcall(callback, geterr, parent._status, table.unpack(values, 1, values.n))

			if not ok then
				doreject(child, err)
			elseif parent._status == "Resolved" then
				settle(child, "Resolved", table.unpack(values, 1, values.n))
			else
				settle(child, "Rejected", table.unpack(values, 1, values.n))
			end
		end,
	})

	return child :: any
end

function Promise.Tap(self: PromiseData, callback: (...any) -> ()): Promise
	return Promise.Then(self, function(...)
		callback(...)
		return ...
	end)
end

function Promise.Timeout(self: PromiseData, seconds: number, rejection: any?): Promise
	const timer = Promise.Then(Promise.Delay(seconds) :: any, function()
		return Promise.Reject(if rejection == nil then "Promise timed out" else rejection)
	end)

	return Promise.Race({ self, timer })
end

function Promise.AwaitStatus(self: PromiseData): ...any
	self._handled = true

	if self._status == "Pending" then
		table.insert(self._waiters, coroutine.running())
		return coroutine.yield()
	end

	if self._status == "Cancelled" then
		return "Cancelled"
	end

	return self._status, table.unpack(self._values, 1, self._values.n)
end

function Promise.Await(self: PromiseData): (boolean, ...any)
	local results = table.pack(Promise.AwaitStatus(self))
	const status = results[1]

	if status == "Resolved" then
		return true, table.unpack(results, 2, results.n)
	elseif status == "Rejected" then
		return false, table.unpack(results, 2, results.n)
	end

	return false, "Promise was cancelled"
end

function Promise.Expect(self: PromiseData): ...any
	local results = table.pack(Promise.Await(self))

	if results[1] then
		return table.unpack(results, 2, results.n)
	end

	error(results[2], 0)
end

function Promise.Cancel(self: PromiseData)
	if self._status ~= "Pending" then
		return
	end

	self._status = "Cancelled"
	--warn("cancelled", self._status)

	const hooks = self._cancelHooks
	const consumers = self._pending
	const waiters = self._waiters
	self._cancelHooks = {}
	self._pending = {}
	self._waiters = {}

	for _, consumer in consumers do
		Promise.Cancel(consumer.Child)
	end

	for _, thread in waiters do
		task.defer(thread, "Cancelled")
	end

	for _, hook in hooks do
		task.spawn(hook)
	end

	const parent = self._parent

	if parent and parent._status == "Pending" then
		parent._consumers -= 1

		if parent._consumers <= 0 and #parent._waiters == 0 then
			Promise.Cancel(parent)
		end
	end
end

function Promise.GetStatus(self: PromiseData): Status
	return self._status
end

return Promise
