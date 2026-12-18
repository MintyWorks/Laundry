# Utilities

## Signal

```luau
const signal = Laundry.Signal.New()

const connection = signal:Connect(function(a, b)
	print(a, b)
end)

signal:Once(print)
signal:Fire(1, 2)
signal:Wait()
connection:Disconnect()
signal:Destroy()
```

Every callback runs in its own thread, so a yielding callback never blocks the others. Connecting or disconnecting while the signal fires is safe.

## State

```luau
const health = Laundry.State.New(100)
const percent = Laundry.State.Computed({ health }, function(value)
	return value / 100
end)

health:Observe(function(value, previous)
	print(previous, "->", value)
end, true)

health:Set(80)
health:Update(function(value)
	return value - 10
end)

print(percent:Get())
```

Setting the same value does nothing. `Computed` states are read only and update whenever one of their sources changes. Call `Destroy` on a computed state to stop it listening.

## Timing

```luau
const timer = Laundry.Timing.After(3, function() end)
const loop = Laundry.Timing.Every(1, function(dt) end)
timer:Cancel()
loop:Cancel()

const save = Laundry.Timing.Debounce(2, function(...) end)
save:Call()
save:Flush()
save:Cancel()

const shoot = Laundry.Timing.Throttle(0.25, function(...) end)
if shoot:Call() then
	print("fired")
end
```

`Debounce` runs once after calls stop for the given time. `Throttle` runs the first call and ignores the ones that follow until the time has passed, and `Call` returns whether it ran.

## Cooldown

```luau
const dash = Laundry.Cooldown.New(1.5)

if dash:Use(player) then
	performDash(player)
end

dash:GetRemaining(player)
dash:IsReady(player)
dash:Reset(player)
```

The key is optional. Reset a key when its player leaves.

## RateLimiter

A token bucket per key, for remotes and anything else that needs a burst allowance.

```luau
const limiter = Laundry.RateLimiter.New(10, 2)

remote.OnServerEvent:Connect(function(player)
	if not limiter:Take(player) then
		return
	end
end)

limiter:Remove(player)
```

`New(capacity, refillPerSecond)` starts every key full. `Take(key, cost)` removes tokens when enough are left and returns whether it did.

## Spring

```luau
const spring = Laundry.Spring.New(Vector3.zero, 12, 0.7)
spring:SetTarget(Vector3.new(0, 10, 0))

RunService.Heartbeat:Connect(function(dt)
	part.Position = spring:Step(dt)
end)

spring:Impulse(Vector3.new(0, 20, 0))
spring:Snap(Vector3.zero)
spring:IsSettled()
```

`Speed` is the angular frequency and `Damping` is the damping ratio. Below 1 it overshoots, at 1 it settles without overshoot, above 1 it creeps in. Works with numbers, `Vector2`, `Vector3` and `vector`. The step is exact, so large time steps stay stable.

## Pool

```luau
const pool = Laundry.Pool.New({
	Create = function()
		return template:Clone()
	end,
	Reset = function(item)
		item.Parent = nil
	end,
	MaxSize = 50,
	Prewarm = 10,
})

const bullet = pool:Acquire()
pool:Release(bullet)
```

Items released above `MaxSize` are destroyed. `Clear` and `Destroy` destroy the idle items. Instances are destroyed with `Destroy` unless you pass your own `Destroy`.

## Queue

A double ended queue with constant time operations.

```luau
const queue = Laundry.Queue.New()
queue:Push(1)
queue:PushFront(0)
queue:Pop()
queue:PopBack()
queue:Peek()
queue:Size()
queue:ToArray()
```

## Controllers

A module loader. It loads ModuleScripts as controllers, lets them find each other, and calls a method on all of them at once.

```luau
-- main script
const Controllers = Laundry.Controllers
Controllers.New(script:GetChildren())
Controllers:CallMethod("Hello")
```

```luau
-- inside a controller
const Controllers = Laundry.Controllers

const input = Controllers:GetController("Input")
const combatInput = Controllers:GetController("Combat/Input")

const object = {}

Controllers.New(script:GetChildren())

function object:Hello()
	print("hello")
end

return object
```

`New` takes a list of instances, loads every ModuleScript in it (folders are searched, a module's own children are left for that module to load) and registers each one under its name and under every tail of its path, so `Sword`, `Combat/Sword` and `Game/Combat/Sword` all work. When two controllers share a name the name errors, so use a longer path for those.

```luau
Controllers.Alias({
	Combat = "ReplicatedStorage/Game/Systems/Combat",
	Data = "ServerScriptService/Core/Data/Main",
})

const data = Controllers:GetController("@Data")
const sword = Controllers:Use("@Combat/Sword")
```

`GetController` loads the controller first if it hasn't been yet, and errors if it is in the middle of loading. When two controllers need each other, one of them has to use `Use` instead. `Use` gives back a stand in that forwards to the controller once it has finished loading, so only touch it after loading is done.

`CallMethod(name, ...)` calls `name` on every controller that has it, in load order, and stops if one errors. `SpawnMethod(name, ...)` gives each one its own thread so a yield or an error in one doesn't touch the others. A controller that errors while loading is warned about and skipped.

## Tables

`DeepCopy`, `DeepFreeze`, `DeepEquals`, `Merge`, `DeepMerge`, `Keys`, `Values`, `Count`, `Map`, `Filter`, `Reduce`, `Find`, `Reverse`, `Shuffle`, `Sample`, `Chunk` and `Flatten`.

```luau
const copy = Laundry.Tables.DeepCopy(config)
const merged = Laundry.Tables.DeepMerge(defaults, overrides)
const doubled = Laundry.Tables.Map({ 1, 2, 3 }, function(value)
	return value * 2
end)
const shuffled = Laundry.Tables.Shuffle(list, Random.new(seed))
```

`DeepCopy` and `DeepMerge` copy plain data and keep cycles intact. `Shuffle` and `Sample` take an optional `Random`.

## Easing

Easing functions take progress from 0 to 1 and return the eased progress.

```luau
const ease = Laundry.Easing.Get("QuadOut")
print(ease(0.5))

const fromEnum = Laundry.Easing.FromEnum(Enum.EasingStyle.Back, Enum.EasingDirection.Out)
const curve = Laundry.Easing.Bezier(0.25, 0.1, 0.25, 1)
```

Names are the style plus the direction, like `SineIn`, `CubicInOut` or `BounceOut`. `Linear` also takes a direction so every name has the same shape. `Easing.Functions` holds all of them, and `Get` errors on a name it doesn't know. `Bezier` takes the same four numbers as CSS `cubic-bezier`.

## Maths

```luau
const Maths = Laundry.Maths

Maths.Lerp(0, 10, 0.5)
Maths.InverseLerp(0, 10, 5)
Maths.Remap(5, 0, 10, 100, 200, true)
Maths.Round(17, 5)
Maths.Wrap(370, 0, 360)
Maths.PingPong(time, 3)
Maths.SmoothStep(0, 1, 0.3)
Maths.Damp(current, target, 8, dt)
Maths.MoveToward(current, target, 5 * dt)
Maths.Approx(a, b)
Maths.AngleDiff(from, to)
Maths.LerpAngle(from, to, 0.5)
Maths.Bezier({ a, b, c, d }, 0.5)
Maths.WeightedPick({ "common", "rare" }, { 90, 10 })
```

`Damp` is a frame rate independent version of `a + (b - a) * rate` and works on vectors too. `Bezier` takes any number of points, numbers or vectors. Angles are in radians. `WeightedPick` takes an optional `Random` and returns `nil` when the weights add up to nothing.

## Strings

```luau
const Strings = Laundry.Strings

Strings.Trim("  hi  ")
Strings.Split("a,b,c", ",")
Strings.StartsWith(text, "Hello")
Strings.EndsWith(text, "!")
Strings.Capitalize("sword")
Strings.Truncate(text, 20)
Strings.Commas(1234567)
Strings.Abbreviate(1500)
Strings.Time(3725)
```

`Commas` gives `1,234,567`, `Abbreviate` gives `1.5K` (up to `T`, with an optional number of decimals) and `Time` gives `2:05` or `1:02:05`. `Truncate` counts bytes, so keep it away from text with multi byte characters.
