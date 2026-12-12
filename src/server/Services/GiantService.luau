--!strict
-- The giant: a big R15 NPC with a simple state machine.
--   Sleeping -> Stirring -> Waking -> Chasing -> Returning -> Sleeping
-- Replicated: workspace attribute "GiantState".
--
-- Collision: the giant only collides with parts tagged "GiantBlocker" (floor, walls),
-- so furniture never traps it. The hideout must sit behind a GiantBlocker wall.

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NoiseService = require(script.Parent.NoiseService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local AntiCheatService = require(script.Parent.AntiCheatService)
local MonetizationService = require(script.Parent.MonetizationService)

type GiantState = "Sleeping" | "Stirring" | "Waking" | "Chasing" | "Returning"

local GiantService = {}

local GIANT_GROUP = "Giant"
local BLOCKER_GROUP = "GiantBlocker"
local WALK_ANIMATION = "rbxassetid://507777826" -- Roblox default R15 walk

local giant: Model? = nil
local humanoid: Humanoid? = nil
local root: BasePart? = nil
local walkTrack: AnimationTrack? = nil
local bed: BasePart? = nil
local state: GiantState = "Sleeping"
-- Set by the Sleeping Potion product: ends the current chase and skips the walk back.
local sleepRequested = false

local function setState(newState: GiantState)
	state = newState
	workspace:SetAttribute("GiantState", newState)
end

local function setupCollisionGroups()
	for _, group in { GIANT_GROUP, BLOCKER_GROUP } do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(GIANT_GROUP, "Default", false)
	PhysicsService:CollisionGroupSetCollidable(GIANT_GROUP, GIANT_GROUP, false)
	PhysicsService:CollisionGroupSetCollidable(GIANT_GROUP, BLOCKER_GROUP, true)

	local function mark(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CollisionGroup = BLOCKER_GROUP
		end
	end
	for _, instance in CollectionService:GetTagged(BLOCKER_GROUP) do
		mark(instance)
	end
	CollectionService:GetInstanceAddedSignal(BLOCKER_GROUP):Connect(mark)
end

local function buildFallbackGiant(): Model
	-- Used only if the avatar service fails: a single-block giant that still works.
	local model = Instance.new("Model")
	local body = Instance.new("Part")
	body.Name = "HumanoidRootPart"
	body.Size = Vector3.new(2, 2, 1)
	body.Color = Color3.fromRGB(230, 190, 150)
	body.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(2, 1, 1)
	head.CFrame = body.CFrame * CFrame.new(0, 1.5, 0)
	head.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = body
	weld.Part1 = head
	weld.Parent = body
	local hum = Instance.new("Humanoid")
	hum.HipHeight = 1
	hum.Parent = model
	model.PrimaryPart = body
	return model
end

local function buildGiant(): Model
	local ok, result = pcall(function()
		local description = Instance.new("HumanoidDescription")
		local skin = Color3.fromRGB(230, 190, 150)
		description.HeadColor = skin
		description.LeftArmColor = skin
		description.RightArmColor = skin
		description.LeftLegColor = Color3.fromRGB(60, 70, 120)
		description.RightLegColor = Color3.fromRGB(60, 70, 120)
		description.TorsoColor = Color3.fromRGB(110, 150, 200)
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	local model: Model = if ok then result :: Model else buildFallbackGiant()
	if not ok then
		warn("[GiantService] avatar build failed, using fallback:", result)
	end
	model.Name = "Giant"
	model:ScaleTo(Config.Giant.Scale)

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = GIANT_GROUP
			-- Only the root keeps physical collision (with floor/walls via groups).
			descendant.CanCollide = descendant.Name == "HumanoidRootPart"
			descendant.CanTouch = false
		end
	end
	return model
end

local function bedTopCFrame(): CFrame
	local b = bed :: BasePart
	return b.CFrame * CFrame.new(0, b.Size.Y / 2, 0)
end

-- Where the giant stands when it gets out of bed: beside the bed, towards the room centre.
local function standCFrame(): CFrame
	local b = bed :: BasePart
	local h = humanoid :: Humanoid
	local r = root :: BasePart
	local flat = Vector3.new(-b.Position.X, 0, -b.Position.Z)
	local direction = if flat.Magnitude > 1 then flat.Unit else Vector3.new(0, 0, 1)
	local distance = math.max(b.Size.X, b.Size.Z) / 2 + Config.Giant.Scale * 2
	local spot = Vector3.new(b.Position.X, 0, b.Position.Z) + direction * distance

	-- Find the ground under that spot.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { giant :: Model }
	local hit = workspace:Raycast(spot + Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), params)
	local groundY = if hit then hit.Position.Y else 0
	local height = groundY + h.HipHeight + r.Size.Y / 2
	return CFrame.lookAt(Vector3.new(spot.X, height, spot.Z), Vector3.new(0, height, 0))
end

local function lieDown()
	local model = giant :: Model
	local r = root :: BasePart
	r.Anchored = true
	local top = bedTopCFrame()
	-- Lie on the back, head towards the bed's -Z end.
	local lying = CFrame.new(top.Position + Vector3.new(0, r.Size.Z * 0.75, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
	model:PivotTo(lying)
	if walkTrack then
		walkTrack:Stop()
	end
end

local function standUp()
	local model = giant :: Model
	local r = root :: BasePart
	model:PivotTo(standCFrame())
	r.Anchored = false
	r:SetNetworkOwner(nil)
end

local function headPosition(): Vector3?
	if not giant then
		return nil
	end
	local head = giant:FindFirstChild("Head") :: BasePart?
	return if head then head.Position else (root and root.Position)
end

local function horizontalDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function playerRoot(player: Player): BasePart?
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function pickTarget(): Player?
	local loudest = NoiseService:GetLoudestRecent()
	if loudest and playerRoot(loudest) then
		return loudest
	end
	-- Otherwise the nearest player who is out of the hideout.
	local r = root :: BasePart
	local best: Player? = nil
	local bestDistance = math.huge
	for _, player in Players:GetPlayers() do
		local state = PlayerStateService:Get(player)
		local pr = playerRoot(player)
		if state and not state.InHideout and pr then
			local d = horizontalDistance(pr.Position, r.Position)
			if d < bestDistance then
				best = player
				bestDistance = d
			end
		end
	end
	return best
end

local function hideoutCFrame(): CFrame?
	local spawnLocation = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawnLocation then
		return spawnLocation.CFrame + Vector3.new(0, 4, 0)
	end
	local zone = CollectionService:GetTagged("Hideout")[1] :: BasePart?
	return if zone then zone.CFrame else nil
end

local function catchPlayer(player: Player)
	local lost = PlayerStateService:TakeBag(player)
	local target = hideoutCFrame()
	if target then
		AntiCheatService:TeleportTo(player, target)
	end
	player:SetAttribute("TimesCaught", (player:GetAttribute("TimesCaught") or 0) + 1)
	if #lost > 0 then
		PlayerStateService:Notify(player, "CAUGHT! You dropped " .. #lost .. " loot.", "bad")
	else
		PlayerStateService:Notify(player, "CAUGHT! Back to the hole!", "bad")
	end
	PlayerStateService:NotifyAll(player.DisplayName .. " got caught by the giant!", "info")
end

-- Checks everyone near the giant; returns true if anyone was caught.
local function tryCatch(): boolean
	local r = root :: BasePart
	local reach = Config.Giant.Scale * 6
	local caughtAny = false
	for _, player in Players:GetPlayers() do
		local state = PlayerStateService:Get(player)
		local pr = playerRoot(player)
		if state and not state.InHideout and pr then
			local close = horizontalDistance(pr.Position, r.Position) <= Config.Giant.CatchRadius
			local reachable = math.abs(pr.Position.Y - r.Position.Y) <= reach
			if close and reachable then
				catchPlayer(player)
				caughtAny = true
			end
		end
	end
	return caughtAny
end

local function chase()
	setState("Chasing")
	local h = humanoid :: Humanoid
	local r = root :: BasePart
	h.WalkSpeed = Config.Giant.WalkSpeed
	if walkTrack then
		walkTrack:Play()
	end

	local started = os.clock()
	local lastTargetSeen = os.clock()
	while os.clock() - started < Config.Giant.ChaseDuration and not sleepRequested do
		local target = pickTarget()
		local targetRoot = target and playerRoot(target)
		if targetRoot then
			lastTargetSeen = os.clock()
			h:MoveTo(Vector3.new(targetRoot.Position.X, r.Position.Y, targetRoot.Position.Z))
		elseif os.clock() - lastTargetSeen > Config.Giant.GiveUpAfterNoTarget then
			break
		end
		tryCatch()
		task.wait(Config.Giant.RepathInterval)
	end
end

local function returnToBed()
	local h = humanoid :: Humanoid
	local r = root :: BasePart
	if not sleepRequested then
		setState("Returning")
		local goal = standCFrame()
		h:MoveTo(goal.Position)
		local started = os.clock()
		while horizontalDistance(r.Position, goal.Position) > 6 and os.clock() - started < 15 and not sleepRequested do
			tryCatch()
			task.wait(0.25)
		end
	end
	h:MoveTo(r.Position)
	lieDown()
	NoiseService:Reset(if sleepRequested then 0 else Config.Giant.NoiseAfterSleep)
	sleepRequested = false
	setState("Sleeping")
	PlayerStateService:NotifyAll("The giant fell back asleep... zzz", "good")
end

-- Sleeping Potion: true if it had an effect worth charging for (always, for now).
local function forceSleep(): boolean
	if state == "Sleeping" or state == "Stirring" then
		NoiseService:Reset(0)
		setState("Sleeping")
	else
		sleepRequested = true
	end
	return true
end

local function wakeUp()
	setState("Waking")
	PlayerStateService:NotifyAll("THE GIANT IS WAKING UP! RUN TO THE HOLE!", "bad")
	standUp()
	task.wait(Config.Giant.WakeUpTime)
	if not sleepRequested then
		chase()
	end
	returnToBed()
end

function GiantService:GetState(): string
	return state
end

function GiantService:Init()
	setupCollisionGroups()
	setState("Sleeping")
	NoiseService:SetListener(headPosition)
	MonetizationService:SetSleepHandler(forceSleep)
end

function GiantService:Start()
	bed = CollectionService:GetTagged("GiantBed")[1] :: BasePart?
	if not bed then
		warn("[GiantService] no part tagged GiantBed; the giant is disabled")
		return
	end

	local model = buildGiant()
	giant = model
	humanoid = model:FindFirstChildOfClass("Humanoid")
	root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		warn("[GiantService] giant has no Humanoid/HumanoidRootPart")
		return
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	model.PrimaryPart = root
	model.Parent = workspace
	lieDown()

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = WALK_ANIMATION
		local ok, track = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		if ok then
			walkTrack = track
		end
	end

	while true do
		task.wait(0.2)
		local noise = NoiseService:GetMeter()
		if noise >= Config.Giant.WakeThreshold then
			wakeUp()
		elseif noise >= Config.Giant.StirThreshold then
			if state ~= "Stirring" then
				setState("Stirring")
			end
		elseif state ~= "Sleeping" then
			setState("Sleeping")
		end
	end
end

return GiantService
