--!strict

const TextService = game:GetService("TextService")

const Hamper = require("../Hamper")

-- one glyph on an atlas image, all sizes are in atlas pixels
export type Glyph = {
	Position: Vector2,
	Size: Vector2,
	Advance: number?, -- defaults to the width
	Origin: Vector2?, -- where the glyph sits relative to the pen
	Image: string?, -- overrides the font image for this glyph
}

export type CustomFont = {
	Image: string?,
	BaseSize: number, -- the Size the glyph data was authored at
	LineHeight: number,
	SpaceWidth: number?,
	Fallback: string?, -- glyph used for characters the font doesn't have
	Glyphs: { [string]: Glyph },
}

export type Alignment = "Left" | "Center" | "Right" | "Justified"

export type Stroke = { Color: Color3?, Thickness: number?, Transparency: number? }

export type Customization = {
	Font: (Font | CustomFont)?,
	Size: number?,
	Color: Color3?,
	Transparency: number?,
	Alignment: Alignment?,
	VerticalAlignment: ("Top" | "Center" | "Bottom")?,
	LineHeight: number?, -- multiplier
	CharacterSpacing: number?,
	WordSpacing: number?,
	Wrapped: boolean?,
	Dynamic: boolean?, -- lay out again whenever the frame resizes
	ScaleReference: Vector2?, -- Size is authored for a frame this big, everything scales with the real one
	Stroke: Stroke?, -- Roblox fonts only
}

type Config = {
	Font: Font | CustomFont,
	Size: number,
	Color: Color3,
	Transparency: number,
	Alignment: Alignment,
	VerticalAlignment: "Top" | "Center" | "Bottom",
	LineHeight: number,
	CharacterSpacing: number,
	WordSpacing: number,
	Wrapped: boolean,
	Dynamic: boolean,
	ScaleReference: Vector2?,
	Stroke: Stroke?,
}

export type Character = {
	Text: string,
	Index: number,
	Word: number,
	Line: number,
	Position: Vector2,
	Size: Vector2,
	Instance: GuiObject?, -- TextLabel or ImageLabel, tween it all you want
	_advance: number,
	_glyph: Glyph?,
	_origin: Vector2,
}

export type Word = {
	Index: number,
	Line: number,
	Characters: { Character },
	Position: Vector2,
	Size: Vector2,
	_gap: number,
	_spaces: number,
	_width: number,
}

export type Line = {
	Index: number,
	Words: { Word },
	Position: Vector2,
	Size: Vector2,
	_width: number,
	_last: boolean,
}

export type Layout = {
	Characters: { Character },
	Words: { Word },
	Lines: { Line },
	Bounds: Vector2,
	TextSize: number,
}

export type TextRedux = {
	Frame: GuiObject,
	Text: string,
	Update: (self: TextRedux) -> (),
	SetText: (self: TextRedux, text: string) -> (),
	SetCustomization: (self: TextRedux, custom: Customization) -> (),
	GetCustomization: (self: TextRedux) -> Customization,
	GetCharacters: (self: TextRedux) -> { Character },
	GetWords: (self: TextRedux) -> { Word },
	GetLines: (self: TextRedux) -> { Line },
	GetBounds: (self: TextRedux) -> Vector2,
	IsDestroyed: (self: TextRedux) -> boolean,
	Destroy: (self: TextRedux) -> (),
}

type HandleData = {
	Frame: GuiObject,
	Text: string,
	_config: Config,
	_hamper: Hamper.Hamper,
	_layout: Layout?,
	_instances: { GuiObject },
	_busy: boolean,
	_again: boolean,
	_destroyed: boolean,
}

const defaults: Config = {
	Font = Font.fromEnum(Enum.Font.BuilderSans),
	Size = 24,
	Color = Color3.new(1, 1, 1),
	Transparency = 0,
	Alignment = "Left",
	VerticalAlignment = "Top",
	LineHeight = 1,
	CharacterSpacing = 0,
	WordSpacing = 0,
	Wrapped = true,
	Dynamic = true,
}

const handles: { [GuiObject]: HandleData } = setmetatable({}, { __mode = "k" }) :: any
const sheets: { [string]: { [string]: Vector2 } } = {}
local params: GetTextBoundsParams? = nil

const TextRedux = {}
const Handle = {}
Handle.__index = Handle

const function merge(base: Config, extra: Customization): Config
	const out: any = table.clone(base)

	for key, value in extra :: any do
		out[key] = value
	end

	return out
end

-- yields the first time a string is measured
const function measure(font: Font, size: number, text: string): Vector2
	const key = `{font.Family}|{font.Weight.Value}|{font.Style.Value}|{size}`
	local sheet = sheets[key]

	if sheet == nil then
		sheet = {}
		sheets[key] = sheet
	end

	local bounds = sheet[text]

	if bounds == nil then
		local p = params

		if p == nil then
			p = Instance.new("GetTextBoundsParams")
			p.Width = math.huge
			params = p
		end

		p.Font = font
		p.Size = size
		p.Text = text
		bounds = TextService:GetTextBoundsAsync(p)
		sheet[text] = bounds
	end

	return bounds
end

-- advance, width, height, glyph, origin
const function measureChar(
	font: Font | CustomFont,
	size: number,
	char: string
): (number, number, number, Glyph?, Vector2)
	if typeof(font) == "Font" then
		const bounds = measure(font :: Font, size, char)
		return bounds.X, bounds.X, bounds.Y, nil, Vector2.zero
	end

	const custom = font :: CustomFont
	const k = size / custom.BaseSize
	local glyph = custom.Glyphs[char]

	if glyph == nil and custom.Fallback then
		glyph = custom.Glyphs[custom.Fallback]
	end

	if glyph == nil then
		return 0, 0, 0, nil, Vector2.zero
	end

	const advance = (glyph.Advance or glyph.Size.X) * k
	const origin = (glyph.Origin or Vector2.zero) * k

	return advance, glyph.Size.X * k, glyph.Size.Y * k, glyph, origin
end

const function lineHeightOf(font: Font | CustomFont, size: number): number
	if typeof(font) == "Font" then
		return measure(font :: Font, size, "Ag").Y
	end

	const custom = font :: CustomFont
	return custom.LineHeight * size / custom.BaseSize
end

const function spaceWidthOf(font: Font | CustomFont, size: number): number
	if typeof(font) == "Font" then
		return measure(font :: Font, size, "a a").X - measure(font :: Font, size, "aa").X
	end

	const custom = font :: CustomFont
	return (custom.SpaceWidth or custom.BaseSize * 0.3) * size / custom.BaseSize
end

const function newWord(spaces: number): Word
	return {
		Index = 0,
		Line = 0,
		Characters = {},
		Position = Vector2.zero,
		Size = Vector2.zero,
		_gap = 0,
		_spaces = spaces,
		_width = 0,
	}
end

const function newLine(index: number): Line
	return {
		Index = index,
		Words = {},
		Position = Vector2.zero,
		Size = Vector2.zero,
		_width = 0,
		_last = false,
	}
end

-- a word wider than the frame gets chopped into pieces that each fit
const function splitWord(word: Word, limit: number): { Word }
	const parts: { Word } = {}
	local current = newWord(word._spaces)

	for _, char in word.Characters do
		if #current.Characters > 0 and current._width + char._advance > limit then
			table.insert(parts, current)
			current = newWord(0)
		end

		table.insert(current.Characters, char)
		current._width += char._advance
	end

	table.insert(parts, current)

	return parts
end

-- pure layout, no instances. frameSize is the frame's AbsoluteSize
const function layout(text: string, c: Config, frameSize: Vector2): Layout
	local scale = 1

	if c.ScaleReference and frameSize.X > 0 and frameSize.Y > 0 then
		scale = math.min(frameSize.X / c.ScaleReference.X, frameSize.Y / c.ScaleReference.Y)
	end

	const size = math.max(1, math.round(c.Size * scale))
	const spacing = c.CharacterSpacing * scale
	const font = c.Font
	const lineH = lineHeightOf(font, size) * c.LineHeight
	const spaceW = spaceWidthOf(font, size) + c.WordSpacing * scale

	-- an unmeasured frame (not parented yet) shouldn't wrap everything into a column
	const wrapAt = if c.Wrapped and frameSize.X > 0 then frameSize.X else math.huge

	const characters: { Character } = {}
	const words: { Word } = {}
	const lines: { Line } = {}

	if utf8.len(text) == nil then
		text = text:gsub("[\128-\255]", "?")
	end

	for _, paragraph in string.split((text:gsub("\r", "")), "\n") do
		const built: { Word } = {}
		local current: Word? = nil
		local pending = 0

		for _, cp in utf8.codes(paragraph) do
			const ch = utf8.char(cp)

			if ch == " " or ch == "\t" then
				if current then
					table.insert(built, current)
					current = nil
				end

				pending += if ch == "\t" then 4 else 1
			else
				if current == nil then
					current = newWord(pending)
					pending = 0
				end

				const word = current :: Word
				const advance, w, h, glyph, origin = measureChar(font, size, ch)

				const char: Character = {
					Text = ch,
					Index = 0,
					Word = 0,
					Line = 0,
					Position = Vector2.zero,
					Size = Vector2.new(w, h),
					Instance = nil,
					_advance = advance + spacing,
					_glyph = glyph,
					_origin = origin,
				}

				table.insert(word.Characters, char)
				word._width += char._advance
			end
		end

		if current then
			table.insert(built, current)
		end

		local line = newLine(#lines + 1)
		local first = true

		for _, word in built do
			const parts = if word._width > wrapAt then splitWord(word, wrapAt) else { word }

			for _, part in parts do
				local gap = 0

				if #line.Words > 0 or first then
					gap = part._spaces * spaceW
				end

				if #line.Words > 0 and line._width + gap + part._width > wrapAt then
					table.insert(lines, line)
					line = newLine(#lines + 1)
					gap = 0
				end

				part._gap = gap
				line._width += gap + part._width
				table.insert(line.Words, part)
				table.insert(words, part)
				first = false
			end
		end

		line._last = true
		table.insert(lines, line)
	end

	local widest = 0

	for _, line in lines do
		widest = math.max(widest, line._width)
	end

	const width = math.max(frameSize.X, widest)
	const total = #lines * lineH

	local top = 0

	if c.VerticalAlignment == "Center" then
		top = (frameSize.Y - total) / 2
	elseif c.VerticalAlignment == "Bottom" then
		top = frameSize.Y - total
	end

	local charIndex = 0
	local wordIndex = 0

	for li, line in lines do
		const y = top + (li - 1) * lineH
		const gaps = #line.Words - 1
		local x = 0
		local extra = 0

		if c.Alignment == "Center" then
			x = (width - line._width) / 2
		elseif c.Alignment == "Right" then
			x = width - line._width
		elseif c.Alignment == "Justified" and not line._last and gaps > 0 and wrapAt < math.huge then
			extra = math.max(0, (width - line._width) / gaps)
		end

		line.Position = Vector2.new(x, y)
		line.Size = Vector2.new(line._width, lineH)

		for wi, word in line.Words do
			wordIndex += 1
			word.Index = wordIndex
			word.Line = li
			x += word._gap + (if wi > 1 then extra else 0)
			word.Position = Vector2.new(x, y)
			word.Size = Vector2.new(word._width, lineH)

			for _, char in word.Characters do
				charIndex += 1
				char.Index = charIndex
				char.Word = wordIndex
				char.Line = li

				-- roblox fonts center in the line, atlas fonts use their own origin
				const ox = if char._glyph then char._origin.X else 0
				const oy = if char._glyph then char._origin.Y else (lineH - char.Size.Y) / 2
				char.Position = Vector2.new(x + ox, y + oy)

				table.insert(characters, char)
				x += char._advance
			end
		end
	end

	return {
		Characters = characters,
		Words = words,
		Lines = lines,
		Bounds = Vector2.new(widest, total),
		TextSize = size,
	}
end

const function makeText(): TextLabel
	const label = Instance.new("TextLabel")
	label.Name = "Char"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.AutoLocalize = false
	label.RichText = false
	label.TextWrapped = false
	label.TextScaled = false
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	return label
end

const function makeImage(): ImageLabel
	const label = Instance.new("ImageLabel")
	label.Name = "Char"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.ScaleType = Enum.ScaleType.Stretch
	return label
end

const function render(self: HandleData, lay: Layout)
	const c = self._config
	const font = c.Font
	const pool = self._instances

	for i, char in lay.Characters do
		const glyph = char._glyph
		local inst: any = pool[i]

		if inst ~= nil and inst:IsA("ImageLabel") ~= (glyph ~= nil) then
			inst:Destroy()
			inst = nil
		end

		if inst == nil then
			inst = if glyph then makeImage() else makeText()
			pool[i] = inst
		end

		inst.Size = UDim2.fromOffset(char.Size.X, char.Size.Y)
		inst.Position = UDim2.fromOffset(char.Position.X, char.Position.Y)

		if glyph then
			inst.Image = glyph.Image or (font :: CustomFont).Image or ""
			inst.ImageRectOffset = glyph.Position
			inst.ImageRectSize = glyph.Size
			inst.ImageColor3 = c.Color
			inst.ImageTransparency = c.Transparency
		else
			inst.FontFace = font :: Font
			inst.TextSize = lay.TextSize
			inst.Text = char.Text
			inst.TextColor3 = c.Color
			inst.TextTransparency = c.Transparency

			local stroke = inst:FindFirstChildOfClass("UIStroke")

			if c.Stroke then
				if stroke == nil then
					stroke = Instance.new("UIStroke")
					stroke.Parent = inst
				end

				stroke.Color = c.Stroke.Color or Color3.new()
				stroke.Thickness = c.Stroke.Thickness or 1
				stroke.Transparency = c.Stroke.Transparency or 0
			elseif stroke then
				stroke:Destroy()
			end
		end

		char.Instance = inst
		inst.Parent = self.Frame
	end

	for i = #pool, #lay.Characters + 1, -1 do
		pool[i]:Destroy()
		pool[i] = nil
	end
end

const function run(self: HandleData)
	const lay = layout(self.Text, self._config, self.Frame.AbsoluteSize)

	-- measuring yields, the frame may have been destroyed meanwhile
	if self._destroyed then
		return
	end

	self._layout = lay
	render(self, lay)
end

const function watch(self: HandleData)
	self._hamper:Remove("size")

	if self._config.Dynamic then
		self._hamper:Connect(self.Frame:GetPropertyChangedSignal("AbsoluteSize"), function()
			Handle.Update(self)
		end, "size")
	end
end

-- creates the text inside frame, or updates it if the frame already has some.
-- yields while glyphs get measured the first time
function TextRedux.Create(frame: GuiObject, text: string, custom: Customization?): TextRedux
	local self = handles[frame]

	if self and not self._destroyed then
		self.Text = text

		if custom then
			self._config = merge(self._config, custom)
			watch(self)
		end
	else
		self = {
			Frame = frame,
			Text = text,
			_config = if custom then merge(defaults, custom) else defaults,
			_hamper = Hamper.New(),
			_layout = nil,
			_instances = {},
			_busy = false,
			_again = false,
			_destroyed = false,
		}

		setmetatable(self :: any, Handle)
		handles[frame] = self

		self._hamper:Connect(frame.Destroying, function()
			Handle.Destroy(self :: any)
		end)

		watch(self)
	end

	Handle.Update(self :: any)

	return self :: any
end

function TextRedux.Get(frame: GuiObject): TextRedux?
	const found = handles[frame]

	if found and not found._destroyed then
		return found :: any
	end

	return nil
end

-- size of some text without drawing it, maxWidth wraps if given
function TextRedux.Measure(text: string, custom: Customization?, maxWidth: number?): Vector2
	const config = if custom then merge(defaults, custom) else defaults
	return layout(text, config, Vector2.new(maxWidth or 0, 0)).Bounds
end

function Handle.Update(self: HandleData)
	if self._destroyed then
		return
	end

	if self._busy then
		self._again = true
		return
	end

	self._busy = true

	local ok, err = pcall(function()
		repeat
			self._again = false
			run(self)
		until not self._again or self._destroyed
	end)

	self._busy = false

	if not ok then
		error(err, 0)
	end
end

function Handle.SetText(self: HandleData, text: string)
	self.Text = text
	Handle.Update(self)
end

function Handle.SetCustomization(self: HandleData, custom: Customization)
	self._config = merge(self._config, custom)
	watch(self)
	Handle.Update(self)
end

function Handle.GetCustomization(self: HandleData): Customization
	return table.clone(self._config) :: any
end

function Handle.GetCharacters(self: HandleData): { Character }
	return if self._layout then self._layout.Characters else {}
end

function Handle.GetWords(self: HandleData): { Word }
	return if self._layout then self._layout.Words else {}
end

function Handle.GetLines(self: HandleData): { Line }
	return if self._layout then self._layout.Lines else {}
end

function Handle.GetBounds(self: HandleData): Vector2
	return if self._layout then self._layout.Bounds else Vector2.zero
end

function Handle.IsDestroyed(self: HandleData): boolean
	return self._destroyed
end

function Handle.Destroy(self: HandleData)
	if self._destroyed then
		return
	end

	self._destroyed = true
	handles[self.Frame] = nil
	self._hamper:Destroy()

	for _, inst in self._instances do
		inst:Destroy()
	end

	table.clear(self._instances)
	self._layout = nil
end

return TextRedux
