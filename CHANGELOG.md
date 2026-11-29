# Changelog

## 0.3.1

- `UReact` replaces the `UI` module that shipped in 0.3.0, so use `Laundry.UReact` from here on
- `UReact` is a reactive UI library that combines automatic tracking and scopes into one design
- Values are callable and track themselves, with `Computed`, `Effect`, `Observe`, `Batch`, `Untrack`, `Context`, `Root` and `Mount`
- Scopes are hampers, so they can do everything a hamper can, and a running computed or effect owns what it makes
- `New` and `Hydrate` with events, children, `Out`, `Ref`, `Hover`, `Press`, `Focus`, attributes and actions
- `Show` and `Switch` with `Fallback` and `Exit`, `For` for lists, and `Map` and `MapPairs` for tables
- `Spring` and `Tween` built on `Spring` and `Tweenies`, and `Text` built on `TextRedux`
- Laundry `State` works as an input everywhere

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
