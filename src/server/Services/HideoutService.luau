--!strict
-- The hideout (mouse hole): safe zone + where stolen loot is turned into cash.
-- Zones are invisible box parts tagged "Hideout".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local OnboardingService = require(script.Parent.OnboardingService)
local Analytics = require(script.Parent.Parent.Util.Analytics)

local HideoutService = {}

local CHECK_INTERVAL = 0.2

local function isInside(zone: BasePart, point: Vector3): boolean
	local localPoint = zone.CFrame:PointToObjectSpace(point)
	local half = zone.Size / 2
	return math.abs(localPoint.X) <= half.X and math.abs(localPoint.Y) <= half.Y and math.abs(localPoint.Z) <= half.Z
end

local function inAnyHideout(point: Vector3): boolean
	for _, zone in CollectionService:GetTagged("Hideout") do
		if zone:IsA("BasePart") and isInside(zone, point) then
			return true
		end
	end
	return false
end

local function deposit(player: Player)
	local data = DataService:Get(player)
	if not data or PlayerStateService:GetBagWeight(player) <= 0 then
		return
	end
	local items = PlayerStateService:TakeBag(player)
	local value = 0
	for _, item in items do
		value += item.Value
	end
	local earned = value * MonetizationService:GetCashMultiplier(player)
	data.Cash += earned
	data.TotalStolen += value
	PlayerStateService:Refresh(player)
	PlayerStateService:Notify(player, "Sold " .. #items .. " loot for $" .. earned .. "!", "good")
	Analytics.Source(player, earned, data.Cash, "Gameplay", "SellLoot")
	OnboardingService:Complete(player, "Sell")
end

function HideoutService:IsInHideout(player: Player): boolean
	local state = PlayerStateService:Get(player)
	return state ~= nil and state.InHideout
end

function HideoutService:Start()
	if #CollectionService:GetTagged("Hideout") == 0 then
		warn("[HideoutService] no part tagged Hideout; loot can't be sold")
	end
	while true do
		task.wait(CHECK_INTERVAL)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local inside = root ~= nil and inAnyHideout(root.Position)
			local wasInside = HideoutService:IsInHideout(player)
			PlayerStateService:SetInHideout(player, inside)
			if inside then
				deposit(player)
			elseif wasInside and root ~= nil then
				OnboardingService:Complete(player, "LeaveHideout")
			end
		end
	end
end

return HideoutService
