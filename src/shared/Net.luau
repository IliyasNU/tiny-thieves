--!strict
-- Remote events live in ReplicatedStorage.Remotes.
-- The server creates them; clients wait for them. Use Net.Get(name) on both sides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

-- Every remote the game uses. Add new names here so both sides agree.
Net.Names = {
	SetSneak = "SetSneak", -- client -> server: (sneaking: boolean)
	BuyUpgrade = "BuyUpgrade", -- client -> server: (upgradeId: string)
	Notify = "Notify", -- server -> client: (text: string, kind: "info" | "good" | "bad")
}

local function getFolder(): Folder
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild("Remotes")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Remotes"
			folder.Parent = ReplicatedStorage
		end
		return folder :: Folder
	end
	return ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.Get(name: string): RemoteEvent
	local folder = getFolder()
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(name)
		if existing then
			return existing :: RemoteEvent
		end
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(name) :: RemoteEvent
end

return Net
