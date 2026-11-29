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
export type Scope = any

type Extras = { { [string]: any } }

const scopeMethods: { [string]: any } = {}

const scopeMeta = {
	__index = scopeMethods,
}

const function applyExtras(scope: any, extras: Extras)
	for _, methods in extras do
		for name, fn in methods do
			if scopeMethods[name] ~= nil then
				error(`{name} is already a scope method, pick another name`, 4)
			end

			rawset(scope, name, fn)
		end
	end
end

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

function UReact.Scope(...: { [string]: any }): Scope
	const scope = Hamper.New()
	const extras: Extras = { ... }

	setmetatable(scope :: any, scopeMeta)
	rawset(scope :: any, "_extras", extras)
	applyExtras(scope, extras)

	return scope
end

-- a new scope with the same extra methods, which is independent of this one
function scopeMethods.Derive(self: any): Scope
	return UReact.Scope(table.unpack(rawget(self, "_extras") or {}))
end

-- like Derive but dies with the scope it came from
function scopeMethods.Inner(self: any): Scope
	const kid = scopeMethods.Derive(self)
	self:Add(kid, "Destroy")
	return kid
end

function scopeMethods.Value(self: any, initial: any, equals: any?): any
	return Reactive.within(self, Reactive.source, initial, equals)
end

function scopeMethods.Computed(self: any, fn: any, equals: any?): any
	return Reactive.within(self, Reactive.computed, fn, equals)
end

function scopeMethods.Effect(self: any, fn: any): any
	return Reactive.within(self, Reactive.effect, fn)
end

function scopeMethods.Observe(self: any, target: any, callback: any, immediate: boolean?): any
	return Reactive.within(self, Reactive.observe, target, callback, immediate)
end

function scopeMethods.Map(self: any, input: any, process: any, destroy: any?): any
	return Reactive.within(self, Dynamic.map, input, process, destroy)
end

function scopeMethods.MapPairs(self: any, input: any, process: any, destroy: any?): any
	return Reactive.within(self, Dynamic.mapPairs, input, process, destroy)
end

function scopeMethods.Tween(self: any, goal: any, options: any?): any
	return Reactive.within(self, Animate.tween, goal, options)
end

function scopeMethods.Spring(self: any, goal: any, speed: any?, damping: any?): (any, any)
	return Reactive.within(self, Animate.spring, goal, speed, damping)
end

function scopeMethods.Show(self: any, condition: any, component: any, options: ShowOptions?): any
	return Reactive.within(self, Dynamic.show, condition, component, options)
end

function scopeMethods.Switch(self: any, source: any): (map: { [any]: any }, options: ShowOptions?) -> any
	const pick = Dynamic.switch(source)

	return function(map, options)
		return Reactive.within(self, pick, map, options)
	end
end

function scopeMethods.For(self: any, source: any, builder: any, options: ForOptions?): any
	return Reactive.within(self, Dynamic.forEach, source, builder, options)
end

function scopeMethods.New(self: any, class: string | Instance): (props: Props) -> any
	const make = Build.create(class)

	return function(props)
		return Reactive.within(self, make, props)
	end
end

function scopeMethods.Hydrate(self: any, instance: Instance): (props: Props) -> any
	const make = Build.hydrate(instance)

	return function(props)
		return Reactive.within(self, make, props)
	end
end

function scopeMethods.Text(self: any, props: Props): any
	return Reactive.within(self, Text.create, props)
end

return {
	Scope = UReact.Scope,

	Value = Reactive.source,
	Computed = Reactive.computed,
	Effect = Reactive.effect,
	Observe = Reactive.observe,
	Batch = Reactive.batch,
	Untrack = Reactive.untrack,
	Peek = Reactive.peek,
	Read = Reactive.read,
	Cleanup = Reactive.cleanup,
	Context = Reactive.context,
	Root = Reactive.root,
	IsReadable = Reactive.isReadable,

	New = Build.create,
	Hydrate = Build.hydrate,
	Mount = Build.mount,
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
