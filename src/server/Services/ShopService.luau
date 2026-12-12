--!strict
-- Upgrade shop. The client only asks; the server checks level, cost and cash.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)

local ShopService = {}

local lastRequest: { [Player]: number } = {}
local MIN_SECONDS_BETWEEN_REQUESTS = 0.2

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
	PlayerStateService:Notify(player, def.DisplayName .. " upgraded to level " .. (level + 1) .. "!", "good")
end

function ShopService:Start()
	Net.Get(Net.Names.BuyUpgrade).OnServerEvent:Connect(function(player, upgradeId)
		if type(upgradeId) ~= "string" then
			return
		end
		local now = os.clock()
		if now - (lastRequest[player] or 0) < MIN_SECONDS_BETWEEN_REQUESTS then
			return
		end
		lastRequest[player] = now
		buy(player, upgradeId)
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return ShopService
