--!strict
-- Single source of truth for all tunable game numbers.
-- Designers (and agents) should tweak values here, never hard-code them in services.

export type LootDef = {
	Id: string,
	DisplayName: string,
	Value: number, -- cash paid when deposited in the hideout
	Weight: number, -- bag slots it takes; also scales pickup time and noise
	SpawnWeight: number, -- relative chance to spawn
	Color: Color3,
	Size: Vector3,
}

export type UpgradeDef = {
	Id: string,
	DisplayName: string,
	Description: string,
	Values: { number }, -- value per level, index 1 = base (free)
	Costs: { number }, -- cost to reach that level, Costs[1] is always 0
}

local Config = {}

Config.SaveKey = "TinyThieves_PlayerData_v1"
Config.AutosaveInterval = 60

Config.Movement = {
	SneakSpeed = 8,
	BaseWalkSpeed = 16,
	-- Server treats anything at or below SneakSpeed + tolerance as "sneaking" for noise.
	SneakTolerance = 1.5,
}

Config.Noise = {
	-- Noise added to the giant's meter per second of movement (before distance falloff).
	WalkPerSecond = 9,
	SneakPerSecond = 0.6,
	Jump = 4,
	-- Landing noise grows with fall height: LandBase + fallStuds * LandPerStud
	LandBase = 2,
	LandPerStud = 0.35,
	LandMinFallStuds = 6,
	PickupPerWeight = 2,
	-- Players farther than this from the giant's head make no noise for it.
	HearingRadius = 260,
}

Config.Giant = {
	Scale = 9,
	WakeThreshold = 100,
	StirThreshold = 60,
	DecayPerSecond = 4,
	WakeUpTime = 2.5, -- seconds between "Waking" and the chase starting
	ChaseDuration = 22, -- max seconds awake before going back to bed
	GiveUpAfterNoTarget = 5, -- seconds with nobody outside the hideout
	WalkSpeed = 30,
	CatchRadius = 14, -- horizontal studs from the giant's root
	RepathInterval = 0.4,
	-- After going back to sleep the meter starts here, so the next wake comes sooner.
	NoiseAfterSleep = 15,
}

Config.Loot = {
	RespawnMin = 20,
	RespawnMax = 45,
	PickupSecondsPerWeight = 0.35,
	Items = {
		{ Id = "Crumb", DisplayName = "Cookie Crumb", Value = 1, Weight = 1, SpawnWeight = 45, Color = Color3.fromRGB(196, 150, 92), Size = Vector3.new(1, 0.6, 1) },
		{ Id = "Button", DisplayName = "Shiny Button", Value = 4, Weight = 1, SpawnWeight = 25, Color = Color3.fromRGB(80, 160, 255), Size = Vector3.new(1.4, 0.3, 1.4) },
		{ Id = "Coin", DisplayName = "Giant Coin", Value = 12, Weight = 2, SpawnWeight = 15, Color = Color3.fromRGB(255, 205, 60), Size = Vector3.new(2.4, 0.4, 2.4) },
		{ Id = "Ring", DisplayName = "Ruby Ring", Value = 35, Weight = 2, SpawnWeight = 8, Color = Color3.fromRGB(230, 40, 70), Size = Vector3.new(1.8, 1.8, 0.5) },
		{ Id = "Cookie", DisplayName = "Whole Cookie", Value = 50, Weight = 4, SpawnWeight = 5, Color = Color3.fromRGB(150, 100, 50), Size = Vector3.new(3.5, 0.8, 3.5) },
		{ Id = "GoldenKey", DisplayName = "Golden Key", Value = 200, Weight = 3, SpawnWeight = 2, Color = Color3.fromRGB(255, 230, 120), Size = Vector3.new(1, 3, 0.4) },
	} :: { LootDef },
}

Config.Upgrades = {
	{
		Id = "Bag",
		DisplayName = "Bigger Bag",
		Description = "Carry more loot per trip",
		Values = { 3, 5, 8, 12, 16, 22 },
		Costs = { 0, 40, 150, 450, 1200, 3000 },
	},
	{
		Id = "Shoes",
		DisplayName = "Quiet Shoes",
		Description = "Make less noise while moving",
		Values = { 1, 0.85, 0.72, 0.6, 0.5 },
		Costs = { 0, 80, 300, 900, 2500 },
	},
	{
		Id = "Legs",
		DisplayName = "Quick Legs",
		Description = "Run faster (still loud!)",
		Values = { 0, 2, 4, 6, 8 },
		Costs = { 0, 60, 250, 800, 2200 },
	},
} :: { UpgradeDef }

-- Set real IDs after creating them in Creator Hub. 0 = disabled.
Config.Monetization = {
	Gamepasses = {
		DoubleCash = 0,
	},
	Products = {
		-- [productId] = cash granted
		CashPacks = {} :: { [number]: number },
		-- Puts the giant straight back to sleep for the whole server.
		SleepPotion = 0,
	},
	DoubleCashMultiplier = 2,
}

-- Server-side cheat checks. Tuned to be forgiving: a false positive only pulls the player back
-- a few studs, and kicks need many strikes in a short window.
Config.AntiCheat = {
	CheckInterval = 0.5, -- seconds between speed/fly checks per player
	SpeedTolerance = 1.4, -- multiplier on the fastest legal walk speed
	DistanceSlack = 8, -- extra studs allowed per check (lag, physics jitter)
	MaxRiseAboveGround = 14, -- studs above the last floor height (a normal jump is ~7)
	SolidCheckRadius = 0.4, -- root inside an anchored, collidable part = noclip
	StrikeWindow = 60, -- seconds
	StrikesToKick = 12, -- strikes inside StrikeWindow before a kick (never kicks in Studio)
	TeleportGrace = 1.5, -- seconds of no checks after a server teleport or respawn
	PickupHoldTolerance = 0.25, -- seconds a hold may be shorter than HoldDuration (ping jitter)
	PickupDistanceSlack = 5, -- studs beyond the prompt's MaxActivationDistance
	MinSecondsBetweenPickups = 0.3,
}

-- Token buckets for client -> server remotes: [remote] = { per second, burst }.
Config.RemoteLimits = {
	SetSneak = { PerSecond = 4, Burst = 6 },
	BuyUpgrade = { PerSecond = 4, Burst = 6 },
}

-- Daily login reward. Day 1, day 2, ...; after the last entry the last value repeats.
-- Missing a UTC day resets the streak to day 1.
Config.Daily = {
	Rewards = { 25, 40, 60, 90, 130, 180, 300 },
	NotifyDelay = 5, -- seconds after load, so the client HUD is listening
}

-- Loot index: the first time a player steals each kind of loot they get this bonus
-- (multiplied by the item's value), paid straight to cash.
Config.Index = {
	FirstFindBonusMultiplier = 1,
}

-- First-session tutorial. Steps complete in order; each one is logged as an onboarding
-- funnel step in Creator Analytics. Hints are player-facing (English).
Config.Onboarding = {
	Steps = {
		{ Id = "Sneak", Hint = "Press C (or the Sneak button) to sneak. Sneaking is quiet!" },
		{ Id = "LeaveHideout", Hint = "Sneak out of the mouse hole into the giant's bedroom." },
		{ Id = "Steal", Hint = "Find shiny loot and hold E to steal it." },
		{ Id = "Sell", Hint = "Bring your loot back to the mouse hole to sell it." },
		{ Id = "Upgrade", Hint = "Open the Shop and buy your first upgrade." },
	},
}

function Config.GetUpgrade(id: string): UpgradeDef?
	for _, def in Config.Upgrades do
		if def.Id == id then
			return def
		end
	end
	return nil
end

function Config.GetLoot(id: string): LootDef?
	for _, def in Config.Loot.Items do
		if def.Id == id then
			return def
		end
	end
	return nil
end

return Config
