--!strict

const Hamper = require("./Hamper")
const Signal = require("./Signal")

type StateData = {
	Changed: Signal.Signal<any, any>,
	_value: any,
	_readonly: boolean,
	_hamper: Hamper.Hamper,
}

export type State<T> = {
	Changed: Signal.Signal<T, T>,
	Get: (self: State<T>) -> T,
	Set: (self: State<T>, value: T) -> (),
	Update: (self: State<T>, updater: (T) -> T) -> (),
	Observe: (self: State<T>, callback: (value: T, previous: T) -> (), immediate: boolean?) -> Signal.Connection,
	Destroy: (self: State<T>) -> (),
}

const State = {}
State.__index = State

const function put(self: StateData, value: any)
	const previous = self._value

	if previous == value then
		return
	end

	self._value = value
	--print("changed", previous, value)
	self.Changed:Fire(value, previous)
end

const function mk(value: any): StateData
	return setmetatable({
		Changed = Signal.New(),
		_value = value,
		_readonly = false,
		_hamper = Hamper.New(),
	}, State) :: any
end

function State.New<T>(initial: T): State<T>
	return mk(initial) :: any
end

function State.Computed<T>(sources: { any }, compute: (...any) -> T): State<T>
	const count = #sources

	const function calc(): any
		const values = table.create(count)

		for index, source in sources do
			values[index] = source:Get()
		end

		return compute(table.unpack(values, 1, count))
	end

	const self = mk(calc())
	self._readonly = true

	for _, source in sources do
		self._hamper:Connect(source.Changed, function()
			put(self, calc())
		end)
	end

	return self :: any
end

function State.Get(self: StateData): any
	return self._value
end

function State.Set(self: StateData, value: any)
	if self._readonly then
		error("Computed state is read only", 2)
	end

	put(self, value)
end

function State.Update(self: StateData, updater: (any) -> any)
	State.Set(self, updater(self._value))
end

function State.Observe(
	self: StateData,
	callback: (value: any, previous: any) -> (),
	immediate: boolean?
): Signal.Connection
	if immediate then
		task.spawn(callback, self._value, self._value)
	end

	return self.Changed:Connect(callback)
end

function State.Destroy(self: StateData)
	self._hamper:Destroy()
	self.Changed:Destroy()
end

return State
