--!strict
-- Builds a grey-box "giant's bedroom" if the place has no map yet, so the game is
-- playable straight after `rojo build`. Once a real map exists, it is left alone.
--
-- A real map only needs these CollectionService tags:
--   "Hideout"      invisible box part(s): safe zone + deposit area (the mouse hole)
--   "GiantBed"     a part the giant sleeps on (top surface) and returns to
--   "LootSpawn"    parts where loot appears; optional number attribute "MinValue"
--   "GiantBlocker" floor and walls: the only things the giant collides with
-- Players should spawn inside the hideout (put the SpawnLocation there).

local CollectionService = game:GetService("CollectionService")

local MapBootstrap = {}

local WOOD = Color3.fromRGB(120, 84, 56)
local DARK_WOOD = Color3.fromRGB(84, 58, 40)
local WALL = Color3.fromRGB(70, 80, 110)
local FLOOR = Color3.fromRGB(150, 120, 90)

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A loot spawn marker sitting on a surface whose top is at y.
local function lootSpawn(parent: Instance, x: number, y: number, z: number, minValue: number?)
	local marker = part(parent, "LootSpawn", Vector3.new(2, 0.2, 2), CFrame.new(x, y + 0.1, z), Color3.new(1, 1, 1))
	marker.Transparency = 1
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	if minValue then
		marker:SetAttribute("MinValue", minValue)
	end
	CollectionService:AddTag(marker, "LootSpawn")
end

local function build()
	local map = Instance.new("Folder")
	map.Name = "Map"
	map.Parent = workspace

	-- Room: 360 x 360, walls 120 tall. Hideout is a small room behind the west wall.
	part(map, "Floor", Vector3.new(360, 2, 360), CFrame.new(0, -1, 0), FLOOR, Enum.Material.WoodPlanks)
	part(map, "WallNorth", Vector3.new(360, 120, 4), CFrame.new(0, 60, -182), WALL)
	part(map, "WallSouth", Vector3.new(360, 120, 4), CFrame.new(0, 60, 182), WALL)
	part(map, "WallEast", Vector3.new(4, 120, 360), CFrame.new(182, 60, 0), WALL)

	-- West wall with a mouse hole (10 wide, 9 tall) at z = 0.
	part(map, "WallWestA", Vector3.new(4, 120, 175), CFrame.new(-182, 60, -92.5), WALL)
	part(map, "WallWestB", Vector3.new(4, 120, 175), CFrame.new(-182, 60, 92.5), WALL)
	part(map, "WallWestTop", Vector3.new(4, 111, 10), CFrame.new(-182, 64.5, 0), WALL)

	-- Hideout room behind the hole: too small for the giant.
	part(map, "HideoutFloor", Vector3.new(40, 2, 40), CFrame.new(-204, -1, 0), Color3.fromRGB(90, 70, 60), Enum.Material.Fabric)
	part(map, "HideoutBack", Vector3.new(4, 20, 40), CFrame.new(-226, 10, 0), DARK_WOOD)
	part(map, "HideoutSideA", Vector3.new(40, 20, 4), CFrame.new(-204, 10, -22), DARK_WOOD)
	part(map, "HideoutSideB", Vector3.new(40, 20, 4), CFrame.new(-204, 10, 22), DARK_WOOD)
	part(map, "HideoutRoof", Vector3.new(44, 2, 48), CFrame.new(-204, 21, 0), DARK_WOOD)

	local zone = part(map, "HideoutZone", Vector3.new(40, 20, 40), CFrame.new(-204, 10, 0), Color3.fromRGB(80, 255, 120))
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	CollectionService:AddTag(zone, "Hideout")

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 140)
	light.Range = 30
	light.Brightness = 2
	light.Parent = part(map, "Candle", Vector3.new(1, 3, 1), CFrame.new(-220, 1.5, 14), Color3.fromRGB(255, 240, 200), Enum.Material.Neon)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HideoutSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(-212, 0.5, 0)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = map

	-- Giant's bed in the north-east corner. Top surface at y = 16.
	local bed = part(map, "GiantBed", Vector3.new(70, 16, 110), CFrame.new(130, 8, -110), Color3.fromRGB(200, 200, 230), Enum.Material.Fabric)
	CollectionService:AddTag(bed, "GiantBed")
	part(map, "Pillow", Vector3.new(50, 6, 18), CFrame.new(130, 19, -155), Color3.new(1, 1, 1), Enum.Material.Fabric)

	local moon = Instance.new("PointLight")
	moon.Color = Color3.fromRGB(150, 170, 255)
	moon.Range = 60
	moon.Brightness = 1.5
	moon.Parent = part(map, "NightLight", Vector3.new(3, 3, 3), CFrame.new(170, 40, -170), Color3.fromRGB(180, 200, 255), Enum.Material.Neon)

	-- Table in the middle: top at y = 40, reached by a staircase of books.
	part(map, "TableTop", Vector3.new(60, 3, 60), CFrame.new(0, 38.5, 0), WOOD, Enum.Material.Wood)
	for _, offset in { Vector3.new(-26, 0, -26), Vector3.new(26, 0, -26), Vector3.new(-26, 0, 26), Vector3.new(26, 0, 26) } do
		part(map, "TableLeg", Vector3.new(4, 37, 4), CFrame.new(offset.X, 18.5, offset.Z), DARK_WOOD, Enum.Material.Wood)
	end
	local bookColors = { Color3.fromRGB(180, 60, 60), Color3.fromRGB(60, 120, 180), Color3.fromRGB(70, 150, 90), Color3.fromRGB(200, 160, 60) }
	for i = 1, 8 do
		local height = i * 5
		part(map, "Book" .. i, Vector3.new(10, height, 12), CFrame.new(-45, height / 2, -60 + i * 8), bookColors[(i - 1) % 4 + 1])
	end
	-- Ruler bridge from the top book (x -50..-40) to the table edge (x = -30).
	part(map, "Ruler", Vector3.new(18, 1, 4), CFrame.new(-36, 40.5, 4), Color3.fromRGB(230, 220, 120))

	-- Chair next to the table: seat at y = 22.
	part(map, "ChairSeat", Vector3.new(30, 3, 30), CFrame.new(60, 20.5, 40), WOOD, Enum.Material.Wood)
	part(map, "ChairBack", Vector3.new(30, 30, 3), CFrame.new(60, 37, 56), WOOD, Enum.Material.Wood)
	for _, offset in { Vector3.new(-13, 0, -13), Vector3.new(13, 0, -13), Vector3.new(-13, 0, 13), Vector3.new(13, 0, 13) } do
		part(map, "ChairLeg", Vector3.new(3, 19, 3), CFrame.new(60 + offset.X, 9.5, 40 + offset.Z), DARK_WOOD, Enum.Material.Wood)
	end
	part(map, "Shoebox", Vector3.new(16, 10, 24), CFrame.new(80, 5, 40), Color3.fromRGB(220, 120, 60))

	-- Bookshelf on the south wall with two shelves.
	part(map, "ShelfBack", Vector3.new(80, 70, 2), CFrame.new(-60, 35, 179), DARK_WOOD, Enum.Material.Wood)
	part(map, "ShelfLow", Vector3.new(80, 2, 20), CFrame.new(-60, 24, 170), WOOD, Enum.Material.Wood)
	part(map, "ShelfHigh", Vector3.new(80, 2, 20), CFrame.new(-60, 48, 170), WOOD, Enum.Material.Wood)
	part(map, "ToyBlockA", Vector3.new(12, 12, 12), CFrame.new(-110, 6, 165), Color3.fromRGB(240, 80, 80))
	part(map, "ToyBlockB", Vector3.new(12, 12, 12), CFrame.new(-104, 17, 165), Color3.fromRGB(80, 200, 120))
	-- Stairs of dominoes in front of the shelf (not under it) up to the high shelf.
	for i = 1, 8 do
		local top = i * 6
		part(map, "Domino" .. i, Vector3.new(7, top, 10), CFrame.new(25 - i * 7, top / 2, 152), Color3.fromRGB(240, 240, 235))
	end

	-- Rug (decor) and a few obstacles on the floor.
	part(map, "Rug", Vector3.new(120, 0.4, 90), CFrame.new(20, 0.2, 90), Color3.fromRGB(140, 50, 70), Enum.Material.Fabric)
	part(map, "Slipper", Vector3.new(14, 6, 30), CFrame.new(90, 3, -40), Color3.fromRGB(110, 110, 180), Enum.Material.Fabric)
	part(map, "Mug", Vector3.new(12, 14, 12), CFrame.new(-100, 7, -100), Color3.fromRGB(230, 230, 230), Enum.Material.Glass)

	-- Loot spawns. Floor: cheap. Furniture: richer. Next to the giant: richest.
	for _, pos in {
		{ -140, -60 }, { -140, 60 }, { -100, 0 }, { -60, -120 }, { -60, 120 }, { -20, -40 },
		{ 30, 140 }, { 60, -140 }, { 100, 100 }, { 120, 20 }, { 150, 130 }, { -130, 140 },
	} do
		lootSpawn(map, pos[1], 0, pos[2])
	end
	for _, pos in { { -15, -15 }, { 15, -15 }, { -15, 15 }, { 15, 15 }, { 0, 0 } } do
		lootSpawn(map, pos[1], 40, pos[2], 4)
	end
	lootSpawn(map, 55, 22, 35, 4)
	lootSpawn(map, 65, 22, 45, 4)
	for _, x in { -85, -60, -35 } do
		lootSpawn(map, x, 25, 168, 4)
		lootSpawn(map, x, 49, 168, 12)
	end
	lootSpawn(map, 100, 16, -80, 35)
	lootSpawn(map, 160, 16, -70, 35)

	-- The giant collides only with these (see GiantService).
	for _, child in map:GetChildren() do
		local isStructure = string.sub(child.Name, 1, 4) == "Wall"
			or child.Name == "Floor"
			or (string.sub(child.Name, 1, 7) == "Hideout" and child.Name ~= "HideoutZone" and child.Name ~= "HideoutSpawn")
		if isStructure then
			CollectionService:AddTag(child, "GiantBlocker")
		end
	end
end

function MapBootstrap:Init()
	if #CollectionService:GetTagged("Hideout") > 0 then
		return
	end
	build()
	print("[MapBootstrap] built grey-box test map")
end

return MapBootstrap
