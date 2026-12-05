--!strict

const Hamper = require("../Hamper")

type Equals = (a: any, b: any) -> boolean

-- anything that can own cleanup work: running nodes, roots and scope frames
type Frame = {
	owner: Hamper.Hamper?,
	parent: Frame?,
	ctx: { [any]: any }?,
}

type NodeData = {
	kind: number, -- 0 source, 1 computed, 2 effect, 3 frame
	value: any,
	fn: ((...any) -> any)?,
	state: number, -- 0 clean, 1 maybe stale, 2 stale
	sources: { NodeData }?,
	observers: { NodeData }?,
	gets: { NodeData }?, -- read this run but not in the same place last run
	matched: number, -- how many leading sources were read again in the same order
	sourceSlots: { number }?, -- where this node sits in each source's observers
	observerSlots: { number }?, -- where each observer has this node in its sources
	equals: Equals?,
	readonly: boolean,
	running: boolean,
	destroyed: boolean,
	owner: Hamper.Hamper?,
	parent: Frame?,
	ctx: { [any]: any }?, -- only context frames have one, it is not set up front so a node stays at 16 fields
}

type ReadMethods<T> = {
	Get: (self: any) -> T,
	Peek: (self: any) -> T,
	Observe: (self: any, callback: (value: T, previous: T) -> (), immediate: boolean?) -> () -> (),
	Destroy: (self: any) -> (),
}

type WriteMethods<T> = {
	Set: (self: any, value: T, force: boolean?) -> (),
	Update: (self: any, updater: (T) -> T) -> (),
}

export type Readable<T> = (() -> T) & ReadMethods<T>
export type Value<T> = (() -> T) & ((T) -> ()) & ReadMethods<T> & WriteMethods<T>
export type Effect = { Destroy: (self: any) -> () }
export type UsedAs<T> = T | Readable<T> | (() -> T)
export type Context<T> = (() -> T) & (<U...>(value: T, fn: () -> U...) -> U...)

const methods = {}

const NodeMeta = {
	__index = methods,
}

const adapters: { [any]: NodeData } = setmetatable({}, { __mode = "k" }) :: any
const queue: { NodeData } = {}

local reader: NodeData? = nil
local frame: Frame? = nil
local batchDepth = 0
local flushing = false

-- live nodes by kind, source / computed / effect / frame
const live = { 0, 0, 0, 0 }

const Reactive = {}

const function newNode(kind: number, fn: ((...any) -> any)?, value: any, equals: Equals?): NodeData
	live[kind + 1] += 1

	return setmetatable({
		kind = kind,
		value = value,
		fn = fn,
		state = 0,
		sources = nil,
		observers = nil,
		gets = nil,
		matched = 0,
		sourceSlots = nil,
		observerSlots = nil,
		equals = equals,
		readonly = false,
		running = false,
		destroyed = false,
		owner = nil,
		parent = frame,
	}, NodeMeta) :: any
end

const function ownerOf(target: Frame?): Hamper.Hamper?
	if target == nil then
		return nil
	end

	local owner = target.owner

	if owner == nil then
		owner = Hamper.New()
		target.owner = owner
	end

	return owner
end

const function cleanOwner(target: Frame)
	const owner = target.owner

	if owner then
		target.owner = nil
		owner:Destroy()
	end
end

const function register(node: NodeData, owner: Hamper.Hamper?)
	const home = owner or ownerOf(frame)

	if home then
		home:Add(node, "Destroy")
	end
end

const function same(node: NodeData, a: any, b: any): boolean
	const eq = node.equals

	if eq then
		return eq(a, b)
	end

	return a == b
end

-- links are two way and each side remembers its place on the other, so a link can be
-- removed in one step however many things are watching the same source
const function addLink(node: NodeData, source: NodeData, at: number)
	const known = source.observers
	const knownSlots = source.observerSlots
	const obs: { NodeData } = known or {}
	const slots: { number } = knownSlots or {}

	if known == nil or knownSlots == nil then
		source.observers = obs
		source.observerSlots = slots
	end

	const place = #obs + 1
	obs[place] = node
	slots[place] = at
	;(node.sourceSlots :: { number })[at] = place
end

const function removeLink(node: NodeData, at: number)
	const sources = node.sources :: { NodeData }
	const mine = node.sourceSlots :: { number }
	const source = sources[at]
	const obs = source.observers :: { NodeData }
	const slots = source.observerSlots :: { number }
	const place = mine[at]
	const last = #obs

	if place ~= last then
		-- the last observer takes the gap and is told where it moved to
		const moved = obs[last]
		const movedAt = slots[last]
		obs[place] = moved
		slots[place] = movedAt
		;(moved.sourceSlots :: { number })[movedAt] = place
	end

	obs[last] = nil
	slots[last] = nil
	sources[at] = nil
	mine[at] = nil
end

const function unlink(node: NodeData)
	const sources = node.sources

	if sources == nil then
		return
	end

	for i = #sources, 1, -1 do
		removeLink(node, i)
	end
end

-- after a run: keep the links that are still read, drop the ones that are not, add new ones
const function commit(node: NodeData, newGets: { NodeData }?, keep: number)
	const existing = node.sources

	if newGets == nil then
		-- the usual case, it read the same things in the same order as last time
		if existing == nil or #existing == keep then
			return
		end
	end

	const sources: { NodeData } = existing or {}

	if existing == nil then
		node.sources = sources
		node.sourceSlots = {}
	end

	for i = #sources, keep + 1, -1 do
		removeLink(node, i)
	end

	if newGets then
		for i = 1, #newGets do
			const at = #sources + 1
			sources[at] = newGets[i]
			addLink(node, newGets[i], at)
		end
	end
end

const function stale(node: NodeData, state: number)
	if node.state >= state then
		return
	end

	const wasClean = node.state == 0
	node.state = state

	if wasClean and node.kind == 2 then
		table.insert(queue, node)
	end

	const obs = node.observers

	if obs then
		for i = 1, #obs do
			stale(obs[i], 1)
		end
	end
end

const function report(err: any)
	task.spawn(error, tostring(err), 0)
end

const function traceback(err: any): string
	return debug.traceback(tostring(err), 2)
end

local flush: () -> ()

const function read(node: NodeData): any
	if node.running then
		error("Circular dependency between reactive values", 0)
	end

	if node.kind ~= 0 and node.state ~= 0 and not node.destroyed then
		Reactive._refresh(node)
	end

	const r = reader

	if r and r ~= node then
		const found = r.gets

		if found then
			found[#found + 1] = node
		else
			const sources = r.sources
			const at = r.matched + 1

			if sources and sources[at] == node then
				-- same thing in the same place as last run, nothing to link
				r.matched = at
			else
				r.gets = { node }
			end
		end
	end

	return node.value
end

const function update(node: NodeData)
	cleanOwner(node)

	const prevReader, prevFrame = reader, frame
	reader, frame = node, node
	node.gets = nil
	node.matched = 0
	node.running = true
	batchDepth += 1

	const ok, result = xpcall(node.fn :: any, traceback)

	batchDepth -= 1
	node.running = false
	reader, frame = prevReader, prevFrame

	const newGets = node.gets
	const sources = node.sources

	if newGets or (sources and #sources ~= node.matched) then
		commit(node, newGets, node.matched)
		node.gets = nil
	end

	if not ok then
		report(result)
	elseif node.kind == 1 then
		const old = node.value
		node.value = result

		if not same(node, old, result) then
			const obs = node.observers

			if obs then
				for i = 1, #obs do
					const observer = obs[i]

					-- whoever read this to trigger the refresh is about to see the new value anyway
					if observer ~= prevReader then
						-- a clean effect has to be queued or it would sit dirty and never run
						if observer.state == 0 and observer.kind == 2 then
							queue[#queue + 1] = observer
						end

						observer.state = 2
					end
				end
			end
		end
	end

	flush()
end

function Reactive._refresh(node: NodeData)
	if node.destroyed then
		node.state = 0
		return
	end

	if node.running then
		error("Circular dependency between reactive values", 0)
	end

	if node.state == 1 then
		const sources = node.sources

		if sources then
			for i = 1, #sources do
				Reactive._refresh(sources[i])

				if node.state == 2 then
					break
				end
			end
		end
	end

	if node.state == 2 then
		node.state = 0
		update(node)
	else
		node.state = 0
	end
end

flush = function()
	if flushing or batchDepth > 0 then
		return
	end

	flushing = true
	local i = 1

	while i <= #queue do
		const node = queue[i]
		i += 1

		if i > 50000 then
			report("Reactive effects keep triggering each other, is one of them writing a value it reads?")
			break
		end

		const ok, err = pcall(Reactive._refresh, node)

		if not ok then
			report(err)
		end
	end

	table.clear(queue)
	flushing = false
end

const function setValue(node: NodeData, value: any, force: boolean?)
	if not force and same(node, node.value, value) then
		return
	end

	node.value = value

	const obs = node.observers

	if obs then
		for i = 1, #obs do
			stale(obs[i], 2)
		end
	end

	flush()
end

const function destroyNode(node: NodeData)
	if node.destroyed then
		return
	end

	node.destroyed = true
	live[node.kind + 1] -= 1
	unlink(node)
	cleanOwner(node)
end

const function isNode(x: any): boolean
	return getmetatable(x :: any) == NodeMeta
end

const function isState(x: any): boolean
	return typeof(x) == "table" and not isNode(x) and typeof(x.Get) == "function" and typeof(x.Changed) == "table"
end

const function adapt(state: any): NodeData
	const existing = adapters[state]

	if existing then
		return existing
	end

	const node = newNode(0, nil, state:Get(), nil)
	node.parent = nil
	node.readonly = true
	adapters[state] = node

	state.Changed:Connect(function(value: any)
		setValue(node, value)
	end)

	return node
end

-- how many live nodes there are, for spotting leaks. includes the ones UReact makes itself
function Reactive.stats(): { Values: number, Computeds: number, Effects: number, Scopes: number }
	return { Values = live[1], Computeds = live[2], Effects = live[3], Scopes = live[4] }
end

function Reactive.isReadable(x: any): boolean
	const kind = typeof(x)

	if kind == "function" then
		return true
	end

	if kind ~= "table" then
		return false
	end

	if isNode(x) then
		return (x :: any).kind < 2
	end

	return isState(x)
end

function Reactive.isValue(x: any): boolean
	return isNode(x) and (x :: any).kind == 0 and not (x :: any).readonly
end

function Reactive.read(x: any): any
	const kind = typeof(x)

	if kind == "function" then
		return x()
	end

	if kind == "table" then
		if isNode(x) then
			return read(x)
		end

		if isState(x) then
			return read(adapt(x))
		end
	end

	return x
end

function Reactive.peek(x: any): any
	const kind = typeof(x)

	if kind == "function" then
		return Reactive.untrack(x)
	end

	if kind == "table" then
		if isNode(x) then
			if x.running then
				error("Circular dependency between reactive values", 0)
			end

			if x.kind ~= 0 and x.state ~= 0 and not x.destroyed then
				Reactive._refresh(x)
			end

			return x.value
		end

		if isState(x) then
			return x:Get()
		end
	end

	return x
end

-- writes through a Value, a plain setter function or a Laundry State
function Reactive.assign(target: any, value: any)
	if isNode(target) then
		setValue(target, value)
	elseif typeof(target) == "function" then
		target(value)
	elseif typeof(target) == "table" and typeof(target.Set) == "function" then
		target:Set(value)
	else
		error("Cannot assign to a " .. typeof(target), 2)
	end
end

const function finishFrame(prevFrame: Frame?, prevReader: NodeData?, ok: boolean, ...: any): ...any
	frame, reader = prevFrame, prevReader

	if not ok then
		error((...), 0)
	end

	return ...
end

function Reactive.untrack(fn: (...any) -> ...any, ...: any): ...any
	const prevFrame, prevReader = frame, reader
	reader = nil
	return finishFrame(prevFrame, prevReader, pcall(fn, ...))
end

-- runs fn with every owned thing going into this hamper, used by scopes
function Reactive.within(owner: Hamper.Hamper, fn: (...any) -> ...any, ...: any): ...any
	const prevFrame, prevReader = frame, reader
	frame = { owner = owner, parent = prevFrame, ctx = nil } :: Frame
	reader = nil
	return finishFrame(prevFrame, prevReader, pcall(fn, ...))
end

function Reactive.runIn(target: Frame, fn: (...any) -> ...any, ...: any): ...any
	const prevFrame, prevReader = frame, reader
	frame = target
	reader = nil
	return finishFrame(prevFrame, prevReader, pcall(fn, ...))
end

-- a loose frame that is destroyed by whoever made it, not by the current owner
function Reactive.frame(): any
	return newNode(3, nil, nil, nil)
end

function Reactive.destroy(target: any)
	destroyNode(target)
end

function Reactive.currentOwner(): Hamper.Hamper?
	return ownerOf(frame)
end

function Reactive.ownerOf(target: any): Hamper.Hamper?
	return ownerOf(target)
end

function Reactive.hasOwner(): boolean
	return frame ~= nil
end

function Reactive.batch(fn: () -> ())
	batchDepth += 1
	const ok, err = pcall(fn :: any)
	batchDepth -= 1

	if batchDepth == 0 then
		flush()
	end

	if not ok then
		error(err, 0)
	end
end

function Reactive.source<T>(initial: T, equals: Equals?): Value<T>
	const node = newNode(0, nil, initial, equals)
	register(node, nil)
	return node :: any
end

function Reactive.computed<T>(fn: () -> T, equals: Equals?): Readable<T>
	const node = newNode(1, fn :: any, nil, equals)
	node.readonly = true
	node.state = 2
	register(node, nil)
	Reactive._refresh(node)
	return node :: any
end

function Reactive.effect(fn: () -> ()): Effect
	const node = newNode(2, fn :: any, nil, nil)
	node.state = 2
	register(node, nil)
	Reactive._refresh(node)
	return node :: any
end

-- a read only source that only the library itself writes to
function Reactive.output<T>(initial: T): Readable<T>
	const node = newNode(0, nil, initial, nil)
	node.readonly = true
	register(node, nil)
	return node :: any
end

-- calls back when something changes, returns the function that stops it
function Reactive.observe(target: any, callback: (value: any, previous: any) -> (), immediate: boolean?): () -> ()
	local first = true
	local previous: any = nil

	const watcher = Reactive.effect(function()
		const value = Reactive.read(target)

		if first then
			first = false
			previous = value

			if immediate then
				Reactive.untrack(callback, value, value)
			end

			return
		end

		const before = previous
		previous = value
		Reactive.untrack(callback, value, before)
	end)

	return function()
		destroyNode(watcher :: any)
	end
end

function Reactive.set(node: any, value: any, force: boolean?)
	setValue(node, value, force)
end

function Reactive.cleanup(item: any)
	const owner = ownerOf(frame)

	if owner == nil then
		error("cleanup was called outside of a root, scope or reactive function", 2)
	end

	if typeof(item) == "table" and not isNode(item) then
		if typeof(item.Destroy) ~= "function" and typeof(item.Disconnect) ~= "function" then
			-- objects with lowercase destroy and disconnect methods
			if typeof(item.destroy) == "function" then
				owner:Add(function()
					item:destroy()
				end)
				return
			elseif typeof(item.disconnect) == "function" then
				owner:Add(function()
					item:disconnect()
				end)
				return
			end
		end
	end

	owner:Add(item)
end

function Reactive.root(fn: (destroy: () -> ()) -> ...any): (() -> (), ...any)
	const node = newNode(3, nil, nil, nil)
	register(node, nil)

	const function destroy()
		destroyNode(node)
	end

	const prevFrame, prevReader = frame, reader
	frame = node
	reader = nil

	const ok, result = pcall(function()
		return table.pack(destroy, fn(destroy))
	end)

	frame, reader = prevFrame, prevReader

	if not ok then
		destroyNode(node)
		error(result, 0)
	end

	return table.unpack(result :: any, 1, (result :: any).n)
end

function Reactive.context<T>(default: T?): Context<T>
	const key = {}

	const function ctx(...: any): any
		if select("#", ...) == 0 then
			local at = frame

			while at do
				const values = at.ctx

				if values and values[key] ~= nil then
					return values[key]
				end

				at = at.parent
			end

			return default
		end

		const value, fn = ...
		const node = newNode(3, nil, nil, nil)
		node.ctx = { [key] = value }
		register(node, nil)

		const prevFrame, prevReader = frame, reader
		frame = node
		reader = nil

		return finishFrame(prevFrame, prevReader, pcall(fn))
	end

	return ctx :: any
end

function methods.Get(self: NodeData): any
	return read(self)
end

function methods.Peek(self: NodeData): any
	return Reactive.peek(self)
end

function methods.Set(self: NodeData, value: any, force: boolean?)
	if self.readonly or self.kind ~= 0 then
		error("This value is read only", 2)
	end

	setValue(self, value, force)
end

function methods.Update(self: NodeData, updater: (any) -> any)
	if self.readonly or self.kind ~= 0 then
		error("This value is read only", 2)
	end

	setValue(self, updater(Reactive.peek(self)))
end

function methods.Observe(self: NodeData, callback: (value: any, previous: any) -> (), immediate: boolean?): () -> ()
	return Reactive.observe(self, callback, immediate)
end

function methods.Destroy(self: NodeData)
	destroyNode(self)
end

NodeMeta.__call = function(self: NodeData, ...: any): any
	if select("#", ...) == 0 then
		return read(self)
	end

	if self.readonly or self.kind ~= 0 then
		error("This value is read only", 2)
	end

	setValue(self, (...))
	return nil
end

return Reactive
