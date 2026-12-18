--!strict

const Controllers = require("@self/Controllers")
const Cooldown = require("@self/Cooldown")
const Easing = require("@self/Easing")
const Hamper = require("@self/Hamper")
const Maths = require("@self/Maths")
const Pool = require("@self/Pool")
const Promise = require("@self/Promise")
const Queue = require("@self/Queue")
const RateLimiter = require("@self/RateLimiter")
const Signal = require("@self/Signal")
const Spring = require("@self/Spring")
const State = require("@self/State")
const Strings = require("@self/Strings")
const Tables = require("@self/Tables")
const Timing = require("@self/Timing")
const Animations = require("@self/roblox/Animations")
const Colors = require("@self/roblox/Colors")
const Emitter = require("@self/roblox/Emitter")
const Instances = require("@self/roblox/Instances")
const Players = require("@self/roblox/Players")
const TextRedux = require("@self/roblox/TextRedux")
const Tweenies = require("@self/roblox/Tweenies")
const UReact = require("@self/ureact")

--const Net = require("@self/roblox/Net")

export type Cooldown = Cooldown.Cooldown
export type Hamper = Hamper.Hamper
export type Pool<T> = Pool.Pool<T>
export type PoolOptions<T> = Pool.PoolOptions<T>
export type Promise<T = any> = Promise.Promise<T>
export type PromiseStatus = Promise.Status
export type Queue<T> = Queue.Queue<T>
export type RateLimiter = RateLimiter.RateLimiter
export type Signal<T... = ...any> = Signal.Signal<T...>
export type Connection = Signal.Connection
export type Spring = Spring.Spring
export type State<T> = State.State<T>
export type Timer = Timing.Timer
export type Debounced = Timing.Debounced
export type Throttled = Timing.Throttled
export type EaseFn = Easing.EaseFn
export type Tweenies = Tweenies.Tweenies
export type TweeniesOptions = Tweenies.Options
export type Emitter = Emitter.Emitter
export type EmitterConfig = Emitter.Config
export type AnimationController = Animations.Controller
export type TextRedux = TextRedux.TextRedux
export type TextCustomization = TextRedux.Customization
export type CustomFont = TextRedux.CustomFont
export type UReactReadable<T> = UReact.Readable<T>
export type UReactValue<T> = UReact.Value<T>
export type UReactUsedAs<T> = UReact.UsedAs<T>
export type UReactContext<T> = UReact.Context<T>
export type UReactScope = UReact.Scope
export type UReactProps = UReact.Props
export type UReactAction = UReact.Action
export type UReactShowOptions = UReact.ShowOptions
export type UReactForOptions = UReact.ForOptions

return {
	Animations = Animations,
	Colors = Colors,
	Controllers = Controllers,
	Cooldown = Cooldown,
	Easing = Easing,
	Emitter = Emitter,
	Hamper = Hamper,
	Maths = Maths,
	Pool = Pool,
	Promise = Promise,
	Queue = Queue,
	RateLimiter = RateLimiter,
	Signal = Signal,
	Spring = Spring,
	State = State,
	Strings = Strings,
	Tables = Tables,
	TextRedux = TextRedux,
	Timing = Timing,
	Tweenies = Tweenies,
	UReact = UReact,
	Instances = Instances,
	Players = Players,
}
