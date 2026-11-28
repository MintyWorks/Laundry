--!strict

const CollectionService = game:GetService("CollectionService")

const Hamper = require("../Hamper")
const Promise = require("../Promise")

const Instances = {}

function Instances.Create(
	className: string,
	properties: { [string]: any }?,
	children: { Instance }?
): any
	const instance = Instance.new(className :: any)
	const target: any = instance
	local parent: Instance? = nil

	if properties then
		for name, value in properties do
			if name == "Parent" then
				parent = value
			else
				target[name] = value
			end
		end
	end

	if children then
		for _, child in children do
			child.Parent = instance
		end
	end

	--instance.Archivable = false
	instance.Parent = parent

	return instance
end

function Instances.WaitForChild(parent: Instance, name: string, timeout: number?): Promise.Promise
	const existing = parent:FindFirstChild(name)

	if existing then
		return Promise.Resolve(existing)
	end

	return Promise.New(function(resolve, reject, onCancel)
		local connection: any = nil
		local timer: thread? = nil

		const function finish()
			if connection then
				connection:Disconnect()
			end

			if timer then
				pcall(task.cancel, timer)
			end
		end

		connection = parent.ChildAdded:Connect(function(child)
			if child.Name == name then
				finish()
				resolve(child)
			end
		end)

		if timeout then
			timer = task.delay(timeout, function()
				-- finish() would cancel this very thread before it can reject
				timer = nil
				finish()
				reject(`Timed out waiting for {name} in {parent:GetFullName()}`)
			end)
		end

		onCancel(finish)
	end)
end

function Instances.Tagged(
	tag: string,
	onAdded: (instance: Instance, hamper: Hamper.Hamper) -> (),
	onRemoved: ((instance: Instance) -> ())?
): Hamper.Hamper
	const root = Hamper.New()

	const function add(instance: Instance)
		const scope = root:Extend(instance)
		task.spawn(onAdded, instance, scope)
	end

	root:Connect(CollectionService:GetInstanceAddedSignal(tag), add)

	root:Connect(CollectionService:GetInstanceRemovedSignal(tag), function(instance: Instance)
		root:Remove(instance)

		if onRemoved then
			task.spawn(onRemoved, instance)
		end
	end)

	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end

	return root
end

function Instances.ObserveChildren(
	parent: Instance,
	onAdded: (child: Instance, hamper: Hamper.Hamper) -> (),
	onRemoved: ((child: Instance) -> ())?
): Hamper.Hamper
	const root = Hamper.New()

	const function add(child: Instance)
		const scope = root:Extend(child)
		task.spawn(onAdded, child, scope)
	end

	root:Connect(parent.ChildAdded, add)

	root:Connect(parent.ChildRemoved, function(child: Instance)
		root:Remove(child)

		if onRemoved then
			task.spawn(onRemoved, child)
		end
	end)

	for _, child in parent:GetChildren() do
		add(child)
	end

	return root
end

function Instances.ObserveProperty(
	instance: Instance,
	property: string,
	callback: (value: any) -> (),
	immediate: boolean?
): RBXScriptConnection
	const target: any = instance

	const connection = instance:GetPropertyChangedSignal(property):Connect(function()
		callback(target[property])
	end)

	if immediate then
		task.spawn(callback, target[property])
	end

	return connection
end

function Instances.ClearChildren(parent: Instance, className: string?)
	for _, child in parent:GetChildren() do
		if className == nil or child:IsA(className) then
			child:Destroy()
		end
	end
end

return Instances
