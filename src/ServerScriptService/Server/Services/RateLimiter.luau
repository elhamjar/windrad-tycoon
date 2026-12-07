--!strict
-- RateLimiter: Token-Bucket pro Spieler und Schlüssel (z. B. Remote-Name).
-- Nutzung:
--   local limiter = RateLimiter.new(10, 5) -- max. 10 Burst, 5 Aufrufe/s Nachfüllrate
--   if not limiter:allow(player) then return end
-- Einträge werden bei PlayerRemoving automatisch gelöscht.

local Players = game:GetService("Players")

type Bucket = { tokens: number, last: number }

export type Limiter = {
	capacity: number,
	refillPerSecond: number,
	buckets: { [Player]: Bucket },
	allow: (self: Limiter, player: Player, cost: number?) -> boolean,
}

local RateLimiter = {}
RateLimiter.__index = RateLimiter

local allLimiters: { Limiter } = setmetatable({}, { __mode = "v" }) :: any

function RateLimiter.new(capacity: number, refillPerSecond: number): Limiter
	assert(capacity > 0 and refillPerSecond > 0, "RateLimiter: ungültige Parameter")
	local self = setmetatable({
		capacity = capacity,
		refillPerSecond = refillPerSecond,
		buckets = {},
	}, RateLimiter) :: any
	table.insert(allLimiters, self)
	return self :: Limiter
end

function RateLimiter.allow(self: Limiter, player: Player, cost: number?): boolean
	local price = cost or 1
	local now = os.clock()
	local bucket = self.buckets[player]
	if not bucket then
		bucket = { tokens = self.capacity, last = now }
		self.buckets[player] = bucket
	end
	local elapsed = now - bucket.last
	bucket.tokens = math.min(self.capacity, bucket.tokens + elapsed * self.refillPerSecond)
	bucket.last = now
	if bucket.tokens >= price then
		bucket.tokens -= price
		return true
	end
	return false
end

Players.PlayerRemoving:Connect(function(player: Player)
	for _, limiter in allLimiters do
		limiter.buckets[player] = nil
	end
end)

return RateLimiter
