-- ServerScriptService/Server/Services/Garage (ModuleScript)
-- Achat des motos, choix de la moto et de la couleur. Le client envoie une intention, le serveur vérifie
-- tout (la moto existe, le joueur a l'argent, il la possède) avant de toucher aux données.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))
local Bikes = require(script.Parent.Bikes)
local Economy = require(script.Parent.Economy)
local PlayerData = require(script.Parent.PlayerData)
local PlayerState = require(script.Parent.PlayerState)
local RemoteGuard = require(script.Parent.RemoteGuard)
local Remotes = require(script.Parent.Remotes)

local Garage = {}

local function buy(player: Player, bikeId: any)
	local data = PlayerData.get(player)
	local bike = Rules.bike(bikeId)
	if not data then
		return
	end
	if not bike then
		RemoteGuard.reject(player, "moto inconnue")
		return
	end
	if data.bikes[bike.id] then
		Remotes.notify(player, `Tu as déjà la {bike.name}.`)
		return
	end
	if not Economy.trySpend(player, bike.price, "Shop", bike.id) then
		Remotes.notify(player, `Il te manque {Format.money(bike.price - data.money)} pour la {bike.name}.`, "warning")
		return
	end
	data.bikes[bike.id] = true
	data.equipped = bike.id
	PlayerState.garage(player, data)
	PlayerData.saveSoon(player)
	Remotes.notify(player, `{bike.name} achetée ! Appuie sur « Moto » pour la sortir.`, "success")
	Bikes.refresh(player)
end

local function equip(player: Player, bikeId: any)
	local data = PlayerData.get(player)
	local bike = Rules.bike(bikeId)
	if not data then
		return
	end
	if not bike or not data.bikes[bike.id] then
		RemoteGuard.reject(player, "moto non possédée")
		return
	end
	if data.equipped == bike.id then
		return
	end
	data.equipped = bike.id
	PlayerState.garage(player, data)
	PlayerData.saveSoon(player)
	Bikes.refresh(player)
end

local function paint(player: Player, colorId: any)
	local data = PlayerData.get(player)
	local color = Rules.color(colorId)
	if not data then
		return
	end
	if not color then
		RemoteGuard.reject(player, "couleur inconnue")
		return
	end
	if color.vip and data.passes.VIP ~= true then
		Remotes.notify(player, `La peinture {color.id} est réservée aux VIP.`, "warning")
		return
	end
	data.color = color.id
	PlayerState.garage(player, data)
	PlayerData.saveSoon(player)
	Bikes.recolor(player)
end

function Garage.start(prompt: ProximityPrompt?)
	RemoteGuard.connect(Remotes.RequestBuyBike, 1, 3, buy)
	RemoteGuard.connect(Remotes.RequestEquipBike, 2, 4, equip)
	RemoteGuard.connect(Remotes.RequestColor, 3, 6, paint)
	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			Remotes.OpenGarage:FireClient(player)
		end)
	end
end

return Garage
