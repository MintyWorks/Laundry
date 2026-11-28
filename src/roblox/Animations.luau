--!strict

const ContentProvider = game:GetService("ContentProvider")

const Hamper = require("../Hamper")
const Promise = require("../Promise")

export type LoadOptions = {
	Priority: Enum.AnimationPriority?,
	Looped: boolean?,
	Speed: number?,
	Weight: number?,
	FadeTime: number?,
	Group: string?, -- playing one animation stops the others in its group
}

export type PlayOptions = {
	FadeTime: number?,
	Weight: number?,
	Speed: number?,
	Looped: boolean?,
	Restart: boolean?, -- restart if it's already playing
}

export type AnimationId = string | number | Animation

export type Controller = {
	Animator: Animator,
	Load: (self: Controller, name: string, id: AnimationId, options: LoadOptions?) -> Controller,
	LoadMany: (self: Controller, list: { [string]: any }) -> Controller,
	Preload: (self: Controller, onProgress: ((done: number, total: number) -> ())?) -> Promise.Promise,
	Play: (self: Controller, name: string, options: PlayOptions?) -> AnimationTrack,
	PlayAsync: (self: Controller, name: string, options: PlayOptions?) -> Promise.Promise,
	Stop: (self: Controller, name: string, fade: number?) -> (),
	StopGroup: (self: Controller, group: string, fade: number?) -> (),
	StopAll: (self: Controller, fade: number?) -> (),
	Get: (self: Controller, name: string) -> AnimationTrack?,
	Has: (self: Controller, name: string) -> boolean,
	IsPlaying: (self: Controller, name: string) -> boolean,
	SetSpeed: (self: Controller, name: string, speed: number) -> (),
	SetWeight: (self: Controller, name: string, weight: number, fade: number?) -> (),
	OnMarker: (self: Controller, name: string, marker: string, callback: () -> ()) -> RBXScriptConnection,
	Destroy: (self: Controller) -> (),
}

type Entry = {
	Name: string,
	Animation: Animation,
	Track: AnimationTrack?,
	Options: LoadOptions,
}

type ControllerData = {
	Animator: Animator,
	_entries: { [string]: Entry },
	_hamper: Hamper.Hamper,
	_destroyed: boolean,
}

const Animations = {}
Animations.__index = Animations

const function toId(id: string | number): string
	if type(id) == "number" then
		return `rbxassetid://{id}`
	end

	if id:match("^%d+$") then
		return "rbxassetid://" .. id
	end

	return id
end

const function findAnimator(target: Instance): Animator
	if target:IsA("Animator") then
		return target
	end

	local host: Instance? = target

	if not (target:IsA("Humanoid") or target:IsA("AnimationController")) then
		host = target:FindFirstChildWhichIsA("Humanoid", true)
			or target:FindFirstChildWhichIsA("AnimationController", true)
	end

	if host == nil then
		error("Animations needs a Humanoid, AnimationController, Animator or a model holding one", 3)
	end

	local animator = host:FindFirstChildOfClass("Animator")

	if animator == nil then
		animator = Instance.new("Animator")
		animator.Parent = host
	end

	return animator :: Animator
end

const function track(self: ControllerData, entry: Entry): AnimationTrack
	local loaded = entry.Track

	if loaded == nil then
		if self._destroyed then
			error("Animation controller was destroyed", 3)
		end

		const made = self.Animator:LoadAnimation(entry.Animation)
		const options = entry.Options

		if options.Priority then
			made.Priority = options.Priority
		end

		if options.Looped ~= nil then
			made.Looped = options.Looped
		end

		self._hamper:Add(made, "Destroy")
		entry.Track = made
		loaded = made
	end

	return loaded :: AnimationTrack
end

const function entryOf(self: ControllerData, name: string): Entry
	const entry = self._entries[name]

	if entry == nil then
		error(`No animation called {name}`, 3)
	end

	return entry
end

-- target is a Humanoid, AnimationController, Animator or a model with one of those
function Animations.New(target: Instance): Controller
	const self: ControllerData = setmetatable({
		Animator = findAnimator(target),
		_entries = {},
		_hamper = Hamper.New(),
		_destroyed = false,
	}, Animations) :: any

	return self :: any
end

function Animations.Load(self: ControllerData, name: string, id: AnimationId, options: LoadOptions?): any
	const old = self._entries[name]

	if old then
		if old.Track then
			old.Track:Stop(0)
			old.Track:Destroy()
		end
	end

	local animation: Animation

	if typeof(id) == "Instance" then
		animation = id
	else
		animation = Instance.new("Animation")
		animation.Name = name
		animation.AnimationId = toId(id :: string | number)
		self._hamper:Add(animation)
	end

	self._entries[name] = {
		Name = name,
		Animation = animation,
		Track = nil,
		Options = options or {},
	}

	return self
end

function Animations.LoadMany(self: ControllerData, list: { [string]: any }): any
	for name, item in list do
		if type(item) == "table" then
			Animations.Load(self, name, item.Id, item)
		else
			Animations.Load(self, name, item)
		end
	end

	return self
end

-- loads the assets and builds every track so the first Play has no hitch
function Animations.Preload(self: ControllerData, onProgress: ((done: number, total: number) -> ())?): Promise.Promise
	return Promise.New(function(resolve, reject, onCancel)
		local cancelled = false
		onCancel(function()
			cancelled = true
		end)

		task.spawn(function()
			const list: { Instance } = {}

			for _, entry in self._entries do
				table.insert(list, entry.Animation)
			end

			local done = 0
			const total = #list

			const ok, err = pcall(function()
				ContentProvider:PreloadAsync(list, function()
					done += 1

					if onProgress then
						onProgress(done, total)
					end
				end)

				if cancelled or self._destroyed then
					return
				end

				for _, entry in self._entries do
					track(self, entry)
				end
			end)

			if cancelled then
				return
			end

			if ok then
				resolve(self)
			else
				reject(err)
			end
		end)
	end)
end

function Animations.Play(self: ControllerData, name: string, options: PlayOptions?): AnimationTrack
	const entry = entryOf(self, name)
	const loaded = track(self, entry)
	const opts: PlayOptions = options or {}
	const base = entry.Options

	const fade = opts.FadeTime or base.FadeTime or 0.1
	const weight = opts.Weight or base.Weight or 1
	const speed = opts.Speed or base.Speed or 1

	if base.Group then
		Animations.StopGroup(self, base.Group, fade, name)
	end

	if opts.Looped ~= nil then
		loaded.Looped = opts.Looped
	end

	if loaded.IsPlaying then
		if not opts.Restart then
			loaded:AdjustSpeed(speed)
			loaded:AdjustWeight(weight, fade)
			return loaded
		end

		loaded:Stop(0)
	end

	loaded:Play(fade, weight, speed)

	return loaded
end

-- resolves when the track stops, so don't wait on a looped one
function Animations.PlayAsync(self: ControllerData, name: string, options: PlayOptions?): Promise.Promise
	const loaded = Animations.Play(self, name, options)

	return Promise.New(function(resolve, _, onCancel)
		const conn = loaded.Stopped:Once(function()
			resolve(loaded)
		end)

		onCancel(function()
			conn:Disconnect()
		end)
	end)
end

function Animations.Stop(self: ControllerData, name: string, fade: number?)
	const entry = entryOf(self, name)

	if entry.Track and entry.Track.IsPlaying then
		entry.Track:Stop(fade or entry.Options.FadeTime or 0.1)
	end
end

function Animations.StopGroup(self: ControllerData, group: string, fade: number?, except: string?)
	for name, entry in self._entries do
		if name ~= except and entry.Options.Group == group then
			if entry.Track and entry.Track.IsPlaying then
				entry.Track:Stop(fade or entry.Options.FadeTime or 0.1)
			end
		end
	end
end

function Animations.StopAll(self: ControllerData, fade: number?)
	for _, entry in self._entries do
		if entry.Track and entry.Track.IsPlaying then
			entry.Track:Stop(fade or entry.Options.FadeTime or 0.1)
		end
	end
end

function Animations.Get(self: ControllerData, name: string): AnimationTrack?
	const entry = self._entries[name]

	if entry == nil then
		return nil
	end

	return track(self, entry)
end

function Animations.Has(self: ControllerData, name: string): boolean
	return self._entries[name] ~= nil
end

function Animations.IsPlaying(self: ControllerData, name: string): boolean
	const entry = self._entries[name]
	return entry ~= nil and entry.Track ~= nil and entry.Track.IsPlaying
end

function Animations.SetSpeed(self: ControllerData, name: string, speed: number)
	track(self, entryOf(self, name)):AdjustSpeed(speed)
end

function Animations.SetWeight(self: ControllerData, name: string, weight: number, fade: number?)
	track(self, entryOf(self, name)):AdjustWeight(weight, fade)
end

function Animations.OnMarker(
	self: ControllerData,
	name: string,
	marker: string,
	callback: () -> ()
): RBXScriptConnection
	const conn = track(self, entryOf(self, name)):GetMarkerReachedSignal(marker):Connect(callback)
	self._hamper:Add(conn)
	return conn
end

function Animations.Destroy(self: ControllerData)
	if self._destroyed then
		return
	end

	Animations.StopAll(self, 0)
	self._destroyed = true
	self._hamper:Destroy()
	table.clear(self._entries)
end

-- loads assets without a controller, ids can be numbers, strings or Animations
function Animations.PreloadIds(ids: { AnimationId }, onProgress: ((done: number, total: number) -> ())?): Promise.Promise
	return Promise.New(function(resolve, reject, onCancel)
		local cancelled = false
		onCancel(function()
			cancelled = true
		end)

		task.spawn(function()
			const list: { Instance } = {}
			const temp: { Instance } = {}

			for _, id in ids do
				if typeof(id) == "Instance" then
					table.insert(list, id)
				else
					const animation = Instance.new("Animation")
					animation.AnimationId = toId(id :: string | number)
					table.insert(list, animation)
					table.insert(temp, animation)
				end
			end

			local done = 0
			const total = #list

			const ok, err = pcall(function()
				ContentProvider:PreloadAsync(list, function()
					done += 1

					if onProgress then
						onProgress(done, total)
					end
				end)
			end)

			for _, animation in temp do
				animation:Destroy()
			end

			if cancelled then
				return
			end

			if ok then
				resolve()
			else
				reject(err)
			end
		end)
	end)
end

return Animations
