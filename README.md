# Laundry

A utility library for Roblox projects. It bundles the small pieces most games end up rewriting: a cleaner, promises, signals, reactive state, timing helpers, tweens, text and particles, UReact for reactive UI, plus Roblox specific helpers for players, tags, instances and animations.

## Features

- `Hamper`: a Janitor style cleaner. Takes functions, connections, instances, threads, promises and anything with `Destroy`, `Disconnect`, `Cancel` or `Clean`. Cleans in reverse order, supports keys, child hampers, delayed and spawned threads, and instance linking
- `Promise`: cancellable promises with `Then`, `Catch`, `Finally`, `Tap`, `Timeout`, `Await`, `Expect`, plus `All`, `AllSettled`, `Race`, `Any`, `Retry`, `Delay`, `FromEvent`, `Try` and `Promisify`. Cancelling a chain cancels what nobody else is waiting on
- `Signal`: yield safe signal with `Connect`, `Once`, `Wait` and typed arguments
- `State`: reactive values and `Computed` values built from other states
- `Timing`: `After`, `Every`, `Debounce` and `Throttle` with cancel support
- `Cooldown` and `RateLimiter`: per key cooldowns and token buckets for abilities and remotes
- `Spring`: critically, under and over damped springs for numbers and vectors
- `Controllers`: a module loader. Loads ModuleScripts as controllers, finds them by name, path or alias, and calls a method on all of them with `CallMethod` or `SpawnMethod`. `Use` covers controllers that need each other
- `Pool`, `Queue` and `Tables` utilities
- `Easing`, `Maths` and `Strings`: easing curves (including `Bezier`), lerp/remap/damp style maths and string formatting like `Commas`, `Abbreviate` and `Time`
- `Players`: `OnPlayer`, `OnCharacter` and `OnPlayerCharacter` that hand you a hamper that cleans itself when the player or character goes away
- `Instances`: `Create`, `WaitForChild` (as a promise), `Tagged`, `ObserveChildren`, `ObserveProperty`
- `Tweenies`: tweens for instances, attributes, models and plain tables, with beziers, repeats, reverses and Oklab color blending
- `TextRedux`: per character text with word wrapping, alignment, strokes and custom glyph atlas fonts, where every character is its own label you can tween
- `Emitter`: pooled part and `ParticleEmitter` bursts with spread, gravity, spin, scale and color over lifetime
- `Animations`: named animation tracks with groups, fading, preloading and marker callbacks
- `Colors`: Oklab `Lerp`, `Lighten`, `Darken` and `ColorSequence` sampling
- `UReact`: a reactive UI library. Values that track themselves, scopes that are hampers, `New` with events, children and special keys, `Show`, `Switch` and `For` with exit times, springs, tweens, per character text and leak stats, all built on the rest of Laundry
- Written in strict Luau

## Install

```toml
[dependencies]
Laundry = "mintyworks/laundry@0.3.2"
```

Check Releases for rbxm build

## Example

```luau
const Laundry = require("@packages/laundry")

Laundry.Players.OnPlayerCharacter(function(player, character, hamper)
	const humanoid = character:WaitForChild("Humanoid")

	hamper:Connect(humanoid.Died, function()
		print(player.Name, "died")
	end)

	hamper:Delay(5, function()
		print("still alive after 5 seconds")
	end)
end)

Laundry.Promise.Retry(function()
	return loadData(player)
end, 3, 1):Then(function(data)
	print(data)
end):Catch(warn)
```

Docs: [getting started](docs/getting-started.md), [hamper](docs/hamper.md), [promise](docs/promise.md), [utilities](docs/utilities.md), [roblox helpers](docs/roblox.md) and [UReact](docs/ureact.md).

## License

MIT. See [LICENSE](LICENSE).
