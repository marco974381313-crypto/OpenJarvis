-- ServerScriptService/Server/Services/Map (ModuleScript)
-- Construit la mine au démarrage du serveur : sol, point d'apparition, chemin, puis une zone par type
-- de rocher (sol coloré, panneau, rochers tagués « Rock »). Les zones qui demandent des rebirths sont
-- entourées de barrières taguées « ZoneGate » : le script client ZoneGates les ouvre pour les joueurs
-- qui ont assez de rebirths. Tout est réglé dans GameConfig.
-- La carte n'existe donc qu'en jeu : en mode édition, le Workspace reste vide.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))

local ROCK_TAG = "Rock"
local GATE_TAG = "ZoneGate"
local GATE_HEIGHT = 20 -- assez haut pour qu'on ne saute pas par-dessus, même depuis un panneau
local GRID_COLUMNS = 4
local FLOOR_TOP = 0.4 -- hauteur du dessus des sols de zone

local Map = {}

-- Crée une pièce ancrée sans la placer dans le monde : l'appelant règle Parent en dernier.
local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local target: any = p
	for key, value in props do
		target[key] = value
	end
	return p
end

local function sign(text: string, base: Vector3, parent: Instance)
	local post = part({
		Name = "SignPost",
		Size = Vector3.new(0.6, 4, 0.6),
		CFrame = CFrame.new(base + Vector3.new(0, 2, 0)),
		Color = Color3.fromRGB(110, 80, 50),
		Material = Enum.Material.Wood,
	})
	post.Parent = parent

	-- Sans rotation, la face avant (Front) regarde vers -Z, c'est-à-dire vers le point d'apparition.
	local board = part({
		Name = "Sign",
		Size = Vector3.new(14, 4.5, 0.5),
		CFrame = CFrame.new(base + Vector3.new(0, 5.6, 0)),
		Color = Color3.fromRGB(70, 50, 35),
		Material = Enum.Material.Wood,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.TextStrokeTransparency = 0.4
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.08, 0)
	padding.PaddingBottom = UDim.new(0.08, 0)
	padding.PaddingLeft = UDim.new(0.04, 0)
	padding.PaddingRight = UDim.new(0.04, 0)
	padding.Parent = label
	label.Parent = gui
	gui.Parent = board
	board.Parent = parent
end

local function rock(info, position: Vector3, rng: Random, parent: Instance)
	local size = rng:NextNumber(3.8, 5.2)
	local p = part({
		Name = info.id,
		Size = Vector3.new(size, size * 0.8, size),
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.4 - 0.3, 0))
			* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
		Color = Rules.color(info.color),
		Material = Rules.material(info.material, Enum.Material.Slate),
	})
	p:SetAttribute("RockType", info.id)
	p:SetAttribute("MaxHp", info.hp)
	p:SetAttribute("Hp", info.hp)
	p:SetAttribute("Broken", false)
	CollectionService:AddTag(p, ROCK_TAG)
	p.Parent = parent
end

-- Quatre murs autour d'une zone. Solides pour tout le monde côté serveur ; chaque client ouvre ceux
-- des zones que son joueur a débloquées.
local function gates(info, centerZ: number, parent: Instance)
	local m = Config.map
	local walls = {
		Front = CFrame.new(0, GATE_HEIGHT / 2, centerZ - m.zoneDepth / 2),
		Back = CFrame.new(0, GATE_HEIGHT / 2, centerZ + m.zoneDepth / 2),
		Left = CFrame.new(-m.zoneWidth / 2, GATE_HEIGHT / 2, centerZ),
		Right = CFrame.new(m.zoneWidth / 2, GATE_HEIGHT / 2, centerZ),
	}
	for name, cframe in walls do
		local alongX = name == "Front" or name == "Back"
		local wall = part({
			Name = `Gate{name}`,
			Size = if alongX
				then Vector3.new(m.zoneWidth + 1, GATE_HEIGHT, 1)
				else Vector3.new(1, GATE_HEIGHT, m.zoneDepth),
			CFrame = cframe,
			Color = Rules.color(info.color),
			Material = Enum.Material.ForceField,
			CastShadow = false,
		})
		wall:SetAttribute("MinRebirths", Rules.rebirthsNeeded(info))
		CollectionService:AddTag(wall, GATE_TAG)
		wall.Parent = parent
	end
end

function Map.build()
	local m = Config.map
	local folder = Instance.new("Folder")
	folder.Name = "Mine"

	-- Dans un place créé à partir du modèle « Baseplate », on garde son sol et son point d'apparition.
	if not Workspace:FindFirstChild("Baseplate") then
		local ground = part({
			Name = "Ground",
			Size = Vector3.new(400, 2, 600),
			CFrame = CFrame.new(0, -1, 200),
			Color = Color3.fromRGB(95, 160, 75),
			Material = Enum.Material.Grass,
		})
		ground.Parent = folder
	end
	if not Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		local spawnLocation = Instance.new("SpawnLocation")
		spawnLocation.Anchored = true
		spawnLocation.Size = Vector3.new(10, 1, 10)
		spawnLocation.CFrame = CFrame.new(0, 0.5, 0)
		spawnLocation.Duration = 0 -- pas de champ de force à l'apparition
		spawnLocation.Color = Color3.fromRGB(240, 200, 80)
		spawnLocation.TopSurface = Enum.SurfaceType.Smooth
		spawnLocation.Parent = folder
	end

	local lastZoneEnd = m.firstZoneZ + (#Config.rocks - 1) * m.zoneSpacing + m.zoneDepth / 2
	local path = part({
		Name = "Path",
		Size = Vector3.new(10, 0.2, lastZoneEnd - 4),
		CFrame = CFrame.new(0, 0.1, (lastZoneEnd + 4) / 2),
		Color = Color3.fromRGB(160, 150, 130),
		Material = Enum.Material.Cobblestone,
	})
	path.Parent = folder

	local rows = math.ceil(m.rocksPerZone / GRID_COLUMNS)
	for index, info in Config.rocks do
		local zone = Instance.new("Folder")
		zone.Name = `Zone{index}_{info.id}`
		local centerZ = m.firstZoneZ + (index - 1) * m.zoneSpacing

		local floor = part({
			Name = "Floor",
			Size = Vector3.new(m.zoneWidth, FLOOR_TOP, m.zoneDepth),
			CFrame = CFrame.new(0, FLOOR_TOP / 2, centerZ),
			Color = Rules.color(info.floor or info.color),
			Material = Enum.Material.Slate,
		})
		floor.Parent = zone

		local needed = Rules.pickaxe(info.minPickaxe)
		local lines = { `Zone {index} : {info.name}` }
		if Rules.rebirthsNeeded(info) > 0 then
			table.insert(lines, `Après {Format.rebirths(Rules.rebirthsNeeded(info))}`)
			gates(info, centerZ, zone)
		end
		if needed then
			table.insert(lines, `{needed.name} requise`)
		end
		sign(table.concat(lines, "\n"), Vector3.new(-14, 0, centerZ - m.zoneDepth / 2 - 2), zone)

		-- Rochers sur une grille légèrement décalée au hasard (graine fixe : la carte est la même à chaque partie).
		local rng = Random.new(index * 7919)
		for n = 0, m.rocksPerZone - 1 do
			local column = n % GRID_COLUMNS
			local row = n // GRID_COLUMNS
			local x = -m.zoneWidth / 2 + (column + 0.5) * m.zoneWidth / GRID_COLUMNS + rng:NextNumber(-2.5, 2.5)
			local z = centerZ - m.zoneDepth / 2 + (row + 0.5) * m.zoneDepth / rows + rng:NextNumber(-2.5, 2.5)
			rock(info, Vector3.new(x, FLOOR_TOP, z), rng, zone)
		end
		zone.Parent = folder
	end

	folder.Parent = Workspace
end

return Map
