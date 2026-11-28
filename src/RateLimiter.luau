--!strict

type Bucket = {
	Tokens: number,
	Updated: number,
}

type RateLimiterData = {
	Capacity: number,
	Rate: number,
	_buckets: { [any]: Bucket },
}

export type RateLimiter = {
	Capacity: number,
	Rate: number,
	Take: (self: RateLimiter, key: any?, cost: number?) -> boolean,
	GetTokens: (self: RateLimiter, key: any?) -> number,
	Remove: (self: RateLimiter, key: any?) -> (),
	Clear: (self: RateLimiter) -> (),
}

const none = {}

const RateLimiter = {}
RateLimiter.__index = RateLimiter

const function topup(self: RateLimiterData, id: any): Bucket
	const now = os.clock()
	local bucket = self._buckets[id]

	if bucket == nil then
		bucket = { Tokens = self.Capacity, Updated = now }
		self._buckets[id] = bucket
	else
		bucket.Tokens = math.min(self.Capacity, bucket.Tokens + (now - bucket.Updated) * self.Rate)
		bucket.Updated = now
	end

	return bucket
end

function RateLimiter.New(capacity: number, refillPerSecond: number): RateLimiter
	return setmetatable({
		Capacity = capacity,
		Rate = refillPerSecond,
		_buckets = {},
	}, RateLimiter) :: any
end

function RateLimiter.Take(self: RateLimiterData, key: any?, cost: number?): boolean
	const bucket = topup(self, if key == nil then none else key)
	const amount = cost or 1

	if bucket.Tokens < amount then
		return false
	end

	--bucket.Tokens = 0 -- for testbruh
	bucket.Tokens -= amount

	return true
end

function RateLimiter.GetTokens(self: RateLimiterData, key: any?): number
	return topup(self, if key == nil then none else key).Tokens
end

function RateLimiter.Remove(self: RateLimiterData, key: any?)
	self._buckets[if key == nil then none else key] = nil
end

function RateLimiter.Clear(self: RateLimiterData)
	self._buckets = {}
end

return RateLimiter
