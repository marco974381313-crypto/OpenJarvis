-- ReplicatedStorage/Shared/Rules (ModuleScript)
-- Les règles du jeu calculées à partir de GameConfig. Le serveur s'en sert pour décider,
-- le client seulement pour afficher les mêmes chiffres.
local Config = require(script.Parent.GameConfig)

local Rules = {}

local pickaxesById = {}
local tiers = {}
for index, pickaxe in Config.pickaxes do
	pickaxesById[pickaxe.id] = pickaxe
	tiers[pickaxe.id] = index
	local previous = Config.pickaxes[index - 1]
	assert(
		previous == nil or (pickaxe.minRebirths or 0) >= (previous.minRebirths or 0),
		`GameConfig : les minRebirths des pioches doivent aller en croissant ({pickaxe.id})`
	)
end

local rocksById = {}
for _, rock in Config.rocks do
	rocksById[rock.id] = rock
end

local productsById = {}
for _, product in Config.products do
	productsById[product.id] = product
end

local upgradesById = {}
for _, upgrade in Config.upgrades or {} do
	assert(upgrade.growth > 1, `GameConfig : la croissance de prix de {upgrade.id} doit être supérieure à 1`)
	upgradesById[upgrade.id] = upgrade
end

-- Lire une table avec une clé nil ou d'un type inattendu renvoie simplement nil.
function Rules.pickaxe(id: any)
	return pickaxesById[id]
end

function Rules.firstPickaxe()
	return Config.pickaxes[1]
end

function Rules.rock(id: any)
	return rocksById[id]
end

function Rules.product(id: any)
	return productsById[id]
end

function Rules.upgrade(id: any)
	return upgradesById[id]
end

-- Multiplicateur de dégâts des améliorations : 1 + somme des (bonusPerLevel × niveau).
function Rules.damageMultiplier(levels: { [string]: number }?): number
	local total = 1
	for _, upgrade in Config.upgrades or {} do
		total += upgrade.bonusPerLevel * ((levels and levels[upgrade.id]) or 0)
	end
	return total
end

-- Prix de `count` niveaux (1 par défaut) achetés à partir du niveau `level`.
function Rules.upgradeCost(upgrade, level: number, count: number?): number
	local k = count or 1
	local first = upgrade.baseCost * upgrade.growth ^ level
	return first * (upgrade.growth ^ k - 1) / (upgrade.growth - 1)
end

-- « Acheter max » : nombre de niveaux abordables avec `coins`, et leur prix total.
function Rules.maxAffordable(upgrade, level: number, coins: number): (number, number)
	local r = upgrade.growth
	local first = upgrade.baseCost * r ^ level
	local room = if upgrade.maxLevel then math.max(upgrade.maxLevel - level, 0) else math.huge
	if coins < first or room <= 0 then
		return 0, 0
	end
	local k = math.min(math.floor(math.log(coins * (r - 1) / first + 1) / math.log(r)), room)
	-- Corrige les arrondis des flottants, dans les deux sens.
	while k > 0 and Rules.upgradeCost(upgrade, level, k) > coins do
		k -= 1
	end
	while k < room and Rules.upgradeCost(upgrade, level, k + 1) <= coins do
		k += 1
	end
	return k, if k > 0 then Rules.upgradeCost(upgrade, level, k) else 0
end

-- Nombre de rebirths qu'il faut pour acheter une pioche ou miner dans une zone (0 si rien).
function Rules.rebirthsNeeded(info): number
	return info.minRebirths or 0
end

function Rules.unlocked(info, rebirths: number?): boolean
	return (rebirths or 0) >= Rules.rebirthsNeeded(info)
end

-- La zone du rocher doit être débloquée par les rebirths, et la pioche doit être assez forte.
function Rules.canMine(pickaxeId: any, rockId: any, rebirths: number?): boolean
	local tier = tiers[pickaxeId]
	local rock = rocksById[rockId]
	if tier == nil or rock == nil or not Rules.unlocked(rock, rebirths) then
		return false
	end
	return tier >= (tiers[rock.minPickaxe] or math.huge)
end

-- Zones que le rebirth n°`rebirth` débloque, pour l'annoncer avant de le faire.
function Rules.zonesUnlockedAt(rebirth: number): { any }
	local zones = {}
	for _, rock in Config.rocks do
		if Rules.rebirthsNeeded(rock) == rebirth then
			table.insert(zones, rock)
		end
	end
	return zones
end

-- Multiplicateur de gains après `rebirths` rebirths : 1, 2.75, 7.56...
function Rules.multiplier(rebirths: number): number
	return Config.rebirth.multiplierGrowth ^ rebirths
end

-- Pièces nécessaires pour le prochain rebirth : 400K, 1.4M, 4.9M...
function Rules.rebirthCost(rebirths: number): number
	return Config.rebirth.baseCost * Config.rebirth.costGrowth ^ rebirths
end

function Rules.color(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

function Rules.material(name: string, fallback: Enum.Material): Enum.Material
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and value then value else fallback
end

return Rules
