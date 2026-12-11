-- ServerScriptService/Server/Services/Purchases (ModuleScript)
-- Produits développeur (Robux). Un seul ProcessReceipt par serveur : il est défini ici et nulle part ailleurs.
-- Le handler est idempotent (un reçu n'est jamais accordé deux fois) et ne confirme qu'après une sauvegarde réussie.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))
local Economy = require(script.Parent.Economy)
local Passes = require(script.Parent.Passes)
local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)

local PURCHASE_HISTORY_SIZE = 100
local DATA_WAIT_SECONDS = 15

local Purchases = {}

-- Ce que donne chaque produit. Les ID viennent de GameConfig.products.
local PRODUCTS: { [number]: (Player) -> boolean } = {}
for _, product in Config.products do
	if product.id <= 0 then
		continue -- produit pas encore créé dans le Creator Hub
	end
	PRODUCTS[product.id] = function(player: Player): boolean
		return Economy.grant(player, product.money, "IAP", "Achat")
	end
end
-- Passes (Argent ×2, VIP) : produits achetés une fois, gardés pour toujours.
for _, pass in Config.passes do
	if pass.id <= 0 then
		continue
	end
	PRODUCTS[pass.id] = function(player: Player): boolean
		return Passes.grant(player, pass.key)
	end
end

-- Garde seulement les reçus les plus récents : un reçu non confirmé en fait forcément partie.
local function trimPurchaseIds(data)
	local entries = {}
	for id, time in data.purchaseIds do
		table.insert(entries, { id = id, time = time })
	end
	if #entries <= PURCHASE_HISTORY_SIZE then
		return
	end
	table.sort(entries, function(a, b)
		return a.time > b.time
	end)
	for i = PURCHASE_HISTORY_SIZE + 1, #entries do
		data.purchaseIds[entries[i].id] = nil
	end
end

-- Roblox appelle souvent ProcessReceipt dès l'arrivée du joueur, avant la fin du chargement de ses données.
local function waitForData(player: Player, timeout: number)
	local deadline = os.clock() + timeout
	local data = PlayerData.get(player)
	while not data and player.Parent and os.clock() < deadline do
		task.wait(0.5)
		data = PlayerData.get(player)
	end
	return data
end

local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local data = player and waitForData(player, DATA_WAIT_SECONDS)
	if not player or not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- réessayé plus tard, par exemple à sa prochaine connexion
	end

	if not data.purchaseIds[receipt.PurchaseId] then
		local grant = PRODUCTS[receipt.ProductId]
		if not grant then
			warn(`Produit inconnu : {receipt.ProductId}. Ajoute-le dans GameConfig.products.`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if not grant(player) then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		data.purchaseIds[receipt.PurchaseId] = os.time()
		trimPurchaseIds(data)
	end

	-- Sauvegarder avant de confirmer. Si la sauvegarde échoue, Roblox renvoie le reçu plus tard,
	-- et purchaseIds empêche un second gain.
	if PlayerData.save(player) then
		Remotes.PurchaseGranted:FireClient(player, receipt.ProductId)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function Purchases.start()
	MarketplaceService.ProcessReceipt = processReceipt
end

return Purchases
