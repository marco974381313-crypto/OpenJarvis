-- ReplicatedStorage/Shared/City (ModuleScript)
-- Plan de la ville, le même pour le serveur (qui la construit) et pour les clients (circulation, carte,
-- nom de la rue). Tout est calculé à partir de GameConfig : rien d'aléatoire ici.
--
-- Repères : X vers l'est, Z vers le sud (la mer est au sud), le sol des rues est à Y = 0.
-- Les rues sont numérotées de 0 à N : la rue i (nord-sud) est à X = road(i), la rue j (est-ouest)
-- à Z = road(j). Le pâté (bx, bz) est entre les rues bx et bx + 1, et bz et bz + 1.
local Config = require(script.Parent:WaitForChild("GameConfig"))

local C = Config.city

local City = {}

City.NAME = Config.cityName
City.N = C.blocks
City.BLOCK = C.block
City.ROAD = C.road
City.PITCH = C.block + C.road
City.HALF = (C.blocks * City.PITCH + C.road) / 2
City.LANE = C.lane -- décalage d'une voie par rapport au milieu de la rue
City.PARKING = C.parking -- décalage des voitures garées
City.BELT = C.belt -- campagne autour de la ville (nord, est, ouest)
City.BEACH = C.beach -- plage au sud
City.SIDEWALK = 0.5 -- hauteur des trottoirs

City.MIN_X = -(City.HALF + City.BELT)
City.MAX_X = City.HALF + City.BELT
City.MIN_Z = -(City.HALF + City.BELT)
City.MAX_Z = City.HALF + City.BEACH -- bord de l'eau

function City.road(i: number): number
	return -City.HALF + City.ROAD / 2 + i * City.PITCH
end

function City.intersection(i: number, j: number): Vector3
	return Vector3.new(City.road(i), 0, City.road(j))
end

-- minX, minZ, maxX, maxZ du pâté de maisons (trottoir compris).
function City.blockBounds(bx: number, bz: number): (number, number, number, number)
	local half = City.ROAD / 2
	return City.road(bx) + half, City.road(bz) + half, City.road(bx + 1) - half, City.road(bz + 1) - half
end

function City.blockCenter(bx: number, bz: number): Vector3
	local minX, minZ, maxX, maxZ = City.blockBounds(bx, bz)
	return Vector3.new((minX + maxX) / 2, 0, (minZ + maxZ) / 2)
end

-- Quartiers ----------------------------------------------------------------------------------

local function key(bx: number, bz: number): number
	return bx * 100 + bz
end

local specials: { [number]: string } = {}
local S = Config.specials
specials[key(S.plaza[1], S.plaza[2])] = "plaza"
specials[key(S.garage[1], S.garage[2])] = "garage"
specials[key(S.stunts[1], S.stunts[2])] = "stunts"
specials[key(S.station[1], S.station[2])] = "station"
for _, p in S.parks do
	specials[key(p[1], p[2])] = "park"
end

local shopsByBlock = {}
for _, shop in Config.shops do
	shopsByBlock[key(shop.block[1], shop.block[2])] = shop
end

City.DISTRICT_NAMES = {
	plaza = "Grand-Place",
	garage = "Moto Shop",
	stunts = "Zone de cascades",
	station = "Station-service",
	park = "Parc",
	towers = "Centre-ville",
	commercial = "Quartier commerçant",
	seafront = "Front de mer",
	industrial = "Zone industrielle",
	residential = "Quartier résidentiel",
}

-- Le genre de chaque pâté : tours au centre, commerces autour, maisons à l'extérieur,
-- usines à l'est et hôtels face à la mer.
function City.district(bx: number, bz: number): string
	local special = specials[key(bx, bz)]
	if special then
		return special
	end
	if shopsByBlock[key(bx, bz)] then
		return "commercial"
	end
	local middle = (City.N - 1) / 2
	local d = math.max(math.abs(bx - middle), math.abs(bz - middle))
	if d <= 1.5 then
		return "towers"
	end
	if bz == City.N - 1 then
		return "seafront"
	end
	if d <= 2.5 then
		return "commercial"
	end
	if bx == City.N - 1 and bz <= 4 then
		return "industrial"
	end
	return "residential"
end

-- Distance du pâté au centre : 0,5 pour les 4 du milieu, 3,5 pour ceux du bord.
function City.ring(bx: number, bz: number): number
	local middle = (City.N - 1) / 2
	return math.max(math.abs(bx - middle), math.abs(bz - middle))
end

function City.shopAt(bx: number, bz: number)
	return shopsByBlock[key(bx, bz)]
end

-- Noms de rues ---------------------------------------------------------------------------------

function City.streetX(j: number): string -- rue est-ouest numéro j
	return Config.streetsX[j + 1] or "Rue"
end

function City.streetZ(i: number): string -- rue nord-sud numéro i
	return Config.streetsZ[i + 1] or "Rue"
end

-- « Rue Victor Hugo » -> « rue Victor Hugo » pour écrire une adresse.
local function lowerFirst(text: string): string
	return string.lower(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- Numéro de maison : impair d'un côté de la rue, pair de l'autre, croissant le long de la rue.
local function houseNumber(along: number, odd: boolean): number
	return math.floor((along + City.HALF) / 24) * 2 + (if odd then 1 else 2)
end

-- Nom du lieu où se trouve une position : la rue, le carrefour ou le quartier.
function City.locate(pos: Vector3): string
	if pos.Z > City.HALF + 4 then
		return "Plage"
	end
	if math.abs(pos.X) > City.HALF + 4 or pos.Z < -City.HALF - 4 then
		return "Campagne"
	end
	local first = City.road(0)
	local fx = (pos.X - first) / City.PITCH
	local fz = (pos.Z - first) / City.PITCH
	local i = math.clamp(math.floor(fx + 0.5), 0, City.N)
	local j = math.clamp(math.floor(fz + 0.5), 0, City.N)
	local margin = City.ROAD / 2 + 1
	local onX = math.abs(pos.Z - City.road(j)) <= margin -- dans une rue est-ouest
	local onZ = math.abs(pos.X - City.road(i)) <= margin -- dans une rue nord-sud
	if onX and onZ then
		return `{City.streetX(j)} · {City.streetZ(i)}`
	elseif onX then
		return City.streetX(j)
	elseif onZ then
		return City.streetZ(i)
	end
	local bx = math.clamp(math.floor(fx), 0, City.N - 1)
	local bz = math.clamp(math.floor(fz), 0, City.N - 1)
	local shop = City.shopAt(bx, bz)
	if shop then
		return shop.name
	end
	return City.DISTRICT_NAMES[City.district(bx, bz)] or City.NAME
end

-- Adresses de livraison : le milieu de chaque côté des pâtés habités, au bord du trottoir.
local ADDRESS_DISTRICTS = {
	residential = true,
	commercial = true,
	towers = true,
	seafront = true,
	industrial = true,
	station = true,
}
local addressCache: { { position: Vector3, label: string } }? = nil

function City.addresses(): { { position: Vector3, label: string } }
	if addressCache then
		return addressCache
	end
	local list = {}
	local function add(position: Vector3, street: string, along: number, odd: boolean)
		table.insert(list, { position = position, label = `{houseNumber(along, odd)} {lowerFirst(street)}` })
	end
	for bx = 0, City.N - 1 do
		for bz = 0, City.N - 1 do
			if ADDRESS_DISTRICTS[City.district(bx, bz)] then
				local minX, minZ, maxX, maxZ = City.blockBounds(bx, bz)
				local center = City.blockCenter(bx, bz)
				add(Vector3.new(center.X, 0, minZ), City.streetX(bz), center.X, false) -- côté nord
				add(Vector3.new(center.X, 0, maxZ), City.streetX(bz + 1), center.X, true) -- côté sud
				add(Vector3.new(minX, 0, center.Z), City.streetZ(bx), center.Z, false) -- côté ouest
				add(Vector3.new(maxX, 0, center.Z), City.streetZ(bx + 1), center.Z, true) -- côté est
			end
		end
	end
	addressCache = list
	return list
end

-- Commerces où l'on récupère les commandes : la boutique est au milieu du côté sud du pâté.
function City.shops()
	local list = {}
	for _, shop in Config.shops do
		local bx, bz = shop.block[1], shop.block[2]
		local _, _, _, maxZ = City.blockBounds(bx, bz)
		local center = City.blockCenter(bx, bz)
		table.insert(list, {
			id = shop.id,
			name = shop.name,
			rgb = shop.rgb,
			bx = bx,
			bz = bz,
			pickup = Vector3.new(center.X, 0, maxZ),
		})
	end
	return list
end

-- Entrée de la concession (pâté « garage ») : face à la Grand-Place, à l'est.
function City.garageEntrance(): Vector3
	local bx, bz = S.garage[1], S.garage[2]
	local _, _, maxX = City.blockBounds(bx, bz)
	return Vector3.new(maxX - 10, City.SIDEWALK, City.blockCenter(bx, bz).Z)
end

function City.spawnPosition(): Vector3
	local center = City.blockCenter(S.plaza[1], S.plaza[2])
	return Vector3.new(center.X, City.SIDEWALK, center.Z + 46)
end

-- Feux tricolores ---------------------------------------------------------------------------

City.LIGHT_CYCLE = 30 -- secondes : 12 s de vert et 3 s d'orange pour chaque axe

function City.controlled(i: number, j: number): boolean
	return i >= 3 and i <= 5 and j >= 3 and j <= 5
end

-- axis « x » : véhicules qui roulent vers l'est ou l'ouest ; « z » : vers le nord ou le sud.
-- t vient de workspace:GetServerTimeNow(), pour que tous les clients voient les mêmes feux.
function City.lightState(i: number, j: number, axis: string, t: number): string
	local phase = (t + ((i + j) % 2) * 7) % City.LIGHT_CYCLE
	if axis == "x" then
		if phase < 12 then
			return "green"
		elseif phase < 15 then
			return "yellow"
		end
		return "red"
	end
	if phase >= 15 and phase < 27 then
		return "green"
	elseif phase >= 27 then
		return "yellow"
	end
	return "red"
end

return City
