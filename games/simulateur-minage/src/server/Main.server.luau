-- ServerScriptService/Server/Main (Script)
-- Point d'entrée du serveur : construit la mine, branche les services, puis prépare chaque joueur
-- une fois ses données chargées.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))

local Services = script.Parent:WaitForChild("Services")
local _Remotes = require(Services.Remotes) -- crée ReplicatedStorage.Remotes avant l'arrivée des clients
local Map = require(Services.Map)
local Mining = require(Services.Mining)
local Pickaxes = require(Services.Pickaxes)
local PlayerData = require(Services.PlayerData)
local PlayerState = require(Services.PlayerState)
local Purchases = require(Services.Purchases)
local Shop = require(Services.Shop)

-- Remet d'aplomb des données abîmées ou issues d'une ancienne version du jeu.
local function sanitize(data)
	if type(data.coins) ~= "number" or data.coins ~= data.coins or data.coins < 0 or data.coins == math.huge then
		data.coins = 0
	end
	if type(data.rebirths) ~= "number" or data.rebirths ~= data.rebirths or data.rebirths < 0 then
		data.rebirths = 0
	end
	data.rebirths = math.floor(data.rebirths)
	if type(data.owned) ~= "table" then
		data.owned = {}
	end
	for id in data.owned do
		local pickaxe = Rules.pickaxe(id)
		if not pickaxe or not Rules.unlocked(pickaxe, data.rebirths) then
			data.owned[id] = nil -- pioche retirée du jeu, ou impossible avec ce nombre de rebirths
		end
	end
	data.owned[Rules.firstPickaxe().id] = true
	if type(data.equipped) ~= "string" or not data.owned[data.equipped] then
		data.equipped = Rules.firstPickaxe().id
	end
	if type(data.upgrades) ~= "table" then
		data.upgrades = {}
	end
	for id, level in data.upgrades do
		local upgrade = Rules.upgrade(id)
		if not upgrade or type(level) ~= "number" or level ~= level or level < 0 then
			data.upgrades[id] = nil -- amélioration retirée du jeu, ou valeur abîmée
		else
			data.upgrades[id] = if upgrade.maxLevel then math.min(math.floor(level), upgrade.maxLevel) else math.floor(level)
		end
	end
	if type(data.purchaseIds) ~= "table" then
		data.purchaseIds = {}
	end
end

local function onLoaded(player: Player, data)
	sanitize(data)
	PlayerState.init(player, data)
	-- Le client affiche un bandeau quand rien n'est sauvegardé (Studio sans accès aux API).
	player:SetAttribute("DataNotSaved", PlayerData.isMemoryOnly(player))
	Pickaxes.equip(player)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		-- L'outil disparaît à chaque mort : on redonne la pioche équipée à la réapparition.
		task.defer(function()
			if player.Character == character and PlayerData.get(player) then
				Pickaxes.equip(player)
			end
		end)
	end)
end

-- Une erreur dans la carte ne doit pas empêcher les sauvegardes et les achats de démarrer.
local mapOk, mapErr = pcall(Map.build)
if not mapOk then
	warn(`Construction de la mine échouée : {mapErr}`)
end
Mining.start()
Shop.start()
Purchases.start()

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

PlayerData.onLoaded(onLoaded)
PlayerData.start()
