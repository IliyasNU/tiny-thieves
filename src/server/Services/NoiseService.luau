--!strict
-- Server-authoritative noise. Noise is computed from what characters actually do
-- (real velocity, jumps, falls), never from what the client says, so speed exploits
-- only make a cheater louder.
--
-- Replicated: workspace attribute "GiantNoise" (0..Config.Giant.WakeThreshold).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerStateService = require(script.Parent.PlayerStateService)

local NoiseService = {}

local meter = 0
-- How loud each player has been recently; decays over time. Used to pick the giant's target.
local recent: { [Player]: number } = {}
local RECENT_DECAY_PER_SECOND = 0.6 -- fraction kept per second ~ exp(-0.5)

local listenerPosition: () -> Vector3? = function()
	return nil
end

local function meterIsOpen(): boolean
	local state = workspace:GetAttribute("GiantState")
	return state == nil or state == "Sleeping" or state == "Stirring"
end

local function falloff(position: Vector3?): number
	local listener = listenerPosition()
	if not position or not listener then
		return 1
	end
	local distance = (position - listener).Magnitude
	local t = math.clamp(1 - distance / Config.Noise.HearingRadius, 0, 1)
	return math.sqrt(t)
end

-- Called by GiantService so noise fades with distance from the giant's head.
function NoiseService:SetListener(getPosition: () -> Vector3?)
	listenerPosition = getPosition
end

function NoiseService:GetMeter(): number
	return meter
end

function NoiseService:Reset(value: number)
	meter = math.clamp(value, 0, Config.Giant.WakeThreshold)
	workspace:SetAttribute("GiantNoise", meter)
	table.clear(recent)
end

-- Adds noise made by `player` at `position`. Ignored while the player is in the hideout.
function NoiseService:AddNoise(player: Player, amount: number, position: Vector3?)
	local state = PlayerStateService:Get(player)
	if not state or state.InHideout or amount <= 0 then
		return
	end
	local shoes = PlayerStateService:GetUpgradeValue(player, "Shoes")
	local heard = amount * shoes * falloff(position)
	if heard <= 0 then
		return
	end
	recent[player] = (recent[player] or 0) + heard
	if meterIsOpen() then
		meter = math.min(meter + heard, Config.Giant.WakeThreshold)
	end
end

-- The player who has been loudest lately (and is still outside the hideout), if any.
function NoiseService:GetLoudestRecent(): Player?
	local best: Player? = nil
	local bestScore = 0.5
	for player, score in recent do
		local state = PlayerStateService:Get(player)
		if state and not state.InHideout and score > bestScore then
			best = player
			bestScore = score
		end
	end
	return best
end

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root then
		return
	end
	local fallStartY: number? = nil

	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			NoiseService:AddNoise(player, Config.Noise.Jump, root.Position)
		elseif new == Enum.HumanoidStateType.Freefall then
			fallStartY = root.Position.Y
		elseif new == Enum.HumanoidStateType.Landed then
			if fallStartY then
				local fall = fallStartY - root.Position.Y
				if fall >= Config.Noise.LandMinFallStuds then
					NoiseService:AddNoise(player, Config.Noise.LandBase + fall * Config.Noise.LandPerStud, root.Position)
				end
			end
			fallStartY = nil
		end
	end)
end

function NoiseService:Init()
	workspace:SetAttribute("GiantNoise", 0)
end

function NoiseService:Start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			task.spawn(watchCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		recent[player] = nil
	end)

	local lastReplicated = -1
	RunService.Heartbeat:Connect(function(dt)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 then
				local velocity = root.AssemblyLinearVelocity
				local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
				if speed > 1 and humanoid.FloorMaterial ~= Enum.Material.Air then
					local sneaking = speed <= Config.Movement.SneakSpeed + Config.Movement.SneakTolerance
					local rate = if sneaking then Config.Noise.SneakPerSecond else Config.Noise.WalkPerSecond
					NoiseService:AddNoise(player, rate * dt, root.Position)
				end
			end
		end

		local keep = RECENT_DECAY_PER_SECOND ^ dt
		for player, score in recent do
			local decayed = score * keep
			recent[player] = if decayed < 0.01 then nil else decayed
		end

		if meterIsOpen() then
			meter = math.max(0, meter - Config.Giant.DecayPerSecond * dt)
		end

		-- Replicate in whole numbers to avoid attribute spam.
		local rounded = math.floor(meter + 0.5)
		if rounded ~= lastReplicated then
			lastReplicated = rounded
			workspace:SetAttribute("GiantNoise", rounded)
		end
	end)
end

return NoiseService
