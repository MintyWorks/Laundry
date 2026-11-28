--!strict

const Maths = {}

function Maths.Lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Maths.InverseLerp(a: number, b: number, value: number): number
	if a == b then
		return 0
	end

	return (value - a) / (b - a)
end

function Maths.Remap(
	value: number,
	inMin: number,
	inMax: number,
	outMin: number,
	outMax: number,
	clamp: boolean?
): number
	local t = Maths.InverseLerp(inMin, inMax, value)

	if clamp then
		t = math.clamp(t, 0, 1)
	end

	return outMin + (outMax - outMin) * t
end

function Maths.Round(value: number, step: number?): number
	const s = step or 1
	return math.round(value / s) * s
end

function Maths.Wrap(value: number, min: number, max: number): number
	const range = max - min

	if range == 0 then
		return min
	end

	return min + (value - min) % range
end

function Maths.PingPong(t: number, length: number): number
	const wrapped = t % (length * 2)
	return length - math.abs(wrapped - length)
end

function Maths.SmoothStep(a: number, b: number, t: number): number
	const x = math.clamp(Maths.InverseLerp(a, b, t), 0, 1)
	return x * x * (3 - 2 * x)
end

-- frame rate independent version of a + (b - a) * rate, works on vectors too
function Maths.Damp(a: any, b: any, rate: number, dt: number): any
	return a + (b - a) * (1 - math.exp(-rate * dt))
end

function Maths.MoveToward(current: number, target: number, maxDelta: number): number
	if math.abs(target - current) <= maxDelta then
		return target
	end

	return current + math.sign(target - current) * maxDelta
end

function Maths.Approx(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-5)
end

-- radians
function Maths.AngleDiff(from: number, to: number): number
	const turn = math.pi * 2
	return (to - from + math.pi) % turn - math.pi
end

function Maths.LerpAngle(from: number, to: number, t: number): number
	return from + Maths.AngleDiff(from, to) * t
end

-- de casteljau, points can be numbers or vectors
function Maths.Bezier(points: { any }, t: number): any
	const count = #points

	if count == 0 then
		error("Bezier needs at least one point", 2)
	end

	const work = table.clone(points)

	for level = count - 1, 1, -1 do
		for i = 1, level do
			work[i] = work[i] + (work[i + 1] - work[i]) * t
		end
	end

	return work[1]
end

function Maths.WeightedPick<T>(items: { T }, weights: { number }, rng: Random?): T?
	local total = 0

	for i = 1, #items do
		total += weights[i] or 0
	end

	if total <= 0 then
		return nil
	end

	local roll = (if rng then rng:NextNumber() else math.random()) * total

	for i = 1, #items do
		roll -= weights[i] or 0

		if roll <= 0 then
			return items[i]
		end
	end

	return items[#items]
end

return Maths
