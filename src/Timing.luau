--!strict

type TimerData = {
	Active: boolean,
	_thread: thread?,
}

export type Timer = {
	Active: boolean,
	Cancel: (self: Timer) -> (),
}

type DebouncedData = {
	_seconds: number,
	_callback: (...any) -> (),
	_args: { n: number, [number]: any }?,
	_thread: thread?,
}

export type Debounced = {
	Call: (self: Debounced, ...any) -> (),
	Flush: (self: Debounced) -> (),
	Cancel: (self: Debounced) -> (),
	IsPending: (self: Debounced) -> boolean,
}

type ThrottledData = {
	_seconds: number,
	_callback: (...any) -> (),
	_ready: number,
}

export type Throttled = {
	Call: (self: Throttled, ...any) -> boolean,
	Reset: (self: Throttled) -> (),
}

const Timer = {}
Timer.__index = Timer

const Debounced = {}
Debounced.__index = Debounced

const Throttled = {}
Throttled.__index = Throttled

const Timing = {}

function Timer.Cancel(self: TimerData)
	if not self.Active then
		return
	end

	self.Active = false

	if self._thread then
		pcall(task.cancel, self._thread)
		self._thread = nil
	end
end

function Timing.After(seconds: number, callback: () -> ()): Timer
	const timer: TimerData = setmetatable({ Active = true, _thread = nil }, Timer) :: any

	timer._thread = task.delay(seconds, function()
		timer.Active = false
		timer._thread = nil
		callback()
	end)

	return timer :: any
end

function Timing.Every(seconds: number, callback: (dt: number) -> ()): Timer
	const timer: TimerData = setmetatable({ Active = true, _thread = nil }, Timer) :: any

	timer._thread = task.spawn(function()
		local prev = os.clock()

		while timer.Active do
			task.wait(seconds)

			if not timer.Active then
				break
			end

			const now = os.clock()
			task.spawn(callback, now - prev)
			prev = now
		end
	end)

	return timer :: any
end

function Debounced.Call(self: DebouncedData, ...: any)
	if self._thread then
		pcall(task.cancel, self._thread)
	end

	self._args = table.pack(...)

	self._thread = task.delay(self._seconds, function()
		const args = self._args
		self._thread = nil
		self._args = nil

		if args then
			self._callback(table.unpack(args, 1, args.n))
		end
	end)
end

function Debounced.Flush(self: DebouncedData)
	const args = self._args

	if self._thread then
		pcall(task.cancel, self._thread)
	end

	self._thread = nil
	self._args = nil

	if args then
		self._callback(table.unpack(args, 1, args.n))
	end
end

function Debounced.Cancel(self: DebouncedData)
	if self._thread then
		pcall(task.cancel, self._thread)
	end

	self._thread = nil
	self._args = nil
end

function Debounced.IsPending(self: DebouncedData): boolean
	return self._thread ~= nil
end

function Throttled.Call(self: ThrottledData, ...: any): boolean
	const now = os.clock()

	if now < self._ready then
		return false
	end

	--self._ready = now
	self._ready = now + self._seconds
	self._callback(...)

	return true
end

function Throttled.Reset(self: ThrottledData)
	self._ready = 0
end

function Timing.Debounce(seconds: number, callback: (...any) -> ()): Debounced
	return setmetatable({
		_seconds = seconds,
		_callback = callback,
		_args = nil,
		_thread = nil,
	}, Debounced) :: any
end

function Timing.Throttle(seconds: number, callback: (...any) -> ()): Throttled
	return setmetatable({
		_seconds = seconds,
		_callback = callback,
		_ready = 0,
	}, Throttled) :: any
end

return Timing
