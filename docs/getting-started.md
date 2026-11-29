# Getting started

Laundry is a single package. Install it with Wally or point Rojo at `src`.

```toml
[dependencies]
Laundry = "mintyworks/laundry@0.3.0"
```

```luau
const Laundry = require("@packages/laundry")

const Hamper = Laundry.Hamper
const Promise = Laundry.Promise
```

Every module is also a type, so `Laundry.Hamper` works as both the constructor table and the `Hamper` type.

```luau
const hamper: Laundry.Hamper = Laundry.Hamper.New()
const promise: Laundry.Promise<number> = Laundry.Promise.Resolve(5)
```

## What to reach for

- Something needs to be undone later: [Hamper](hamper.md)
- Something happens later or can fail: [Promise](promise.md)
- Something needs to react to a value, a timer or a spring, or needs easing, maths or string formatting: [utilities](utilities.md)
- Something needs to follow a player, a character, a tag or an instance, or needs tweens, text, particles, animations or colors: [roblox helpers](roblox.md)
- Something needs an interface that stays in sync with your data: [UReact](ureact.md)

The modules in the utilities page only use the `task` library, so they run anywhere Roblox Luau runs. `Players`, `Instances`, `Colors`, `Tweenies`, `TextRedux`, `Emitter` and `Animations` live in the roblox folder and use Roblox services and instances, and so does `UReact`.
