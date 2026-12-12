--!strict
-- Upgrade shop. The client only asks; the server checks level, cost and cash.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local OnboardingService = require(script.Parent.OnboardingService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local Analytics = require(script.Parent.Parent.Util.Analytics)

local ShopService = {}

local function buy(player: Player, upgradeId: string)
	local def = Config.GetUpgrade(upgradeId)
	local data = DataService:Get(player)
	if not def or not data then
		return
	end
	local level = data.Upgrades[upgradeId] or 1
	if level >= #def.Values then
		PlayerStateService:Notify(player, def.DisplayName .. " is maxed out!", "info")
		return
	end
	local cost = def.Costs[level + 1]
	if data.Cash < cost then
		PlayerStateService:Notify(player, "Not enough cash: need $" .. cost, "bad")
		return
	end
	data.Cash -= cost
	data.Upgrades[upgradeId] = level + 1
	PlayerStateService:Refresh(player)
	Analytics.Sink(player, cost, data.Cash, "Shop", upgradeId .. "_" .. (level + 1))
	OnboardingService:Complete(player, "Upgrade")
	PlayerStateService:Notify(player, def.DisplayName .. " upgraded to level " .. (level + 1) .. "!", "good")
end

function ShopService:Start()
	local limit = Config.RemoteLimits.BuyUpgrade
	local limiter = RateLimiter.new(limit.PerSecond, limit.Burst)
	Net.Get(Net.Names.BuyUpgrade).OnServerEvent:Connect(function(player, upgradeId)
		-- Intent only: the id is checked against Config, the price and cash come from the server.
		if type(upgradeId) ~= "string" or #upgradeId > 32 or not limiter.Allow(player) then
			return
		end
		buy(player, upgradeId)
	end)
end

return ShopService
