--!strict

const RunService = game:GetService("RunService")

const Spring = require("../Spring")
const Tweenies = require("../roblox/Tweenies")
const Reactive = require("./Reactive")

type Codec = {
	split: (value: any) -> { number },
	join: (parts: { number }) -> any,
}

type Animator = {
	active: boolean,
	dead: boolean,
	step: (dt: number) -> boolean,
}

export type Control = (change: {
	position: any?,
	velocity: any?,
	impulse: any?,
}) -> ()

const codecs: { [string]: Codec } = {
	number = {
		split = function(v: number)
			return { v }
		end,
		join = function(p)
			return p[1]
		end,
	},
	Vector2 = {
		split = function(v: Vector2)
			return { v.X, v.Y }
		end,
		join = function(p)
			return Vector2.new(p[1], p[2])
		end,
	},
	Vector3 = {
		split = function(v: Vector3)
			return { v.X, v.Y, v.Z }
		end,
		join = function(p)
			return Vector3.new(p[1], p[2], p[3])
		end,
	},
	UDim = {
		split = function(v: UDim)
			return { v.Scale, v.Offset }
		end,
		join = function(p)
			return UDim.new(p[1], p[2])
		end,
	},
	UDim2 = {
		split = function(v: UDim2)
			return { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset }
		end,
		join = function(p)
			return UDim2.new(p[1], p[2], p[3], p[4])
		end,
	},
	Color3 = {
		split = function(v: Color3)
			return { v.R, v.G, v.B }
		end,
		join = function(p)
			return Color3.new(math.clamp(p[1], 0, 1), math.clamp(p[2], 0, 1), math.clamp(p[3], 0, 1))
		end,
	},
	Rect = {
		split = function(v: Rect)
			return { v.Min.X, v.Min.Y, v.Max.X, v.Max.Y }
		end,
		join = function(p)
			return Rect.new(p[1], p[2], p[3], p[4])
		end,
	},
}

const active: { Animator } = {}
local conn: RBXScriptConnection? = nil

const Animate = {}

const function stepAll(dt: number)
	-- a long frame would make the solver overshoot wildly
	const clamped = math.min(dt, 1 / 15)
	local i = 1

	while i <= #active do
		const animator = active[i]

		if not animator.dead and animator.step(clamped) then
			i += 1
		else
			animator.active = false
			table.remove(active, i)
		end
	end

	if #active == 0 and conn then
		conn:Disconnect()
		conn = nil
	end
end

const function wake(animator: Animator)
	if animator.active or animator.dead then
		return
	end

	animator.active = true
	table.insert(active, animator)

	if conn == nil then
		conn = RunService.Heartbeat:Connect(stepAll)
	end
end

const function codecFor(value: any): Codec
	const codec = codecs[typeof(value)]

	if codec == nil then
		error(`Cannot animate a {typeof(value)}, springs take numbers, Vector2, Vector3, UDim, UDim2, Color3 and Rect`, 3)
	end

	return codec
end

function Animate.spring(goal: any, speed: any?, damping: any?): (Reactive.Readable<any>, Control)
	const start = Reactive.peek(goal)
	const codec = codecFor(start)
	const out = Reactive.output(start)
	const springs = {}
	const parts = codec.split(start)

	for i, n in parts do
		springs[i] = Spring.New(n, 10, 1)
	end

	const values = table.create(#springs, 0)
	local first = true

	const animator: Animator = {
		active = false,
		dead = false,
		step = function(dt: number)
			local moving = false

			for i, s in springs do
				values[i] = s:Step(dt)

				if not s:IsSettled() then
					moving = true
				end
			end

			if not moving then
				for i, s in springs do
					s:Snap(s:GetTarget())
					values[i] = s:Get()
				end
			end

			Reactive.set(out, codec.join(values))

			return moving
		end,
	}

	Reactive.effect(function()
		const target = codec.split(Reactive.read(goal))
		const w = Reactive.read(speed) or 10
		const z = Reactive.read(damping) or 1

		for i, s in springs do
			s.Speed = w
			s.Damping = z
			s:SetTarget(target[i])
		end

		if first then
			first = false
		else
			wake(animator)
		end
	end)

	if Reactive.hasOwner() then
		Reactive.cleanup(function()
			animator.dead = true
		end)
	end

	const function control(change)
		if change.position ~= nil then
			const place = codec.split(change.position)

			for i, s in springs do
				const target = s:GetTarget()
				s:Snap(place[i])
				s:SetTarget(target)
			end
		end

		if change.velocity ~= nil then
			const speeds = codec.split(change.velocity)

			for i, s in springs do
				s:Impulse(speeds[i] - s:GetVelocity())
			end
		end

		if change.impulse ~= nil then
			const kicks = codec.split(change.impulse)

			for i, s in springs do
				s:Impulse(kicks[i])
			end
		end

		wake(animator)
	end

	return out, control
end

const function toOptions(options: any): Tweenies.Options
	if options == nil then
		return {}
	end

	if typeof(options) == "TweenInfo" then
		return {
			Time = options.Time,
			Delay = options.DelayTime,
			Easing = options.EasingStyle,
			Direction = options.EasingDirection,
			Repeats = options.RepeatCount,
			Reverses = options.Reverses,
		}
	end

	return options
end

-- options can be a Tweenies options table or a TweenInfo, and can be reactive
function Animate.tween(goal: any, options: any?): Reactive.Readable<any>
	const start = Reactive.peek(goal)
	const out = Reactive.output(start)
	const box = { value = start }
	local first = true

	Reactive.effect(function()
		const target = Reactive.read(goal)

		if first then
			first = false
			return
		end

		const tween = Tweenies.New(box, { value = { From = box.value, To = target } }, toOptions(Reactive.peek(options)))

		tween.Updated:Connect(function()
			Reactive.set(out, box.value)
		end)

		tween.Completed:Connect(function()
			box.value = target
			Reactive.set(out, target)
		end)

		tween:Start()

		Reactive.cleanup(function()
			tween:Destroy()
		end)
	end)

	return out
end

return Animate
