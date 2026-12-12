--!strict
-- Daily login reward with a streak. Granted automatically (no remote, nothing to exploit)
-- when a player's data loads, and again if they are still online when the UTC day changes.
--
-- Replicated: Player attribute "DailyStreak".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Analytics = require(script.Parent.Parent.Util.Analytics)

local DailyRewardService = {}

local SECONDS_PER_DAY = 86400
local CHECK_INTERVAL = 60

local function today(): number
	return os.time() // SECONDS_PER_DAY
end

local function rewardFor(streak: number): number
	local rewards = Config.Daily.Rewards
	return rewards[math.clamp(streak, 1, #rewards)]
end

local function tryGrant(player: Player, delaySeconds: number)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local day = today()
	if data.LastDailyDay == day then
		player:SetAttribute("DailyStreak", data.DailyStreak)
		return
	end
	local streak = if data.LastDailyDay == day - 1 then data.DailyStreak + 1 else 1
	local reward = rewardFor(streak)
	data.DailyStreak = streak
	data.LastDailyDay = day
	data.Cash += reward
	player:SetAttribute("DailyStreak", streak)
	PlayerStateService:Refresh(player)
	Analytics.Source(player, reward, data.Cash, "TimedReward", "DailyReward")

	task.delay(delaySeconds, function()
		if player.Parent then
			PlayerStateService:Notify(player, "Daily reward: +$" .. reward .. " (day " .. streak .. " streak)", "good")
		end
	end)
end

function DailyRewardService:Start()
	DataService.PlayerLoaded:Connect(function(player: Player)
		tryGrant(player, Config.Daily.NotifyDelay)
	end)
	for _, player in Players:GetPlayers() do
		tryGrant(player, Config.Daily.NotifyDelay)
	end

	while true do
		task.wait(CHECK_INTERVAL)
		for _, player in Players:GetPlayers() do
			tryGrant(player, 0)
		end
	end
end

return DailyRewardService
