--!strict
-- The loot Index (collection book). The first time a player steals each kind of loot it is
-- recorded and pays a one-time bonus. Gives new players a goal beyond "more cash".
--
-- Replicated: Player attributes "IndexCount" and "IndexTotal".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Analytics = require(script.Parent.Parent.Util.Analytics)

local IndexService = {}

local function count(data: DataService.PlayerData): number
	local n = 0
	for _ in data.Collected do
		n += 1
	end
	return n
end

local function publish(player: Player, data: DataService.PlayerData)
	player:SetAttribute("IndexCount", count(data))
	player:SetAttribute("IndexTotal", #Config.Loot.Items)
end

-- Called by LootService after a successful steal.
function IndexService:Record(player: Player, lootId: string)
	local data = DataService:Get(player)
	local def = Config.GetLoot(lootId)
	if not data or not def or data.Collected[lootId] then
		return
	end
	data.Collected[lootId] = true
	local bonus = math.floor(def.Value * Config.Index.FirstFindBonusMultiplier)
	if bonus > 0 then
		data.Cash += bonus
		Analytics.Source(player, bonus, data.Cash, "Gameplay", "IndexBonus_" .. lootId)
	end
	publish(player, data)
	PlayerStateService:Refresh(player)
	local found = count(data)
	PlayerStateService:Notify(
		player,
		"New in your Index: " .. def.DisplayName .. " (" .. found .. "/" .. #Config.Loot.Items .. ") +$" .. bonus,
		"good"
	)
	if found == #Config.Loot.Items then
		PlayerStateService:NotifyAll(player.DisplayName .. " completed the loot Index!", "info")
		Analytics.Custom(player, "IndexCompleted")
	end
end

function IndexService:Start()
	DataService.PlayerLoaded:Connect(function(player: Player, data: DataService.PlayerData)
		publish(player, data)
	end)
	for _, player in Players:GetPlayers() do
		local data = DataService:Get(player)
		if data then
			publish(player, data)
		end
	end
end

return IndexService
