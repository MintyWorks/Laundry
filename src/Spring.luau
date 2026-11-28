--!strict

type SpringData = {
	Speed: number,
	Damping: number,
	_position: any,
	_velocity: any,
	_target: any,
}

export type Spring = {
	Speed: number,
	Damping: number,
	SetTarget: (self: Spring, target: any) -> (),
	Impulse: (self: Spring, vel: any) -> (),
	Snap: (self: Spring, value: any) -> (),
	Step: (self: Spring, dt: number) -> any,
	Get: (self: Spring) -> any,
	GetTarget: (self: Spring) -> any,
	GetVelocity: (self: Spring) -> any,
	IsSettled: (self: Spring, eps: number?) -> boolean,
}

const Spring = {}
Spring.__index = Spring

const function mag(value: any): number
	const kind = typeof(value)

	if kind == "number" then
		return math.abs(value)
	end

	if kind == "vector" then
		return vector.magnitude(value)
	end

	return value.Magnitude
end

function Spring.New(initial: any, speed: number?, damping: number?): Spring
	--local speed = speed or 12
	return setmetatable({
		Speed = speed or 10,
		Damping = damping or 1,
		_position = initial,
		_velocity = initial * 0,
		_target = initial,
	}, Spring) :: any
end

function Spring.SetTarget(self: SpringData, target: any)
	self._target = target
end

function Spring.Impulse(self: SpringData, vel: any)
	self._velocity += vel
end

function Spring.Snap(self: SpringData, value: any)
	self._position = value
	self._target = value
	self._velocity = value * 0
end

function Spring.Step(self: SpringData, dt: number): any
	const w = self.Speed
	const z = self.Damping

	if w <= 0 or dt <= 0 then
		return self._position
	end

	const off = self._position - self._target
	const vel = self._velocity

	local newoff: any
	local newvel: any

	if math.abs(z - 1) < 1e-4 then
		const decay = math.exp(-w * dt)
		const carry = vel + off * w
		newoff = (off + carry * dt) * decay
		newvel = (vel - carry * (w * dt)) * decay
	elseif z < 1 then
		const damped = w * math.sqrt(1 - z * z)
		const decay = math.exp(-z * w * dt)
		const cos = math.cos(damped * dt)
		const sin = math.sin(damped * dt)
		const zw = z * w
		const b = (vel + off * zw) * (1 / damped)
		newoff = (off * cos + b * sin) * decay
		newvel = ((b * damped - off * zw) * cos - (b * zw + off * damped) * sin) * decay
	else
		const root = math.sqrt(z * z - 1)
		const r1 = -w * (z - root)
		const r2 = -w * (z + root)
		const c1 = (vel - off * r2) * (1 / (r1 - r2))
		const c2 = off - c1
		const e1 = math.exp(r1 * dt)
		const e2 = math.exp(r2 * dt)
		newoff = c1 * e1 + c2 * e2
		newvel = c1 * (r1 * e1) + c2 * (r2 * e2)
	end

	--print(newoff, newvel)
	self._position = self._target + newoff
	self._velocity = newvel

	return self._position
end

function Spring.Get(self: SpringData): any
	return self._position
end

function Spring.GetTarget(self: SpringData): any
	return self._target
end

function Spring.GetVelocity(self: SpringData): any
	return self._velocity
end

function Spring.IsSettled(self: SpringData, eps: number?): boolean
	const limit = eps or 1e-3
	return mag(self._position - self._target) < limit and mag(self._velocity) < limit
end

return Spring
