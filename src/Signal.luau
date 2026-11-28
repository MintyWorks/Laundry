--!strict

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

type ConnectionData = {
	Connected: boolean,
	_callback: (...any) -> (),
	_once: boolean,
	_signal: SignalData,
}

type SignalData = {
	_connections: { ConnectionData },
	_waiting: { thread },
	_firing: number,
	_dirty: boolean,
	_destroyed: boolean,
}

export type Signal<T... = ...any> = {
	Connect: (self: Signal<T...>, callback: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, callback: (T...) -> ()) -> Connection,
	Wait: (self: Signal<T...>) -> T...,
	Fire: (self: Signal<T...>, T...) -> (),
	DisconnectAll: (self: Signal<T...>) -> (),
	GetConnectionCount: (self: Signal<T...>) -> number,
	Destroy: (self: Signal<T...>) -> (),
}

const Connection = {}
Connection.__index = Connection

const Signal = {}
Signal.__index = Signal

const function tidy(self: SignalData)
	const live: { ConnectionData } = {}

	for _, connection in self._connections do
		if connection.Connected then
			table.insert(live, connection)
		end
	end

	self._connections = live
	self._dirty = false
end

function Connection.Disconnect(self: ConnectionData)
	if not self.Connected then
		return
	end

	self.Connected = false

	const signal = self._signal

	if signal._firing == 0 then
		const index = table.find(signal._connections, self)

		if index then
			table.remove(signal._connections, index)
		end
	else
		signal._dirty = true
	end
end

function Signal.New(): Signal
	return setmetatable({
		_connections = {},
		_waiting = {},
		_firing = 0,
		_dirty = false,
		_destroyed = false,
	}, Signal) :: any
end

function Signal.Connect(self: SignalData, callback: (...any) -> ()): Connection
	const connection: ConnectionData = setmetatable({
		Connected = not self._destroyed,
		_callback = callback,
		_once = false,
		_signal = self,
	}, Connection) :: any

	if not self._destroyed then
		table.insert(self._connections, connection)
		--table.insert(self._connections, 1, connection)
	end

	return connection :: any
end

function Signal.Once(self: SignalData, callback: (...any) -> ()): Connection
	const connection = Signal.Connect(self, callback)
	const data: ConnectionData = connection :: any
	data._once = true
	return connection
end

function Signal.Wait(self: SignalData): ...any
	table.insert(self._waiting, coroutine.running())
	return coroutine.yield()
end

function Signal.Fire(self: SignalData, ...: any)
	if self._destroyed then
		return
	end

	self._firing += 1
	--print("fire", #self._connections)

	const connections = self._connections
	const count = #connections

	for index = 1, count do
		const connection = connections[index]

		if connection.Connected then
			if connection._once then
				connection.Connected = false
				self._dirty = true
			end

			task.spawn(connection._callback, ...)
		end
	end

	self._firing -= 1

	if self._firing == 0 and self._dirty then
		tidy(self)
	end

	if #self._waiting > 0 then
		const waiting = self._waiting
		self._waiting = {}

		for _, thread in waiting do
			task.spawn(thread, ...)
		end
	end
end

function Signal.DisconnectAll(self: SignalData)
	for _, connection in self._connections do
		connection.Connected = false
	end

	self._connections = {}
	self._dirty = false
end

function Signal.GetConnectionCount(self: SignalData): number
	local count = 0

	for _, connection in self._connections do
		if connection.Connected then
			count += 1
		end
	end

	return count
end

function Signal.Destroy(self: SignalData)
	Signal.DisconnectAll(self)
	--self._connections = nil
	self._destroyed = true
end

return Signal
