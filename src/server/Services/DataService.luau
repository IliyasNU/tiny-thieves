--!strict
-- Loads and saves persistent player data with DataStoreService.
-- NOTE: there is no session locking here. Before a public launch, swap the internals
-- for ProfileStore (https://devforum.roblox.com/t/3215840) and keep this module's API.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type PlayerData = {
	Cash: number,
	TotalStolen: number,
	Upgrades: { [string]: number }, -- upgradeId -> level (1 = base)
	ProcessedPurchases: { string }, -- recent ProcessReceipt purchase ids, newest last
	DailyStreak: number, -- consecutive UTC days with a login, 0 = never claimed
	LastDailyDay: number, -- UTC day number (os.time() // 86400) of the last daily reward
	Collected: { [string]: boolean }, -- lootId -> stolen at least once (the Index)
	OnboardingStep: number, -- tutorial steps completed (see Config.Onboarding.Steps)
}

local DataService = {}

local store: DataStore? = nil
local cache: { [Player]: PlayerData } = {}
-- Players whose load failed: we never save for them, so we can't overwrite good data.
local unsafe: { [Player]: boolean } = {}
local loadedSignal = Instance.new("BindableEvent")

DataService.PlayerLoaded = loadedSignal.Event -- fires (player, data)

local function defaultData(): PlayerData
	local upgrades = {}
	for _, def in Config.Upgrades do
		upgrades[def.Id] = 1
	end
	return {
		Cash = 0,
		TotalStolen = 0,
		Upgrades = upgrades,
		ProcessedPurchases = {},
		DailyStreak = 0,
		LastDailyDay = 0,
		Collected = {},
		OnboardingStep = 0,
	}
end

-- Fills in fields added after a player's data was first saved.
local function reconcile(raw: any): PlayerData
	local data = defaultData()
	if type(raw) ~= "table" then
		return data
	end
	if type(raw.Cash) == "number" then
		data.Cash = raw.Cash
	end
	if type(raw.TotalStolen) == "number" then
		data.TotalStolen = raw.TotalStolen
	end
	if type(raw.Upgrades) == "table" then
		for id, level in raw.Upgrades do
			local def = Config.GetUpgrade(id)
			if def and type(level) == "number" then
				data.Upgrades[id] = math.clamp(math.floor(level), 1, #def.Values)
			end
		end
	end
	if type(raw.DailyStreak) == "number" then
		data.DailyStreak = math.max(0, math.floor(raw.DailyStreak))
	end
	if type(raw.LastDailyDay) == "number" then
		data.LastDailyDay = math.floor(raw.LastDailyDay)
	end
	if type(raw.Collected) == "table" then
		for id, found in raw.Collected do
			if type(id) == "string" and found == true and Config.GetLoot(id) then
				data.Collected[id] = true
			end
		end
	end
	if type(raw.OnboardingStep) == "number" then
		data.OnboardingStep = math.clamp(math.floor(raw.OnboardingStep), 0, #Config.Onboarding.Steps)
	elseif data.TotalStolen > 0 then
		-- Saved before the tutorial existed: this player already knows the game.
		data.OnboardingStep = #Config.Onboarding.Steps
	end
	if type(raw.ProcessedPurchases) == "table" then
		for _, id in raw.ProcessedPurchases do
			if type(id) == "string" then
				table.insert(data.ProcessedPurchases, id)
			end
		end
	end
	return data
end

local function key(player: Player): string
	return "Player_" .. player.UserId
end

local function withRetries<T>(fn: () -> T, attempts: number): (boolean, T | string)
	local lastErr: string = "unknown error"
	for i = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = tostring(result)
		task.wait(i)
	end
	return false, lastErr
end

local function load(player: Player)
	local data: PlayerData
	if store then
		local ok, result = withRetries(function()
			return (store :: DataStore):GetAsync(key(player))
		end, 3)
		if ok then
			data = reconcile(result)
		else
			warn("[DataService] load failed for", player.Name, result)
			unsafe[player] = true
			data = defaultData()
		end
	else
		data = defaultData()
	end

	if not player.Parent then
		unsafe[player] = nil -- left while loading; PlayerRemoving already ran
		return
	end
	cache[player] = data
	loadedSignal:Fire(player, data)
end

-- Returns true when the data is safely in the DataStore.
local function save(player: Player): boolean
	local data = cache[player]
	if not data or not store or unsafe[player] then
		return false
	end
	local ok, err = withRetries(function()
		return (store :: DataStore):UpdateAsync(key(player), function()
			return data
		end)
	end, 3)
	if not ok then
		warn("[DataService] save failed for", player.Name, err)
	end
	return ok
end

function DataService:Get(player: Player): PlayerData?
	return cache[player]
end

-- False when DataStores are unavailable (Studio without API access): nothing is saved.
function DataService:IsPersistent(): boolean
	return store ~= nil
end

function DataService:IsLoaded(player: Player): boolean
	return cache[player] ~= nil
end

function DataService:Save(player: Player): boolean
	return save(player)
end

function DataService:Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.SaveKey)
	end)
	if ok then
		store = result
	else
		-- Happens in Studio when "Enable Studio Access to API Services" is off.
		warn("[DataService] DataStore unavailable, progress will not save:", result)
	end
end

function DataService:Start()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		save(player)
		cache[player] = nil
		unsafe[player] = nil
	end)

	game:BindToClose(function()
		if RunService:IsStudio() then
			task.wait(1)
		end
		for player in cache do
			task.spawn(save, player)
		end
		task.wait(3)
	end)

	while true do
		task.wait(Config.AutosaveInterval)
		for player in cache do
			task.spawn(save, player)
		end
	end
end

return DataService
