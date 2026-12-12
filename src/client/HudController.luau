--!strict
-- HUD: giant noise meter + state banner, cash/bag panel, sneak/shop buttons,
-- notifications, tutorial hint, and danger effects (red vignette + camera shake) while the giant hunts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Ui = require(script.Parent.Ui)

export type Callbacks = {
	OnSneakPressed: () -> (),
	OnShopPressed: () -> (),
}

local HudController = {}

local player = Players.LocalPlayer

local STATE_TEXT: { [string]: string } = {
	Sleeping = "Zzz... the giant is asleep",
	Stirring = "The giant is stirring... SHHH!",
	Waking = "THE GIANT IS WAKING UP!",
	Chasing = "RUN TO THE MOUSE HOLE!",
	Returning = "The giant is going back to bed...",
}

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function buildMeter(screen: ScreenGui)
	local holder = Ui.Frame(screen, UDim2.fromOffset(380, 64), UDim2.new(0.5, 0, 0, 8), Vector2.new(0.5, 0))
	local banner = Ui.Label(holder, "", UDim2.new(1, -20, 0, 26), UDim2.fromOffset(10, 4), 20)
	banner.TextXAlignment = Enum.TextXAlignment.Center

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -20, 0, 18)
	track.Position = UDim2.fromOffset(10, 36)
	track.BackgroundColor3 = Color3.fromRGB(10, 10, 20)
	track.BorderSizePixel = 0
	track.Parent = holder
	Ui.Corner(track, 8)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Ui.Colors.Good
	fill.BorderSizePixel = 0
	fill.Parent = track
	Ui.Corner(fill, 8)

	local function update()
		local noise = numberAttribute(workspace, "GiantNoise")
		local state = workspace:GetAttribute("GiantState")
		local ratio = math.clamp(noise / Config.Giant.WakeThreshold, 0, 1)
		local awake = state == "Waking" or state == "Chasing"
		if awake then
			ratio = 1
		end
		TweenService:Create(fill, TweenInfo.new(0.15), { Size = UDim2.fromScale(ratio, 1) }):Play()
		local stirRatio = Config.Giant.StirThreshold / Config.Giant.WakeThreshold
		fill.BackgroundColor3 = if ratio >= stirRatio then Ui.Colors.Bad elseif ratio >= stirRatio * 0.6 then Ui.Colors.Warn else Ui.Colors.Good
		banner.Text = STATE_TEXT[if type(state) == "string" then state else "Sleeping"] or ""
		banner.TextColor3 = if awake then Ui.Colors.Bad else Ui.Colors.Text
	end
	workspace:GetAttributeChangedSignal("GiantNoise"):Connect(update)
	workspace:GetAttributeChangedSignal("GiantState"):Connect(update)
	update()
end

local function buildStatsPanel(screen: ScreenGui)
	local panel = Ui.Frame(screen, UDim2.fromOffset(240, 120), UDim2.new(0, 12, 1, -12), Vector2.new(0, 1))
	local cash = Ui.Label(panel, "", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(12, 6), 26)
	cash.TextColor3 = Ui.Colors.Good
	local bag = Ui.Label(panel, "", UDim2.new(1, -20, 0, 24), UDim2.fromOffset(12, 38), 18)
	local status = Ui.Label(panel, "", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(12, 64), 15)
	status.TextColor3 = Ui.Colors.Muted
	local progress = Ui.Label(panel, "", UDim2.new(1, -20, 0, 22), UDim2.fromOffset(12, 90), 15)
	progress.TextColor3 = Ui.Colors.Accent

	local function update()
		cash.Text = "$" .. numberAttribute(player, "Cash")
		local weight = numberAttribute(player, "BagWeight")
		local capacity = numberAttribute(player, "BagCapacity")
		bag.Text = "Bag " .. weight .. "/" .. capacity .. "  ($" .. numberAttribute(player, "BagValue") .. ")"
		bag.TextColor3 = if capacity > 0 and weight >= capacity then Ui.Colors.Warn else Ui.Colors.Text
		if player:GetAttribute("InHideout") == true then
			status.Text = "Safe in the hideout"
		elseif player:GetAttribute("Sneaking") == true then
			status.Text = "Sneaking (quiet)"
		else
			status.Text = "Running (LOUD) - press C to sneak"
		end
		local indexTotal = numberAttribute(player, "IndexTotal")
		local streak = numberAttribute(player, "DailyStreak")
		local parts: { string } = {}
		if indexTotal > 0 then
			table.insert(parts, "Index " .. numberAttribute(player, "IndexCount") .. "/" .. indexTotal)
		end
		if streak > 0 then
			table.insert(parts, "Day " .. streak .. " streak")
		end
		progress.Text = table.concat(parts, "  |  ")
	end
	player.AttributeChanged:Connect(update)
	update()
end

local function buildButtons(screen: ScreenGui, callbacks: Callbacks)
	local sneak = Ui.Button(screen, "Sneak", UDim2.fromOffset(130, 56), UDim2.new(1, -150, 1, -150))
	local shop = Ui.Button(screen, "Shop", UDim2.fromOffset(130, 56), UDim2.new(1, -150, 1, -84), Ui.Colors.Good)
	sneak.Activated:Connect(callbacks.OnSneakPressed)
	shop.Activated:Connect(callbacks.OnShopPressed)

	local function update()
		local on = player:GetAttribute("Sneaking") == true
		sneak.Text = if on then "Sneak: ON" else "Sneak: OFF"
		sneak.BackgroundColor3 = if on then Ui.Colors.Accent else Color3.fromRGB(90, 90, 110)
	end
	player:GetAttributeChangedSignal("Sneaking"):Connect(update)
	update()
end

local function buildNotifications(screen: ScreenGui)
	local list = Instance.new("Frame")
	list.Size = UDim2.fromOffset(360, 300)
	list.Position = UDim2.new(0.5, 0, 0, 84)
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.BackgroundTransparency = 1
	list.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local counter = 0
	Net.Get(Net.Names.Notify).OnClientEvent:Connect(function(text: string, kind: string)
		counter += 1
		local toast = Ui.Frame(list, UDim2.fromOffset(340, 36), UDim2.new())
		toast.LayoutOrder = counter
		local label = Ui.Label(toast, text, UDim2.new(1, -16, 1, 0), UDim2.fromOffset(8, 0), 17)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextColor3 = if kind == "good" then Ui.Colors.Good elseif kind == "bad" then Ui.Colors.Bad else Ui.Colors.Text
		task.delay(3, function()
			local fade = TweenInfo.new(0.4)
			TweenService:Create(toast, fade, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
			task.wait(0.45)
			toast:Destroy()
		end)
	end)
end

local function buildDangerEffects(screen: ScreenGui)
	local vignette = Instance.new("Frame")
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundColor3 = Ui.Colors.Bad
	vignette.BackgroundTransparency = 1
	vignette.BorderSizePixel = 0
	vignette.ZIndex = 0
	vignette.Parent = screen
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, 1),
		NumberSequenceKeypoint.new(0.75, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	gradient.Parent = vignette

	local camera = workspace.CurrentCamera
	RunService:BindToRenderStep("GiantDanger", Enum.RenderPriority.Camera.Value + 1, function()
		local state = workspace:GetAttribute("GiantState")
		local hunting = state == "Waking" or state == "Chasing"
		if not hunting or player:GetAttribute("InHideout") == true then
			vignette.BackgroundTransparency = 1
			return
		end
		local pulse = (math.sin(os.clock() * 6) + 1) / 2
		vignette.BackgroundTransparency = 0.55 + pulse * 0.3

		-- Shake harder the closer the giant is.
		local giant = workspace:FindFirstChild("Giant")
		local giantRoot = giant and giant:FindFirstChild("HumanoidRootPart") :: BasePart?
		local character = player.Character
		local myRoot = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if giantRoot and myRoot then
			local distance = (giantRoot.Position - myRoot.Position).Magnitude
			local intensity = math.clamp(1 - distance / 150, 0, 1) * 0.5
			if intensity > 0 then
				camera.CFrame *= CFrame.new(
					(math.random() - 0.5) * intensity,
					(math.random() - 0.5) * intensity,
					0
				)
			end
		end
	end)
end

local function buildTutorialHint(screen: ScreenGui)
	local holder = Ui.Frame(screen, UDim2.fromOffset(420, 44), UDim2.new(0.5, 0, 1, -100), Vector2.new(0.5, 1))
	holder.BackgroundColor3 = Ui.Colors.Accent
	holder.BackgroundTransparency = 0.2
	local label = Ui.Label(holder, "", UDim2.new(1, -16, 1, 0), UDim2.fromOffset(8, 0), 18)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextWrapped = true

	local function update()
		local hint = player:GetAttribute("TutorialHint")
		local text = if type(hint) == "string" then hint else ""
		label.Text = text
		holder.Visible = text ~= ""
	end
	player:GetAttributeChangedSignal("TutorialHint"):Connect(update)
	update()
end

function HudController.Start(screen: ScreenGui, callbacks: Callbacks)
	buildDangerEffects(screen)
	buildMeter(screen)
	buildStatsPanel(screen)
	buildButtons(screen, callbacks)
	buildNotifications(screen)
	buildTutorialHint(screen)
end

return HudController
