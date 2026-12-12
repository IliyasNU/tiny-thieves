--!strict
-- Thin, crash-proof wrapper around AnalyticsService (Creator Hub → Analytics).
-- Every call is wrapped in pcall: analytics must never break gameplay.

local AnalyticsService = game:GetService("AnalyticsService")

local Analytics = {}

Analytics.Currency = "Cash"

-- Cash coming in (selling loot, daily reward, purchases).
function Analytics.Source(player: Player, amount: number, balance: number, transactionType: string, sku: string)
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Source,
			Analytics.Currency,
			amount,
			balance,
			transactionType,
			sku
		)
	end)
end

-- Cash going out (upgrades).
function Analytics.Sink(player: Player, amount: number, balance: number, transactionType: string, sku: string)
	pcall(function()
		AnalyticsService:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Sink,
			Analytics.Currency,
			amount,
			balance,
			transactionType,
			sku
		)
	end)
end

function Analytics.Funnel(player: Player, step: number, stepName: string)
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, stepName)
	end)
end

function Analytics.Custom(player: Player, eventName: string, value: number?)
	pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, value or 1)
	end)
end

return Analytics
