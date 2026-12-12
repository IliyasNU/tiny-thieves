--!strict
-- Runtime (non-saved) state per player: bag contents, sneaking, hideout flag.
-- Mirrors what the client needs onto Player attributes, which replicate automatically:
--   Cash, BagWeight, BagCapacity, BagValue, Sneaking, InHideout, Upgrade_<Id>

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(script.Parent.DataService)
local OnboardingService = require(script.Parent.OnboardingService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

export type BagItem = { Id: string, Value: number, Weight: number }

export type RuntimeState = {
	Bag: { BagItem },
	Sneaking: boolean,
	InHideout: boolean,
}

local PlayerStateService = {}

local states: { [Player]: RuntimeState } = {}
local notifyRemote: RemoteEvent

local function upgradeValue(player: Player, upgradeId: string): number
	local def = Config.GetUpgrade(upgradeId)
	if not def then
		return 0
	end
	local data = DataService:Get(player)
	local level = if data then data.Upgrades[upgradeId] or 1 else 1
	return def.Values[math.clamp(level, 1, #def.Values)]
end

function PlayerStateService:Get(player: Player): RuntimeState?
	return states[player]
end

function PlayerStateService:GetUpgradeValue(player: Player, upgradeId: string): number
	return upgradeValue(player, upgradeId)
end

function PlayerStateService:GetBagCapacity(player: Player): number
	return upgradeValue(player, "Bag")
end

function PlayerStateService:GetBagWeight(player: Player): number
	local state = states[player]
	if not state then
		return 0
	end
	local total = 0
	for _, item in state.Bag do
		total += item.Weight
	end
	return total
end

function PlayerStateService:GetBagValue(player: Player): number
	local state = states[player]
	if not state then
		return 0
	end
	local total = 0
	for _, item in state.Bag do
		total += item.Value
	end
	return total
end

function PlayerStateService:CanCarry(player: Player, weight: number): boolean
	return self:GetBagWeight(player) + weight <= self:GetBagCapacity(player)
end

function PlayerStateService:AddToBag(player: Player, item: BagItem)
	local state = states[player]
	if not state then
		return
	end
	table.insert(state.Bag, item)
	self:Refresh(player)
end

-- Empties the bag and returns what was in it.
function PlayerStateService:TakeBag(player: Player): { BagItem }
	local state = states[player]
	if not state then
		return {}
	end
	local items = state.Bag
	state.Bag = {}
	self:Refresh(player)
	return items
end

function PlayerStateService:SetInHideout(player: Player, inside: boolean)
	local state = states[player]
	if not state or state.InHideout == inside then
		return
	end
	state.InHideout = inside
	player:SetAttribute("InHideout", inside)
end

function PlayerStateService:ApplyWalkSpeed(player: Player)
	local state = states[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not humanoid then
		return
	end
	if state.Sneaking then
		humanoid.WalkSpeed = Config.Movement.SneakSpeed
	else
		humanoid.WalkSpeed = Config.Movement.BaseWalkSpeed + upgradeValue(player, "Legs")
	end
end

-- Pushes saved + runtime values to attributes so the client HUD can read them.
function PlayerStateService:Refresh(player: Player)
	local data = DataService:Get(player)
	if data then
		player:SetAttribute("Cash", data.Cash)
		local leaderstats = player:FindFirstChild("leaderstats")
		local cashStat = leaderstats and leaderstats:FindFirstChild("Cash")
		if cashStat and cashStat:IsA("IntValue") then
			cashStat.Value = data.Cash
		end
		for _, def in Config.Upgrades do
			player:SetAttribute("Upgrade_" .. def.Id, data.Upgrades[def.Id] or 1)
		end
	end
	player:SetAttribute("BagWeight", self:GetBagWeight(player))
	player:SetAttribute("BagCapacity", self:GetBagCapacity(player))
	player:SetAttribute("BagValue", self:GetBagValue(player))
	self:ApplyWalkSpeed(player)
end

function PlayerStateService:Notify(player: Player, text: string, kind: string?)
	notifyRemote:FireClient(player, text, kind or "info")
end

function PlayerStateService:NotifyAll(text: string, kind: string?)
	notifyRemote:FireAllClients(text, kind or "info")
end

function PlayerStateService:Init()
	notifyRemote = Net.Get(Net.Names.Notify)
end

function PlayerStateService:Start()
	local function onPlayer(player: Player)
		states[player] = { Bag = {}, Sneaking = false, InHideout = false }
		local leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		local cashStat = Instance.new("IntValue")
		cashStat.Name = "Cash"
		cashStat.Parent = leaderstats
		leaderstats.Parent = player
		player:SetAttribute("Sneaking", false)
		player:SetAttribute("InHideout", false)
		player.CharacterAdded:Connect(function(character)
			local state = states[player]
			if state then
				state.Bag = {} -- respawning loses the bag
				state.Sneaking = false
				player:SetAttribute("Sneaking", false)
			end
			task.spawn(function()
				character:WaitForChild("Humanoid", 5)
				self:Refresh(player)
			end)
		end)
		self:Refresh(player)
	end

	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	DataService.PlayerLoaded:Connect(function(player: Player)
		self:Refresh(player)
	end)

	local sneakLimit = Config.RemoteLimits.SetSneak
	local sneakLimiter = RateLimiter.new(sneakLimit.PerSecond, sneakLimit.Burst)
	Net.Get(Net.Names.SetSneak).OnServerEvent:Connect(function(player, sneaking)
		local state = states[player]
		if not state or type(sneaking) ~= "boolean" or not sneakLimiter.Allow(player) then
			return
		end
		if state.Sneaking == sneaking then
			return
		end
		state.Sneaking = sneaking
		player:SetAttribute("Sneaking", sneaking)
		self:ApplyWalkSpeed(player)
		if sneaking then
			OnboardingService:Complete(player, "Sneak")
		end
	end)
end

return PlayerStateService
