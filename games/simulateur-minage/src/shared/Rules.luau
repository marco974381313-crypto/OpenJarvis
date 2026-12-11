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
end

local rocksById = {}
for _, rock in Config.rocks do
	rocksById[rock.id] = rock
end

local productsById = {}
for _, product in Config.products do
	productsById[product.id] = product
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

function Rules.canMine(pickaxeId: any, rockId: any): boolean
	local tier = tiers[pickaxeId]
	local rock = rocksById[rockId]
	if tier == nil or rock == nil then
		return false
	end
	return tier >= (tiers[rock.minPickaxe] or math.huge)
end

-- Multiplicateur de gains après `rebirths` rebirths : 1, 2.75, 7.56...
function Rules.multiplier(rebirths: number): number
	return Config.rebirth.multiplierGrowth ^ rebirths
end

-- Pièces nécessaires pour le prochain rebirth : 150K, 450K, 1.35M...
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
