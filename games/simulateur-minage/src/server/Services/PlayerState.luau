-- ServerScriptService/Server/Services/PlayerState (ModuleScript)
-- Recopie les données du serveur là où le client peut les lire : attributs du Player
-- (Coins, Rebirths, Equipped, Owned) et leaderstats pour la liste des joueurs.
-- Le client ne fait qu'afficher ces valeurs ; il ne les renvoie jamais.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Format = require(Shared:WaitForChild("Format"))

local COINS_STAT = "Pièces"
local REBIRTHS_STAT = "Rebirths"

local PlayerState = {}

local function stat(player: Player, name: string): ValueBase?
	local leaderstats = player:FindFirstChild("leaderstats")
	return leaderstats and leaderstats:FindFirstChild(name) :: ValueBase?
end

function PlayerState.init(player: Player, data)
	if not player:FindFirstChild("leaderstats") then
		local leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		-- StringValue : la liste des joueurs affiche « 1.25M » au lieu d'un nombre à 7 chiffres.
		local coins = Instance.new("StringValue")
		coins.Name = COINS_STAT
		coins.Parent = leaderstats
		local rebirths = Instance.new("IntValue")
		rebirths.Name = REBIRTHS_STAT
		rebirths.Parent = leaderstats
		leaderstats.Parent = player
	end
	PlayerState.coins(player, data)
	PlayerState.progress(player, data)
end

function PlayerState.coins(player: Player, data)
	player:SetAttribute("Coins", data.coins)
	local value = stat(player, COINS_STAT)
	if value and value:IsA("StringValue") then
		value.Value = Format.abbreviate(data.coins)
	end
end

function PlayerState.progress(player: Player, data)
	local owned = {}
	for _, pickaxe in Config.pickaxes do
		if data.owned[pickaxe.id] then
			table.insert(owned, pickaxe.id)
		end
	end
	player:SetAttribute("Rebirths", data.rebirths)
	player:SetAttribute("Equipped", data.equipped)
	player:SetAttribute("Owned", table.concat(owned, ",")) -- un attribut ne peut pas contenir de table
	for _, upgrade in Config.upgrades or {} do
		player:SetAttribute(`Upgrade_{upgrade.id}`, data.upgrades[upgrade.id] or 0)
	end
	local value = stat(player, REBIRTHS_STAT)
	if value and value:IsA("IntValue") then
		value.Value = data.rebirths
	end
end

return PlayerState
