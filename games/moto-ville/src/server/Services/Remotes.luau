-- ServerScriptService/Server/Services/Remotes (ModuleScript)
-- Crée ReplicatedStorage.Remotes au démarrage du serveur. Les clients les attendent avec WaitForChild.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:FindFirstChild("Remotes")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
end

local function event(name: string): RemoteEvent
	local remote = folder:FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	return remote :: RemoteEvent
end

local Remotes = {}

-- Client vers serveur : des intentions, toujours branchées derrière RemoteGuard et revérifiées.
Remotes.RequestBike = event("RequestBike") -- () faire venir sa moto et monter dessus
Remotes.RequestBuyBike = event("RequestBuyBike") -- (bikeId) acheter une moto
Remotes.RequestEquipBike = event("RequestEquipBike") -- (bikeId) choisir une moto achetée
Remotes.RequestColor = event("RequestColor") -- (colorId) changer la couleur
Remotes.RequestMission = event("RequestMission") -- ("delivery") ou ("race", raceId)
Remotes.CancelMission = event("CancelMission") -- () arrêter la mission en cours
Remotes.ClaimDaily = event("ClaimDaily") -- () récupérer le cadeau du jour

-- Serveur vers client : uniquement de l'affichage.
Remotes.PurchaseGranted = event("PurchaseGranted") -- (productId) achat Robux accordé ET sauvegardé
Remotes.Notify = event("Notify") -- (texte, genre) message à l'écran
Remotes.Earned = event("Earned") -- (montant, raison) petit « +120 € » près du compteur
Remotes.OpenGarage = event("OpenGarage") -- () le joueur a parlé au vendeur de la concession

function Remotes.notify(player: Player, text: string, kind: string?)
	Remotes.Notify:FireClient(player, text, kind or "info")
end

return Remotes
