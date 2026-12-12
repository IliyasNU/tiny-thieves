--!strict
-- Client entry point. Builds the HUD and input controllers.

local Ui = require(script:WaitForChild("Ui"))
local SneakController = require(script:WaitForChild("SneakController"))
local ShopController = require(script:WaitForChild("ShopController"))
local HudController = require(script:WaitForChild("HudController"))

local screen = Ui.Screen("TinyThievesHud")

SneakController.Start()
local shop = ShopController.Start(screen)
HudController.Start(screen, {
	OnSneakPressed = SneakController.Toggle,
	OnShopPressed = shop.Toggle,
})
