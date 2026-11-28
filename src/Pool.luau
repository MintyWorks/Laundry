--!strict

export type PoolOptions<T> = {
	Create: () -> T,
	Reset: ((item: T) -> ())?,
	Destroy: ((item: T) -> ())?,
	MaxSize: number?,
	Prewarm: number?,
}

type PoolData = {
	_create: () -> any,
	_reset: ((item: any) -> ())?,
	_destroy: (item: any) -> (),
	_maxSize: number,
	_idle: { any },
	_idleSet: { [any]: boolean },
}

export type Pool<T> = {
	Acquire: (self: Pool<T>) -> T,
	Release: (self: Pool<T>, item: T) -> (),
	GetIdleCount: (self: Pool<T>) -> number,
	Clear: (self: Pool<T>) -> (),
	Destroy: (self: Pool<T>) -> (),
}

const Pool = {}
Pool.__index = Pool

const function defdestroy(item: any)
	if typeof(item) == "Instance" then
		item:Destroy()
	elseif type(item) == "table" and typeof(item.Destroy) == "function" then
		item:Destroy()
	end
end

function Pool.New<T>(options: PoolOptions<T>): Pool<T>
	const self: PoolData = setmetatable({
		_create = options.Create,
		_reset = options.Reset,
		_destroy = options.Destroy or defdestroy,
		_maxSize = options.MaxSize or math.huge,
		_idle = {},
		_idleSet = {},
	}, Pool) :: any

	if options.Prewarm then
		for _ = 1, math.min(options.Prewarm, self._maxSize) do
			const item = self._create()
			table.insert(self._idle, item)
			self._idleSet[item] = true
		end
	end

	return self :: any
end

function Pool.Acquire(self: PoolData): any
	const item = table.remove(self._idle)

	if item == nil then
		return self._create()
	end

	self._idleSet[item] = nil

	return item
end

function Pool.Release(self: PoolData, item: any)
	if self._idleSet[item] then
		return
	end

	if self._reset then
		self._reset(item)
	end

	--print(#self._idle)
	if #self._idle >= self._maxSize then
		self._destroy(item)
		return
	end

	table.insert(self._idle, item)
	self._idleSet[item] = true
end

function Pool.GetIdleCount(self: PoolData): number
	return #self._idle
end

function Pool.Clear(self: PoolData)
	const idle = self._idle
	self._idle = {}
	self._idleSet = {}

	for _, item in idle do
		self._destroy(item)
	end
end

function Pool.Destroy(self: PoolData)
	Pool.Clear(self)
end

return Pool
