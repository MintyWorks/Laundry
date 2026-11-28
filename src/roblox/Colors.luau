--!strict

const Colors = {}

const function toLinear(x: number): number
	return if x <= 0.04045 then x / 12.92 else ((x + 0.055) / 1.055) ^ 2.4
end

const function fromLinear(x: number): number
	return if x <= 0.0031308 then x * 12.92 else 1.055 * x ^ (1 / 2.4) - 0.055
end

const function cbrt(x: number): number
	return if x < 0 then -((-x) ^ (1 / 3)) else x ^ (1 / 3)
end

-- returns Vector3(L, a, b)
function Colors.ToOklab(color: Color3): Vector3
	const r = toLinear(color.R)
	const g = toLinear(color.G)
	const b = toLinear(color.B)

	const l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
	const m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
	const s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)

	return Vector3.new(
		0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
	)
end

function Colors.FromOklab(lab: Vector3): Color3
	const l = (lab.X + 0.3963377774 * lab.Y + 0.2158037573 * lab.Z) ^ 3
	const m = (lab.X - 0.1055613458 * lab.Y - 0.0638541728 * lab.Z) ^ 3
	const s = (lab.X - 0.0894841775 * lab.Y - 1.291485548 * lab.Z) ^ 3

	const r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
	const g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
	const b = -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s

	return Color3.new(
		fromLinear(math.clamp(r, 0, 1)),
		fromLinear(math.clamp(g, 0, 1)),
		fromLinear(math.clamp(b, 0, 1))
	)
end

-- blends in oklab so mid colors don't go muddy like they do with plain rgb
function Colors.Lerp(a: Color3, b: Color3, t: number): Color3
	if t <= 0 then
		return a
	elseif t >= 1 then
		return b
	end

	return Colors.FromOklab(Colors.ToOklab(a):Lerp(Colors.ToOklab(b), t))
end

function Colors.Lighten(color: Color3, amount: number): Color3
	const lab = Colors.ToOklab(color)
	return Colors.FromOklab(Vector3.new(math.clamp(lab.X + amount, 0, 1), lab.Y, lab.Z))
end

function Colors.Darken(color: Color3, amount: number): Color3
	return Colors.Lighten(color, -amount)
end

function Colors.Sample(sequence: ColorSequence, t: number): Color3
	const points = sequence.Keypoints
	const count = #points

	if t <= points[1].Time then
		return points[1].Value
	elseif t >= points[count].Time then
		return points[count].Value
	end

	for i = 1, count - 1 do
		const a = points[i]
		const b = points[i + 1]

		if t <= b.Time then
			const span = b.Time - a.Time
			return Colors.Lerp(a.Value, b.Value, if span > 0 then (t - a.Time) / span else 1)
		end
	end

	return points[count].Value
end

return Colors
