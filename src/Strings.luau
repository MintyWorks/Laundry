--!strict

const suffixes = { "K", "M", "B", "T" }

const Strings = {}

function Strings.Trim(text: string): string
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

function Strings.Split(text: string, sep: string): { string }
	return string.split(text, sep)
end

function Strings.StartsWith(text: string, prefix: string): boolean
	return text:sub(1, #prefix) == prefix
end

function Strings.EndsWith(text: string, suffix: string): boolean
	return suffix == "" or text:sub(-#suffix) == suffix
end

function Strings.Capitalize(text: string): string
	return text:sub(1, 1):upper() .. text:sub(2)
end

function Strings.Truncate(text: string, length: number, tail: string?): string
	if #text <= length then
		return text
	end

	const mark = tail or "..."
	return text:sub(1, math.max(0, length - #mark)) .. mark
end

function Strings.Commas(value: number): string
	const sign, whole, frac = tostring(value):match("^(-?)(%d+)(%.?%d*)$")

	if whole == nil then
		return tostring(value)
	end

	const spaced = (whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
	return (sign :: string) .. spaced .. (frac :: string)
end

function Strings.Abbreviate(value: number, decimals: number?): string
	const places = decimals or 1
	const abs = math.abs(value)

	if abs < 1000 then
		const whole = math.floor(abs)
		return (if value < 0 and whole > 0 then "-" else "") .. whole
	end

	local index = 0
	local scaled = abs

	while scaled >= 1000 and index < #suffixes do
		scaled /= 1000
		index += 1
	end

	const mult = 10 ^ places
	scaled = math.floor(scaled * mult) / mult

	local text = string.format(`%.{places}f`, scaled)

	if text:find(".", 1, true) then
		text = (text:gsub("%.?0+$", ""))
	end

	return (if value < 0 then "-" else "") .. text .. suffixes[index]
end

function Strings.Time(seconds: number): string
	const total = math.max(0, math.floor(seconds))
	const h = total // 3600
	const m = (total % 3600) // 60
	const s = total % 60

	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end

	return string.format("%d:%02d", m, s)
end

return Strings
