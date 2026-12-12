--!strict
-- Per-player token bucket for remotes. `Allow(player)` returns false when the player is
-- sending faster than `perSecond` (with short bursts up to `burst`).

local Players = game:GetService("Players")

export type Limiter = {
	Allow: (player: Player) -> boolean,
}

type Bucket = { Tokens: number, Last: number }

local RateLimiter = {}

function RateLimiter.new(perSecond: number, burst: number): Limiter
	local buckets: { [Player]: Bucket } = {}

	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
	end)

	local function allow(player: Player): boolean
		local now = os.clock()
		local bucket: Bucket = buckets[player] or { Tokens = burst, Last = now }
		buckets[player] = bucket
		bucket.Tokens = math.min(burst, bucket.Tokens + (now - bucket.Last) * perSecond)
		bucket.Last = now
		if bucket.Tokens < 1 then
			return false
		end
		bucket.Tokens -= 1
		return true
	end

	return { Allow = allow }
end

return RateLimiter
