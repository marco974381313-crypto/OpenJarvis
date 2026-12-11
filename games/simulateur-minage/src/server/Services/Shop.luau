-- ServerScriptService/Server/Services/Shop (ModuleScript)
-- Achat et équipement des pioches, améliorations et rebirth. Le client n'envoie que l'identifiant :
-- le prix, le solde, les rebirths et ce que le joueur possède sont lus côté serveur.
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
	if not Rules.unlocked(pickaxe, data.rebirths) then
		local needed = Format.rebirths(Rules.rebirthsNeeded(pickaxe))
		Remotes.notify(player, `Il te faut {needed} pour acheter cette pioche.`, "warning")
		return
	end
	if not Economy.trySpend(player, pickaxe.price, "Shop", pickaxe.id) then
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

-- mode "one" : un niveau ; mode "max" : tous les niveaux abordables (« Acheter max »).
local function buyUpgrade(player: Player, upgradeId: unknown, mode: unknown)
	if type(upgradeId) ~= "string" or (mode ~= "one" and mode ~= "max") then
		RemoteGuard.reject(player, "amélioration : arguments invalides")
		return
	end
	local upgrade = Rules.upgrade(upgradeId)
	if not upgrade then
		RemoteGuard.reject(player, "amélioration : inconnue")
		return
	end
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local level = data.upgrades[upgrade.id] or 0
	if upgrade.maxLevel and level >= upgrade.maxLevel then
		return
	end
	local count, cost = 1, Rules.upgradeCost(upgrade, level, 1)
	if mode == "max" then
		count, cost = Rules.maxAffordable(upgrade, level, data.coins)
	end
	if count <= 0 or not Economy.trySpend(player, cost, "Shop", upgrade.id) then
		local missing = math.ceil(Rules.upgradeCost(upgrade, level, 1) - data.coins)
		Remotes.notify(player, `Il te manque {Format.abbreviate(missing)} pièces.`, "warning")
		return
	end
	data.upgrades[upgrade.id] = level + count
	PlayerState.progress(player, data)
	PlayerData.saveSoon(player)
	if count > 1 then
		Remotes.notify(player, `{upgrade.name} : +{count} niveaux (niveau {level + count})`, "success")
	end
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
	Economy.spendAll(player, "Gameplay")
	data.rebirths += 1
	local first = Rules.firstPickaxe()
	data.owned = { [first.id] = true }
	data.equipped = first.id
	data.upgrades = {}
	PlayerState.progress(player, data)
	Pickaxes.equip(player)
	PlayerData.saveSoon(player)
	local multiplier = Format.multiplier(Rules.multiplier(data.rebirths))
	Remotes.notify(player, `Rebirth n°{data.rebirths} ! Tes gains sont multipliés par {multiplier}.`, "success")
	for _, zone in Rules.zonesUnlockedAt(data.rebirths) do
		Remotes.notify(player, `Nouvelle zone débloquée : {zone.name} !`, "success")
	end
end

function Shop.start()
	RemoteGuard.connect(Remotes.RequestPurchase, 2, 4, buyPickaxe)
	RemoteGuard.connect(Remotes.RequestEquip, 2, 4, equipPickaxe)
	RemoteGuard.connect(Remotes.RequestRebirth, 0.5, 2, rebirth)
	RemoteGuard.connect(Remotes.RequestUpgrade, 4, 6, buyUpgrade) -- clics rapides sur « +1 »
end

return Shop
