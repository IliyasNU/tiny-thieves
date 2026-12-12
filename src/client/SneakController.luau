--!strict
-- Sneak toggle: C or Left Ctrl on keyboard, ButtonB on gamepad, HUD button on mobile.
-- The server sets the actual walk speed; noise is judged from real movement speed.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local SneakController = {}

local player = Players.LocalPlayer
local remote: RemoteEvent

function SneakController.IsSneaking(): boolean
	return player:GetAttribute("Sneaking") == true
end

function SneakController.Toggle()
	remote:FireServer(not SneakController.IsSneaking())
end

function SneakController.Start()
	remote = Net.Get(Net.Names.SetSneak)
	ContextActionService:BindAction("ToggleSneak", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			SneakController.Toggle()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB)
end

return SneakController
