--!strict
-- Spawns loot on parts tagged "LootSpawn" and lets players steal it with a ProximityPrompt.
-- A spawn's optional "MinValue" attribute restricts it to items worth at least that much.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NoiseService = require(script.Parent.NoiseService)
local PlayerStateService = require(script.Parent.PlayerStateService)

local LootService = {}

local lootFolder: Folder
local occupied: { [BasePart]: boolean } = {}

local function pickDefinition(minValue: number): Config.LootDef?
	local candidates: { Config.LootDef } = {}
	local total = 0
	for _, def in Config.Loot.Items do
		if def.Value >= minValue then
			table.insert(candidates, def)
			total += def.SpawnWeight
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = math.random() * total
	for _, def in candidates do
		roll -= def.SpawnWeight
		if roll <= 0 then
			return def
		end
	end
	return candidates[#candidates]
end

local spawnAt: (spawnPart: BasePart) -> ()

local function scheduleRespawn(spawnPart: BasePart)
	task.delay(math.random(Config.Loot.RespawnMin, Config.Loot.RespawnMax), function()
		if spawnPart.Parent then
			spawnAt(spawnPart)
		end
	end)
end

spawnAt = function(spawnPart: BasePart)
	if occupied[spawnPart] then
		return
	end
	local minValue = spawnPart:GetAttribute("MinValue")
	local def = pickDefinition(if type(minValue) == "number" then minValue else 0)
	if not def then
		return
	end
	occupied[spawnPart] = true

	local item = Instance.new("Part")
	item.Name = def.Id
	item.Size = def.Size
	item.Color = def.Color
	item.Material = if def.Value >= 35 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	item.Anchored = true
	item.CanCollide = false
	item.CFrame = spawnPart.CFrame * CFrame.new(0, def.Size.Y / 2 + 0.2, 0)
	item:SetAttribute("LootId", def.Id)

	if def.Value >= 35 then
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = def.Color
		sparkles.Parent = item
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = def.DisplayName
	prompt.ActionText = "Steal ($" .. def.Value .. ")"
	prompt.HoldDuration = def.Weight * Config.Loot.PickupSecondsPerWeight
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = item

	local taken = false
	prompt.Triggered:Connect(function(player: Player)
		if taken then
			return
		end
		if not PlayerStateService:CanCarry(player, def.Weight) then
			PlayerStateService:Notify(player, "Bag full! Bring your loot to the mouse hole.", "bad")
			return
		end
		taken = true
		PlayerStateService:AddToBag(player, { Id = def.Id, Value = def.Value, Weight = def.Weight })
		NoiseService:AddNoise(player, Config.Noise.PickupPerWeight * def.Weight, item.Position)
		item:Destroy()
		occupied[spawnPart] = nil
		scheduleRespawn(spawnPart)
	end)

	item.Parent = lootFolder
end

function LootService:Init()
	lootFolder = Instance.new("Folder")
	lootFolder.Name = "Loot"
	lootFolder.Parent = workspace
end

function LootService:Start()
	for _, instance in CollectionService:GetTagged("LootSpawn") do
		if instance:IsA("BasePart") then
			spawnAt(instance)
		end
	end
	CollectionService:GetInstanceAddedSignal("LootSpawn"):Connect(function(instance)
		if instance:IsA("BasePart") then
			spawnAt(instance)
		end
	end)
end

return LootService
