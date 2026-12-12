--!strict
-- Tiny helpers for building UI in code (no Studio-made GUIs needed).

local Players = game:GetService("Players")

local Ui = {}

Ui.Colors = {
	Panel = Color3.fromRGB(25, 25, 40),
	Text = Color3.fromRGB(245, 245, 255),
	Muted = Color3.fromRGB(170, 170, 200),
	Good = Color3.fromRGB(90, 220, 120),
	Bad = Color3.fromRGB(255, 80, 80),
	Warn = Color3.fromRGB(255, 190, 60),
	Accent = Color3.fromRGB(120, 140, 255),
}

function Ui.Screen(name: string): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

function Ui.Corner(parent: Instance, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 10)
	corner.Parent = parent
end

function Ui.Stroke(parent: Instance, color: Color3?, thickness: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.new(0, 0, 0)
	stroke.Thickness = thickness or 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

function Ui.Frame(parent: Instance, size: UDim2, position: UDim2, anchor: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Size = size
	frame.Position = position
	frame.AnchorPoint = anchor or Vector2.zero
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Parent = parent
	Ui.Corner(frame)
	return frame
end

function Ui.Label(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number?): TextLabel
	local label = Instance.new("TextLabel")
	label.Text = text
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.TextColor3 = Ui.Colors.Text
	label.Font = Enum.Font.FredokaOne
	label.TextSize = textSize or 18
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Parent = label
	return label
end

function Ui.Button(parent: Instance, text: string, size: UDim2, position: UDim2, color: Color3?): TextButton
	local button = Instance.new("TextButton")
	button.Text = text
	button.Size = size
	button.Position = position
	button.BackgroundColor3 = color or Ui.Colors.Accent
	button.TextColor3 = Ui.Colors.Text
	button.Font = Enum.Font.FredokaOne
	button.TextSize = 20
	button.AutoButtonColor = true
	button.Parent = parent
	Ui.Corner(button)
	Ui.Stroke(button, Color3.new(0, 0, 0), 2)
	return button
end

return Ui
