# Hamper

A `Hamper` collects things that need cleaning up and cleans them in one call. Items are cleaned in reverse order, so whatever was added last goes first. A cleanup that errors is warned about and does not stop the rest.

```luau
const hamper = Laundry.Hamper.New()

hamper:Add(part)
hamper:Add(function()
	print("cleaned")
end)
hamper:Connect(RunService.Heartbeat, function(dt)
	step(dt)
end)

hamper:Clean()
```

## What it accepts

- functions are called
- threads are cancelled with `task.cancel`
- connections are disconnected
- instances are destroyed
- tables use the first of `Destroy`, `Disconnect`, `Cancel`, `Clean` they have, or the method name you pass as the second argument to `Add`

```luau
hamper:Add(connectionObject, "Close")
```

## Keys

Give an item a key to replace it later. Adding under an existing key cleans the old item first.

```luau
hamper:Add(createHighlight(), nil, "highlight")
hamper:Add(createHighlight(), nil, "highlight")

hamper:Get("highlight")
hamper:Has("highlight")
hamper:Remove("highlight")
hamper:Detach("highlight")
```

`Remove` cleans the item, `Detach` takes it out without cleaning it. Both also accept the item itself instead of a key.

## Helpers

```luau
hamper:Connect(signal, callback, key)
hamper:Delay(2, callback, key)
hamper:Spawn(callback, key)
hamper:AddPromise(promise)
hamper:Extend(key)
hamper:LinkToInstance(instance)
```

`Delay` and `Spawn` take themselves out of the hamper once they finish. `AddPromise` cancels the promise on clean and drops it once it settles. `Extend` returns a child hamper that is destroyed with its parent.

## Clean and Destroy

`Clean` empties the hamper and leaves it usable. `Destroy` cleans it and marks it destroyed, after which anything added is cleaned straight away. `LinkToInstance` destroys the hamper when the instance is destroyed.

```luau
const hamper = Laundry.Hamper.New()
hamper:LinkToInstance(script.Parent)

hamper:Connect(script.Parent.Touched, function(other)
	print(other.Name)
end)
```
