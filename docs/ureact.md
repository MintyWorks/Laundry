# UReact

UReact is Laundry's UI library. Think of it as what you get if [Fusion](https://elttob.uk/Fusion/0.3/tutorials/) and [Vide](https://centau.github.io/vide/) had a child: it keeps what each does best and drops the rest.

- from Vide: values you call like functions, reads that track themselves, and ownership that just follows the code, so there is almost no ceremony
- from Fusion: lifetimes you can hold in your hand (a scope), lists and tables that reuse work, the special keys, and `Hydrate`
- from Laundry: a scope **is** a [Hamper](hamper.md), animation runs on [Tweenies](roblox.md) and `Spring`, text runs on [TextRedux](roblox.md), and Laundry `State` works as an input anywhere
- new in UReact: one `For` that can key by anything, exit times on everything that leaves, `On`, `After` and `Every` that clean up after themselves, live leak stats, and an engine built so that big interfaces stay cheap

There is exactly one way to do each thing, and it all lives on one table.

```luau
const UReact = Laundry.UReact
```

## A first look

```luau
const app = UReact.Mount(function()
	const count = UReact.Value(0)

	return UReact.New("TextButton")({
		Size = UDim2.fromOffset(200, 50),
		Text = function()
			return `Clicked {count()} times`
		end,
		Activated = function()
			count(count() + 1)
		end,
	})
end, playerGui.ScreenGui)

app:Destroy()
```

`Mount` runs your function, parents what it returns and hands back a **scope**. Destroying the scope tears down everything the function made: instances, effects, connections. There is nothing else to track.

## The one idea: everything belongs to something

Whatever you create while something is running belongs to it, and goes away when it does. The things that can own are:

- a **scope**, which `Mount` returns and `UReact.Scope()` makes
- a **running computed or effect**, which owns what it made during that run and cleans it up before the next one

That is the whole model. You never pass an owner around, and you never destroy individual things.

```luau
UReact.Effect(function()
	const frame = UReact.New("Frame")({ Name = name() })

	UReact.On(someSignal, function()
		print("hi")
	end)
end)
```

Each time `name` changes, the old frame is destroyed, the old connection is disconnected, and new ones are made.

### Scopes

A scope is a Hamper you can run things in.

```luau
const scope = UReact.Scope()

scope:Run(function()
	-- everything made in here belongs to the scope
	return buildSomething()
end)

scope:Add(function()
	print("cleaned up")
end)

scope:Destroy()
```

| Scope method | Does |
| --- | --- |
| `Run(fn, ...)` | runs a function, and everything it makes belongs to the scope, returns what the function returns |
| `Inner()` | a new scope that is destroyed together with this one |
| `Add`, `Connect`, `Delay`, `Spawn`, `Clean`, `Destroy`... | everything a [Hamper](hamper.md) does |

Scopes only decide how long things live. Making things is always the same, inside or outside a scope.

### On, After and Every

They tie themselves to whatever is running, so you never disconnect or cancel them.

```luau
UReact.On(RunService.Heartbeat, function(dt)
	step(dt)
end)

UReact.After(2, function()
	print("two seconds later")
end)

UReact.Every(1, function()
	print("every second")
end)
```

`On` returns the connection and `After` and `Every` return the thread, in case you want them early.

### Cleanup and context

`UReact.Cleanup(x)` hands anything a Hamper takes (a function, connection, instance or object with `Destroy`) to whatever is running.

A context hands a value down without passing it through every component. It reaches things built later too, like an effect that reruns or a `Show` that switches on.

```luau
const theme = UReact.Context("light")

theme("dark", function()
	print(theme())
	UReact.Mount(app, gui)
end)

print(theme())
```

## Values

```luau
const count = UReact.Value(0)

count()
count(5)
count:Get()
count:Set(5)
count:Update(function(n)
	return n + 1
end)
count:Peek()
```

Calling a value with nothing reads it and calling it with something sets it. `Peek` reads without being tracked. Setting a value to something equal does nothing, and `count:Set(value, true)` forces it, which you want after changing a table in place. The second argument to `UReact.Value` is your own equality function.

`UReact.Computed` makes a value out of other values, and `UReact.Effect` runs something whenever what it reads changes.

```luau
const doubled = UReact.Computed(function()
	return count() * 2
end)

UReact.Effect(function()
	print("count is", count())
end)
```

There is no list of dependencies. Whatever you read while a computed or effect runs is tracked.

- A computed only reruns when something it read changed, and nothing downstream reruns if the result is equal to the last one
- Updates are glitch free: something that depends on two values that both changed runs once, with both new values
- `UReact.Peek(x)` reads without tracking, and `UReact.Untrack(fn)` runs a function without tracking anything inside it
- `UReact.Batch(fn)` holds effects back until the function finishes, so several sets cause one rerun
- A plain function counts as a reactive expression anywhere a value is accepted
- `UReact.Read(x)` reads a value, a function or a Laundry `State`, and gives back anything else as it is, so a function can accept either
- An effect that writes to something it reads reruns until the value stops changing, and an error is reported if it never does
- Don't yield inside computeds and effects, spawn instead
- An error in a computed or effect is reported and everything else keeps running

### Watching

```luau
const stop = UReact.Observe(count, function(new, old)
	print(old, "->", new)
end, true)
```

`Observe` works on values, computeds, functions and Laundry `State`. The callback gets the new and old value, and the last argument also runs it right away. It returns a function that stops it. Values have the same thing as `count:Observe(callback)`.

### Laundry State

A Laundry `State` is read like any other value and is tracked in computeds, effects and properties.

```luau
const health = Laundry.State.New(100)

UReact.Effect(function()
	print(UReact.Read(health))
end)

health:Set(50)
```

## Instances

`UReact.New(class)(props)` makes an instance. Pass an instance instead of a class name to clone it. `UReact.Hydrate(instance)(props)` does the same to one that already exists and leaves it alone when cleaned up.

```luau
UReact.New("Frame")({
	Name = "Panel",
	Size = UDim2.fromScale(1, 1),
	Visible = isOpen,
	BackgroundColor3 = function()
		return if hovered() then red else gray
	end,
	Parent = gui,
})
```

A property can be:

- a plain value
- a value, computed, spring, tween or Laundry `State`, which keeps the property up to date
- a function, which is an expression that keeps the property up to date
- for an event, a function, which is connected as the handler

Properties are applied before children and `Parent` last, so the instance never shows up half built.

### Children

Everything in the array part of the table is a child: an instance, an array of children, `nil` or `false` (skipped, so `cond and Child` works), a function or a readable value.

```luau
UReact.New("Frame")({
	UReact.New("UICorner")({}),
	{ headerA, headerB },
	isOpen and body,
	function()
		return if loading() then spinner else list
	end,
})
```

A function or readable is rebuilt whenever what it reads changes. Instances that function made are destroyed on the rerun, and instances it only returned (like ones a `Show` or `For` manages) are removed from the parent when no longer returned.

### Special keys

These are the table keys in `[ ]`. Anywhere one takes something to write to, it can be a `Value`, a setter function or a Laundry `State`.

| Key | What it does |
| --- | --- |
| `[UReact.Children]` | the same as the array part |
| `[UReact.OnEvent("Activated")]` | connects a handler to an event |
| `[UReact.OnChange("Text")]` | calls a function with the new value when a property changes, not for the first one |
| `[UReact.Out("Text")]` | writes the property into a value now and every time it changes |
| `[UReact.Attribute("Power")]` | sets an attribute, which can be reactive |
| `[UReact.AttributeChange("Power")]` | calls a function when an attribute changes |
| `[UReact.AttributeOut("Power")]` | writes an attribute into a value |
| `[UReact.Ref]` | puts the instance in a value, and clears it when destroyed |
| `[UReact.Hover]` | keeps a value `true` while the mouse is over it |
| `[UReact.Press]` | keeps a value `true` while it is held down by the mouse or a finger |
| `[UReact.Focus]` | keeps a value `true` while a `TextBox` has focus |

### Actions

An action is a function that gets the instance, made with `UReact.Action(fn, priority)`. Actions run first, lowest priority first, before properties and children, and can use `UReact.Cleanup`. `UReact.Changed(property, fn)` is an action that calls `fn` with the current value and again on every change.

```luau
UReact.New("TextBox")({
	UReact.Changed("Text", function(text)
		query(text)
	end),
	UReact.Action(function(box)
		box:CaptureFocus()
	end),
})
```

It works in reverse too: if you destroy an instance yourself, its bindings are released and stop running.

## Control flow

### Show and Switch

`UReact.Show(condition, component, options)` builds the component while the condition is truthy and tears it down when it isn't. It returns a readable holding the instance, which you can use as a child.

```luau
UReact.New("Frame")({
	UReact.Show(isOpen, function()
		return UReact.New("Frame")({ Name = "Menu" })
	end, {
		Fallback = function()
			return UReact.New("TextLabel")({ Text = "Closed" })
		end,
		Exit = 0.3,
	}),
})
```

It only rebuilds when the condition goes between truthy and falsy, and what the component reads is not tracked, so it doesn't rebuild when those things change.

| Option | What it does |
| --- | --- |
| `Fallback` | built while the condition is falsy |
| `Exit` | seconds to keep the old one alive after it leaves, so it can animate out |

`UReact.Switch(source)` does the same with a table of components, and takes the same options.

```luau
UReact.Switch(tab)({
	Shop = function()
		return shopPage()
	end,
	Inventory = function()
		return inventoryPage()
	end,
}, { Fallback = notFound, Exit = 0.2 })
```

### For

`UReact.For(source, builder, options)` builds one item per entry and keeps each as long as it stays. The builder gets the **item** and its **index**, both as readables that update, and returns an instance.

```luau
UReact.New("Frame")({
	UReact.For(players, function(player, index)
		return UReact.New("TextLabel")({
			Text = function()
				return `{index()}. {player().Name}`
			end,
			LayoutOrder = index,
		})
	end),
})
```

What an entry belongs to is up to you, with the `By` option:

| `By` | An entry belongs to | Updates when something changes |
| --- | --- | --- |
| `"Value"` (default) | the value itself | the index |
| `"Index"` | its position | the item |
| a function | whatever the function returns for an item and index | both |

A function is the one to reach for when your list is rebuilt from scratch each time, like a snapshot from a server, but the entries have stable ids. Nothing is rebuilt and the readables just show the new data.

```luau
UReact.For(snapshot, buildRow, {
	By = function(entry)
		return entry.id
	end,
	Exit = 0.2,
})
```

`Exit` keeps a removed entry alive for that many seconds. Entries are destroyed when they leave the list, and arrays come out in order. Values should be unique with `By = "Value"`.

### Map

For when you want data out of a table instead of an instance list. Every entry has its own scope and reruns by itself when something it reads changes, and entries that stay the same are reused.

```luau
const labels = UReact.Map(names, function(name)
	return UReact.New("TextLabel")({ Text = name })
end)

const byId = UReact.MapPairs(players, function(key, player)
	return player.UserId, player.Name
end)
```

`Map` reuses an entry by value and `MapPairs` by key, as long as the value stays the same. `MapPairs` returns the new key and the new value. Both take an optional last argument that is called with an entry's result when it goes away.

## Animation

### Spring

```luau
const size, control = UReact.Spring(goal, 20, 1)
```

It returns a readable that eases toward the goal, and a function to push it around. Speed (default 10) and damping (default 1) can be reactive, and a damping under 1 overshoots. It works on numbers, `Vector2`, `Vector3`, `UDim`, `UDim2`, `Color3` and `Rect`.

```luau
control({ impulse = 40 })
control({ velocity = 0 })
control({ position = 100 })
```

`impulse` adds velocity, `velocity` sets it and `position` jumps without changing the goal. All springs share one heartbeat connection that disconnects once everything has settled.

### Tween

```luau
const faded = UReact.Tween(goal, { Time = 0.3, Easing = "QuadOut" })
```

Options are the same as [Tweenies](roblox.md), or a `TweenInfo`, and can be reactive. Every time the goal changes it tweens from wherever the value is now. Anything Tweenies can tween works, including colors blended in Oklab.

Both return a readable like any other, so they go straight into a property.

## Text

`UReact.Text(props)` makes a frame with [TextRedux](roblox.md) in it, so every character is its own label. The text properties use the names you know from a `TextLabel`, can be reactive, and everything else goes to the frame.

```luau
const frame = UReact.Text({
	Text = message,
	TextSize = 28,
	TextColor3 = Color3.new(1, 0.8, 0.2),
	TextXAlignment = Enum.TextXAlignment.Center,
	Size = UDim2.fromScale(1, 0.2),
	Redux = redux,
})
```

| Property | TextRedux |
| --- | --- |
| `Text` | the text |
| `Font` | `Font` (a `Font`, an `Enum.Font` or a `CustomFont`) |
| `TextSize` | `Size` |
| `TextColor3`, `TextTransparency` | `Color`, `Transparency` |
| `TextXAlignment`, `TextYAlignment` | `Alignment`, `VerticalAlignment` |
| `TextWrapped` | `Wrapped` |
| `LineHeight`, `CharacterSpacing`, `WordSpacing`, `Dynamic`, `ScaleReference`, `Stroke` | the same |
| `Redux` | a value that gets the TextRedux handle |

Layout happens off to the side, so a change shows up a moment later rather than inside the effect that caused it. Only what changed is sent to TextRedux. The `Redux` handle is how you get at the characters.

```luau
UReact.Effect(function()
	const handle = redux()

	if handle then
		for index, char in handle:GetCharacters() do
			Laundry.Tweenies.Play(char.Instance, {
				TextTransparency = { From = 1, To = 0 },
			}, { Delay = index * 0.03 })
		end
	end
end)
```

## Components

A component is a function. It takes props, which can be values or readables, and returns an instance. There is nothing to register.

```luau
const function Button(props)
	const hovered = UReact.Value(false)

	return UReact.New("TextButton")({
		Text = props.Text,
		[UReact.Hover] = hovered,
		BackgroundTransparency = UReact.Tween(UReact.Computed(function()
			return if hovered() then 0 else 0.5
		end), { Time = 0.1, Easing = "QuadOut" }),
		[UReact.OnEvent("Activated")] = props.OnClick,
	})
end

UReact.Mount(function()
	return UReact.New("Frame")({
		Button({ Text = "Play", OnClick = play }),
		Button({ Text = "Quit", OnClick = quit }),
	})
end, gui)
```

Everything `Button` makes belongs to whatever called it, so cleanup follows the tree without any extra work.

## Finding leaks

`UReact.Stats()` says how many reactive things are alive right now.

```luau
const before = UReact.Stats()

const app = UReact.Mount(buildMenu, gui)
app:Destroy()

print(UReact.Stats().Effects - before.Effects) -- 0
```

It counts `Values`, `Computeds`, `Effects` and `Scopes`, including the ones UReact makes for itself. After you destroy something, the numbers should be back to where they were. If they aren't, something outlived its owner.

## Speed

The engine tracks dependencies incrementally. When something reruns and reads the same things in the same order, which is almost always, nothing is relinked. Links between a value and the things watching it can be removed in one step, so tearing down a big interface that all reads one theme value is cheap, and nodes only allocate what they actually use.

These are the numbers from the engine's benchmarks (best of 9 runs under the plain Luau interpreter, so look at the ratios, not the milliseconds). They compare the final engine to UReact's own first draft, not to Fusion or Vide.

| Workload | First draft | Now | |
| --- | --- | --- | --- |
| 10k effects over 100 values, 500k reruns | 381 ms | 390 ms | same |
| 1 value watched by 5k effects, 100 updates | 995 ms | 218 ms | 4.6x faster |
| a chain of 1500 computeds, 150 updates | 126 ms | 111 ms | 1.1x faster |
| 2k effects whose dependency flips, 50 flips | 149 ms | 85 ms | 1.7x faster |
| create and destroy 20k nodes watching one value | 209 ms | 86 ms | 2.4x faster |
| one effect reading 20 values, 30k reruns | 194 ms | 144 ms | 1.3x faster |

Steady work, where nothing changes shape, costs the same as before. The gains are where it used to hurt: lots of things watching one value, dependencies that change, and teardown.

## Types

The types are exported from Laundry.

```luau
function Counter(start: Laundry.UReactValue<number>, label: Laundry.UReactUsedAs<string>): Instance
	-- ...
end
```

`UReactReadable<T>` is anything you can read, `UReactValue<T>` one you can also set, and `UReactUsedAs<T>` is a plain `T` or a readable one. `UReactScope`, `UReactContext<T>`, `UReactProps`, `UReactAction`, `UReactShowOptions` and `UReactForOptions` are there as well. `New` returns `any` since which class you get depends on a string, so cast it when you want the real type.

```luau
const frame = UReact.New("Frame")({}) :: Frame
```
