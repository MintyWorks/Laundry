# UReact

UReact is Laundry's UI library. It takes the best parts of two libraries and makes them one design:

- from [Vide](https://centau.github.io/vide/): reads are tracked automatically, values are callable, and you never list dependencies
- from [Fusion](https://elttob.uk/Fusion/0.3/tutorials/): scopes that make lifetimes explicit, the special keys, and table helpers that reuse work
- from Laundry: a scope **is** a [Hamper](hamper.md), animation runs on [Tweenies](roblox.md) and `Spring`, text runs on [TextRedux](roblox.md), and Laundry `State` works as an input anywhere

There is one way to do each thing, and everything lives on one table.

```luau
const UReact = Laundry.UReact
```

## A first look

```luau
const destroy = UReact.Mount(function()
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

destroy()
```

`Mount` runs your function, parents what it returns and gives you back one function that tears down everything it made. No connections to track and nothing to disconnect.

Prefer to say exactly what owns what? Use a scope.

```luau
const scope = UReact.Scope()

const count = scope:Value(0)

scope:New("TextButton")({
	Text = scope:Computed(function()
		return `Clicked {count()} times`
	end),
	Activated = function()
		count(count() + 1)
	end,
})

scope:Destroy()
```

Both do the same job, and you can mix them freely.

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

There is no list of dependencies and no `use`. Whatever you read while a computed or effect runs is tracked.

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

## Ownership

Everything you make belongs to something, and when that thing goes away so does everything it owns: instances are destroyed, effects stop, connections disconnect. Things that can own:

- a **root**, made with `UReact.Mount` or `UReact.Root`
- a **running computed or effect**, which owns what it made during that run and cleans it up before the next one
- a **scope**

```luau
UReact.Effect(function()
	const frame = UReact.New("Frame")({ Name = name() })

	UReact.Cleanup(function()
		print("before the next run, or when destroyed")
	end)
end)
```

Each time `name` changes, the old frame is destroyed and a new one is made. You never destroy anything yourself.

`UReact.Cleanup` takes anything a Hamper takes: functions, connections, instances and objects with `Destroy`. `UReact.Root(fn)` returns the function that destroys everything, followed by whatever your function returned. `UReact.Mount(component, target)` is a root that also parents the result to the target, the same as children.

### Scopes

A scope is a root you hold on to. It is a Hamper, so it does everything a Hamper does as well.

```luau
const scope = UReact.Scope()

scope:Connect(someSignal, function() end)
scope:Delay(5, function() end)
scope:Add(function()
	print("cleaned up")
end)

scope:Destroy()
```

| Scope method | Does |
| --- | --- |
| `Value`, `Computed`, `Effect`, `Observe` | the same as on `UReact`, owned by the scope |
| `New`, `Hydrate`, `Text` | the same, owned by the scope |
| `Show`, `Switch`, `For`, `Map`, `MapPairs` | the same, owned by the scope |
| `Tween`, `Spring` | the same, owned by the scope |
| `Run(fn, ...)` | runs a function, and everything it makes is owned by the scope |
| `Inner()` | a new scope that is destroyed with this one |
| `Derive()` | a new independent scope |
| `Clean()` | destroys everything it owns and stays usable |

`Run` is how you put ordinary functions, like your own components, under a scope.

```luau
const function Card(title)
	return UReact.New("Frame")({ Name = title })
end

const card = scope:Run(Card, "Shop")
```

### Your own scope methods

Pass tables of functions to `UReact.Scope` to add methods. The first argument is always the scope.

```luau
const Components = {
	Card = function(scope, props)
		return scope:New("Frame")({
			Name = props.Title,
			BackgroundColor3 = Color3.fromRGB(30, 30, 30),
		})
	end,
}

const scope = UReact.Scope(Components)
scope:Card({ Title = "Shop" })
scope:Inner():Card({ Title = "Inventory" })
```

Inner and derived scopes have the same methods. A method can't reuse the name of a built in one.

### Context

A context hands a value down without passing it through every component. It reaches things that are built later too, like an effect that reruns or a `Show` that switches on.

```luau
const theme = UReact.Context("light")

theme("dark", function()
	print(theme())
	UReact.Mount(app, gui)
end)

print(theme())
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

### Cleanup, both ways

Instances made inside a root, scope or reactive function are destroyed with it. It works in reverse too: if you destroy an instance yourself, its bindings are released and stop running.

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

By default an entry belongs to its value, so reordering the list moves the same instances around instead of rebuilding them, and the index readable updates. With `By = "Index"` an entry belongs to its position, and the item readable updates instead.

| Option | What it does |
| --- | --- |
| `By` | `"Value"` (default) or `"Index"` |
| `Exit` | seconds to keep a removed entry alive |

Entries are destroyed when they leave the list. Arrays come out in order. Values should be unique with `By = "Value"`, so use `By = "Index"` if they aren't.

### Map

For when you want data out of a table instead of an instance list. Every entry has its own scope and reruns by itself when something it reads changes, and entries that stay the same are reused.

```luau
const labels = scope:Map(names, function(name)
	return UReact.New("TextLabel")({ Text = name })
end)

const byId = scope:MapPairs(players, function(key, player)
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

```luau
const hovered = scope:Value(false)

scope:New("TextButton")({
	[UReact.Hover] = hovered,
	BackgroundTransparency = scope:Tween(scope:Computed(function()
		return if hovered() then 0 else 0.5
	end), { Time = 0.15, Easing = "QuadOut" }),
})
```

## Text

`UReact.Text(props)` makes a frame with [TextRedux](roblox.md) in it, so every character is its own label. The text properties use the names you know from a `TextLabel`, can be reactive, and everything else goes to the frame.

```luau
const frame = scope:Text({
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

Everything `Button` makes belongs to whatever called it, so cleanup follows the tree without any extra work. When you want the Fusion habit of calling components as `scope:Button(...)`, pass them as scope methods.

## Coming from Fusion or Vide

| If you know | UReact |
| --- | --- |
| Fusion `scope:Value`, Vide `source` | `UReact.Value`, `scope:Value` |
| Fusion `scope:Computed(function(use)`, Vide `derive` | `UReact.Computed(function()`, no `use` |
| Fusion `scope:Observer` | `UReact.Observe`, `value:Observe` |
| Fusion `scope:New`, Vide `create` | `UReact.New` |
| Fusion `scope:Hydrate` | `UReact.Hydrate` |
| Fusion `peek`, Vide `read` | `UReact.Peek`, `UReact.Read` |
| Vide `effect`, `batch`, `untrack`, `cleanup`, `context`, `root`, `mount` | the same names on `UReact`, capitalized |
| Vide `show`, `switch` | `UReact.Show`, `UReact.Switch`, with `Fallback` and `Exit` |
| Vide `indexes`, `values` | `UReact.For`, with `By = "Index"` for `indexes` |
| Fusion `ForValues`, `ForPairs` | `UReact.Map`, `UReact.MapPairs` |
| Fusion `OnEvent`, `OnChange`, `Out`, `Children`, attribute keys | the same names on `UReact` |
| Vide `action`, `changed` | `UReact.Action`, `UReact.Changed` |
| Fusion `Tween`, `Spring`, Vide `spring` | `UReact.Tween`, `UReact.Spring` |

The things that went away are on purpose. There is no `use` since reads track themselves, and no scope argument on computeds since a running computed already owns what it makes.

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
