--!strict
-- First-session tutorial. Steps complete strictly in order (Config.Onboarding.Steps).
-- Other services call :Complete(player, stepId) when the player does the thing; callers
-- don't need to check whether the step is current.
--
-- Replicated: Player attribute "TutorialHint" (empty string when the tutorial is done).
-- Analytics: one onboarding funnel step per completed step (step 1 = "Joined").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local Analytics = require(script.Parent.Parent.Util.Analytics)

local OnboardingService = {}

local steps = Config.Onboarding.Steps

local function showHint(player: Player, completed: number)
	local nextStep = steps[completed + 1]
	player:SetAttribute("TutorialHint", if nextStep then nextStep.Hint else "")
end

function OnboardingService:IsDone(player: Player): boolean
	local data = DataService:Get(player)
	return data ~= nil and data.OnboardingStep >= #steps
end

-- Completes `stepId` and any earlier steps the player skipped (e.g. ran out without
-- sneaking), so the hint never gets stuck. Already-completed steps are ignored.
function OnboardingService:Complete(player: Player, stepId: string)
	local data = DataService:Get(player)
	if not data then
		return
	end
	local target = 0
	for index, step in steps do
		if step.Id == stepId then
			target = index
			break
		end
	end
	if target <= data.OnboardingStep then
		return
	end
	for index = data.OnboardingStep + 1, target do
		-- Funnel step 1 is "Joined", so tutorial step N is funnel step N + 1.
		Analytics.Funnel(player, index + 1, steps[index].Id)
	end
	data.OnboardingStep = target
	showHint(player, target)
end

local function onLoaded(player: Player, data: DataService.PlayerData)
	if data.OnboardingStep == 0 then
		Analytics.Funnel(player, 1, "Joined")
	end
	showHint(player, data.OnboardingStep)
end

function OnboardingService:Start()
	DataService.PlayerLoaded:Connect(onLoaded)
	-- Players whose data loaded before this service started.
	for _, player in Players:GetPlayers() do
		local data = DataService:Get(player)
		if data then
			onLoaded(player, data)
		end
	end
end

return OnboardingService
