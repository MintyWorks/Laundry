--!strict

const RunService = game:GetService("RunService")

const Hamper = require("../Hamper")
const Pool = require("../Pool")
const Tweenies = require("./Tweenies")

export type Range = number | NumberRange

export type Config = {
	-- a BasePart (MeshPart, Part with a SpecialMesh...), a list of them to pick from, or a ParticleEmitter
	Template: Instance | { Instance },
	Parent: Instance?,
	Count: number?, -- default burst size
	Lifetime: Range?,
	Speed: Range?,
	Spread: number?, -- cone half angle in degrees
	Aim: Vector3?, -- emit direction, relative to the origin
	Radius: number?, -- spawn inside a sphere this big
	Gravity: Vector3?,
	Scale: { From: Range, To: Range }?, -- multiplies the template size
	Spin: Range?, -- degrees per second, rolled per axis
	Transparency: { From: number, To: number }?,
	Color: { From: Color3, To: Color3 }?,
	Easing: (Enum.EasingStyle | string | ((t: number) -> number))?,
	Direction: Enum.EasingDirection?,
	PoolSize: number?, -- idle parts kept around
	Max: number?, -- live particle cap
	Seed: number?,
}

export type Origin = CFrame | Vector3 | BasePart | Attachment | () -> CFrame | Vector3

export type Emitter = {
	Emit: (self: Emitter, origin: Origin, count: number?) -> (),
	Start: (self: Emitter, origin: Origin, rate: number) -> (),
	Stop: (self: Emitter) -> (),
	Clear: (self: Emitter) -> (),
	GetCount: (self: Emitter) -> number,
	Destroy: (self: Emitter) -> (),
}

type EmitterData = {
	_hamper: Hamper.Hamper,
	_pool: Pool.Pool<any>,
	_parent: Instance,
	_particle: boolean,
	_rng: Random,
	_count: number,
	_lifetime: Range,
	_speed: Range,
	_spread: number,
	_aim: Vector3,
	_radius: number,
	_gravity: Vector3,
	_scaleFrom: Range,
	_scaleTo: Range,
	_spin: Range,
	_fade: { From: number, To: number },
	_color: { From: Color3, To: Color3 }?,
	_easing: any,
	_direction: any,
	_max: number,
	_live: { [any]: any },
	_sizes: { [any]: Vector3 },
	_alive: number,
	_hostLife: number,
}

const Emitter = {}
Emitter.__index = Emitter

const function pick(range: Range, rng: Random): number
	if typeof(range) == "number" then
		return range
	end

	return rng:NextNumber(range.Min, range.Max)
end

const function resolve(origin: any): CFrame
	const kind = typeof(origin)

	if kind == "CFrame" then
		return origin
	elseif kind == "Vector3" then
		return CFrame.new(origin)
	elseif kind == "function" then
		return resolve(origin())
	elseif kind == "Instance" then
		if origin:IsA("Attachment") then
			return origin.WorldCFrame
		elseif origin:IsA("BasePart") then
			return origin.CFrame
		end
	end

	error(`Emitter cannot use a {kind} as an origin`, 3)
end

const function prepTemplate(part: BasePart): BasePart
	const clone = part:Clone()
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.CastShadow = false
	clone.Massless = true
	clone.Parent = nil
	return clone
end

function Emitter.New(config: Config): Emitter
	const hamper = Hamper.New()
	const rng = if config.Seed then Random.new(config.Seed) else Random.new()

	const raw = config.Template
	const templates: { Instance } = if typeof(raw) == "Instance" then { raw :: any } else (raw :: any)

	if #templates == 0 then
		error("Emitter needs a Template", 2)
	end

	const particle = templates[1]:IsA("ParticleEmitter")

	for _, template in templates do
		if template:IsA("ParticleEmitter") ~= particle then
			error("Emitter templates can't mix ParticleEmitters and parts", 2)
		end

		if not particle and not template:IsA("BasePart") then
			error(`Emitter template {template:GetFullName()} is not a BasePart`, 2)
		end
	end

	local hostLife = 0

	if particle then
		for _, template in templates do
			hostLife = math.max(hostLife, (template :: ParticleEmitter).Lifetime.Max)
		end
	end

	const self: EmitterData = setmetatable({
		_hamper = hamper,
		_pool = nil :: any,
		_parent = config.Parent or workspace,
		_particle = particle,
		_rng = rng,
		_count = config.Count or 10,
		_lifetime = config.Lifetime or 1,
		_speed = config.Speed or 10,
		_spread = config.Spread or 0,
		_aim = config.Aim or Vector3.yAxis,
		_radius = config.Radius or 0,
		_gravity = config.Gravity or Vector3.zero,
		_scaleFrom = if config.Scale then config.Scale.From else 1,
		_scaleTo = if config.Scale then config.Scale.To else 1,
		_spin = config.Spin or 0,
		_fade = config.Transparency or { From = 0, To = 1 },
		_color = config.Color,
		_easing = config.Easing or "Linear",
		_direction = config.Direction,
		_max = config.Max or 200,
		_live = {},
		_sizes = setmetatable({}, { __mode = "k" }) :: any,
		_alive = 0,
		_hostLife = hostLife,
	}, Emitter) :: any

	self._pool = Pool.New({
		Create = function()
			const template = templates[rng:NextInteger(1, #templates)]

			if particle then
				const host = Instance.new("Part")
				host.Anchored = true
				host.CanCollide = false
				host.CanQuery = false
				host.CanTouch = false
				host.CastShadow = false
				host.Transparency = 1
				host.Size = Vector3.one * 0.1

				const fx = template:Clone() :: ParticleEmitter
				fx.Enabled = false
				fx.Parent = host

				return host
			end

			const part = prepTemplate(template :: BasePart)
			self._sizes[part] = part.Size
			return part
		end,
		Reset = function(item)
			item.Parent = nil
		end,
		MaxSize = config.PoolSize or 100,
	})

	hamper:Add(function()
		Emitter.Clear(self)
		self._pool:Destroy()
	end)

	return self :: any
end

const function release(self: EmitterData, tween: any, part: any)
	if self._live[tween] then
		self._live[tween] = nil
		self._alive -= 1
	end

	self._pool:Release(part)
end

const function spawn(self: EmitterData, origin: CFrame)
	const rng = self._rng
	const part: BasePart = self._pool:Acquire()

	const life = math.max(0.01, pick(self._lifetime, rng))
	const speed = pick(self._speed, rng)

	-- random direction inside the cone around aim
	local aim = self._aim
	aim = if aim.Magnitude > 0 then aim.Unit else Vector3.yAxis

	const up = if math.abs(aim.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	const around = rng:NextNumber(0, math.pi * 2)
	const tilt = math.rad(self._spread) * math.sqrt(rng:NextNumber())

	const dir = (
		origin.Rotation
		* CFrame.lookAlong(Vector3.zero, aim, up)
		* CFrame.Angles(0, 0, around)
		* CFrame.Angles(tilt, 0, 0)
	).LookVector

	local start = origin.Position

	if self._radius > 0 then
		const offset = Vector3.new(
			rng:NextNumber(-1, 1),
			rng:NextNumber(-1, 1),
			rng:NextNumber(-1, 1)
		)

		if offset.Magnitude > 0 then
			start += offset.Unit * (self._radius * rng:NextNumber())
		end
	end

	const vel = dir * speed
	const gravity = self._gravity
	const finish = start + vel * life + gravity * (0.5 * life * life)

	-- quadratic bezier with this control point is exactly the ballistic arc
	const control = start + vel * (life * 0.5)

	const base = self._sizes[part]
	const from = base * pick(self._scaleFrom, rng)
	const to = base * pick(self._scaleTo, rng)

	const spin = Vector3.new(pick(self._spin, rng), pick(self._spin, rng), pick(self._spin, rng))
	const angle = Vector3.new(rng:NextNumber(0, 360), rng:NextNumber(0, 360), rng:NextNumber(0, 360))

	const goals: { [string]: any } = {
		Position = { From = start, To = finish, Bezier = if gravity ~= Vector3.zero then { control } else nil },
		Orientation = { From = angle, To = angle + spin * life },
		Size = { From = from, To = to },
		Transparency = { From = self._fade.From, To = self._fade.To },
	}

	if self._color then
		goals.Color = { From = self._color.From, To = self._color.To }
	end

	local tween: any

	tween = Tweenies.New(part, goals, {
		Time = life,
		Easing = self._easing,
		Direction = self._direction,
		OnComplete = function()
			release(self, tween, part)
		end,
	})

	self._live[tween] = part
	self._alive += 1
	tween:Start()
	part.Parent = self._parent
end

const function burst(self: EmitterData, origin: CFrame, count: number)
	if self._particle then
		const host: Part = self._pool:Acquire()
		host.CFrame = origin
		host.Parent = self._parent
		self._live[host] = host

		const fx = host:FindFirstChildWhichIsA("ParticleEmitter") :: ParticleEmitter
		fx:Emit(count)

		self._hamper:Delay(self._hostLife + 0.25, function()
			-- Clear may have already taken it back
			if self._live[host] then
				self._live[host] = nil
				self._pool:Release(host)
			end
		end)

		return
	end

	for _ = 1, count do
		if self._alive >= self._max then
			break
		end

		spawn(self, origin)
	end
end

function Emitter.Emit(self: EmitterData, origin: Origin, count: number?)
	burst(self, resolve(origin), count or self._count)
end

-- keeps emitting at rate per second, origin can be a function so it follows something
function Emitter.Start(self: EmitterData, origin: Origin, rate: number)
	local carry = 0

	self._hamper:Connect(RunService.Heartbeat, function(dt)
		carry += dt * rate
		const whole = math.floor(carry)

		if whole > 0 then
			carry -= whole
			burst(self, resolve(origin), whole)
		end
	end, "loop")
end

function Emitter.Stop(self: EmitterData)
	self._hamper:Remove("loop")
end

function Emitter.Clear(self: EmitterData)
	for key, part in self._live do
		if key ~= part then
			key:Destroy()
		end

		self._pool:Release(part)
	end

	table.clear(self._live)
	self._alive = 0
end

function Emitter.GetCount(self: EmitterData): number
	return self._alive
end

function Emitter.Destroy(self: EmitterData)
	self._hamper:Destroy()
end

return Emitter
