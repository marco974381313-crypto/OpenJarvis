-- ServerScriptService/Server/Services/Economy (ModuleScript)
-- Chaque pièce entre ou sort par ces fonctions, côté serveur uniquement (skill roblox-simulator-economy).
local AnalyticsService = game:GetService("AnalyticsService")

local PlayerData = require(script.Parent.PlayerData)
local PlayerState = require(script.Parent.PlayerState)

local Economy = {}

local function valid(amount: number): boolean
	return typeof(amount) == "number" and amount == amount and amount >= 0 and amount < math.huge
end

local function log(player: Player, flow: Enum.AnalyticsEconomyFlowType, amount: number, balance: number, transactionType: string?, sku: string?)
	if transactionType and amount > 0 then
		pcall(AnalyticsService.LogEconomyEvent, AnalyticsService, player, flow, "Coins", amount, balance, transactionType, sku)
	end
end

-- transactionType : nil pour les gains très fréquents (chaque coup de pioche), qu'on ne journalise pas un par un.
function Economy.grant(player: Player, amount: number, transactionType: string?): boolean
	local data = PlayerData.get(player)
	if not data or not valid(amount) then
		return false
	end
	data.coins += amount
	PlayerState.coins(player, data)
	log(player, Enum.AnalyticsEconomyFlowType.Source, amount, data.coins, transactionType)
	return true
end

function Economy.trySpend(player: Player, amount: number, transactionType: string, sku: string?): boolean
	local data = PlayerData.get(player)
	if not data or not valid(amount) or data.coins < amount then
		return false
	end
	data.coins -= amount
	PlayerState.coins(player, data)
	log(player, Enum.AnalyticsEconomyFlowType.Sink, amount, data.coins, transactionType, sku)
	return true
end

-- Rebirth : toutes les pièces repartent à zéro.
function Economy.spendAll(player: Player, transactionType: string): number
	local data = PlayerData.get(player)
	if not data then
		return 0
	end
	local amount = data.coins
	data.coins = 0
	PlayerState.coins(player, data)
	log(player, Enum.AnalyticsEconomyFlowType.Sink, amount, 0, transactionType, "Rebirth")
	return amount
end

return Economy
