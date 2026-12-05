--!strict

const Hamper = require("./Hamper")
const Animate = require("@self/Animate")
const Build = require("@self/Build")
const Dynamic = require("@self/Dynamic")
const Reactive = require("@self/Reactive")
const Text = require("@self/Text")

export type Readable<T> = Reactive.Readable<T>
export type Value<T> = Reactive.Value<T>
export type UsedAs<T> = Reactive.UsedAs<T>
export type Context<T> = Reactive.Context<T>
export type Effect = Reactive.Effect
export type Action = Build.Action
export type ShowOptions = Dynamic.ShowOptions
export type ForOptions = Dynamic.ForOptions
export type Props = { [any]: any }

-- a scope is a hamper that can also run things on its behalf
export type Scope = Hamper.Hamper & {
	Run: (self: any, fn: (...any) -> ...any, ...any) -> ...any,
	Inner: (self: any) -> any,
}

const scopeMethods: { [string]: any } = {}

const scopeMeta = {
	__index = scopeMethods,
}

-- a scope can do everything a hamper can
for name, fn in Hamper :: any do
	if type(fn) == "function" and name ~= "New" and string.sub(name, 1, 2) ~= "__" then
		scopeMethods[name] = fn
	end
end

const UReact = {}

-- everything made while a function runs inside a scope belongs to it
function scopeMethods.Run(self: any, fn: (...any) -> ...any, ...: any): ...any
	return Reactive.within(self, fn, ...)
end

-- a new scope that is destroyed together with this one
function scopeMethods.Inner(self: any): any
	const kid = UReact.Scope()
	self:Add(kid, "Destroy")
	return kid
end

function UReact.Scope(): Scope
	const scope = Hamper.New()
	setmetatable(scope :: any, scopeMeta)
	return scope :: any
end

-- runs a component in a new scope, parents what it returns, and gives the scope back
function UReact.Mount(component: () -> any, target: Instance?): Scope
	const scope = UReact.Scope()

	Reactive.within(scope, function()
		const result = component()

		if target then
			Build.attach(target, result)
		end
	end)

	return scope
end

-- connects and disconnects with whatever is running
function UReact.On(signal: any, callback: (...any) -> ()): any
	const conn = signal:Connect(callback)

	if Reactive.hasOwner() then
		Reactive.cleanup(conn)
	end

	return conn
end

function UReact.After(seconds: number, callback: () -> ()): thread
	const owner = Reactive.currentOwner()

	if owner then
		return owner:Delay(seconds, callback)
	end

	return task.delay(seconds, callback)
end

function UReact.Every(seconds: number, callback: () -> ()): thread
	const function loop()
		while true do
			task.wait(seconds)

			const ok, err = pcall(callback :: any)

			if not ok then
				warn(err)
			end
		end
	end

	const owner = Reactive.currentOwner()

	if owner then
		return owner:Spawn(loop)
	end

	return task.spawn(loop)
end

return {
	Value = Reactive.source,
	Computed = Reactive.computed,
	Effect = Reactive.effect,
	Observe = Reactive.observe,
	Batch = Reactive.batch,
	Untrack = Reactive.untrack,
	Peek = Reactive.peek,
	Read = Reactive.read,
	IsReadable = Reactive.isReadable,

	Scope = UReact.Scope,
	Mount = UReact.Mount,
	Cleanup = Reactive.cleanup,
	Context = Reactive.context,
	On = UReact.On,
	After = UReact.After,
	Every = UReact.Every,
	Stats = Reactive.stats,

	New = Build.create,
	Hydrate = Build.hydrate,
	Text = Text.create,
	Action = Build.action,
	Changed = Build.changed,

	Show = Dynamic.show,
	Switch = Dynamic.switch,
	For = Dynamic.forEach,
	Map = Dynamic.map,
	MapPairs = Dynamic.mapPairs,

	Spring = Animate.spring,
	Tween = Animate.tween,

	Children = Build.Children,
	Ref = Build.Ref,
	Hover = Build.Hover,
	Press = Build.Press,
	Focus = Build.Focus,
	OnEvent = Build.OnEvent,
	OnChange = Build.OnChange,
	Out = Build.Out,
	Attribute = Build.Attribute,
	AttributeChange = Build.AttributeChange,
	AttributeOut = Build.AttributeOut,
}
