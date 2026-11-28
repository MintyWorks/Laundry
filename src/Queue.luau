--!strict

type QueueData = {
	_items: { [number]: any },
	_first: number,
	_last: number,
}

export type Queue<T> = {
	Push: (self: Queue<T>, value: T) -> (),
	PushFront: (self: Queue<T>, value: T) -> (),
	Pop: (self: Queue<T>) -> T?,
	PopBack: (self: Queue<T>) -> T?,
	Peek: (self: Queue<T>) -> T?,
	PeekBack: (self: Queue<T>) -> T?,
	Size: (self: Queue<T>) -> number,
	IsEmpty: (self: Queue<T>) -> boolean,
	Clear: (self: Queue<T>) -> (),
	ToArray: (self: Queue<T>) -> { T },
}

const Queue = {}
Queue.__index = Queue

function Queue.New<T>(): Queue<T>
	return setmetatable({
		_items = {},
		_first = 1,
		_last = 0,
	}, Queue) :: any
end

function Queue.FromArray<T>(values: { T }): Queue<T>
	const self: QueueData = Queue.New() :: any

	for _, value in values do
		Queue.Push(self, value)
	end

	return self :: any
end

function Queue.Push(self: QueueData, value: any)
	self._last += 1
	self._items[self._last] = value
end

function Queue.PushFront(self: QueueData, value: any)
	self._first -= 1
	self._items[self._first] = value
end

function Queue.Pop(self: QueueData): any
	if self._first > self._last then
		return nil
	end

	const value = self._items[self._first]
	--print("poppped", value)
	self._items[self._first] = nil
	self._first += 1

	if self._first > self._last then
		self._first = 1
		self._last = 0
	end

	return value
end

function Queue.PopBack(self: QueueData): any
	if self._first > self._last then
		return nil
	end

	const value = self._items[self._last]
	self._items[self._last] = nil
	self._last -= 1

	if self._first > self._last then
		self._first = 1
		self._last = 0
	end

	return value
end

function Queue.Peek(self: QueueData): any
	return self._items[self._first]
end

function Queue.PeekBack(self: QueueData): any
	return self._items[self._last]
end

function Queue.Size(self: QueueData): number
	return self._last - self._first + 1
end

function Queue.IsEmpty(self: QueueData): boolean
	return self._first > self._last
end

function Queue.Clear(self: QueueData)
	self._items = {}
	self._first = 1
	self._last = 0
end

function Queue.ToArray(self: QueueData): { any }
	const result = table.create(self._last - self._first + 1)

	for index = self._first, self._last do
		table.insert(result, self._items[index])
	end

	return result
end

return Queue
