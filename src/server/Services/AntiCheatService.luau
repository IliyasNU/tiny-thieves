--!strict
-- Server-side movement checks. Each client owns its character's physics, so an exploiter can
-- teleport, fly, speed-hack or walk through walls (e.g. straight into the mouse hole to sell).
-- We can't stop the client from trying, but the server refuses to accept the result: it keeps
-- the last position that passed every check and pulls the character back there
-- ("rubber-banding") when a check fails. Repeated strikes in a short window kick (not in Studio).
--
-- Checks:
--   * Noclip: the root is inside an anchored, collidable part (every frame).
--   * Speed/teleport: horizontal distance since the last check > legal speed * time + slack.
--   * Fly: the root is far above the last height where the humanoid stood on something.
-- Other services report suspicious actions with :Flag(player, reason) and move characters
-- with :TeleportTo(player, cframe) so the checks don't fire on legit server teleports.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerStateService = require(script.Parent.PlayerStateService)

type Track = {
	LastValid: CFrame,
	LastCheckPosition: Vector3,
	LastCheckTime: number,
	GroundY: number,
	GraceUntil: number,
	LastStrike: number,
}

local AntiCheatService = {}

local settings = Config.AntiCheat
local STRIKE_COOLDOWN = 0.5
local SOLID_MARGIN = 0.2 -- the root's centre must be this deep inside a part to count
local tracks: { [Player]: Track } = {}
local strikes: { [Player]: { number } } = {}
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.RespectCanCollide = true

local function getParts(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return root, humanoid
end

local function resetTrack(player: Player, root: BasePart, grace: number)
	local now = os.clock()
	tracks[player] = {
		LastValid = root.CFrame,
		LastCheckPosition = root.Position,
		LastCheckTime = now,
		GroundY = root.Position.Y,
		GraceUntil = now + grace,
		LastStrike = 0,
	}
end

local function maxLegalSpeed(player: Player): number
	return Config.Movement.BaseWalkSpeed + PlayerStateService:GetUpgradeValue(player, "Legs")
end

-- Records a strike; kicks after too many in the window. Safe to call from any service.
function AntiCheatService:Flag(player: Player, reason: string)
	local now = os.clock()
	local list = strikes[player] or {}
	strikes[player] = list
	table.insert(list, now)
	while #list > 0 and now - list[1] > settings.StrikeWindow do
		table.remove(list, 1)
	end
	warn(("[AntiCheat] %s: %s (%d strikes)"):format(player.Name, reason, #list))
	if #list >= settings.StrikesToKick and not RunService:IsStudio() then
		player:Kick("Unusual movement detected. Please rejoin.")
	end
end

-- Server-initiated teleport (caught by the giant, etc.). Use this instead of PivotTo.
function AntiCheatService:TeleportTo(player: Player, target: CFrame)
	local character = player.Character
	if not character then
		return
	end
	character:PivotTo(target)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		resetTrack(player, root, settings.TeleportGrace)
	end
end

local function rubberBand(player: Player, root: BasePart, track: Track, reason: string)
	local character = player.Character
	if character then
		character:PivotTo(track.LastValid)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	track.LastCheckPosition = track.LastValid.Position
	track.LastCheckTime = os.clock()
	track.GroundY = track.LastValid.Position.Y
	-- A held exploit fails every frame; count it as one strike per STRIKE_COOLDOWN.
	local now = os.clock()
	if now - track.LastStrike >= STRIKE_COOLDOWN then
		track.LastStrike = now
		AntiCheatService:Flag(player, reason)
	end
end

local function insideSolid(root: BasePart, exclude: { Instance }): boolean
	overlapParams.FilterDescendantsInstances = exclude
	-- Bounding-box query first, then an exact test. Only plain block Parts are tested exactly;
	-- wedges, meshes and rotated bounding boxes would give false positives, so they're skipped.
	local hits = workspace:GetPartBoundsInRadius(root.Position, settings.SolidCheckRadius, overlapParams)
	for _, hit in hits do
		if hit.Anchored and hit.CanCollide and hit:IsA("Part") then
			local block = hit :: Part
			if block.Shape == Enum.PartType.Block then
				local localPoint = block.CFrame:PointToObjectSpace(root.Position)
				local half = block.Size / 2 - Vector3.one * SOLID_MARGIN
				local inside = math.abs(localPoint.X) < half.X
					and math.abs(localPoint.Y) < half.Y
					and math.abs(localPoint.Z) < half.Z
				if inside then
					return true
				end
			end
		end
	end
	return false
end

local function step()
	local now = os.clock()
	-- Characters and the giant never count as "solid".
	local exclude: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local giant = workspace:FindFirstChild("Giant")
	if giant then
		table.insert(exclude, giant)
	end

	for _, player in Players:GetPlayers() do
		local root, humanoid = getParts(player)
		local track = tracks[player]
		if not root or not humanoid or not track then
			continue
		end
		if now < track.GraceUntil then
			track.LastValid = root.CFrame
			track.LastCheckPosition = root.Position
			track.LastCheckTime = now
			track.GroundY = root.Position.Y
			continue
		end

		if humanoid.FloorMaterial ~= Enum.Material.Air then
			track.GroundY = root.Position.Y
		end

		if insideSolid(root, exclude) then
			rubberBand(player, root, track, "inside solid geometry")
			continue
		end
		if root.Position.Y - track.GroundY > settings.MaxRiseAboveGround then
			rubberBand(player, root, track, "too high above the floor")
			continue
		end

		local elapsed = now - track.LastCheckTime
		if elapsed >= settings.CheckInterval then
			local delta = root.Position - track.LastCheckPosition
			local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
			local allowed = maxLegalSpeed(player) * settings.SpeedTolerance * elapsed + settings.DistanceSlack
			if flat > allowed then
				rubberBand(player, root, track, ("moved %.0f studs in %.2fs (max %.0f)"):format(flat, elapsed, allowed))
				continue
			end
			track.LastValid = root.CFrame
			track.LastCheckPosition = root.Position
			track.LastCheckTime = now
		end
	end
end

function AntiCheatService:Start()
	local function onCharacter(player: Player, character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
		if root and player.Character == character then
			resetTrack(player, root, settings.TeleportGrace)
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		tracks[player] = nil
		strikes[player] = nil
	end)

	RunService.Heartbeat:Connect(step)
end

return AntiCheatService
