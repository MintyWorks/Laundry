# Changelog

## 0.3.2

- Added `Controllers`, a module loader modeled on YuriYves/luau-controllers
- `New` loads ModuleScripts (folders are searched, modules with children load their own) and registers each one by name and by every tail of its path, so lookups never search at runtime
- `GetController` finds one by name (`Input`), path (`Combat/Input`) or alias (`@Data`), and errors on a name that more than one controller has
- `Alias` maps a short name to a path like `ReplicatedStorage/Game/Systems/Combat`
- `Use` is `GetController` for controllers that need each other, it hands back a stand in that forwards once the controller has loaded
- `CallMethod` runs a method on every controller in order and stops at the first error, `SpawnMethod` gives each controller its own thread
- A controller that errors while loading is warned about and skipped, the rest keep loading

## 0.3.1

- `UReact` replaces the `UI` module that shipped in 0.3.0, so use `Laundry.UReact` from here on
- `UReact` is a reactive UI library with one way to do each thing: values you call like functions that track themselves, and scopes that are hampers
- `Mount` gives back a scope, `Run` and `Inner` put work under one, and a running computed or effect owns what it makes
- `New` and `Hydrate` with events, children, `Out`, `Ref`, `Hover`, `Press`, `Focus`, attributes and actions
- `Show`, `Switch` and `For` with `Fallback` and `Exit`, `For` keyed by value, index or any function, and `Map` and `MapPairs` for tables
- `On`, `After` and `Every` that clean up after themselves, and `Stats` for finding leaks
- `Spring` and `Tween` built on `Spring` and `Tweenies`, and `Text` built on `TextRedux`
- Laundry `State` works as an input everywhere
- Dependency tracking is incremental, up to 4x faster with many watchers on one value and 2x faster to tear down

## 0.3.0

- Added `UI`, a first version of the reactive UI library, replaced by `UReact` in 0.3.1

## 0.2.1

- Maintenance release

## 0.2.0

- Added `Tweenies`, `TextRedux`, `Emitter`, `Animations` and `Colors` for Roblox, plus `Easing`, `Maths` and `Strings`
- Documented all of the above in the docs site
- Fixed `Instances.WaitForChild` never rejecting on timeout
- Fixed `TextRedux` getting stuck and ignoring updates after a measuring error
- Fixed `RateLimiter.Remove` not removing the default key
- Fixed `Emitter` holding on to destroyed parts
- Fixed `Strings.Abbreviate` rounding negative numbers below 1000 away from zero

## 0.1.0

- Added `Hamper`, `Promise`, `Signal`, `State`, `Timing`, `Cooldown`, `RateLimiter`, `Spring`, `Pool`, `Queue` and `Tables`
- Added `Players` and `Instances` helpers for Roblox
- Added a docs site built from `docs/` and deployed to GitHub Pages
