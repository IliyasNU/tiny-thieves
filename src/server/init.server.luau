--!strict
-- Server entry point. Services are ModuleScripts in ./Services.
-- Order matters: every service gets :Init() first (wire up state), then :Start() (connect events, loops).

local Services = script:WaitForChild("Services")

local order = {
	"MapBootstrap", -- builds a grey-box test map if the place has none
	"DataService",
	"OnboardingService", -- tutorial steps; needs only DataService
	"PlayerStateService",
	"AntiCheatService", -- movement checks; other services report to it
	"MonetizationService",
	"DailyRewardService",
	"IndexService",
	"NoiseService",
	"GiantService",
	"LootService",
	"HideoutService",
	"ShopService",
}

local loaded = {}
for _, name in order do
	local module = require(Services:WaitForChild(name)) :: any
	loaded[name] = module
	if module.Init then
		module:Init()
	end
end

for _, name in order do
	local module = loaded[name]
	if module.Start then
		task.spawn(function()
			module:Start()
		end)
	end
end

print("[TinyThieves] server started")
