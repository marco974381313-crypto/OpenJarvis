-- StarterPlayer/StarterPlayerScripts/Client/Traffic (LocalScript)
-- Circulation et feux tricolores, calculés par chaque client (rien ne passe par le réseau).
-- Les voitures roulent à droite sur le plan de Shared/City, tournent au hasard aux carrefours,
-- s'arrêtent au feu rouge et derrière ce qui les précède (voitures et joueurs). Elles apparaissent
-- autour du joueur et sont recyclées quand il s'éloigne. Les feux suivent l'heure du serveur :
-- tous les joueurs voient les mêmes couleurs au même moment.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CarModel = require(Shared:WaitForChild("CarModel"))
local City = require(Shared:WaitForChild("City"))

local CAR_COUNT = 18
local SPAWN_MIN, SPAWN_MAX = 140, 420
local DESPAWN = 560
local TURN_SPEED = 16
local HALF = City.ROAD / 2
local LANE = City.LANE
local LOOK_AHEAD = 30
local WAIT_BEFORE_SQUEEZE = 6 -- bloquée par une autre voiture depuis 6 s : elle passe quand même

local DIRS = { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }

type Car = {
	model: Model,
	kind: string, -- "straight" (entre deux carrefours) ou "turn" (dans un carrefour)
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	length: number,
	dist: number,
	i: number, -- carrefour vers lequel on roule (ou dans lequel on tourne)
	j: number,
	dir: Vector3,
	speed: number,
	cruise: number,
	position: Vector3,
	forward: Vector3,
	waited: number,
	squeeze: number,
}

local random = Random.new()
local folder = Instance.new("Folder")
folder.Name = "Circulation"
folder.Parent = Workspace

local function rightOf(dir: Vector3): Vector3
	return Vector3.new(-dir.Z, 0, dir.X)
end

local function inside(i: number, j: number): boolean
	return i >= 0 and i <= City.N and j >= 0 and j <= City.N
end

local function entryPoint(i: number, j: number, dir: Vector3): Vector3
	return City.intersection(i, j) - dir * HALF + rightOf(dir) * LANE
end

local function exitPoint(i: number, j: number, dir: Vector3): Vector3
	return City.intersection(i, j) + dir * HALF + rightOf(dir) * LANE
end

local function bezier(car: Car, t: number): (Vector3, Vector3)
	local u = 1 - t
	local position = car.p0 * (u * u) + car.p1 * (2 * u * t) + car.p2 * (t * t)
	local tangent = (car.p1 - car.p0) * (2 * u) + (car.p2 - car.p1) * (2 * t)
	return position, tangent
end

local function measure(car: Car)
	local length, previous = 0, car.p0
	for k = 1, 8 do
		local position = bezier(car, k / 8)
		length += (position - previous).Magnitude
		previous = position
	end
	car.length = math.max(length, 0.1)
end

-- Tronçon droit du carrefour (i, j) au suivant, dans la direction dir.
local function setStraight(car: Car, i: number, j: number, dir: Vector3)
	car.kind = "straight"
	car.dir = dir
	car.i, car.j = i + dir.X, j + dir.Z
	car.p0 = exitPoint(i, j, dir)
	car.p2 = entryPoint(car.i, car.j, dir)
	car.p1 = (car.p0 + car.p2) / 2
	measure(car)
	car.dist = 0
end

-- Choix au carrefour : tout droit, à gauche ou à droite, demi-tour seulement en cul-de-sac.
local function setTurn(car: Car)
	local options = {}
	for _, d in DIRS do
		if d ~= -car.dir and inside(car.i + d.X, car.j + d.Z) then
			table.insert(options, d)
		end
	end
	local nextDir = if #options > 0 then options[random:NextInteger(1, #options)] else -car.dir
	local center = City.intersection(car.i, car.j)
	car.kind = "turn"
	car.p0 = entryPoint(car.i, car.j, car.dir)
	car.p2 = exitPoint(car.i, car.j, nextDir)
	if nextDir == car.dir then
		car.p1 = (car.p0 + car.p2) / 2
	elseif nextDir == -car.dir then
		car.p1 = center + car.dir * HALF
	else
		car.p1 = center + rightOf(car.dir) * LANE + rightOf(nextDir) * LANE
	end
	car.dir = nextDir
	measure(car)
	car.dist = 0
end

local function newCar(): Car
	local model = CarModel.build(CarModel.COLORS[random:NextInteger(1, #CarModel.COLORS)], if random:NextNumber() < 0.2 then "van" else "car")
	model.Parent = folder
	return {
		model = model,
		kind = "straight",
		p0 = Vector3.zero,
		p1 = Vector3.zero,
		p2 = Vector3.zero,
		length = 1,
		dist = 0,
		i = 0,
		j = 0,
		dir = DIRS[1],
		speed = 0,
		cruise = random:NextNumber(26, 38),
		position = Vector3.new(0, -500, 0),
		forward = DIRS[1],
		waited = 0,
		squeeze = 0,
	}
end

-- Place la voiture sur une rue à bonne distance du joueur (assez loin pour ne pas la voir apparaître).
local function respawn(car: Car, around: Vector3): boolean
	for _ = 1, 40 do
		local i, j = random:NextInteger(0, City.N), random:NextInteger(0, City.N)
		local p = City.intersection(i, j)
		local distance = Vector3.new(p.X - around.X, 0, p.Z - around.Z).Magnitude
		if distance >= SPAWN_MIN and distance <= SPAWN_MAX then
			local options = {}
			for _, d in DIRS do
				if inside(i + d.X, j + d.Z) then
					table.insert(options, d)
				end
			end
			setStraight(car, i, j, options[random:NextInteger(1, #options)])
			car.dist = random:NextNumber(0, car.length * 0.7)
			car.speed = car.cruise
			car.waited = 0
			car.position = bezier(car, car.dist / car.length)
			return true
		end
	end
	return false
end

local function axisOf(dir: Vector3): string
	return if dir.X ~= 0 then "x" else "z"
end

-- Distance au premier obstacle devant la voiture, dans sa voie.
local function obstacleAhead(car: Car, cars: { Car }, riders: { Vector3 }): (number, boolean)
	local nearest, isRider = math.huge, false
	local function check(position: Vector3, rider: boolean)
		local rel = position - car.position
		local along = rel:Dot(car.forward)
		if along <= 0 or along > LOOK_AHEAD then
			return
		end
		local lateral = (rel - car.forward * along)
		if Vector3.new(lateral.X, 0, lateral.Z).Magnitude < 4.5 and along < nearest then
			nearest, isRider = along, rider
		end
	end
	for _, other in cars do
		if other ~= car then
			check(other.position, false)
		end
	end
	for _, position in riders do
		check(position, true)
	end
	return nearest, isRider
end

local function updateCar(car: Car, dt: number, now: number, cars: { Car }, riders: { Vector3 })
	local target = if car.kind == "turn" then TURN_SPEED else car.cruise
	if car.kind == "straight" then
		local remaining = car.length - car.dist
		if remaining < 22 then
			target = math.min(target, TURN_SPEED + remaining) -- ralentit avant le carrefour
		end
		if remaining < 34 and City.controlled(car.i, car.j) then
			local light = City.lightState(car.i, car.j, axisOf(car.dir), now)
			if light == "red" or (light == "yellow" and remaining > 14) then
				target = math.max(0, (remaining - 10) * 2) -- s'arrête à la ligne d'arrêt
			end
		end
	end
	local ahead, isRider = obstacleAhead(car, cars, riders)
	if ahead < LOOK_AHEAD then
		if isRider or car.squeeze <= 0 then
			target = math.min(target, math.max(0, (ahead - 9) * 2))
		end
		if not isRider and car.speed < 1 then
			car.waited += dt
			if car.waited > WAIT_BEFORE_SQUEEZE then
				car.squeeze = 2
				car.waited = 0
			end
		end
	else
		car.waited = 0
	end
	car.squeeze = math.max(0, car.squeeze - dt)

	car.speed += math.clamp(target - car.speed, -45 * dt, 14 * dt)
	car.dist += car.speed * dt
	while car.dist >= car.length do
		local extra = car.dist - car.length
		if car.kind == "straight" then
			setTurn(car)
		else
			setStraight(car, car.i, car.j, car.dir)
		end
		car.dist = extra
	end
	local position, tangent = bezier(car, car.dist / car.length)
	if tangent.Magnitude > 0.01 then
		car.forward = Vector3.new(tangent.X, 0, tangent.Z).Unit
	end
	car.position = position
	car.model:PivotTo(CFrame.lookAt(position, position + car.forward))
end

local cars: { Car } = {}
for _ = 1, CAR_COUNT do
	table.insert(cars, newCar())
end

local function focus(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position else nil
end

RunService.Heartbeat:Connect(function(dt)
	local around = focus()
	if not around then
		return
	end
	local riders = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			table.insert(riders, root.Position)
		end
	end
	local now = Workspace:GetServerTimeNow()
	for _, car in cars do
		local away = Vector3.new(car.position.X - around.X, 0, car.position.Z - around.Z).Magnitude
		if away > DESPAWN then
			if not respawn(car, around) then
				continue
			end
		end
		updateCar(car, math.min(dt, 0.1), now, cars, riders)
	end
end)

-- Feux tricolores -----------------------------------------------------------------------------------

local LIGHT_ON = {
	Rouge = Color3.fromRGB(255, 45, 45),
	Orange = Color3.fromRGB(255, 170, 30),
	Vert = Color3.fromRGB(60, 235, 90),
}
local LIGHT_OFF = Color3.fromRGB(40, 40, 40)
local STATE_LAMP = { red = "Rouge", yellow = "Orange", green = "Vert" }
local shown: { [Instance]: string } = {}

local function updateLights(lights: Instance)
	local now = Workspace:GetServerTimeNow()
	for _, model in lights:GetChildren() do
		local i, j, axis = model:GetAttribute("I"), model:GetAttribute("J"), model:GetAttribute("Axis")
		if type(i) ~= "number" or type(j) ~= "number" or type(axis) ~= "string" then
			continue
		end
		local lampName = STATE_LAMP[City.lightState(i, j, axis, now)]
		if shown[model] == lampName then
			continue
		end
		shown[model] = lampName
		for name, color in LIGHT_ON do
			local lamp = model:FindFirstChild(name) :: BasePart?
			if lamp then
				local on = name == lampName
				lamp.Color = if on then color else LIGHT_OFF
				lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
end

task.spawn(function()
	local city = Workspace:WaitForChild("Ville", 60)
	local lights = city and city:WaitForChild("Feux", 60)
	if not lights then
		return
	end
	lights.DescendantAdded:Connect(function()
		table.clear(shown) -- feu arrivé par le streaming : on le recolore au prochain passage
	end)
	while true do
		updateLights(lights)
		task.wait(0.25)
	end
end)
