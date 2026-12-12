--!strict
-- Upgrade shop window. Reads Cash / Upgrade_<Id> attributes; asks the server to buy.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Ui = require(script.Parent.Ui)

local ShopController = {}

local player = Players.LocalPlayer

local function formatValue(upgradeId: string, value: number): string
	if upgradeId == "Bag" then
		return value .. " slots"
	elseif upgradeId == "Shoes" then
		return math.floor((1 - value) * 100 + 0.5) .. "% quieter"
	elseif upgradeId == "Legs" then
		return "+" .. value .. " speed"
	end
	return tostring(value)
end

function ShopController.Start(screen: ScreenGui): { Toggle: () -> () }
	local remote = Net.Get(Net.Names.BuyUpgrade)

	local window = Ui.Frame(screen, UDim2.fromOffset(440, 90 + #Config.Upgrades * 86), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	window.Name = "Shop"
	window.Visible = false
	window.BackgroundTransparency = 0.1

	local title = Ui.Label(window, "Thief Shop", UDim2.new(1, -60, 0, 40), UDim2.fromOffset(16, 8), 28)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = Ui.Button(window, "X", UDim2.fromOffset(36, 36), UDim2.new(1, -46, 0, 10), Ui.Colors.Bad)
	close.Activated:Connect(function()
		window.Visible = false
	end)

	local refreshers: { () -> () } = {}

	for index, def in Config.Upgrades do
		local row = Ui.Frame(window, UDim2.new(1, -24, 0, 76), UDim2.fromOffset(12, 56 + (index - 1) * 86))
		row.BackgroundTransparency = 0.5
		local name = Ui.Label(row, def.DisplayName, UDim2.new(1, -150, 0, 26), UDim2.fromOffset(12, 6), 20)
		local info = Ui.Label(row, "", UDim2.new(1, -150, 0, 36), UDim2.fromOffset(12, 32), 15)
		info.TextColor3 = Ui.Colors.Muted
		info.TextWrapped = true
		local buy = Ui.Button(row, "", UDim2.fromOffset(120, 52), UDim2.new(1, -132, 0, 12), Ui.Colors.Good)
		buy.Activated:Connect(function()
			remote:FireServer(def.Id)
		end)

		table.insert(refreshers, function()
			local level = player:GetAttribute("Upgrade_" .. def.Id)
			local current = if type(level) == "number" then level else 1
			local cash = player:GetAttribute("Cash")
			local money = if type(cash) == "number" then cash else 0
			name.Text = def.DisplayName .. "  Lv " .. current .. "/" .. #def.Values
			if current >= #def.Values then
				info.Text = def.Description .. "\nNow: " .. formatValue(def.Id, def.Values[current])
				buy.Text = "MAX"
				buy.BackgroundColor3 = Ui.Colors.Muted
			else
				info.Text = def.Description
					.. "\n"
					.. formatValue(def.Id, def.Values[current])
					.. " -> "
					.. formatValue(def.Id, def.Values[current + 1])
				local cost = def.Costs[current + 1]
				buy.Text = "$" .. cost
				buy.BackgroundColor3 = if money >= cost then Ui.Colors.Good else Ui.Colors.Bad
			end
		end)
	end

	local function refreshAll()
		for _, refresh in refreshers do
			refresh()
		end
	end
	player.AttributeChanged:Connect(function(attribute)
		if attribute == "Cash" or string.sub(attribute, 1, 8) == "Upgrade_" then
			refreshAll()
		end
	end)
	refreshAll()

	return {
		Toggle = function()
			window.Visible = not window.Visible
		end,
	}
end

return ShopController
