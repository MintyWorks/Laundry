--!strict

type CooldownData = {
	Duration: number,
	_ready: { [any]: number },
}

export type Cooldown = {
	Duration: number,
	Use: (self: Cooldown, key: any?) -> boolean,
	IsReady: (self: Cooldown, key: any?) -> boolean,
	GetRemaining: (self: Cooldown, key: any?) -> number,
	Reset: (self: Cooldown, key: any?) -> (),
	Clear: (self: Cooldown) -> (),
}

const none = {}

const Cooldown = {}
Cooldown.__index = Cooldown

function Cooldown.New(duration: number): Cooldown
	return setmetatable({
		Duration = duration,
		_ready = {},
	}, Cooldown) :: any
end

function Cooldown.IsReady(self: CooldownData, key: any?): boolean
	const ready = self._ready[if key == nil then none else key]
	return ready == nil or os.clock() >= ready
end

function Cooldown.Use(self: CooldownData, key: any?): boolean
	const id = if key == nil then none else key
	const now = os.clock()
	const ready = self._ready[id]

	if ready ~= nil and now < ready then
		return false
	end

	self._ready[id] = now + self.Duration
	--print(id, now)

	return true
end

function Cooldown.GetRemaining(self: CooldownData, key: any?): number
	const ready = self._ready[if key == nil then none else key]

	if ready == nil then
		return 0
	end

	return math.max(0, ready - os.clock())
end

function Cooldown.Reset(self: CooldownData, key: any?)
	self._ready[if key == nil then none else key] = nil
end

function Cooldown.Clear(self: CooldownData)
	self._ready = {}
end

return Cooldown
