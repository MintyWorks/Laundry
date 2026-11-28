--!strict

const RunService = game:GetService("RunService")

const Easing = require("../Easing")
const Maths = require("../Maths")
const Signal = require("../Signal")
const Colors = require("./Colors")

export type Options = {
	Time: number?,
	Delay: number?,
	Easing: (Enum.EasingStyle | string | ((t: number) -> number))?,
	Direction: Enum.EasingDirection?,
	Repeats: number?, -- extra runs, negative is forever
	Reverses: boolean?,
	FPS: number?, -- caps how often the tween updates
	OnComplete: (() -> ())?,
}

export type Status = "Idle" | "Playing" | "Paused" | "Completed" | "Destroyed"

export type Tweenies = {
	State: Status,
	Target: any,
	Updated: Signal.Signal<number>,
	Completed: Signal.Signal,
	Start: (self: Tweenies) -> Tweenies,
	Stop: (self: Tweenies) -> Tweenies,
	Reset: (self: Tweenies) -> Tweenies,
	Finish: (self: Tweenies) -> Tweenies,
	Wait: (self: Tweenies) -> (),
	Destroy: (self: Tweenies) -> (),
}

type Lerper = (a: any, b: any, t: number, aux: any) -> any

type Prop = {
	name: string,
	mode: number, -- 0 property, 1 attribute, 2 pivot, 3 scale
	from: any,
	to: any,
	lerp: Lerper,
	aux: any,
	points: { any }?,
	cframe: boolean,
	hasFrom: boolean,
}

type TweenData = {
	State: Status,
	Target: any,
	_goals: { [string]: any },
	_props: { Prop }?,
	_time: number,
	_delay: number,
	_delayLeft: number,
	_repeats: number,
	_repeatsLeft: number,
	_reverses: boolean,
	_back: boolean,
	_ease: Easing.EaseFn,
	_interval: number,
	_acc: number,
	_t: number,
	_running: boolean,
	_listed: boolean,
	_waiting: { thread }?,
	_onComplete: (() -> ())?,
}

const Tweenies = {}

Tweenies.Defaults = {
	Time = 1,
	Delay = 0,
	Repeats = 0,
	Reverses = false,
	Easing = "QuadOut" :: any,
}

const active: { TweenData } = {}
local conn: RBXScriptConnection? = nil

const function lerpNumber(a: any, b: any, t: number): any
	return a + (b - a) * t
end

const function lerpMethod(a: any, b: any, t: number): any
	return a:Lerp(b, t)
end

const function numberAt(seq: NumberSequence, t: number): number
	const points = seq.Keypoints
	const count = #points

	if t <= points[1].Time then
		return points[1].Value
	end

	for i = 1, count - 1 do
		const a = points[i]
		const b = points[i + 1]

		if t <= b.Time then
			const span = b.Time - a.Time
			return a.Value + (b.Value - a.Value) * (if span > 0 then (t - a.Time) / span else 1)
		end
	end

	return points[count].Value
end

-- sequences get resampled on the union of both keypoint times
const function sequenceTimes(a: any, b: any): { number }
	const seen: { [number]: boolean } = {}
	const times: { number } = {}

	for _, seq in { a, b } do
		for _, point in seq.Keypoints do
			if not seen[point.Time] then
				seen[point.Time] = true
				table.insert(times, point.Time)
			end
		end
	end

	table.sort(times)

	-- sequences cap out at 20 keypoints
	while #times > 20 do
		table.remove(times, #times - 1)
	end

	return times
end

const function lerpNumberSequence(a: any, b: any, t: number, times: any): any
	const points = {}

	for _, time in times do
		table.insert(
			points,
			NumberSequenceKeypoint.new(
				time,
				numberAt(a, time) + (numberAt(b, time) - numberAt(a, time)) * t
			)
		)
	end

	return NumberSequence.new(points)
end

const function lerpColorSequence(a: any, b: any, t: number, times: any): any
	const points = {}

	for _, time in times do
		table.insert(
			points,
			ColorSequenceKeypoint.new(
				time,
				Colors.Lerp(Colors.Sample(a, time), Colors.Sample(b, time), t)
			)
		)
	end

	return ColorSequence.new(points)
end

const lerps: { [string]: Lerper } = {
	number = lerpNumber,
	Vector2 = lerpNumber,
	Vector3 = lerpNumber,
	vector = lerpNumber,
	CFrame = lerpMethod,
	UDim2 = lerpMethod,
	Color3 = function(a, b, t)
		return Colors.Lerp(a, b, t)
	end,
	UDim = function(a, b, t)
		return UDim.new(a.Scale + (b.Scale - a.Scale) * t, a.Offset + (b.Offset - a.Offset) * t)
	end,
	Rect = function(a, b, t)
		return Rect.new(a.Min:Lerp(b.Min, t), a.Max:Lerp(b.Max, t))
	end,
	NumberRange = function(a, b, t)
		return NumberRange.new(a.Min + (b.Min - a.Min) * t, a.Max + (b.Max - a.Max) * t)
	end,
	string = function(a, b, t)
		-- progressively overwrites a with b, so from "" it's a typewriter
		const total = utf8.len(b) or #b
		const count = math.floor(total * t)
		const cut = utf8.offset(b, count + 1) or #b + 1
		const rest = utf8.offset(a, count + 1) or #a + 1
		return b:sub(1, cut - 1) .. a:sub(rest)
	end,
	NumberSequence = lerpNumberSequence,
	ColorSequence = lerpColorSequence,
}

const function read(target: any, prop: Prop): any
	const mode = prop.mode

	if mode == 0 then
		return target[prop.name]
	elseif mode == 1 then
		return target:GetAttribute(prop.name)
	elseif mode == 2 then
		return target:GetPivot()
	end

	return target:GetScale()
end

const function write(target: any, prop: Prop, value: any)
	const mode = prop.mode

	if mode == 0 then
		target[prop.name] = value
	elseif mode == 1 then
		target:SetAttribute(prop.name, value)
	elseif mode == 2 then
		target:PivotTo(value)
	else
		target:ScaleTo(value)
	end
end

const function curve(prop: Prop, e: number): any
	const pts = prop.points :: { any }
	const count = #pts
	local value: any

	if count == 3 then
		const u = 1 - e
		value = pts[1] * (u * u) + pts[2] * (2 * u * e) + pts[3] * (e * e)
	elseif count == 4 then
		const u = 1 - e
		value = pts[1] * (u * u * u)
			+ pts[2] * (3 * u * u * e)
			+ pts[3] * (3 * u * e * e)
			+ pts[4] * (e * e * e)
	else
		value = Maths.Bezier(pts, e)
	end

	if prop.cframe then
		return prop.from.Rotation:Lerp(prop.to.Rotation, e) + value
	end

	return value
end

const function evaluate(prop: Prop, e: number): any
	if prop.points then
		return curve(prop, e)
	elseif e == 1 then
		return prop.to
	elseif e == 0 then
		return prop.from
	end

	return prop.lerp(prop.from, prop.to, e, prop.aux)
end

const function prepare(self: TweenData)
	const target = self.Target
	const isInstance = typeof(target) == "Instance"
	const props: { Prop } = {}

	for name, spec in self._goals do
		local to: any = spec
		local from: any = nil
		local ctrl: any = nil

		if type(spec) == "table" then
			to = spec.To
			from = spec.From
			ctrl = spec.Bezier
		end

		if to == nil then
			error(`Tweenies goal {name} has no target value`)
		end

		local mode = 0
		local key = name

		if isInstance then
			if name:sub(1, 1) == "@" then
				mode = 1
				key = name:sub(2)
			elseif name == "Pivot" and target:IsA("PVInstance") then
				mode = 2
			elseif name == "Scale" and target:IsA("Model") then
				mode = 3
			end
		end

		const prop: Prop = {
			name = key,
			mode = mode,
			from = from,
			to = to,
			lerp = lerpNumber,
			aux = nil,
			points = nil,
			cframe = false,
			hasFrom = from ~= nil,
		}

		if from == nil then
			from = read(target, prop)
			prop.from = from
		end

		if from == nil then
			error(`Tweenies cannot read {name} on {tostring(target)}`)
		end

		const kind = typeof(to)

		if typeof(from) ~= kind then
			error(`Tweenies {name} goes from {typeof(from)} to {kind}`)
		end

		const lerp = lerps[kind]

		if lerp == nil then
			error(`Tweenies cannot animate a {kind} ({name})`)
		end

		prop.lerp = lerp

		if kind == "NumberSequence" or kind == "ColorSequence" then
			prop.aux = sequenceTimes(from, to)
		end

		if ctrl ~= nil then
			const pts: { any } = {}

			if kind == "CFrame" then
				prop.cframe = true
				table.insert(pts, from.Position)
			elseif kind == "number" or kind == "Vector2" or kind == "Vector3" or kind == "vector" then
				table.insert(pts, from)
			else
				error(`Tweenies Bezier does not work on {kind} ({name})`)
			end

			for _, point in ctrl do
				table.insert(pts, point)
			end

			table.insert(pts, if kind == "CFrame" then to.Position else to)
			prop.points = pts
		end

		table.insert(props, prop)
	end

	self._props = props
end

const function restore(self: TweenData, everything: boolean)
	const props = self._props

	if props == nil then
		return
	end

	for _, prop in props do
		if everything or prop.hasFrom then
			write(self.Target, prop, prop.from)
		end
	end
end

const function rewind(self: TweenData)
	self._t = 0
	self._acc = 0
	self._back = false
	self._delayLeft = self._delay
	self._repeatsLeft = self._repeats
end

const function schedule(self: TweenData)
	self._running = true

	if not self._listed then
		self._listed = true
		table.insert(active, self)
	end
end

const function apply(self: TweenData, alpha: number)
	const props = self._props

	if props == nil then
		return
	end

	const e = self._ease(if self._back then 1 - alpha else alpha)
	const target = self.Target

	for _, prop in props do
		write(target, prop, evaluate(prop, e))
	end

	const updated = rawget(self :: any, "Updated")

	if updated then
		updated:Fire(alpha)
	end
end

const function complete(self: TweenData)
	self.State = "Completed"
	self._running = false

	const waiting = self._waiting

	if waiting then
		self._waiting = nil

		for _, thread in waiting do
			task.spawn(thread)
		end
	end

	const done = rawget(self :: any, "Completed")

	if done then
		done:Fire()
	end

	if self._onComplete then
		self._onComplete()
	end
end

function Tweenies._step(self: TweenData, dt: number)
	if self._interval > 0 then
		self._acc += dt

		if self._acc < self._interval then
			return
		end

		dt = self._acc
		self._acc = 0
	end

	if self._delayLeft > 0 then
		self._delayLeft -= dt

		if self._delayLeft > 0 then
			return
		end

		dt = -self._delayLeft
		self._delayLeft = 0
	end

	self._t += dt

	const alpha = if self._time <= 0 then 1 else math.min(self._t / self._time, 1)
	apply(self, alpha)

	if alpha < 1 or not self._running then
		return
	end

	if self._reverses and not self._back then
		self._back = true
		self._t = 0
		return
	end

	if self._repeatsLeft ~= 0 then
		self._repeatsLeft -= 1
		self._back = false
		self._t = 0
		return
	end

	complete(self)
end

const function step(dt: number)
	const count = #active
	local keep = 0

	for i = 1, count do
		const tween = active[i]

		if tween._running then
			Tweenies._step(tween, dt)
		end

		if tween._running then
			keep += 1
			active[keep] = tween
		else
			tween._listed = false
		end
	end

	-- tweens started from inside callbacks landed past count
	for i = count + 1, #active do
		keep += 1
		active[keep] = active[i]
	end

	for i = #active, keep + 1, -1 do
		active[i] = nil
	end

	if keep == 0 and conn then
		conn:Disconnect()
		conn = nil
	end
end

const function resolveEase(easing: any, direction: any): Easing.EaseFn
	const kind = typeof(easing)

	if easing == nil then
		return resolveEase(Tweenies.Defaults.Easing, direction)
	elseif kind == "function" then
		return easing
	elseif kind == "string" then
		return Easing.Get(easing)
	elseif kind == "EnumItem" then
		return Easing.FromEnum(easing, direction or Enum.EasingDirection.Out)
	end

	error(`Bad tween easing ({kind})`, 3)
end

const meta = {}

function meta.__index(self: any, key: any): any
	if key == "Updated" or key == "Completed" then
		const signal = Signal.New()
		rawset(self, key, signal)
		return signal
	end

	return Tweenies[key]
end

function Tweenies.New(target: any, goals: { [string]: any }, options: Options?): Tweenies
	const opts: Options = options or {}
	const d = Tweenies.Defaults
	const fps = opts.FPS

	local repeats = opts.Repeats or d.Repeats

	if repeats < 0 then
		repeats = math.huge
	end

	const delay = opts.Delay or d.Delay

	const self: TweenData = setmetatable({
		State = "Idle",
		Target = target,
		_goals = goals,
		_props = nil,
		_time = opts.Time or d.Time,
		_delay = delay,
		_delayLeft = delay,
		_repeats = repeats,
		_repeatsLeft = repeats,
		_reverses = if opts.Reverses ~= nil then opts.Reverses else d.Reverses,
		_back = false,
		_ease = resolveEase(opts.Easing, opts.Direction),
		_interval = if fps and fps > 0 then 1 / fps else 0,
		_acc = 0,
		_t = 0,
		_running = false,
		_listed = false,
		_waiting = nil,
		_onComplete = opts.OnComplete,
	}, meta) :: any

	return self :: any
end

function Tweenies.Play(target: any, goals: { [string]: any }, options: Options?): Tweenies
	return Tweenies.New(target, goals, options):Start()
end

function Tweenies.SetDefaults(options: Options)
	const d: any = Tweenies.Defaults

	for key, value in options :: any do
		if key == "Direction" or key == "OnComplete" or key == "FPS" then
			continue
		end

		d[key] = value
	end
end

function Tweenies.Start(self: TweenData): any
	if self.State == "Playing" or self.State == "Destroyed" then
		return self
	end

	if self._props == nil then
		prepare(self)
		restore(self, false)
	elseif self.State == "Completed" then
		rewind(self)
		restore(self, true)
	end

	self.State = "Playing"
	schedule(self)

	if conn == nil then
		conn = RunService.Heartbeat:Connect(step)
	end

	return self
end

-- keeps its progress, Start picks it back up
function Tweenies.Stop(self: TweenData): any
	if self.State == "Playing" then
		self.State = "Paused"
		self._running = false
	end

	return self
end

function Tweenies.Reset(self: TweenData): any
	if self.State == "Destroyed" then
		return self
	end

	self._running = false
	rewind(self)
	restore(self, true)
	self.State = "Idle"

	return self
end

-- jumps to the end value and completes
function Tweenies.Finish(self: TweenData): any
	if self.State == "Destroyed" or self.State == "Completed" then
		return self
	end

	if self._props == nil then
		prepare(self)
	end

	self._back = false
	apply(self, if self._reverses then 0 else 1)
	complete(self)

	return self
end

function Tweenies.Wait(self: TweenData)
	if self.State == "Completed" or self.State == "Destroyed" then
		return
	end

	const waiting = self._waiting or {}
	self._waiting = waiting
	table.insert(waiting, coroutine.running())
	coroutine.yield()
end

function Tweenies.Destroy(self: TweenData)
	if self.State == "Destroyed" then
		return
	end

	self.State = "Destroyed"
	self._running = false
	self._props = nil
	self._onComplete = nil

	for _, name in { "Updated", "Completed" } do
		const signal = rawget(self :: any, name)

		if signal then
			signal:Destroy()
		end
	end

	const waiting = self._waiting

	if waiting then
		self._waiting = nil

		for _, thread in waiting do
			task.spawn(thread)
		end
	end
end

return Tweenies
