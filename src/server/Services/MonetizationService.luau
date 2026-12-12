--!strict
-- Gamepasses and developer products. IDs live in Config.Monetization; 0 means disabled.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local Analytics = require(script.Parent.Parent.Util.Analytics)

local MonetizationService = {}

local ownsDoubleCash: { [Player]: boolean } = {}
local MAX_REMEMBERED_PURCHASES = 50
-- Set by GiantService (it loads after this service, so it registers itself).
local sleepHandler: (() -> boolean)? = nil

function MonetizationService:SetSleepHandler(handler: () -> boolean)
	sleepHandler = handler
end

local function checkPasses(player: Player)
	local passId = Config.Monetization.Gamepasses.DoubleCash
	if passId == 0 then
		return
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end)
	ownsDoubleCash[player] = ok and owns == true
	player:SetAttribute("DoubleCash", ownsDoubleCash[player])
end

function MonetizationService:GetCashMultiplier(player: Player): number
	if ownsDoubleCash[player] then
		return Config.Monetization.DoubleCashMultiplier
	end
	return 1
end

local function processReceipt(receipt): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = DataService:Get(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local purchaseId = tostring(receipt.PurchaseId)
	if table.find(data.ProcessedPurchases, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted -- already granted earlier
	end

	local products = Config.Monetization.Products
	local cash = products.CashPacks[receipt.ProductId]
	local isPotion = products.SleepPotion ~= 0 and receipt.ProductId == products.SleepPotion
	if not cash and not isPotion then
		warn("[Monetization] unknown product", receipt.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if cash then
		data.Cash += cash
		Analytics.Source(player, cash, data.Cash, "IAP", "CashPack_" .. receipt.ProductId)
		PlayerStateService:Notify(player, "+" .. cash .. " cash! Thanks for the support!", "good")
	else
		local handler = sleepHandler
		if not handler or not handler() then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		PlayerStateService:NotifyAll(player.DisplayName .. " used a Sleeping Potion! The giant is out cold.", "good")
		Analytics.Custom(player, "SleepPotionUsed")
	end

	table.insert(data.ProcessedPurchases, purchaseId)
	while #data.ProcessedPurchases > MAX_REMEMBERED_PURCHASES do
		table.remove(data.ProcessedPurchases, 1)
	end
	PlayerStateService:Refresh(player)
	-- Only confirm once the purchase is saved. If the save fails, Roblox retries the receipt
	-- later; the purchase id is already in the cache, so the retry won't grant it twice.
	if DataService:IsPersistent() and not DataService:Save(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService:Start()
	Players.PlayerAdded:Connect(checkPasses)
	for _, player in Players:GetPlayers() do
		task.spawn(checkPasses, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		ownsDoubleCash[player] = nil
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if purchased and passId == Config.Monetization.Gamepasses.DoubleCash then
			ownsDoubleCash[player] = true
			player:SetAttribute("DoubleCash", true)
			PlayerStateService:Notify(player, "Double Cash unlocked!", "good")
		end
	end)

	MarketplaceService.ProcessReceipt = processReceipt
end

return MonetizationService
