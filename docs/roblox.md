# Roblox helpers

## Players

Each callback gets a hamper that is destroyed when the player or character goes away, so connections and instances you add to it never leak.

```luau
Laundry.Players.OnPlayer(function(player, hamper)
	hamper:Connect(player.Chatted, function(message)
		print(player.Name, message)
	end)
end)

Laundry.Players.OnCharacter(player, function(character, hamper)
	hamper:Add(createForceField(character))
end)

Laundry.Players.OnPlayerCharacter(function(player, character, hamper)
	hamper:Delay(3, function()
		print(player.Name, "has been alive for 3 seconds")
	end)
end)
```

Players and characters that already exist when you call these are handled straight away. Each call returns a hamper, so destroying it stops everything it started.

```luau
const character = Laundry.Players.WaitForCharacter(player):Expect()
const humanoid = Laundry.Players.WaitForHumanoid(player, 10):Expect()
```

`WaitForCharacter` rejects with `"Player left"` if the player leaves first.

## Instances

```luau
const part = Laundry.Instances.Create("Part", {
	Anchored = true,
	Size = Vector3.new(4, 1, 4),
	Parent = workspace,
}, {
	Laundry.Instances.Create("PointLight", { Range = 12 }),
})
```

`Parent` is always set last, after the properties and children.

```luau
Laundry.Instances.WaitForChild(workspace, "Map", 10):Then(function(map)
	print(map:GetFullName())
end):Catch(warn)
```

`WaitForChild` returns a promise and rejects after the timeout if you pass one.

```luau
const tagged = Laundry.Instances.Tagged("Door", function(door, hamper)
	hamper:Connect(door.Touched, function(other)
		print(other.Name)
	end)
end, function(door)
	print("lost", door.Name)
end)

Laundry.Instances.ObserveChildren(workspace.Enemies, function(enemy, hamper)
	hamper:Add(createHealthBar(enemy))
end)

Laundry.Instances.ObserveProperty(humanoid, "Health", function(health)
	print(health)
end, true)
```

`Tagged` and `ObserveChildren` call you for existing and future instances and return a hamper that stops watching when destroyed. The hamper passed to your callback is cleaned when the instance loses the tag or leaves the parent.

## Colors

Blending happens in Oklab, so the middle of a gradient doesn't go muddy like it does with plain RGB.

```luau
const mid = Laundry.Colors.Lerp(Color3.new(1, 0, 0), Color3.new(0, 0, 1), 0.5)
const lighter = Laundry.Colors.Lighten(color, 0.1)
const darker = Laundry.Colors.Darken(color, 0.1)
const picked = Laundry.Colors.Sample(sequence, 0.25)

const lab = Laundry.Colors.ToOklab(color)
const back = Laundry.Colors.FromOklab(lab)
```

`Lighten` and `Darken` move lightness by the amount, from 0 to 1. `Sample` reads a `ColorSequence` at a point, and the colors between keypoints are blended the same way. `ToOklab` returns a `Vector3` of L, a and b.

## Tweenies

Tweens anything with properties, not only instances. One heartbeat connection drives every running tween and disconnects when none are left.

```luau
const Tweenies = Laundry.Tweenies

Tweenies.Play(part, {
	Position = Vector3.new(0, 10, 0),
	Transparency = 0.5,
}, { Time = 1, Easing = "BackOut" })

const tween = Tweenies.New(label, { Text = "Hello" }, { Time = 2 })
tween:Start()
tween:Wait()
```

A goal is either the end value or a table with `To`, an optional `From` and an optional `Bezier` list of control points. Without `From` the tween starts from whatever the property is when it starts. Tweenable types are numbers, `Vector2`, `Vector3`, `vector`, `CFrame`, `UDim`, `UDim2`, `Rect`, `NumberRange`, `Color3`, `NumberSequence`, `ColorSequence` and strings. Colors blend in Oklab, and a string goal types itself out over the duration.

```luau
Tweenies.Play(part, {
	Position = { From = start, To = finish, Bezier = { control } },
	["@Charge"] = 1,
	Pivot = CFrame.new(0, 20, 0),
}, { Time = 2 })
```

A name starting with `@` is an attribute. `Pivot` tweens `PivotTo` on parts and models, and `Scale` tweens `ScaleTo` on models. `Bezier` works on numbers, vectors and `CFrame`s, and a `CFrame` blends its rotation separately.

| Option | What it does |
| --- | --- |
| `Time` | seconds per run, default 1 |
| `Delay` | seconds before it starts |
| `Easing` | an `Enum.EasingStyle`, a name like `"QuadOut"` or your own function |
| `Direction` | an `Enum.EasingDirection`, only used with an enum style, default `Out` |
| `Repeats` | extra runs, negative repeats forever |
| `Reverses` | plays back to the start after each run |
| `FPS` | caps how often it updates |
| `OnComplete` | called when it finishes |

`Start` resumes a paused tween or restarts a finished one. `Stop` pauses and keeps the progress, `Reset` goes back to the start, `Finish` jumps to the end and completes, and `Destroy` stops it for good. Every tween has an `Updated` signal that fires with the progress and a `Completed` signal, and `State` is `Idle`, `Playing`, `Paused`, `Completed` or `Destroyed`. `Tweenies.SetDefaults` changes the default time, delay, repeats, reverses and easing for every tween made after it.

## TextRedux

Draws text as one label per character, so every character, word and line can be moved, colored and tweened on its own.

```luau
const text = Laundry.TextRedux.Create(frame, "Hello there", {
	Size = 32,
	Color = Color3.new(1, 0.8, 0.2),
	Alignment = "Center",
	Stroke = { Thickness = 2 },
})

for i, char in text:GetCharacters() do
	Laundry.Tweenies.Play(char.Instance, {
		TextTransparency = { From = 1, To = 0 },
	}, { Delay = i * 0.03 })
end

text:SetText("Something else")
text:Destroy()
```

`Create` yields the first time it measures a font and size, and it updates the text if the frame already has some. It re-lays out whenever the frame resizes unless `Dynamic` is `false`. `char.Instance` is a `TextLabel`, or an `ImageLabel` for a custom font. `TextRedux.Get(frame)` finds the existing text for a frame, and `TextRedux.Measure(text, custom, maxWidth)` gives the size of some text without drawing it. It destroys itself with the frame.

| Customization | What it does |
| --- | --- |
| `Font` | a `Font`, or a `CustomFont` atlas |
| `Size` | text size, default 24 |
| `Color`, `Transparency` | default white and 0 |
| `Alignment` | `"Left"`, `"Center"`, `"Right"` or `"Justified"` |
| `VerticalAlignment` | `"Top"`, `"Center"` or `"Bottom"` |
| `LineHeight` | multiplier on the line height |
| `CharacterSpacing`, `WordSpacing` | extra space in pixels |
| `Wrapped` | wrap at the frame width, default `true` |
| `Dynamic` | lay out again on resize, default `true` |
| `ScaleReference` | the frame size `Size` was authored for, everything scales with the real one |
| `Stroke` | `Color`, `Thickness` and `Transparency`, Roblox fonts only |

A `CustomFont` is a glyph atlas: an `Image`, the `BaseSize` and `LineHeight` the glyph data was authored at, and a `Glyphs` table keyed by character, where each glyph has a `Position` and `Size` on the image and optionally an `Advance`, an `Origin` and its own `Image`. Set `Fallback` to the glyph used for characters the font doesn't have.

## Emitter

Fires particles made from parts, or from a `ParticleEmitter` template, using pooled parts and tweens.

```luau
const sparks = Laundry.Emitter.New({
	Template = workspace.Spark,
	Count = 20,
	Lifetime = NumberRange.new(0.5, 1),
	Speed = NumberRange.new(10, 25),
	Spread = 40,
	Gravity = Vector3.new(0, -30, 0),
	Scale = { From = 1, To = 0 },
})

sparks:Emit(part)
sparks:Start(function()
	return part.CFrame
end, 30)
sparks:Stop()
sparks:Destroy()
```

An origin is a `CFrame`, a `Vector3`, a `BasePart`, an `Attachment`, or a function returning a `CFrame` or `Vector3` so it can follow something. `Emit(origin, count)` fires a burst and `Start(origin, rate)` keeps emitting that many per second until `Stop`. `Clear` removes everything alive and `GetCount` says how many part particles are alive.

The config also takes `Parent`, `Aim`, `Radius`, `Spin`, `Transparency`, `Color`, `Easing`, `Direction`, `PoolSize`, `Max` (the live particle cap, 200 by default) and `Seed`. `Lifetime`, `Speed`, `Spin` and the scale values take a number or a `NumberRange` that gets rolled per particle. Pass a list of parts as `Template` to pick one at random for each. A template is either all parts or all `ParticleEmitter`s. A `ParticleEmitter` keeps its own settings, so options like `Speed` and `Gravity` only apply to parts.

## Animations

A named set of animation tracks on a character or rig, with groups, fading and a hamper that cleans the tracks up.

```luau
const animations = Laundry.Animations.New(character)

animations:LoadMany({
	Idle = { Id = 507766388, Looped = true, Group = "base" },
	Walk = { Id = 507777826, Looped = true, Group = "base" },
	Punch = "rbxassetid://1234567890",
})

animations:Preload():Await()

animations:Play("Walk")
animations:Play("Punch", { FadeTime = 0.05 })
animations:Stop("Walk")
animations:Destroy()
```

`New` takes a `Humanoid`, `AnimationController`, `Animator` or a model that holds one, and makes the `Animator` if it's missing. An id can be a number, a string or an `Animation` instance. Playing something in a group stops the others in that group, and playing something that's already running just adjusts it unless you pass `Restart`.

`Load` takes `Priority`, `Looped`, `Speed`, `Weight`, `FadeTime` and `Group`, and `Play` takes `FadeTime`, `Weight`, `Speed`, `Looped` and `Restart`. `PlayAsync` returns a promise that resolves when the track stops, so don't wait on a looped one. `OnMarker(name, marker, callback)` connects to a keyframe marker. The rest are `Get`, `Has`, `IsPlaying`, `SetSpeed`, `SetWeight`, `Stop`, `StopGroup` and `StopAll`.

`Preload` loads every animation and builds the tracks so the first `Play` doesn't hitch. `Laundry.Animations.PreloadIds(ids, onProgress)` does the same for a list of ids without a controller.
