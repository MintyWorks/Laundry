--!strict

const Reactive = require("./Reactive")

export type ShowOptions = {
	Fallback: (() -> any)?,
	Exit: number?,
}

export type ForOptions = {
	By: ("Value" | "Index" | (item: any, index: any) -> any)?,
	Exit: number?,
}

type Constructor = () -> any

type Entry = {
	kid: any,
	inst: any,
	item: any,
	position: any,
	data: any,
	node: any,
	value: any,
}

const Dynamic = {}

-- an exit time keeps something alive after it is removed, so it can animate out
const function retire(kid: any, exit: number?)
	if exit and exit > 0 then
		task.delay(exit, Reactive.destroy, kid)
	else
		Reactive.destroy(kid)
	end
end

-- runs a constructor in its own frame so it can be torn down on its own
const function build(constructor: (...any) -> any, ...: any): (any, any)
	const kid = Reactive.frame()
	const ok, inst = pcall(Reactive.runIn, kid, constructor, ...)

	if not ok then
		Reactive.destroy(kid)
		error(inst, 0)
	end

	return inst, kid
end

const function present(pick: () -> Constructor?, exit: number?): any
	const result = Reactive.output(nil)

	Reactive.effect(function()
		const constructor = pick()
		local inst: any = nil
		local kid: any = nil

		if constructor then
			inst, kid = build(constructor)
		end

		Reactive.set(result, inst)

		if kid then
			Reactive.cleanup(function()
				retire(kid, exit)
			end)
		end
	end)

	return result
end

function Dynamic.show(condition: any, component: Constructor, options: ShowOptions?): any
	const flag = Reactive.computed(function()
		const value = Reactive.read(condition)
		return value ~= nil and value ~= false
	end)

	const fallback = if options then options.Fallback else nil

	return present(function()
		return if flag() then component else fallback
	end, if options then options.Exit else nil)
end

function Dynamic.switch(source: any): (map: { [any]: Constructor }, options: ShowOptions?) -> any
	return function(map, options)
		const key = Reactive.computed(function()
			return Reactive.read(source)
		end)

		const fallback = if options then options.Fallback else nil

		return present(function()
			return map[key()] or fallback
		end, if options then options.Exit else nil)
	end
end

const function keep(entries: { [any]: Entry })
	if Reactive.hasOwner() then
		Reactive.cleanup(function()
			for _, entry in entries do
				Reactive.destroy(entry.kid)
			end

			table.clear(entries)
		end)
	end
end

const function each(data: any, visit: (key: any, value: any) -> ())
	if #data > 0 then
		for i = 1, #data do
			visit(i, data[i])
		end
	else
		for key, value in data do
			visit(key, value)
		end
	end
end

-- one item per value by default, per index with By = "Index", or per whatever a function says
function Dynamic.forEach(source: any, builder: (item: any, index: any) -> any, options: ForOptions?): any
	const by: any = if options and options.By then options.By else "Value"
	const byFn: ((item: any, index: any) -> any)? = if type(by) == "function" then by else nil

	if byFn == nil and by ~= "Value" and by ~= "Index" then
		error(`For can be By = "Value", By = "Index" or a function, not {tostring(by)}`, 3)
	end

	const byIndex = by == "Index"
	const exit = if options then options.Exit else nil
	const entries: { [any]: Entry } = {}
	const result = Reactive.output({})

	keep(entries)

	Reactive.effect(function()
		const data = Reactive.read(source) or {}
		const out = {}
		const seen: { [any]: boolean } = {}

		each(data, function(index, value)
			const id = if byFn then byFn(value, index) elseif byIndex then index else value

			if seen[id] then
				return
			end

			seen[id] = true

			local entry = entries[id]

			if entry then
				-- whichever of the two is not the id is what moves under an existing entry
				if byFn then
					Reactive.set(entry.item, value)
					Reactive.set(entry.position, index)
				elseif byIndex then
					Reactive.set(entry.item, value)
				else
					Reactive.set(entry.position, index)
				end
			else
				const kid = Reactive.frame()
				const item = Reactive.runIn(kid, Reactive.output, value)
				const position = Reactive.runIn(kid, Reactive.output, index)
				const ok, inst = pcall(Reactive.runIn, kid, builder, item, position)

				if not ok then
					Reactive.destroy(kid)
					error(inst, 0)
				end

				entry = { kid = kid, inst = inst, item = item, position = position }
				entries[id] = entry
			end

			table.insert(out, (entry :: Entry).inst)
		end)

		for id, entry in entries do
			if not seen[id] then
				entries[id] = nil
				retire(entry.kid, exit)
			end
		end

		Reactive.set(result, out)
	end)

	return result
end

type Process = (a: any, b: any) -> (any, any)

-- turns a table into another table, every entry has its own scope and reruns by itself
-- when something it reads changes, and entries that stay the same are reused
const function mapTable(input: any, process: Process, mode: string, destroy: ((a: any, b: any) -> ())?): any
	local entries: { [any]: Entry } = {}

	const function discard(entry: Entry)
		Reactive.destroy(entry.kid)

		if destroy then
			const result = entry.value
			local ok, err

			if mode == "pairs" and result then
				ok, err = pcall(destroy :: any, result[1], result[2])
			else
				ok, err = pcall(destroy :: any, result)
			end

			if not ok then
				warn(err)
			end
		end
	end

	if Reactive.hasOwner() then
		Reactive.cleanup(function()
			for _, entry in entries do
				discard(entry)
			end

			entries = {}
		end)
	end

	const result = Reactive.computed(function()
		const data = Reactive.read(input) or {}
		const nextEntries: { [any]: Entry } = {}
		local output: { [any]: any } = {}

		for key, value in data do
			const id = if mode == "values" then value else key
			local entry: Entry? = nextEntries[id]

			if entry == nil then
				entry = entries[id]

				if entry and mode == "pairs" and entry.data ~= value then
					entry = nil
				end

				if entry == nil then
					const kid = Reactive.frame()

					const node = Reactive.runIn(kid, Reactive.computed, function()
						if mode == "values" then
							return (process(value, nil))
						end

						const newKey, newValue = process(key, value)
						return { newKey, newValue }
					end)

					entry = { kid = kid, inst = nil, data = value, node = node, value = nil, item = nil, position = nil }
				end

				nextEntries[id] = entry :: Entry
			end

			const found = entry :: Entry
			const current = found.node()
			found.value = current

			if mode == "values" then
				output[key] = current
			else
				output[current[1]] = current[2]
			end
		end

		-- anything that did not make it into the new round is done for
		const kept: { [any]: boolean } = {}

		for _, entry in nextEntries do
			kept[entry] = true
		end

		for _, entry in entries do
			if not kept[entry] then
				discard(entry)
			end
		end

		entries = nextEntries

		return output
	end)

	-- entries should be torn down when they leave, not whenever someone next reads
	Reactive.effect(function()
		result()
	end)

	return result
end

function Dynamic.map(input: any, process: (value: any) -> any, destroy: ((result: any) -> ())?): any
	return mapTable(input, process :: any, "values", destroy :: any)
end

function Dynamic.mapPairs(
	input: any,
	process: (key: any, value: any) -> (any, any),
	destroy: ((key: any, value: any) -> ())?
): any
	return mapTable(input, process, "pairs", destroy)
end

return Dynamic
