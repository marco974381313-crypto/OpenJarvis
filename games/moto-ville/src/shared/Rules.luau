-- ReplicatedStorage/Shared/Rules (ModuleScript)
-- Règles du jeu lues par le serveur (qui décide) et par le client (qui affiche) :
-- motos, couleurs, passes, cadeau du jour, récompenses des livraisons, temps des médailles.
local Config = require(script.Parent:WaitForChild("GameConfig"))
local City = require(script.Parent:WaitForChild("City"))

local Rules = {}

local bikesById = {}
for index, bike in Config.bikes do
	bike.index = index
	bikesById[bike.id] = bike
end

local colorsById = {}
for _, color in Config.colors do
	colorsById[color.id] = color
end

local passesByKey = {}
for _, pass in Config.passes do
	passesByKey[pass.key] = pass
end

local racesById = {}
for _, race in Config.races do
	racesById[race.id] = race
end

function Rules.bike(id: any)
	return if type(id) == "string" then bikesById[id] else nil
end

function Rules.firstBike()
	return Config.bikes[1]
end

function Rules.color(id: any)
	return if type(id) == "string" then colorsById[id] else nil
end

function Rules.firstColor()
	return Config.colors[1]
end

function Rules.color3(id: any): Color3
	local color = Rules.color(id) or Rules.firstColor()
	return Color3.fromRGB(color.rgb[1], color.rgb[2], color.rgb[3])
end

-- Aspect complet d'une peinture : couleur, matière (Metal par défaut) et reflet.
function Rules.paint(id: any): (Color3, Enum.Material, number)
	local color = Rules.color(id) or Rules.firstColor()
	local material = Enum.Material.Metal
	if type(color.material) == "string" then
		local ok, found = pcall(function()
			return (Enum.Material :: any)[color.material]
		end)
		if ok and found then
			material = found
		end
	end
	return Rules.color3(color.id), material, if type(color.reflectance) == "number" then color.reflectance else 0
end

-- Passes : achetés une fois en Robux (produit développeur), gardés pour toujours.
function Rules.pass(key: any)
	return if type(key) == "string" then passesByKey[key] else nil
end

-- Cadeau du jour : jour 1 à 7 de la série, puis ça recommence.
function Rules.dailyIndex(streak: number): number
	return ((math.max(1, streak) - 1) % #Config.daily.rewards) + 1
end

function Rules.dailyReward(streak: number): number
	return Config.daily.rewards[Rules.dailyIndex(streak)]
end

function Rules.race(id: any)
	return if type(id) == "string" then racesById[id] else nil
end

-- Points de passage d'une course, au centre des carrefours.
function Rules.racePoints(race): { Vector3 }
	local points = {}
	for _, p in race.points do
		table.insert(points, City.intersection(p[1], p[2]))
	end
	return points
end

-- Longueur réelle (les points voisins sont sur la même rue) et nombre de virages.
function Rules.raceShape(race): (number, number)
	local points = Rules.racePoints(race)
	local length, turns = 0, 0
	for i = 2, #points do
		length += (points[i] - points[i - 1]).Magnitude
		if i < #points then
			local a = (points[i] - points[i - 1]).Unit
			local b = (points[i + 1] - points[i]).Unit
			if a:Dot(b) < 0.5 then
				turns += 1
			end
		end
	end
	return length, turns
end

-- Temps à battre pour chaque médaille, du meilleur au moins bon.
function Rules.medalTimes(race): { { id: string, time: number, share: number } }
	local length, turns = Rules.raceShape(race)
	local list = {}
	for _, medal in Config.medals do
		local time = math.floor(length / medal.speed + turns * medal.turn + 0.5)
		table.insert(list, { id = medal.id, time = time, share = medal.share })
	end
	return list
end

-- Médaille (ou nil) et gain pour un temps donné.
function Rules.raceResult(race, time: number): (string?, number)
	for _, medal in Rules.medalTimes(race) do
		if time <= medal.time then
			return medal.id, math.floor(race.reward * medal.share)
		end
	end
	return nil, math.floor(race.reward * Config.race.finishShare)
end

-- Temps sous lequel une course est impossible sans tricher.
function Rules.raceMinTime(race): number
	local length = Rules.raceShape(race)
	return length / Config.race.maxSpeed
end

-- Distance d'une livraison : en ville on roule dans les rues, donc en « distance de Manhattan ».
function Rules.routeDistance(a: Vector3, b: Vector3): number
	return math.abs(a.X - b.X) + math.abs(a.Z - b.Z)
end

function Rules.deliveryTime(distance: number): number
	local d = Config.delivery
	return math.floor(d.timeBase + distance / d.timeSpeed)
end

function Rules.deliveryReward(distance: number, onTime: boolean): number
	local d = Config.delivery
	local base = d.base + distance * d.perStud
	return math.floor(if onTime then base * (1 + d.onTimeBonus) else base)
end

-- Livraison faite plus vite que la moto la plus rapide en turbo : refusée.
function Rules.deliveryMinTime(distance: number): number
	return distance / Config.race.maxSpeed
end

return Rules
