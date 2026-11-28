# Promise

Promises that can be cancelled. Callbacks always run deferred, never inside the call that settled the promise.

```luau
const Promise = Laundry.Promise

Promise.New(function(resolve, reject, onCancel)
	const thread = task.delay(1, resolve, "done")

	onCancel(function()
		task.cancel(thread)
	end)
end):Then(print)
```

An error inside an executor or a handler rejects the promise. A rejection nobody handles is warned about.

## Chaining

```luau
promise:Then(onResolved, onRejected)
promise:Catch(onRejected)
promise:Finally(function(status, ...) end)
promise:Tap(function(value) end)
promise:Timeout(5, "took too long")
```

Returning a promise from a handler makes the chain wait for it. `Finally` also runs when the promise is cancelled, with the status `"Cancelled"`. `Tap` runs a side effect and passes the values on.

## Waiting

```luau
const ok, value = promise:Await()
const value = promise:Expect()
const status, value = promise:AwaitStatus()
```

`Await` returns `true` and the values, or `false` and the error. A cancelled promise returns `false`. `Expect` returns the values and throws the error otherwise. `AwaitStatus` returns the status first.

## Cancelling

```luau
promise:Cancel()
promise:GetStatus()
```

Cancelling a promise cancels the promises that chain from it. Cancelling the end of a chain walks back up and cancels each promise nothing else is waiting on, so a long running step stops when its result is no longer wanted.

## Static helpers

```luau
Promise.Resolve(value)
Promise.Reject(reason)
Promise.Try(callback, ...)
Promise.Promisify(callback)
Promise.Delay(seconds)
Promise.FromEvent(signal, predicate)
Promise.All({ a, b, c })
Promise.AllSettled({ a, b, c })
Promise.Race({ a, b, c })
Promise.Any({ a, b, c })
Promise.Retry(callback, times, delay)
Promise.Is(value)
```

- `All` resolves with an array of the first value of each promise and rejects on the first rejection
- `AllSettled` resolves with an array of `{ Status, Value }`
- `Race` settles with the first promise to settle and cancels the rest
- `Any` resolves with the first resolved promise, and rejects with an array of errors if every one rejects
- `Retry` calls `callback(attempt)` again after a rejection, up to `times` extra attempts, waiting `delay` seconds between them
- `FromEvent` resolves on the first fire that passes the predicate and disconnects afterwards

```luau
Promise.Retry(function(attempt)
	return Promise.Try(fetchProfile, player.UserId)
end, 3, 2):Timeout(15):Catch(function(reason)
	warn("could not load profile", reason)
end)
```
