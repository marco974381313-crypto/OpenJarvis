-- ServerScriptService/Server/Services/Shop (ModuleScript)
-- Achat et équipement des pioches, et rebirth. Le client n'envoie que l'identifiant de la pioche :
-- le prix, le solde et ce que le joueur possède sont lus côté serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))
local Economy = require(script.Parent.Economy)
local Pickaxes = require(script.Parent.Pickaxes)
local PlayerData = require(script.Parent.PlayerData)
local PlayerState = require(script.Parent.PlayerState)
local RemoteGuard = require(script.Parent.RemoteGuard)
local Remotes = require(script.Parent.Remotes)

local Shop = {}

local function buyPickaxe(player: Player, pickaxeId: unknown)
	if type(pickaxeId) ~= "string" then
		RemoteGuard.reject(player, "achat : type invalide")
		return
	end
	local pickaxe = Rules.pickaxe(pickaxeId)
	if not pickaxe then
		RemoteGuard.reject(player, "achat : pioche inconnue")
		return
	end
	local data = PlayerData.get(player)
	if not data or data.owned[pickaxe.id] then
		return
	end
	if not Economy.trySpend(player, pickaxe.price, Enum.AnalyticsEconomyTransactionType.Shop.Name, pickaxe.id) then
		local missing = math.ceil(pickaxe.price - data.coins)
		Remotes.notify(player, `Il te manque {Format.abbreviate(missing)} pièces.`, "warning")
		return
	end
	data.owned[pickaxe.id] = true
	data.equipped = pickaxe.id
	PlayerState.progress(player, data)
	Pickaxes.equip(player)
	PlayerData.saveSoon(player) -- un crash du serveur ne fera pas perdre la nouvelle pioche
	Remotes.notify(player, `{pickaxe.name} achetée et équipée !`, "success")
end

local function equipPickaxe(player: Player, pickaxeId: unknown)
	if type(pickaxeId) ~= "string" then
		RemoteGuard.reject(player, "équiper : type invalide")
		return
	end
	local pickaxe = Rules.pickaxe(pickaxeId)
	local data = PlayerData.get(player)
	if not pickaxe or not data then
		return
	end
	if not data.owned[pickaxe.id] then
		RemoteGuard.reject(player, "équiper : pioche non possédée")
		return
	end
	if data.equipped == pickaxe.id then
		return
	end
	data.equipped = pickaxe.id
	PlayerState.progress(player, data)
	Pickaxes.equip(player)
end

local function rebirth(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local cost = Rules.rebirthCost(data.rebirths)
	if data.coins < cost then
		Remotes.notify(player, `Il te faut {Format.abbreviate(cost)} pièces pour un rebirth.`, "warning")
		return
	end
	Economy.spendAll(player, Enum.AnalyticsEconomyTransactionType.Gameplay.Name)
	data.rebirths += 1
	local first = Rules.firstPickaxe()
	data.owned = { [first.id] = true }
	data.equipped = first.id
	PlayerState.progress(player, data)
	Pickaxes.equip(player)
	PlayerData.saveSoon(player)
	local multiplier = Format.multiplier(Rules.multiplier(data.rebirths))
	Remotes.notify(player, `Rebirth n°{data.rebirths} ! Tes gains sont multipliés par {multiplier}.`, "success")
end

function Shop.start()
	RemoteGuard.connect(Remotes.RequestPurchase, 2, 4, buyPickaxe)
	RemoteGuard.connect(Remotes.RequestEquip, 2, 4, equipPickaxe)
	RemoteGuard.connect(Remotes.RequestRebirth, 0.5, 2, rebirth)
end

return Shop
