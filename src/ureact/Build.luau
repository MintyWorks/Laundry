--!strict

const Hamper = require("../Hamper")
const Reactive = require("./Reactive")

type Ctx = {
	instance: Instance,
	own: Hamper.Hamper?,
	hamper: Hamper.Hamper?,
}

type Apply = (ctx: Ctx, value: any) -> ()

type Special = {
	stage: number, -- 1 runs with the properties, 2 runs once everything is in place
	apply: Apply,
}

export type Action = {
	run: (instance: Instance) -> (),
	priority: number,
}

const SpecialMeta = {}
const ActionMeta = {}

const eventCache: { [string]: { [string]: boolean } } = {}

const Build = {}

const function special(stage: number, apply: Apply): any
	return setmetatable({ stage = stage, apply = apply }, SpecialMeta)
end

const function isEvent(instance: Instance, name: string): boolean
	const class = instance.ClassName
	local cache = eventCache[class]

	if cache == nil then
		cache = {}
		eventCache[class] = cache
	end

	const found: { [string]: boolean } = cache
	local known = found[name]

	if known == nil then
		const ok, member = pcall(function()
			return (instance :: any)[name]
		end)

		known = ok and typeof(member) == "RBXScriptSignal"
		found[name] = known
	end

	return known
end

const function makeCtx(instance: Instance, own: Hamper.Hamper?): Ctx
	return { instance = instance, own = own, hamper = nil }
end

-- each instance gets one hamper for its bindings, made the first time it needs one
const function bindOf(ctx: Ctx): Hamper.Hamper
	const known = ctx.hamper

	if known then
		return known
	end

	const made = Hamper.New()
	ctx.hamper = made
	made:LinkToInstance(ctx.instance)

	if ctx.own then
		ctx.own:Add(made, "Destroy")
	end

	return made
end

const function bindProp(ctx: Ctx, name: string, source: any)
	const instance = ctx.instance :: any

	Reactive.within(bindOf(ctx), Reactive.effect, function()
		instance[name] = Reactive.read(source)
	end)
end

const function setProp(ctx: Ctx, name: string, value: any)
	const kind = typeof(value)

	if kind == "function" then
		if isEvent(ctx.instance, name) then
			(ctx.instance :: any)[name]:Connect(value)
		else
			bindProp(ctx, name, value)
		end
	elseif kind == "table" and Reactive.isReadable(value) then
		bindProp(ctx, name, value)
	else
		(ctx.instance :: any)[name] = value
	end
end

local addChildren: (ctx: Ctx, value: any, collect: { [any]: boolean }?) -> ()

const function dynamicChildren(ctx: Ctx, source: any)
	local previous: { [any]: boolean } = {}

	Reactive.within(bindOf(ctx), Reactive.effect, function()
		const result = Reactive.read(source)
		const current: { [any]: boolean } = {}

		addChildren(ctx, result, current)

		-- things that stopped being returned leave, the ones this run made are already gone
		for inst in previous do
			if not current[inst] and (inst :: Instance).Parent == ctx.instance then
				(inst :: Instance).Parent = nil
			end
		end

		previous = current
	end)
end

addChildren = function(ctx: Ctx, value: any, collect: { [any]: boolean }?)
	if value == nil or value == false then
		return
	end

	const kind = typeof(value)

	if kind == "Instance" then
		value.Parent = ctx.instance

		if collect then
			collect[value] = true
		end
	elseif kind == "function" then
		dynamicChildren(ctx, value)
	elseif kind == "table" then
		if getmetatable(value) == ActionMeta then
			value.run(ctx.instance)
		elseif Reactive.isReadable(value) then
			dynamicChildren(ctx, value)
		else
			for _, child in value do
				addChildren(ctx, child, collect)
			end
		end
	else
		error(`A {kind} cannot be used as a child`, 0)
	end
end

const function build(instance: Instance, props: { [any]: any }, own: Hamper.Hamper?, owned: boolean): any
	if own and owned then
		own:Add(instance, "Destroy")
	end

	const ctx = makeCtx(instance, own)

	local last = 0
	local actions: { Action }? = nil

	for key, value in props do
		if type(key) == "number" then
			if key > last then
				last = key
			end

			if type(value) == "table" and getmetatable(value) == ActionMeta then
				actions = actions or {}
				table.insert(actions :: { Action }, value)
			end
		end
	end

	if actions then
		table.sort(actions, function(a, b)
			return a.priority < b.priority
		end)

		for _, action in actions do
			action.run(instance)
		end
	end

	local parent: any = nil
	local hasParent = false

	for key, value in props do
		if type(key) == "string" then
			if key == "Parent" then
				parent = value
				hasParent = true
			else
				setProp(ctx, key, value)
			end
		elseif type(key) == "table" and getmetatable(key) == SpecialMeta and (key :: any).stage == 1 then
			(key :: any).apply(ctx, value)
		end
	end

	for i = 1, last do
		const child = props[i]

		if not (type(child) == "table" and getmetatable(child) == ActionMeta) then
			addChildren(ctx, child)
		end
	end

	if hasParent then
		setProp(ctx, "Parent", parent)
	end

	for key, value in props do
		if type(key) == "table" and getmetatable(key) == SpecialMeta and (key :: any).stage == 2 then
			(key :: any).apply(ctx, value)
		end
	end

	return instance
end

-- creates a new instance of a class, or a clone of one you already have
function Build.create(class: string | Instance): (props: { [any]: any }) -> any
	return function(props)
		const instance = if typeof(class) == "string" then Instance.new(class) else (class :: Instance):Clone()
		return build(instance, props, Reactive.currentOwner(), true)
	end
end

-- same as create but on an instance that already exists, which is left alone when cleaning up
function Build.hydrate(instance: Instance): (props: { [any]: any }) -> any
	return function(props)
		return build(instance, props, Reactive.currentOwner(), false)
	end
end

-- parents what a component returned to a target, the same way children are
function Build.attach(target: Instance, result: any)
	addChildren(makeCtx(target, Reactive.currentOwner()), result)
end

function Build.action(run: (instance: Instance) -> (), priority: number?): Action
	return setmetatable({ run = run, priority = priority or 1 }, ActionMeta) :: any
end

function Build.changed(property: string, callback: (value: any) -> ()): Action
	return Build.action(function(instance)
		const conn = (instance :: any):GetPropertyChangedSignal(property):Connect(function()
			callback((instance :: any)[property])
		end)

		if Reactive.hasOwner() then
			Reactive.cleanup(conn)
		end

		callback((instance :: any)[property])
	end)
end

const function remember(make: (name: string) -> Apply, stage: number): (name: string) -> any
	const known: { [string]: any } = {}

	return function(name)
		local key = known[name]

		if key == nil then
			key = special(stage, make(name))
			known[name] = key
		end

		return key
	end
end

Build.Children = special(1, function(ctx, value)
	addChildren(ctx, value)
end)

Build.Ref = special(2, function(ctx, value)
	Reactive.assign(value, ctx.instance)

	bindOf(ctx):Add(function()
		Reactive.assign(value, nil)
	end)
end)

Build.Hover = special(1, function(ctx, value)
	const instance = ctx.instance :: any

	Reactive.assign(value, false)

	instance.MouseEnter:Connect(function()
		Reactive.assign(value, true)
	end)

	instance.MouseLeave:Connect(function()
		Reactive.assign(value, false)
	end)
end)

Build.Press = special(1, function(ctx, value)
	const instance = ctx.instance :: any

	Reactive.assign(value, false)

	instance.InputBegan:Connect(function(input: InputObject)
		const kind = input.UserInputType

		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			Reactive.assign(value, true)
		end
	end)

	instance.InputEnded:Connect(function(input: InputObject)
		const kind = input.UserInputType

		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			Reactive.assign(value, false)
		end
	end)

	instance.MouseLeave:Connect(function()
		Reactive.assign(value, false)
	end)
end)

Build.Focus = special(1, function(ctx, value)
	const instance = ctx.instance :: any

	Reactive.assign(value, false)

	instance.Focused:Connect(function()
		Reactive.assign(value, true)
	end)

	instance.FocusLost:Connect(function()
		Reactive.assign(value, false)
	end)
end)

Build.OnEvent = remember(function(name)
	return function(ctx, value)
		(ctx.instance :: any)[name]:Connect(value)
	end
end, 1)

Build.OnChange = remember(function(name)
	return function(ctx, value)
		const instance = ctx.instance :: any

		instance:GetPropertyChangedSignal(name):Connect(function()
			value(instance[name])
		end)
	end
end, 2)

Build.Out = remember(function(name)
	return function(ctx, value)
		const instance = ctx.instance :: any

		Reactive.assign(value, instance[name])

		instance:GetPropertyChangedSignal(name):Connect(function()
			Reactive.assign(value, instance[name])
		end)
	end
end, 2)

Build.Attribute = remember(function(name)
	return function(ctx, value)
		const instance = ctx.instance

		if Reactive.isReadable(value) then
			Reactive.within(bindOf(ctx), Reactive.effect, function()
				instance:SetAttribute(name, Reactive.read(value))
			end)
		else
			instance:SetAttribute(name, value)
		end
	end
end, 1)

Build.AttributeChange = remember(function(name)
	return function(ctx, value)
		const instance = ctx.instance

		instance:GetAttributeChangedSignal(name):Connect(function()
			value(instance:GetAttribute(name))
		end)
	end
end, 2)

Build.AttributeOut = remember(function(name)
	return function(ctx, value)
		const instance = ctx.instance

		Reactive.assign(value, instance:GetAttribute(name))

		instance:GetAttributeChangedSignal(name):Connect(function()
			Reactive.assign(value, instance:GetAttribute(name))
		end)
	end
end, 2)

return Build
