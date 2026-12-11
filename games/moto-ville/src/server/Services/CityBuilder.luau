-- ServerScriptService/Server/Services/CityBuilder (ModuleScript)
-- Construit la ville de Bellerive au démarrage du serveur, à partir du plan de Shared/City :
-- rues et trottoirs, tours du centre, commerces, maisons, zone industrielle, parcs, Grand-Place avec la
-- mairie, concession Moto Shop, station-service, zone de cascades, plage, mer et montagnes.
-- Tout est ancré. Le tirage aléatoire est fixé (graine de GameConfig) : la ville est la même à chaque fois.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CarModel = require(Shared:WaitForChild("CarModel"))
local City = require(Shared:WaitForChild("City"))
local Config = require(Shared:WaitForChild("GameConfig"))
local BikeBuilder = require(script.Parent.BikeBuilder)

local CityBuilder = {}

-- Matériaux récents lus avec pcall : si l'un d'eux n'existait pas, la ville se construirait quand même.
local function material(name: string, fallback: Enum.Material): Enum.Material
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and value then value else fallback
end

local M = Enum.Material
local MAT = {
	asphalt = material("Asphalt", M.Concrete),
	pavement = material("Pavement", M.Concrete),
	plaster = material("Plaster", M.SmoothPlastic),
	roof = material("ClayRoofTiles", M.Slate),
	shingles = material("RoofShingles", M.Slate),
	limestone = material("Limestone", M.Concrete),
	tiles = material("CeramicTiles", M.Marble),
	corrugated = material("CorrugatedMetal", M.Metal),
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local COLORS = {
	asphalt = rgb(62, 62, 66),
	sidewalk = rgb(175, 172, 165),
	line = rgb(238, 238, 238),
	grass = rgb(92, 150, 72),
	sand = rgb(226, 208, 155),
	concrete = rgb(190, 190, 185),
	dark = rgb(45, 45, 50),
	metal = rgb(75, 78, 85),
	trunk = rgb(105, 72, 45),
	lampDay = rgb(225, 225, 215),
	lampNight = rgb(255, 214, 150),
	windowNight = rgb(255, 205, 135),
	signBlue = rgb(28, 62, 150),
	rock = rgb(118, 108, 98),
}
local LEAVES = { rgb(70, 135, 60), rgb(85, 145, 55), rgb(60, 120, 65), rgb(95, 150, 70) }
local HOUSE_WALLS = { rgb(236, 226, 202), rgb(246, 241, 232), rgb(240, 214, 168), rgb(226, 182, 150), rgb(192, 212, 226), rgb(214, 226, 190) }
local ROOFS = { rgb(172, 78, 56), rgb(142, 62, 46), rgb(82, 82, 92), rgb(122, 92, 72) }
local SHOP_WALLS = { rgb(205, 195, 178), rgb(172, 98, 78), rgb(222, 216, 206), rgb(150, 156, 162), rgb(208, 178, 142), rgb(122, 132, 142) }
local SEA_WALLS = { rgb(248, 248, 245), rgb(245, 232, 210), rgb(214, 236, 240), rgb(250, 228, 220) }
local AWNINGS = { rgb(180, 40, 45), rgb(35, 95, 60), rgb(40, 70, 140), rgb(230, 150, 40), rgb(120, 40, 90) }
local GLASS_TINTS = { rgb(72, 112, 152), rgb(88, 140, 150), rgb(122, 112, 96), rgb(82, 92, 112), rgb(60, 80, 96) }

local rng = Random.new(Config.city.seed)
local nightLights: { { part: BasePart, dayColor: Color3, dayMaterial: Enum.Material, nightColor: Color3, nightMaterial: Enum.Material } } = {}
local stats = { parts = 0 }

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, className: string?): BasePart
	local p = Instance.new(className or "Part") :: BasePart
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	p.Parent = parent
	stats.parts += 1
	return p
end

-- Petit élément de décor : pas d'ombre (moins de travail pour les téléphones).
local function decor(p: BasePart): BasePart
	p.CastShadow = false
	return p
end

local function cylinder(parent: Instance, height: number, diameter: number, position: Vector3, color: Color3, mat: Enum.Material?): BasePart
	-- L'axe d'un cylindre est X : on le tourne d'un quart de tour pour le mettre debout.
	local p = part(parent, Vector3.new(height, diameter, diameter), CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2), color, mat)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Pièce qui s'allume la nuit (DayNight passe d'un état à l'autre).
local function nightLight(p: BasePart, nightColor: Color3, nightMaterial: Enum.Material?)
	table.insert(nightLights, {
		part = p,
		dayColor = p.Color,
		dayMaterial = p.Material,
		nightColor = nightColor,
		nightMaterial = nightMaterial or M.Neon,
	})
end

local function trySet(instance: Instance, property: string, value: any)
	pcall(function()
		(instance :: any)[property] = value
	end)
end

-- Panneau avec du texte sur une ou plusieurs faces.
local function label(p: BasePart, faces: { Enum.NormalId }, text: string, background: Color3, textColor: Color3?, maxDistance: number?)
	for _, face in faces do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		trySet(gui, "LightInfluence", 0.4)
		trySet(gui, "MaxDistance", maxDistance or 220)
		local textLabel = Instance.new("TextLabel")
		textLabel.Size = UDim2.fromScale(1, 1)
		textLabel.BackgroundColor3 = background
		textLabel.BorderSizePixel = 0
		textLabel.Font = Enum.Font.GothamBold
		textLabel.TextColor3 = textColor or Color3.new(1, 1, 1)
		textLabel.TextScaled = true
		textLabel.Text = text
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.04, 0)
		pad.PaddingRight = UDim.new(0.04, 0)
		pad.PaddingTop = UDim.new(0.1, 0)
		pad.PaddingBottom = UDim.new(0.1, 0)
		pad.Parent = textLabel
		textLabel.Parent = gui
		gui.Parent = p
	end
end

local function tree(parent: Instance, x: number, y0: number, z: number, scale: number?)
	local s = scale or rng:NextNumber(0.85, 1.25)
	decor(part(parent, Vector3.new(1.2 * s, 7 * s, 1.2 * s), CFrame.new(x, y0 + 3.5 * s, z), COLORS.trunk, M.Wood))
	local leaves = decor(part(parent, Vector3.one * (9 * s), CFrame.new(x, y0 + 9 * s, z), pick(LEAVES), M.Grass))
	leaves.Shape = Enum.PartType.Ball
end

local function palm(parent: Instance, x: number, y0: number, z: number)
	local lean = CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), 0, math.rad(rng:NextNumber(-8, 8)))
	local base = CFrame.new(x, y0, z) * lean
	decor(part(parent, Vector3.new(1, 14, 1), base * CFrame.new(0, 7, 0), rgb(140, 105, 70), M.Wood))
	for k = 0, 3 do
		local frond = base * CFrame.new(0, 14, 0) * CFrame.Angles(0, k * math.pi / 2 + 0.4, 0) * CFrame.new(0, 0, -3) * CFrame.Angles(math.rad(-18), 0, 0)
		decor(part(parent, Vector3.new(1.6, 0.3, 7), frond, rgb(70, 140, 60), M.Grass))
	end
end

local function bench(parent: Instance, position: Vector3, yaw: number)
	local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	decor(part(parent, Vector3.new(5, 0.4, 1.6), base * CFrame.new(0, 1.6, 0), COLORS.trunk, M.Wood))
	decor(part(parent, Vector3.new(5, 1.2, 0.3), base * CFrame.new(0, 2.4, 0.7), COLORS.trunk, M.Wood))
	decor(part(parent, Vector3.new(4.4, 1.4, 1.2), base * CFrame.new(0, 0.7, 0), COLORS.metal, M.Metal))
end

-- Rampe : la moto monte en roulant dans la direction `dir`. Un WedgePart monte de l'avant (-Z) vers
-- l'arrière (+Z) : son +Z doit donc pointer vers `dir`.
local function ramp(parent: Instance, center: Vector3, dir: Vector3, width: number, height: number, length: number, color: Color3?)
	local base = Vector3.new(center.X, center.Y + height / 2, center.Z)
	return part(parent, Vector3.new(width, height, length), CFrame.lookAt(base, base - dir), color or rgb(205, 120, 40), M.Wood, "WedgePart")
end

-- Sol, plage, mer, montagnes et limites du monde ---------------------------------------------------

local function buildGround(root: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Sol"
	folder.Parent = root
	local H, B = City.HALF, City.BELT
	local width = 2 * (H + B)
	part(folder, Vector3.new(2 * H, 2, 2 * H), CFrame.new(0, -1, 0), COLORS.asphalt, MAT.asphalt)
	part(folder, Vector3.new(width, 2, B), CFrame.new(0, -0.7, -H - B / 2), COLORS.grass, M.Grass)
	part(folder, Vector3.new(B, 2, 2 * H), CFrame.new(-H - B / 2, -0.7, 0), COLORS.grass, M.Grass)
	part(folder, Vector3.new(B, 2, 2 * H), CFrame.new(H + B / 2, -0.7, 0), COLORS.grass, M.Grass)
	-- Promenade du front de mer, puis la plage jusqu'à l'eau.
	part(folder, Vector3.new(width, 2, 12), CFrame.new(0, -0.5, H + 6), COLORS.sidewalk, MAT.pavement)
	local beach = City.BEACH - 12
	part(folder, Vector3.new(width, 2, beach), CFrame.new(0, -0.7, H + 12 + beach / 2), COLORS.sand, M.Sand)
	part(folder, Vector3.new(2000, 2, 900), CFrame.new(0, -16, City.MAX_Z + 450), COLORS.sand, M.Sand)

	-- La mer : de l'eau de terrain (pcall : elle n'est que décorative).
	pcall(function()
		local terrain = Workspace.Terrain
		terrain.WaterColor = rgb(35, 120, 165)
		terrain.WaterTransparency = 0.45
		terrain.WaterReflectance = 0.6
		terrain.WaterWaveSize = 0.12
		terrain:FillBlock(CFrame.new(0, -6, City.MAX_Z + 350), Vector3.new(2200, 12, 700), M.Water)
	end)

	-- Limites invisibles : on ne sort pas de la ville, et on ne tombe pas à l'eau.
	local walls = Instance.new("Folder")
	walls.Name = "Limites"
	walls.Parent = root
	local north, south = -(H + B), City.MAX_Z - 2
	local depth = south - north
	for _, spec in {
		{ Vector3.new(2, 80, depth), Vector3.new(-(H + B), 40, (north + south) / 2) },
		{ Vector3.new(2, 80, depth), Vector3.new(H + B, 40, (north + south) / 2) },
		{ Vector3.new(width, 80, 2), Vector3.new(0, 40, north) },
		{ Vector3.new(width, 80, 2), Vector3.new(0, 40, south) },
	} do
		local wall = part(walls, spec[1], CFrame.new(spec[2]), COLORS.dark)
		wall.Transparency = 1
		wall.CastShadow = false
	end

	-- Montagnes au nord, collines à l'est et à l'ouest (simple décor au-delà des limites).
	local hills = Instance.new("Folder")
	hills.Name = "Montagnes"
	hills.Parent = root
	for k = -3, 3 do
		local size = Vector3.new(rng:NextInteger(320, 480), rng:NextInteger(180, 320), rng:NextInteger(260, 380))
		local cf = CFrame.new(k * 300 + rng:NextInteger(-60, 60), size.Y * 0.2, -(H + B) - 230 - rng:NextInteger(0, 120))
			* CFrame.Angles(math.rad(rng:NextNumber(20, 35)), math.rad(rng:NextNumber(0, 90)), math.rad(rng:NextNumber(-10, 10)))
		decor(part(hills, size, cf, COLORS.rock:Lerp(COLORS.grass, rng:NextNumber(0, 0.4)), M.Rock))
	end
	for _, side in { -1, 1 } do
		for k = -2, 2 do
			local size = Vector3.new(rng:NextInteger(220, 320), rng:NextInteger(80, 150), rng:NextInteger(220, 320))
			local cf = CFrame.new(side * (H + B + 200 + rng:NextInteger(0, 80)), size.Y * 0.1, k * 340)
				* CFrame.Angles(math.rad(rng:NextNumber(15, 28)), math.rad(rng:NextNumber(0, 90)), 0)
			decor(part(hills, size, cf, COLORS.grass:Lerp(COLORS.rock, rng:NextNumber(0, 0.5)), M.Grass))
		end
	end

	-- Arbres dans la campagne autour de la ville.
	local countryside = Instance.new("Folder")
	countryside.Name = "Campagne"
	countryside.Parent = root
	for _ = 1, 40 do
		local side = rng:NextInteger(1, 3)
		local along = rng:NextNumber(-H - B + 15, H + B - 15)
		local depthIn = rng:NextNumber(15, B - 15)
		if side == 1 then
			tree(countryside, along, 0.3, -H - depthIn)
		elseif side == 2 then
			tree(countryside, -H - depthIn, 0.3, rng:NextNumber(-H, H))
		else
			tree(countryside, H + depthIn, 0.3, rng:NextNumber(-H, H))
		end
	end

	-- Plage : palmiers, parasols et un grand tremplin parallèle à la mer.
	local beachFolder = Instance.new("Folder")
	beachFolder.Name = "Plage"
	beachFolder.Parent = root
	for k = 0, 17 do
		local x = -H + 40 + k * ((2 * H - 80) / 17)
		palm(beachFolder, x + rng:NextNumber(-10, 10), 0.3, H + 22 + rng:NextNumber(0, 12))
	end
	for _ = 1, 14 do
		local x, z = rng:NextNumber(-H + 30, H - 30), rng:NextNumber(H + 50, City.MAX_Z - 20)
		decor(cylinder(beachFolder, 8, 0.3, Vector3.new(x, 4.3, z), COLORS.lampDay, M.Metal))
		decor(cylinder(beachFolder, 0.4, 10, Vector3.new(x, 8.4, z), pick(AWNINGS), M.Fabric))
	end
	ramp(beachFolder, Vector3.new(-250, 0.3, H + 75), Vector3.new(1, 0, 0), 16, 8, 26)
	ramp(beachFolder, Vector3.new(250, 0.3, H + 75), Vector3.new(-1, 0, 0), 16, 8, 26)
end

-- Rues : lignes, passages piétons, lampadaires, plaques de rue, feux ------------------------------------

local DIRS = { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }

local function rightOf(dir: Vector3): Vector3
	return Vector3.new(-dir.Z, 0, dir.X)
end

local function lamp(parent: Instance, position: Vector3, toward: Vector3): BasePart
	local base = Vector3.new(position.X, City.SIDEWALK, position.Z)
	local pole = decor(part(parent, Vector3.new(0.5, 14, 0.5), CFrame.new(base + Vector3.new(0, 7, 0)), COLORS.metal, M.Metal))
	local dir = Vector3.new(toward.X - position.X, 0, toward.Z - position.Z).Unit
	local armMid = base + Vector3.new(0, 13.8, 0) + dir * 2.5
	decor(part(parent, Vector3.new(0.35, 0.35, 5), CFrame.lookAt(armMid, armMid + dir), COLORS.metal, M.Metal))
	local bulbPos = base + Vector3.new(0, 13.4, 0) + dir * 4.8
	local bulb = decor(part(parent, Vector3.new(1.4, 0.5, 2.2), CFrame.lookAt(bulbPos, bulbPos + dir), COLORS.lampDay))
	nightLight(bulb, COLORS.lampNight)
	return pole
end

local function streetSign(parent: Instance, center: Vector3, alongX: boolean, name: string)
	local size = if alongX then Vector3.new(9, 1.3, 0.15) else Vector3.new(0.15, 1.3, 9)
	local plate = decor(part(parent, size, CFrame.new(center), COLORS.signBlue))
	local faces = if alongX then { Enum.NormalId.Front, Enum.NormalId.Back } else { Enum.NormalId.Left, Enum.NormalId.Right }
	label(plate, faces, name, COLORS.signBlue, nil, 160)
end

local function trafficLight(parent: Instance, i: number, j: number, dir: Vector3)
	local center = City.intersection(i, j)
	local offset = City.ROAD / 2 + 3
	local foot = center - dir * offset + rightOf(dir) * offset
	decor(part(parent, Vector3.new(0.5, 11, 0.5), CFrame.new(foot.X, City.SIDEWALK + 5.5, foot.Z), COLORS.metal, M.Metal))
	local model = Instance.new("Model")
	model.Name = "Feu"
	model:SetAttribute("I", i)
	model:SetAttribute("J", j)
	model:SetAttribute("Axis", if dir.X ~= 0 then "x" else "z")
	local headPos = Vector3.new(foot.X, City.SIDEWALK + 10.5, foot.Z) - rightOf(dir) * 0.9
	-- L'avant du feu (-Z) regarde les véhicules qui arrivent.
	local head = decor(part(model, Vector3.new(1.4, 4, 1), CFrame.lookAt(headPos, headPos - dir), COLORS.dark))
	head.Name = "Boitier"
	for k, name in { "Rouge", "Orange", "Vert" } do
		local light = decor(part(model, Vector3.new(0.9, 0.9, 0.2), head.CFrame * CFrame.new(0, 1.3 - (k - 1) * 1.3, -0.55), rgb(40, 40, 40)))
		light.Name = name
	end
	model.Parent = parent
end

local function buildStreets(root: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Rues"
	folder.Parent = root
	local lights = Instance.new("Folder")
	lights.Name = "Feux"
	lights.Parent = root
	local N, R = City.N, City.ROAD

	-- Ligne blanche au milieu de chaque tronçon de rue (entre deux carrefours).
	for k = 0, N do
		for s = 0, N - 1 do
			local a, b = City.road(s) + R / 2, City.road(s + 1) - R / 2
			decor(part(folder, Vector3.new(b - a, 0.1, 0.5), CFrame.new((a + b) / 2, 0.05, City.road(k)), COLORS.line))
			decor(part(folder, Vector3.new(0.5, 0.1, b - a), CFrame.new(City.road(k), 0.05, (a + b) / 2), COLORS.line))
		end
	end

	for i = 0, N do
		for j = 0, N do
			local center = City.intersection(i, j)
			-- Lampadaires aux coins nord-est et sud-ouest ; plaques de rue sur celui du nord-est.
			local corner = R / 2 + 6
			if i < N and j > 0 then
				lamp(folder, center + Vector3.new(corner, 0, -corner), center)
				local pole = center + Vector3.new(corner, City.SIDEWALK, -corner)
				streetSign(folder, pole + Vector3.new(4.7, 9.6, 0), true, City.streetX(j))
				streetSign(folder, pole + Vector3.new(0, 8.2, -4.7), false, City.streetZ(i))
			end
			if i > 0 and j < N then
				lamp(folder, center + Vector3.new(-corner, 0, corner), center)
			end

			if City.controlled(i, j) then
				for _, dir in DIRS do
					trafficLight(lights, i, j, dir)
					-- Passage piéton juste avant le carrefour, et ligne d'arrêt devant.
					local crossing = center - dir * (R / 2 + 4)
					local across = rightOf(dir)
					for k = -3, 3 do
						local p = crossing + across * (k * 5.5)
						local size = if dir.X ~= 0 then Vector3.new(6, 0.1, 2.5) else Vector3.new(2.5, 0.1, 6)
						decor(part(folder, size, CFrame.new(p.X, 0.06, p.Z), COLORS.line))
					end
					local stop = center - dir * (R / 2 + 9) + across * (R / 4)
					local size = if dir.X ~= 0 then Vector3.new(1, 0.1, R / 2) else Vector3.new(R / 2, 0.1, 1)
					decor(part(folder, size, CFrame.new(stop.X, 0.06, stop.Z), COLORS.line))
				end
			end
		end
	end

	-- Arbres d'alignement le long des avenues.
	local avenuesX = { 3, 5 } -- Avenue Jean Jaurès, Avenue de la Liberté
	local avenuesZ = { 3, 4 } -- Avenue Gambetta, Avenue Foch
	for _, j in avenuesX do
		for s = 0, N - 1 do
			for _, side in { -1, 1 } do
				for _, t in { 0.3, 0.7 } do
					local x = City.road(s) + City.PITCH * t
					tree(folder, x, City.SIDEWALK, City.road(j) + side * (R / 2 + 3), 0.7)
				end
			end
		end
	end
	for _, i in avenuesZ do
		for s = 0, N - 1 do
			for _, side in { -1, 1 } do
				for _, t in { 0.3, 0.7 } do
					local z = City.road(s) + City.PITCH * t
					tree(folder, City.road(i) + side * (R / 2 + 3), City.SIDEWALK, z, 0.7)
				end
			end
		end
	end
end

-- Voitures garées dans les rues des quartiers résidentiels.
local function buildParkedCars(root: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "VoituresGarees"
	folder.Parent = root
	local placed = 0
	local tries = 0
	while placed < 24 and tries < 400 do
		tries += 1
		local alongX = rng:NextNumber() < 0.5
		local k = rng:NextInteger(0, City.N) -- numéro de la rue
		local s = rng:NextInteger(0, City.N - 1) -- tronçon
		local side = if rng:NextNumber() < 0.5 then 1 else -1
		local bx, bz
		if alongX then
			bx, bz = s, if side > 0 then k else k - 1
		else
			bx, bz = if side > 0 then k else k - 1, s
		end
		if bx < 0 or bz < 0 or bx >= City.N or bz >= City.N or City.district(bx, bz) ~= "residential" then
			continue
		end
		local along = City.road(s) + City.PITCH / 2 + rng:NextNumber(-55, 55)
		local position, dir
		if alongX then
			position = Vector3.new(along, 0, City.road(k) + side * City.PARKING)
			dir = Vector3.new(side, 0, 0) -- garée dans le sens de la circulation : côté sud, vers l'est
		else
			position = Vector3.new(City.road(k) + side * City.PARKING, 0, along)
			dir = Vector3.new(0, 0, -side) -- côté est : vers le nord
		end
		local car = CarModel.build(pick(CarModel.COLORS), if rng:NextNumber() < 0.2 then "van" else "car")
		car:PivotTo(CFrame.lookAt(position, position + dir))
		car.Parent = folder
		placed += 1
	end
end

-- Bâtiments -------------------------------------------------------------------------------------------

local LOT = 48 -- un pâté se découpe en 3 x 3 parcelles de 48 studs (sans le trottoir de 8)
local INNER = 8

local function lotCenter(bx: number, bz: number, lx: number, lz: number): Vector3
	local minX, minZ = City.blockBounds(bx, bz)
	return Vector3.new(minX + INNER + LOT / 2 + lx * LOT, 0, minZ + INNER + LOT / 2 + lz * LOT)
end

-- Rotation qui tourne la façade (-Z) vers la rue la plus proche de la parcelle.
local function lotYaw(lx: number, lz: number): number
	if lz == 0 then
		return 0
	elseif lz == 2 then
		return math.pi
	elseif lx == 0 then
		return math.pi / 2
	end
	return -math.pi / 2
end

local function house(parent: Instance, center: Vector3, yaw: number, y0: number)
	local w, d = rng:NextInteger(18, 24), rng:NextInteger(14, 18)
	local h = if rng:NextNumber() < 0.35 then rng:NextInteger(15, 18) else rng:NextInteger(9, 12)
	local base = CFrame.new(center.X, y0, center.Z) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, -5)
	part(parent, Vector3.new(w, h, d), base * CFrame.new(0, h / 2, 0), pick(HOUSE_WALLS), MAT.plaster)
	-- Toit à deux pentes : deux coins (WedgePart), faîte au milieu.
	local roofH, roofD = rng:NextInteger(5, 7), d / 2 + 0.75
	local roofColor = pick(ROOFS)
	local roofSize = Vector3.new(w + 1.5, roofH, roofD)
	part(parent, roofSize, base * CFrame.new(0, h + roofH / 2, -roofD / 2), roofColor, MAT.roof, "WedgePart")
	part(parent, roofSize, base * CFrame.new(0, h + roofH / 2, roofD / 2) * CFrame.Angles(0, math.pi, 0), roofColor, MAT.roof, "WedgePart")
	local doorX = rng:NextNumber(-w / 4, w / 4)
	decor(part(parent, Vector3.new(3, 6.5, 0.3), base * CFrame.new(doorX, 3.25, -d / 2 - 0.1), rgb(95, 60, 40), M.Wood))
	for _, x in { -w / 2 + 3.5, w / 2 - 3.5 } do
		local window = decor(part(parent, Vector3.new(3.5, 3.2, 0.25), base * CFrame.new(x, h - 4.5, -d / 2 - 0.1), rgb(150, 190, 220), M.Glass))
		if rng:NextNumber() < 0.6 then
			nightLight(window, COLORS.windowNight)
		end
	end
	decor(part(parent, Vector3.new(1.6, 5, 1.6), base * CFrame.new(w / 3, h + roofH * 0.6, d / 5), rgb(150, 70, 55), M.Brick))
end

local function residentialBlock(folder: Instance, bx: number, bz: number)
	local center = City.blockCenter(bx, bz)
	local inner = City.BLOCK - 2 * INNER
	part(folder, Vector3.new(inner, 0.2, inner), CFrame.new(center.X, City.SIDEWALK + 0.1, center.Z), COLORS.grass, M.Grass)
	local y0 = City.SIDEWALK + 0.2
	for lx = 0, 2 do
		for lz = 0, 2 do
			local lot = lotCenter(bx, bz, lx, lz)
			if lx == 1 and lz == 1 then
				-- Jardin commun : arbres et banc, parfois une piscine.
				if rng:NextNumber() < 0.4 then
					decor(part(folder, Vector3.new(18, 0.4, 11), CFrame.new(lot.X, y0 + 0.1, lot.Z), rgb(235, 235, 235), M.Concrete))
					decor(part(folder, Vector3.new(16, 0.45, 9), CFrame.new(lot.X, y0 + 0.12, lot.Z), rgb(70, 170, 220), M.Glass))
				else
					bench(folder, Vector3.new(lot.X, y0, lot.Z + 6), 0)
				end
				tree(folder, lot.X - 14, y0, lot.Z - 12)
				tree(folder, lot.X + 14, y0, lot.Z + 12)
			else
				house(folder, lot, lotYaw(lx, lz), y0)
				if rng:NextNumber() < 0.5 then
					local yaw = lotYaw(lx, lz)
					local back = CFrame.new(lot.X, 0, lot.Z) * CFrame.Angles(0, yaw, 0) * CFrame.new(rng:NextNumber(-14, 14), 0, 15)
					tree(folder, back.X, y0, back.Z)
				end
			end
		end
	end
end

-- Immeuble de commerces : vitrine en bas, auvent, bandes de fenêtres qui s'allument la nuit.
local function shopBuilding(parent: Instance, center: Vector3, yaw: number, y0: number, opts)
	local w, d = opts.w or rng:NextInteger(34, 44), opts.d or rng:NextInteger(30, 40)
	local h = opts.h
	local base = CFrame.new(center.X, y0, center.Z) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, -(LOT - d) / 2 + 2)
	part(parent, Vector3.new(w, h, d), base * CFrame.new(0, h / 2, 0), opts.wall, opts.material or MAT.plaster)
	local front = decor(part(parent, Vector3.new(w - 4, 7, 0.4), base * CFrame.new(0, 4.5, -d / 2 - 0.2), rgb(40, 50, 60), M.Glass))
	nightLight(front, rgb(255, 225, 170))
	decor(part(parent, Vector3.new(w - 4, 0.4, 3.5), base * CFrame.new(0, 9, -d / 2 - 1.75) * CFrame.Angles(math.rad(-12), 0, 0), opts.awning or pick(AWNINGS), M.Fabric))
	local y = 13
	while y + 4 < h - 1 do
		local band = decor(part(parent, Vector3.new(w + 0.4, 3.2, d + 0.4), base * CFrame.new(0, y, 0), rgb(72, 94, 118), M.Glass))
		if rng:NextNumber() < 0.6 then
			nightLight(band, COLORS.windowNight)
		end
		y += 9
	end
	decor(part(parent, Vector3.new(w + 0.8, 1.2, d + 0.8), base * CFrame.new(0, h + 0.6, 0), opts.wall:Lerp(Color3.new(0, 0, 0), 0.25), M.Concrete))
	decor(part(parent, Vector3.new(6, 3, 5), base * CFrame.new(rng:NextNumber(-w / 4, w / 4), h + 2.7, rng:NextNumber(-d / 4, d / 4)), rgb(160, 162, 168), M.Metal))
	if opts.sign then
		local sign = decor(part(parent, Vector3.new(w * 0.75, 3.2, 0.5), base * CFrame.new(0, 12, -d / 2 - 0.35), opts.signColor or COLORS.dark))
		label(sign, { Enum.NormalId.Front }, opts.sign, opts.signColor or COLORS.dark)
	end
end

local function commercialBlock(folder: Instance, bx: number, bz: number, seafront: boolean)
	local ring = City.ring(bx, bz)
	local shop = City.shopAt(bx, bz)
	local y0 = City.SIDEWALK
	for lx = 0, 2 do
		for lz = 0, 2 do
			local lot = lotCenter(bx, bz, lx, lz)
			if lx == 1 and lz == 1 then
				-- Cour intérieure : petit parking.
				decor(part(folder, Vector3.new(40, 0.1, 40), CFrame.new(lot.X, y0 + 0.05, lot.Z), COLORS.asphalt, MAT.asphalt))
				local car = CarModel.build(pick(CarModel.COLORS), "car")
				car:PivotTo(CFrame.new(lot.X - 8, y0 + 0.1, lot.Z) * CFrame.Angles(0, math.pi / 2 * rng:NextInteger(0, 3), 0))
				car.Parent = folder
			elseif shop and lx == 1 and lz == 2 then
				local color = Color3.fromRGB(shop.rgb[1], shop.rgb[2], shop.rgb[3])
				shopBuilding(folder, lot, lotYaw(lx, lz), y0, { h = 14, wall = rgb(235, 230, 220), awning = color, sign = shop.name, signColor = color })
			elseif seafront then
				shopBuilding(folder, lot, lotYaw(lx, lz), y0, { h = rng:NextInteger(30, 56), wall = pick(SEA_WALLS), awning = rgb(40, 110, 170) })
			else
				local h = if ring <= 2.5 then rng:NextInteger(24, 52) else rng:NextInteger(16, 32)
				local wall = pick(SHOP_WALLS)
				shopBuilding(folder, lot, lotYaw(lx, lz), y0, { h = h, wall = wall, material = if wall == SHOP_WALLS[2] then M.Brick else MAT.plaster })
			end
		end
	end
	if seafront then
		local _, _, _, maxZ = City.blockBounds(bx, bz)
		local center = City.blockCenter(bx, bz)
		palm(folder, center.X - 50, y0, maxZ - 3)
		palm(folder, center.X + 50, y0, maxZ - 3)
	end
end

local function tower(parent: Instance, center: Vector3, w: number, d: number, h: number)
	local y0 = City.SIDEWALK
	local tint = pick(GLASS_TINTS)
	local tiered = h > 110 and rng:NextNumber() < 0.35
	local lowH = if tiered then math.floor(h * 0.6) else h
	local core = part(parent, Vector3.new(w, lowH, d), CFrame.new(center.X, y0 + lowH / 2, center.Z), tint, M.Glass)
	core.Reflectance = 0.08
	local lobby = decor(part(parent, Vector3.new(w + 0.6, 9, d + 0.6), CFrame.new(center.X, y0 + 4.5, center.Z), rgb(40, 45, 52), M.Glass))
	nightLight(lobby, rgb(255, 232, 185))
	local y = 23
	while y < lowH - 4 do
		decor(part(parent, Vector3.new(w + 0.8, 1, d + 0.8), CFrame.new(center.X, y0 + y, center.Z), rgb(205, 205, 210), M.Concrete))
		y += 14
	end
	-- Quelques étages éclairés la nuit.
	for _ = 1, 3 do
		local floorY = rng:NextInteger(2, math.max(2, math.floor(lowH / 14) - 1)) * 14 + 7
		if floorY < lowH - 4 then
			local band = decor(part(parent, Vector3.new(w + 0.3, 5, d + 0.3), CFrame.new(center.X, y0 + floorY, center.Z), tint, M.Glass))
			nightLight(band, COLORS.windowNight)
		end
	end
	local top, topW, topD = lowH, w, d
	if tiered then
		topW, topD = math.floor(w * 0.7), math.floor(d * 0.7)
		local upper = part(parent, Vector3.new(topW, h - lowH, topD), CFrame.new(center.X, y0 + lowH + (h - lowH) / 2, center.Z), tint, M.Glass)
		upper.Reflectance = 0.08
		decor(part(parent, Vector3.new(w + 1, 1.5, d + 1), CFrame.new(center.X, y0 + lowH + 0.75, center.Z), rgb(205, 205, 210), M.Concrete))
		top = h
	end
	decor(part(parent, Vector3.new(topW + 1, 2.5, topD + 1), CFrame.new(center.X, y0 + top + 1.25, center.Z), rgb(205, 205, 210), M.Concrete))
	decor(part(parent, Vector3.new(topW * 0.4, 7, topD * 0.4), CFrame.new(center.X, y0 + top + 6, center.Z), COLORS.metal, M.Metal))
	if h > 150 then
		decor(part(parent, Vector3.new(0.6, 25, 0.6), CFrame.new(center.X, y0 + top + 21, center.Z), COLORS.metal, M.Metal))
		decor(part(parent, Vector3.new(1.2, 1.2, 1.2), CFrame.new(center.X, y0 + top + 34, center.Z), rgb(255, 40, 40), M.Neon))
	end
end

local function towersBlock(folder: Instance, bx: number, bz: number)
	local ring = City.ring(bx, bz)
	local minX, minZ = City.blockBounds(bx, bz)
	for qx = 0, 1 do
		for qz = 0, 1 do
			local center = Vector3.new(minX + INNER + 36 + qx * 72, 0, minZ + INNER + 36 + qz * 72)
			local w, d = rng:NextInteger(40, 56), rng:NextInteger(40, 56)
			local h = if ring < 1 then rng:NextInteger(130, 200) else rng:NextInteger(70, 140)
			tower(folder, center, w, d, h)
		end
	end
end

local function industrialBlock(folder: Instance, bx: number, bz: number)
	local center = City.blockCenter(bx, bz)
	local inner = City.BLOCK - 2 * INNER
	local y0 = City.SIDEWALK + 0.1
	part(folder, Vector3.new(inner, 0.1, inner), CFrame.new(center.X, City.SIDEWALK + 0.05, center.Z), rgb(120, 120, 118), M.Concrete)
	local colors = { rgb(176, 180, 186), rgb(150, 64, 52), rgb(72, 110, 140) }
	for k, spec in { { -30, -30, 70, 22, 50 }, { 30, 34, 52, 18, 40 } } do
		local x, z, w, h, d = center.X + spec[1], center.Z + spec[2], spec[3], spec[4], spec[5]
		part(folder, Vector3.new(w, h, d), CFrame.new(x, y0 + h / 2, z), colors[k], MAT.corrugated)
		decor(part(folder, Vector3.new(w + 1, 1, d + 1), CFrame.new(x, y0 + h + 0.5, z), COLORS.dark, M.Metal))
		for _, dx in { -w / 4, w / 4 } do
			decor(part(folder, Vector3.new(10, 12, 0.4), CFrame.new(x + dx, y0 + 6, z - d / 2 - 0.2), rgb(200, 200, 200), MAT.corrugated))
		end
	end
	for k = 0, 5 do
		local stack = if k >= 4 then 8.5 else 0
		local x = center.X - 60 + (k % 4) * 10
		decor(part(folder, Vector3.new(8, 8.5, 20), CFrame.new(x, y0 + 4.25 + stack, center.Z + 40), pick({ rgb(190, 60, 40), rgb(40, 90, 160), rgb(60, 140, 80), rgb(220, 160, 40) }), MAT.corrugated))
	end
	cylinder(folder, 44, 5, Vector3.new(center.X + 56, y0 + 22, center.Z - 56), rgb(200, 60, 50), M.Concrete)
	cylinder(folder, 6, 5.2, Vector3.new(center.X + 56, y0 + 38, center.Z - 56), rgb(240, 240, 240), M.Concrete)
end

local function parkBlock(folder: Instance, bx: number, bz: number)
	local center = City.blockCenter(bx, bz)
	local inner = City.BLOCK - 2 * INNER
	local y0 = City.SIDEWALK + 0.2
	part(folder, Vector3.new(inner, 0.2, inner), CFrame.new(center.X, City.SIDEWALK + 0.1, center.Z), COLORS.grass, M.Grass)
	decor(part(folder, Vector3.new(inner, 0.1, 8), CFrame.new(center.X, y0 + 0.05, center.Z), rgb(200, 185, 150), M.Sand))
	decor(part(folder, Vector3.new(8, 0.1, inner), CFrame.new(center.X, y0 + 0.05, center.Z), rgb(200, 185, 150), M.Sand))
	cylinder(folder, 0.6, 38, Vector3.new(center.X + 36, y0 + 0.2, center.Z - 36), rgb(60, 140, 190), M.Glass)
	cylinder(folder, 0.5, 40, Vector3.new(center.X + 36, y0 + 0.1, center.Z - 36), rgb(150, 140, 120), M.Rock)
	for _ = 1, 14 do
		local qx = if rng:NextNumber() < 0.5 then -1 else 1
		local qz = if rng:NextNumber() < 0.5 then -1 else 1
		if qx == 1 and qz == -1 then
			qx = -1 -- le quart nord-est est occupé par l'étang
		end
		tree(folder, center.X + qx * rng:NextNumber(14, 64), y0, center.Z + qz * rng:NextNumber(14, 64))
	end
	for _, offset in { Vector3.new(10, 0, 10), Vector3.new(-10, 0, -10), Vector3.new(10, 0, -10), Vector3.new(-10, 0, 10) } do
		bench(folder, center + offset + Vector3.new(0, y0, 0), math.atan2(offset.X, offset.Z))
	end
	ramp(folder, Vector3.new(center.X + 40, y0, center.Z + 40), Vector3.new(0, 0, -1), 12, 3, 10)
end

local function plazaBlock(folder: Instance, bx: number, bz: number)
	local center = City.blockCenter(bx, bz)
	local inner = City.BLOCK - 2 * INNER
	local y0 = City.SIDEWALK + 0.2
	part(folder, Vector3.new(inner, 0.2, inner), CFrame.new(center.X, City.SIDEWALK + 0.1, center.Z), rgb(205, 194, 172), MAT.pavement)

	-- Hôtel de ville au nord de la place, façade vers le sud.
	local hallZ = center.Z - 48
	local stone = rgb(232, 222, 200)
	part(folder, Vector3.new(96, 26, 30), CFrame.new(center.X, y0 + 13, hallZ), stone, MAT.limestone)
	part(folder, Vector3.new(100, 8, 34), CFrame.new(center.X, y0 + 30, hallZ), rgb(70, 80, 95), MAT.shingles, "Part")
	for k = -3, 3 do
		cylinder(folder, 18, 2.2, Vector3.new(center.X + k * 8, y0 + 9, hallZ + 19), stone, MAT.limestone)
	end
	decor(part(folder, Vector3.new(60, 2.5, 10), CFrame.new(center.X, y0 + 19.25, hallZ + 19), stone, MAT.limestone))
	local sign = decor(part(folder, Vector3.new(30, 3.5, 0.4), CFrame.new(center.X, y0 + 22.7, hallZ + 15.2), stone, MAT.limestone))
	label(sign, { Enum.NormalId.Back }, "HÔTEL DE VILLE", rgb(232, 222, 200), rgb(60, 50, 40))
	decor(part(folder, Vector3.new(0.4, 14, 0.4), CFrame.new(center.X, y0 + 41, hallZ), COLORS.metal, M.Metal))
	for k, color in { rgb(0, 35, 149), rgb(255, 255, 255), rgb(237, 41, 57) } do
		decor(part(folder, Vector3.new(1.6, 3.6, 0.15), CFrame.new(center.X + 0.2 + k * 1.6, y0 + 46, hallZ), color, M.Fabric))
	end
	for k = 0, 2 do
		local window = decor(part(folder, Vector3.new(6, 6, 0.3), CFrame.new(center.X - 36 + k * 6, y0 + 14, hallZ + 15.1), rgb(60, 80, 100), M.Glass))
		nightLight(window, COLORS.windowNight)
		local window2 = decor(part(folder, Vector3.new(6, 6, 0.3), CFrame.new(center.X + 24 + k * 6, y0 + 14, hallZ + 15.1), rgb(60, 80, 100), M.Glass))
		nightLight(window2, COLORS.windowNight)
	end

	-- Fontaine au milieu de la place.
	local fountain = Vector3.new(center.X, y0, center.Z + 8)
	cylinder(folder, 2.4, 30, fountain + Vector3.new(0, 1.2, 0), rgb(200, 195, 185), MAT.limestone)
	cylinder(folder, 2.5, 27, fountain + Vector3.new(0, 1.3, 0), rgb(70, 150, 200), M.Glass).Transparency = 0.2
	cylinder(folder, 8, 3, fountain + Vector3.new(0, 4, 0), rgb(200, 195, 185), MAT.limestone)
	cylinder(folder, 1, 10, fountain + Vector3.new(0, 8.5, 0), rgb(200, 195, 185), MAT.limestone)
	cylinder(folder, 0.8, 9, fountain + Vector3.new(0, 8.8, 0), rgb(70, 150, 200), M.Glass)

	for k = 0, 7 do
		local angle = k * math.pi / 4 + math.pi / 8
		tree(folder, center.X + math.cos(angle) * 58, y0, center.Z + 14 + math.sin(angle) * 30, 1)
	end
	for k = 0, 3 do
		local angle = k * math.pi / 2
		local p = fountain + Vector3.new(math.cos(angle) * 22, 0, math.sin(angle) * 22)
		bench(folder, p, -angle + math.pi / 2)
	end

	-- Grand panneau de bienvenue et point d'apparition.
	local welcome = part(folder, Vector3.new(34, 7, 1.2), CFrame.new(center.X, y0 + 6.5, center.Z + 62), rgb(240, 120, 30))
	label(welcome, { Enum.NormalId.Front, Enum.NormalId.Back }, `Bienvenue à {City.NAME}`, rgb(240, 120, 30))
	for _, x in { -14, 14 } do
		decor(part(folder, Vector3.new(0.8, 3, 0.8), CFrame.new(center.X + x, y0 + 1.5, center.Z + 62), COLORS.metal, M.Metal))
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Depart"
	spawn.Anchored = true
	spawn.Size = Vector3.new(14, 0.4, 14)
	spawn.CFrame = CFrame.new(City.spawnPosition() + Vector3.new(0, 0.4, 0))
	spawn.Color = rgb(225, 214, 190)
	spawn.Material = MAT.pavement
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = folder
end

local function garageBlock(folder: Instance, bx: number, bz: number): ProximityPrompt
	local center = City.blockCenter(bx, bz)
	local inner = City.BLOCK - 2 * INNER
	local y0 = City.SIDEWALK + 0.2
	part(folder, Vector3.new(inner, 0.2, inner), CFrame.new(center.X, City.SIDEWALK + 0.1, center.Z), rgb(90, 92, 98), MAT.asphalt)

	-- Show-room vitré, ouvert vers l'est (vers la Grand-Place).
	local room = Vector3.new(center.X + 22, y0, center.Z)
	local W, D, H = 72, 62, 18
	part(folder, Vector3.new(W, 0.3, D), CFrame.new(room.X, y0 + 0.15, room.Z), rgb(235, 235, 238), MAT.tiles)
	local glass = rgb(160, 200, 225)
	local function wall(size: Vector3, position: Vector3)
		local p = part(folder, size, CFrame.new(position), glass, M.Glass)
		p.Transparency = 0.55
		p.CastShadow = false
	end
	wall(Vector3.new(W, H, 0.5), room + Vector3.new(0, H / 2, -D / 2))
	wall(Vector3.new(W, H, 0.5), room + Vector3.new(0, H / 2, D / 2))
	wall(Vector3.new(0.5, H, D), room + Vector3.new(-W / 2, H / 2, 0))
	wall(Vector3.new(0.5, H, (D - 16) / 2), room + Vector3.new(W / 2, H / 2, -(D + 16) / 4))
	wall(Vector3.new(0.5, H, (D - 16) / 2), room + Vector3.new(W / 2, H / 2, (D + 16) / 4))
	part(folder, Vector3.new(W + 4, 1.5, D + 4), CFrame.new(room.X, y0 + H + 0.75, room.Z), rgb(40, 42, 48), M.Metal)
	local sign = decor(part(folder, Vector3.new(0.6, 5, 34), CFrame.new(room.X + W / 2 + 0.6, y0 + H - 2, room.Z), rgb(240, 120, 30)))
	label(sign, { Enum.NormalId.Right }, "MOTO SHOP", rgb(240, 120, 30))

	-- Motos exposées sur des podiums, avec leur prix.
	for index, bike in Config.bikes do
		local row = (index - 1) % 3
		local col = math.floor((index - 1) / 3)
		local spot = room + Vector3.new(-22 + col * 22, 0, -20 + row * 20)
		cylinder(folder, 0.8, 11, spot + Vector3.new(0, 0.7, 0), rgb(60, 60, 66), M.Metal)
		local color = Config.colors[(index * 3) % #Config.colors + 1].rgb
		local model = BikeBuilder.build(bike, Color3.fromRGB(color[1], color[2], color[3]), true)
		model:PivotTo(CFrame.new(spot + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, math.rad(-60), 0))
		local tag = Instance.new("BillboardGui")
		tag.Size = UDim2.fromOffset(170, 46)
		tag.StudsOffsetWorldSpace = Vector3.new(0, 6.5, 0)
		tag.MaxDistance = 70
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 0.35
		text.BackgroundColor3 = rgb(25, 25, 30)
		text.Font = Enum.Font.GothamBold
		text.TextColor3 = Color3.new(1, 1, 1)
		text.TextScaled = true
		local price = if bike.price > 0 then `{bike.price} €` else "offerte"
		text.Text = `{bike.name}\n{price}`
		text.Parent = tag
		tag.Parent = model.PrimaryPart
		model.Parent = folder
	end

	-- Comptoir du vendeur : ouvre le garage.
	local counter = part(folder, Vector3.new(3, 3.6, 10), CFrame.new(room.X + W / 2 - 8, y0 + 1.8, room.Z + 18), rgb(240, 120, 30), M.SmoothPlastic)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OuvrirGarage"
	prompt.ActionText = "Ouvrir le garage"
	prompt.ObjectText = "Moto Shop"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	-- Parking devant.
	for k = -1, 1 do
		local car = CarModel.build(pick(CarModel.COLORS), "car")
		car:PivotTo(CFrame.new(center.X - 50, y0, center.Z + k * 16) * CFrame.Angles(0, math.pi / 2, 0))
		car.Parent = folder
	end
	return prompt
end

local function stationBlock(folder: Instance, bx: number, bz: number)
	local center = City.blockCenter(bx, bz)
	local inner = City.BLOCK - 2 * INNER
	local y0 = City.SIDEWALK + 0.2
	part(folder, Vector3.new(inner, 0.2, inner), CFrame.new(center.X, City.SIDEWALK + 0.1, center.Z), rgb(130, 130, 128), M.Concrete)
	local canopy = Vector3.new(center.X, y0, center.Z + 20)
	part(folder, Vector3.new(46, 1.6, 30), CFrame.new(canopy + Vector3.new(0, 13, 0)), rgb(240, 240, 240), M.SmoothPlastic)
	decor(part(folder, Vector3.new(46.2, 0.7, 30.2), CFrame.new(canopy + Vector3.new(0, 12.6, 0)), rgb(30, 140, 70), M.SmoothPlastic))
	for _, x in { -18, 18 } do
		for _, z in { -10, 10 } do
			decor(part(folder, Vector3.new(1.4, 12.2, 1.4), CFrame.new(canopy + Vector3.new(x, 6.1, z)), rgb(235, 235, 235), M.Metal))
		end
	end
	for _, x in { -10, 0, 10 } do
		decor(part(folder, Vector3.new(2, 4.5, 1.4), CFrame.new(canopy + Vector3.new(x, 2.25, 0)), rgb(30, 140, 70), M.SmoothPlastic))
		local screen = decor(part(folder, Vector3.new(1.4, 0.8, 1.5), CFrame.new(canopy + Vector3.new(x, 4, 0)), rgb(200, 255, 220), M.Neon))
		screen.Transparency = 0.2
	end
	part(folder, Vector3.new(40, 11, 22), CFrame.new(center.X, y0 + 5.5, center.Z - 40), rgb(240, 240, 235), MAT.plaster)
	local window = decor(part(folder, Vector3.new(30, 6, 0.4), CFrame.new(center.X, y0 + 4, center.Z - 28.8), rgb(50, 60, 70), M.Glass))
	nightLight(window, rgb(255, 235, 190))
	local sign = decor(part(folder, Vector3.new(24, 3, 0.4), CFrame.new(center.X, y0 + 9, center.Z - 28.8), rgb(30, 140, 70)))
	label(sign, { Enum.NormalId.Back }, "STATION", rgb(30, 140, 70))
	local board = decor(part(folder, Vector3.new(0.6, 6, 8), CFrame.new(center.X + 64, y0 + 9, center.Z + 64), rgb(30, 140, 70)))
	label(board, { Enum.NormalId.Left, Enum.NormalId.Right }, "Sans plomb 1,89 €", rgb(30, 140, 70))
	decor(part(folder, Vector3.new(0.6, 6, 0.6), CFrame.new(center.X + 64, y0 + 3, center.Z + 64), COLORS.metal, M.Metal))
end

local function stuntBlock(folder: Instance, bx: number, bz: number)
	local center = City.blockCenter(bx, bz)
	local inner = City.BLOCK - 2 * INNER
	local y0 = City.SIDEWALK + 0.2
	part(folder, Vector3.new(inner, 0.2, inner), CFrame.new(center.X, City.SIDEWALK + 0.1, center.Z), rgb(150, 150, 152), M.Concrete)
	-- Barrières basses, avec une entrée au milieu de chaque côté.
	local half = inner / 2
	for _, side in { -1, 1 } do
		for _, end_ in { -1, 1 } do
			local along = end_ * (half / 2 + 8)
			decor(part(folder, Vector3.new(half - 16, 1.6, 1), CFrame.new(center.X + along, y0 + 0.8, center.Z + side * half), rgb(220, 60, 50), M.Concrete))
			decor(part(folder, Vector3.new(1, 1.6, half - 16), CFrame.new(center.X + side * half, y0 + 0.8, center.Z + along), rgb(220, 60, 50), M.Concrete))
		end
	end
	local base = Vector3.new(center.X, y0, center.Z)
	-- Grand saut est-ouest : tremplin, trou, réception.
	ramp(folder, base + Vector3.new(-30, 0, -40), Vector3.new(1, 0, 0), 16, 9, 26)
	ramp(folder, base + Vector3.new(34, 0, -40), Vector3.new(-1, 0, 0), 16, 7, 24)
	-- Table : montée, plateau, descente.
	ramp(folder, base + Vector3.new(-48, 0, 30), Vector3.new(0, 0, -1), 14, 5, 12)
	decor(part(folder, Vector3.new(14, 5, 22), CFrame.new(base + Vector3.new(-48, 2.5, 13)), rgb(205, 120, 40), M.Wood))
	ramp(folder, base + Vector3.new(-48, 0, -4), Vector3.new(0, 0, 1), 14, 5, 12)
	-- Petits tremplins.
	ramp(folder, base + Vector3.new(0, 0, 20), Vector3.new(0, 0, -1), 12, 3, 9)
	ramp(folder, base + Vector3.new(20, 0, 50), Vector3.new(1, 0, 0), 12, 4, 11)
	ramp(folder, base + Vector3.new(48, 0, 18), Vector3.new(0, 0, 1), 12, 6, 16)
	-- Quarter : rampe raide contre le bord nord.
	ramp(folder, base + Vector3.new(0, 0, -64), Vector3.new(0, 0, -1), 34, 8, 12, rgb(80, 130, 200))
	local sign = decor(part(folder, Vector3.new(30, 4, 0.6), CFrame.new(center.X, y0 + 9, center.Z + half + 3), rgb(220, 60, 50)))
	label(sign, { Enum.NormalId.Front, Enum.NormalId.Back }, "ZONE DE CASCADES", rgb(220, 60, 50))
	for _, x in { -13, 13 } do
		decor(part(folder, Vector3.new(0.8, 7, 0.8), CFrame.new(center.X + x, y0 + 3.5, center.Z + half + 3), COLORS.metal, M.Metal))
	end
end

local function buildBlocks(root: Instance): ProximityPrompt?
	local blocks = Instance.new("Folder")
	blocks.Name = "Quartiers"
	blocks.Parent = root
	local prompt
	for bx = 0, City.N - 1 do
		for bz = 0, City.N - 1 do
			local folder = Instance.new("Folder")
			local kind = City.district(bx, bz)
			folder.Name = `{City.DISTRICT_NAMES[kind]} {bx}-{bz}`
			local center = City.blockCenter(bx, bz)
			part(folder, Vector3.new(City.BLOCK, City.SIDEWALK, City.BLOCK), CFrame.new(center.X, City.SIDEWALK / 2, center.Z), COLORS.sidewalk, MAT.pavement)
			if kind == "residential" then
				residentialBlock(folder, bx, bz)
			elseif kind == "commercial" then
				commercialBlock(folder, bx, bz, false)
			elseif kind == "seafront" then
				commercialBlock(folder, bx, bz, true)
			elseif kind == "towers" then
				towersBlock(folder, bx, bz)
			elseif kind == "industrial" then
				industrialBlock(folder, bx, bz)
			elseif kind == "park" then
				parkBlock(folder, bx, bz)
			elseif kind == "plaza" then
				plazaBlock(folder, bx, bz)
			elseif kind == "garage" then
				prompt = garageBlock(folder, bx, bz)
			elseif kind == "station" then
				stationBlock(folder, bx, bz)
			elseif kind == "stunts" then
				stuntBlock(folder, bx, bz)
			end
			folder.Parent = blocks
		end
	end
	return prompt
end

-- Construit toute la ville. Renvoie les pièces qui s'allument la nuit et l'invite du vendeur.
function CityBuilder.build()
	local existing = Workspace:FindFirstChild("Ville")
	if existing then
		existing:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Ville"
	local started = os.clock()
	buildGround(root)
	buildStreets(root)
	local prompt = buildBlocks(root)
	buildParkedCars(root)
	root.Parent = Workspace -- parent à la fin : une seule réplication, plus rapide
	print(`Ville de {City.NAME} construite : {stats.parts} pièces en {string.format("%.2f", os.clock() - started)} s`)
	return { nightLights = nightLights, garagePrompt = prompt }
end

return CityBuilder
