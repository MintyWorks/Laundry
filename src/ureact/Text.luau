--!strict

const Reactive = require("./Reactive")
const Build = require("./Build")
const TextRedux = require("../roblox/TextRedux")

-- familiar TextLabel names on the left, TextRedux customization on the right
const mapped: { [string]: string } = {
	Text = "Text",
	Font = "Font",
	TextSize = "Size",
	TextColor3 = "Color",
	TextTransparency = "Transparency",
	TextXAlignment = "Alignment",
	TextYAlignment = "VerticalAlignment",
	TextWrapped = "Wrapped",
	LineHeight = "LineHeight",
	CharacterSpacing = "CharacterSpacing",
	WordSpacing = "WordSpacing",
	Dynamic = "Dynamic",
	ScaleReference = "ScaleReference",
	Stroke = "Stroke",
	Redux = "Redux",
}

const Text = {}

const function convert(name: string, value: any): any
	if typeof(value) ~= "EnumItem" then
		return value
	end

	if name == "Font" then
		return Font.fromEnum(value :: any)
	end

	return value.Name
end

const function sameCustom(a: { [string]: any }?, b: { [string]: any }): boolean
	if a == nil then
		return false
	end

	for key, value in b do
		if a[key] ~= value then
			return false
		end
	end

	for key in a do
		if b[key] == nil then
			return false
		end
	end

	return true
end

function Text.create(props: { [any]: any }): any
	const frameProps: { [any]: any } = { BackgroundTransparency = 1, BorderSizePixel = 0 }
	const textProps: { [string]: any } = {}

	for key, value in props do
		const target = if type(key) == "string" then mapped[key] else nil

		if target then
			textProps[target] = value
		else
			frameProps[key] = value
		end
	end

	const ref = textProps.Redux
	textProps.Redux = nil

	const frame = Build.create("Frame")(frameProps)

	local handle: any = nil
	local working = false
	local dirty = false
	local alive = true
	local nextText = ""
	local nextCustom: { [string]: any } = {}
	local doneText: string? = nil
	local doneCustom: { [string]: any }? = nil

	-- creating the layout can yield, so it never happens inside a reactive run
	const function settle()
		repeat
			dirty = false

			if not alive then
				break
			end

			if handle == nil then
				handle = TextRedux.Create(frame, nextText, nextCustom)

				if ref ~= nil then
					Reactive.assign(ref, handle)
				end
			else
				if not sameCustom(doneCustom, nextCustom) then
					handle:SetCustomization(nextCustom)
				end

				if doneText ~= nextText then
					handle:SetText(nextText)
				end
			end

			doneText = nextText
			doneCustom = nextCustom
		until not dirty
	end

	const function pump()
		if working then
			dirty = true
			return
		end

		working = true

		task.spawn(function()
			const ok, err = pcall(settle :: any)
			working = false

			if not ok then
				warn(err)
			end
		end)
	end

	const watcher = Reactive.effect(function()
		local text = ""
		const custom: { [string]: any } = {}

		for key, value in textProps do
			const converted = convert(key, Reactive.read(value))

			if key == "Text" then
				text = tostring(converted or "")
			elseif converted ~= nil then
				custom[key] = converted
			end
		end

		nextText = text
		nextCustom = custom
		pump()
	end)

	frame.Destroying:Connect(function()
		alive = false
		Reactive.destroy(watcher)
	end)

	return frame
end

return Text
