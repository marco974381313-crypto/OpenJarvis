-- ServerScriptService/Server/Services/Economy (ModuleScript)
-- Chaque euro entre ou sort par ces fonctions, côté serveur uniquement.
local AnalyticsService = game:GetService("AnalyticsService")

local PlayerData = require(script.Parent.PlayerData)
local PlayerState = require(script.Parent.PlayerState)
local Remotes = require(script.Parent.Remotes)

local Economy = {}

local function valid(amount: number): boolean
	return typeof(amount) == "number" and amount == amount and amount >= 0 and amount < math.huge
end

-- Analytics ne doit jamais casser une transaction : tout, y compris la lecture des Enum, est dans le pcall.
-- Sinon une erreur après « data.money += amount » ferait échouer ProcessReceipt après le gain,
-- et Roblox renverrait le reçu : le joueur serait payé deux fois.
local function log(player: Player, flowName: string, amount: number, balance: number, transactionType: string, sku: string?)
	if amount <= 0 then
		return
	end
	pcall(function()
		local flow = (Enum.AnalyticsEconomyFlowType :: any)[flowName]
		AnalyticsService:LogEconomyEvent(player, flow, "Euros", amount, balance, transactionType, sku)
	end)
end

-- reason : texte court affiché à côté du gain (« Livraison », « Saut »...), ou nil pour ne rien afficher.
-- Le pass Argent ×2 double ce que l'on gagne en jouant (« Gameplay »), pas les euros achetés en Robux.
function Economy.grant(player: Player, amount: number, transactionType: string, reason: string?): boolean
	local data = PlayerData.get(player)
	if not data or not valid(amount) then
		return false
	end
	amount = math.floor(amount)
	if transactionType == "Gameplay" and data.passes.DoubleMoney == true then
		amount *= 2
		reason = if reason then `{reason} ×2` else nil
	end
	data.money += amount
	PlayerState.money(player, data)
	log(player, "Source", amount, data.money, transactionType, reason)
	if reason and amount > 0 then
		pcall(Remotes.Earned.FireClient, Remotes.Earned, player, amount, reason)
	end
	return true
end

function Economy.trySpend(player: Player, amount: number, transactionType: string, sku: string?): boolean
	local data = PlayerData.get(player)
	if not data or not valid(amount) or data.money < amount then
		return false
	end
	data.money -= amount
	PlayerState.money(player, data)
	log(player, "Sink", amount, data.money, transactionType, sku)
	return true
end

return Economy
