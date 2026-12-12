--!strict
-- Spawns loot on parts tagged "LootSpawn" and lets players steal it with a ProximityPrompt.
-- A spawn's optional "MinValue" attribute restricts it to items worth at least that much.
--
-- Anti-cheat: exploit tools can fire a ProximityPrompt's Triggered without holding it or from
-- across the map. The server checks that the hold really began and lasted HoldDuration, that the
-- player stands next to the item, and that they aren't stealing faster than a human can.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NoiseService = require(script.Parent.NoiseService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local AntiCheatService = require(script.Parent.AntiCheatService)
local IndexService = require(script.Parent.IndexService)
local OnboardingService = require(script.Parent.OnboardingService)

local LootService = {}

local lootFolder: Folder
local occupied: { [BasePart]: boolean } = {}
local lastPickup: { [Player]: number } = {}
local settings = Config.AntiCheat

-- Returns nil when the pickup is legit, otherwise a reason to flag.
local function rejectReason(player: Player, item: BasePart, prompt: ProximityPrompt, holdStart: number?): string?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return "pickup without a live character"
	end
	local now = os.clock()
	if not holdStart or now - holdStart < prompt.HoldDuration - settings.PickupHoldTolerance then
		return "pickup without holding the prompt"
	end
	local distance = (root.Position - item.Position).Magnitude
	if distance > prompt.MaxActivationDistance + settings.PickupDistanceSlack then
		return ("pickup from %.0f studs away"):format(distance)
	end
	if now - (lastPickup[player] or 0) < settings.MinSecondsBetweenPickups then
		return "pickups too fast"
	end
	return nil
end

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

	-- When each player started holding this prompt (server clock).
	local holdStarts: { [Player]: number } = {}
	prompt.PromptButtonHoldBegan:Connect(function(player: Player)
		holdStarts[player] = os.clock()
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player: Player)
		-- HoldEnded can arrive together with Triggered, so clear it a moment later,
		-- and only if the player hasn't started a new hold since.
		local started = holdStarts[player]
		task.delay(0.1, function()
			if holdStarts[player] == started then
				holdStarts[player] = nil
			end
		end)
	end)

	local taken = false
	prompt.Triggered:Connect(function(player: Player)
		if taken then
			return
		end
		local reason = rejectReason(player, item, prompt, holdStarts[player])
		holdStarts[player] = nil
		if reason then
			AntiCheatService:Flag(player, reason)
			return
		end
		if not PlayerStateService:CanCarry(player, def.Weight) then
			PlayerStateService:Notify(player, "Bag full! Bring your loot to the mouse hole.", "bad")
			return
		end
		taken = true
		lastPickup[player] = os.clock()
		PlayerStateService:AddToBag(player, { Id = def.Id, Value = def.Value, Weight = def.Weight })
		NoiseService:AddNoise(player, Config.Noise.PickupPerWeight * def.Weight, item.Position)
		IndexService:Record(player, def.Id)
		OnboardingService:Complete(player, "Steal")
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
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastPickup[player] = nil
	end)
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
