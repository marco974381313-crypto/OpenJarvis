-- ServerScriptService/Server/Services/PlayerState (ModuleScript)
-- Recopie les données du serveur là où le client peut les lire : attributs du Player
-- (Money, Bikes, Equipped, Color, Record_*, Medal_*, Pass_*) et leaderstats pour la liste des joueurs.
-- Le client ne fait qu'afficher ces valeurs ; il ne les renvoie jamais.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Format = require(Shared:WaitForChild("Format"))

local MONEY_STAT = "Argent"
local DELIVERIES_STAT = "Livraisons"

local PlayerState = {}

local function stat(player: Player, name: string): ValueBase?
	local leaderstats = player:FindFirstChild("leaderstats")
	return leaderstats and leaderstats:FindFirstChild(name) :: ValueBase?
end

function PlayerState.init(player: Player, data)
	if not player:FindFirstChild("leaderstats") then
		local leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		-- StringValue : la liste des joueurs affiche « 125.4K € » au lieu d'un nombre à 6 chiffres.
		local money = Instance.new("StringValue")
		money.Name = MONEY_STAT
		money.Parent = leaderstats
		local deliveries = Instance.new("IntValue")
		deliveries.Name = DELIVERIES_STAT
		deliveries.Parent = leaderstats
		leaderstats.Parent = player
	end
	PlayerState.money(player, data)
	PlayerState.garage(player, data)
	PlayerState.records(player, data)
	PlayerState.deliveries(player, data)
	PlayerState.passes(player, data)
end

-- Pass_DoubleMoney, Pass_VIP : posés par le serveur, donc fiables (Economy lit Pass_DoubleMoney).
function PlayerState.passes(player: Player, data)
	for _, pass in Config.passes do
		player:SetAttribute(`Pass_{pass.key}`, data.passes[pass.key] == true)
	end
end

function PlayerState.money(player: Player, data)
	player:SetAttribute("Money", data.money)
	local value = stat(player, MONEY_STAT)
	if value and value:IsA("StringValue") then
		value.Value = Format.money(data.money)
	end
end

function PlayerState.garage(player: Player, data)
	local owned = {}
	for _, bike in Config.bikes do
		if data.bikes[bike.id] then
			table.insert(owned, bike.id)
		end
	end
	player:SetAttribute("Bikes", table.concat(owned, ",")) -- un attribut ne peut pas contenir de table
	player:SetAttribute("Equipped", data.equipped)
	player:SetAttribute("Color", data.color)
end

function PlayerState.records(player: Player, data)
	for _, race in Config.races do
		player:SetAttribute(`Record_{race.id}`, data.records[race.id] or 0)
		player:SetAttribute(`Medal_{race.id}`, data.medals[race.id] or "")
	end
end

function PlayerState.deliveries(player: Player, data)
	local value = stat(player, DELIVERIES_STAT)
	if value and value:IsA("IntValue") then
		value.Value = data.deliveries
	end
end

return PlayerState
