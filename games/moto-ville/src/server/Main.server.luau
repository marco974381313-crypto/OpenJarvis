-- ServerScriptService/Server/Main (Script)
-- Point d'entrée du serveur : construit la ville, branche les services, puis prépare chaque joueur
-- une fois ses données chargées.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Rules = require(Shared:WaitForChild("Rules"))

local Services = script.Parent:WaitForChild("Services")
local _Remotes = require(Services.Remotes) -- crée ReplicatedStorage.Remotes avant l'arrivée des clients
local Bikes = require(Services.Bikes)
local CityBuilder = require(Services.CityBuilder)
local Daily = require(Services.Daily)
local DayNight = require(Services.DayNight)
local Garage = require(Services.Garage)
local Jobs = require(Services.Jobs)
local Passes = require(Services.Passes)
local PlayerData = require(Services.PlayerData)
local PlayerState = require(Services.PlayerState)
local Purchases = require(Services.Purchases)
local Stunts = require(Services.Stunts)

-- Maj sert au turbo : on retire le verrouillage de la souris qui utilise la même touche.
StarterPlayer.EnableMouseLockOption = false

local function validNumber(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

-- Remet d'aplomb des données abîmées ou issues d'une ancienne version du jeu.
local function sanitize(data)
	if not validNumber(data.money) then
		data.money = 0
	end
	data.money = math.floor(data.money)
	if type(data.bikes) ~= "table" then
		data.bikes = {}
	end
	for id in data.bikes do
		if not Rules.bike(id) then
			data.bikes[id] = nil -- moto retirée du jeu
		end
	end
	data.bikes[Rules.firstBike().id] = true
	if not Rules.bike(data.equipped) or not data.bikes[data.equipped] then
		data.equipped = Rules.firstBike().id
	end
	if type(data.passes) ~= "table" then
		data.passes = {}
	end
	for key, owned in data.passes do
		if owned ~= true then
			data.passes[key] = nil
		end
	end
	local color = Rules.color(data.color)
	if not color or (color.vip and data.passes.VIP ~= true) then
		data.color = Rules.firstColor().id
	end
	if type(data.records) ~= "table" then
		data.records = {}
	end
	for id, time in data.records do
		if not Rules.race(id) or not validNumber(time) then
			data.records[id] = nil
		end
	end
	if type(data.medals) ~= "table" then
		data.medals = {}
	end
	for id, medal in data.medals do
		if not Rules.race(id) or type(medal) ~= "string" then
			data.medals[id] = nil
		end
	end
	if not validNumber(data.deliveries) then
		data.deliveries = 0
	end
	data.deliveries = math.floor(data.deliveries)
	if type(data.purchaseIds) ~= "table" then
		data.purchaseIds = {}
	end
	if type(data.daily) ~= "table" then
		data.daily = {}
	end
	if type(data.daily.last) ~= "number" or data.daily.last ~= data.daily.last then
		data.daily.last = -1
	end
	if not validNumber(data.daily.streak) then
		data.daily.streak = 0
	end
	data.daily.last = math.floor(data.daily.last)
	data.daily.streak = math.floor(data.daily.streak)
end

local function onLoaded(player: Player, data)
	sanitize(data)
	PlayerState.init(player, data)
	Daily.refresh(player, data)
	Passes.apply(player)
	-- Le client affiche un bandeau quand rien n'est sauvegardé (Studio sans accès aux API).
	player:SetAttribute("DataNotSaved", PlayerData.isMemoryOnly(player))
end

-- Une erreur dans la ville ne doit pas empêcher les sauvegardes et les achats de démarrer.
local city = { nightLights = {}, garagePrompt = nil }
local cityOk, cityResult = pcall(CityBuilder.build)
if cityOk then
	city = cityResult
else
	warn(`Construction de {Config.cityName} échouée : {cityResult}`)
	-- Sol de secours, pour que les joueurs ne tombent pas dans le vide.
	local floor = Instance.new("SpawnLocation")
	floor.Anchored = true
	floor.Size = Vector3.new(400, 1, 400)
	floor.Position = Vector3.new(0, -0.5, 0)
	floor.Neutral = true
	floor.Duration = 0
	floor.Parent = workspace
end

DayNight.start(city.nightLights)
Bikes.start()
Garage.start(city.garagePrompt)
Jobs.start()
Stunts.start()
Daily.start()
Passes.start()
Purchases.start()

PlayerData.onLoaded(onLoaded)
PlayerData.start()
