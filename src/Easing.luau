--!strict

export type EaseFn = (t: number) -> number

const pi = math.pi
const c1 = 1.70158
const c3 = c1 + 1
const c4 = (2 * pi) / 3

const function bounceOut(t: number): number
	const n = 7.5625
	const d = 2.75

	if t < 1 / d then
		return n * t * t
	elseif t < 2 / d then
		t -= 1.5 / d
		return n * t * t + 0.75
	elseif t < 2.5 / d then
		t -= 2.25 / d
		return n * t * t + 0.9375
	end

	t -= 2.625 / d
	return n * t * t + 0.984375
end

-- "in" curves, the other two directions are derived from these
const ins: { [string]: EaseFn } = {
	Sine = function(t)
		return 1 - math.cos(t * pi / 2)
	end,
	Quad = function(t)
		return t * t
	end,
	Cubic = function(t)
		return t * t * t
	end,
	Quart = function(t)
		return t * t * t * t
	end,
	Quint = function(t)
		return t * t * t * t * t
	end,
	Exponential = function(t)
		return if t <= 0 then 0 else 2 ^ (10 * t - 10)
	end,
	Circular = function(t)
		return 1 - math.sqrt(1 - t * t)
	end,
	Back = function(t)
		return c3 * t * t * t - c1 * t * t
	end,
	Elastic = function(t)
		if t <= 0 then
			return 0
		elseif t >= 1 then
			return 1
		end

		return -(2 ^ (10 * t - 10)) * math.sin((t * 10 - 10.75) * c4)
	end,
	Bounce = function(t)
		return 1 - bounceOut(1 - t)
	end,
}

const functions: { [string]: EaseFn } = {
	LinearIn = function(t)
		return t
	end,
	LinearOut = function(t)
		return t
	end,
	LinearInOut = function(t)
		return t
	end,
}

for name, fn in ins do
	functions[name .. "In"] = fn

	functions[name .. "Out"] = function(t)
		return 1 - fn(1 - t)
	end

	functions[name .. "InOut"] = function(t)
		if t < 0.5 then
			return fn(2 * t) / 2
		end

		return 1 - fn(2 - 2 * t) / 2
	end
end

const Easing = {}

Easing.Functions = functions

function Easing.Get(name: string): EaseFn
	const fn = functions[name]

	if fn == nil then
		error(`Unknown easing {name}`, 2)
	end

	return fn
end

-- takes Enum.EasingStyle and Enum.EasingDirection items
function Easing.FromEnum(style: any, direction: any): EaseFn
	return Easing.Get(style.Name .. direction.Name)
end

function Easing.Bezier(x1: number, y1: number, x2: number, y2: number): EaseFn
	const cx = 3 * x1
	const bx = 3 * (x2 - x1) - cx
	const ax = 1 - cx - bx
	const cy = 3 * y1
	const by = 3 * (y2 - y1) - cy
	const ay = 1 - cy - by

	return function(u)
		if u <= 0 then
			return 0
		elseif u >= 1 then
			return 1
		end

		local t = u

		for _ = 1, 8 do
			const x = ((ax * t + bx) * t + cx) * t - u

			if math.abs(x) < 1e-5 then
				break
			end

			const slope = (3 * ax * t + 2 * bx) * t + cx

			if math.abs(slope) < 1e-6 then
				break
			end

			t = math.clamp(t - x / slope, 0, 1)
		end

		return ((ay * t + by) * t + cy) * t
	end
end

return Easing
