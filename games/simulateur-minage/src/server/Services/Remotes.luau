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
Remotes.RequestPurchase = event("RequestPurchase") -- (pickaxeId) acheter une pioche
Remotes.RequestEquip = event("RequestEquip") -- (pickaxeId) équiper une pioche possédée
Remotes.RequestRebirth = event("RequestRebirth") -- () faire un rebirth
Remotes.RequestUpgrade = event("RequestUpgrade") -- (upgradeId, "one" | "max") acheter des niveaux

-- Serveur vers client : uniquement de l'affichage.
Remotes.PurchaseGranted = event("PurchaseGranted") -- (productId) achat Robux accordé ET sauvegardé
Remotes.Notify = event("Notify") -- (texte, genre) message à l'écran
Remotes.Mined = event("Mined") -- (rocher, gain) petit « +12 » à côté du compteur

function Remotes.notify(player: Player, text: string, kind: string?)
	Remotes.Notify:FireClient(player, text, kind or "info")
end

return Remotes
