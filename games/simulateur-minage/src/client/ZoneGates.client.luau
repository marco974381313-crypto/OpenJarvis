-- StarterPlayer/StarterPlayerScripts/Client/ZoneGates (LocalScript)
-- Ouvre, pour ce joueur seulement, les barrières des zones qu'il a débloquées avec ses rebirths.
-- Côté serveur, les barrières restent solides pour tout le monde. Ce script les rend traversables et
-- invisibles chez ce joueur : son personnage est simulé par son propre client, donc il passe, et les
-- autres joueurs restent bloqués chez eux. Un tricheur pourrait ouvrir les barrières chez lui, mais le
-- serveur refuse quand même le minage dans une zone verrouillée (Mining vérifie les rebirths).
-- Marche aussi avec StreamingEnabled : les barrières qui arrivent sont suivies par leur tag.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local player = Players.LocalPlayer

local GATE_TAG = "ZoneGate"

local function update(gate: Instance)
	if not gate:IsA("BasePart") then
		return
	end
	local needed = gate:GetAttribute("MinRebirths")
	local rebirths = player:GetAttribute("Rebirths")
	-- Tant que les données ne sont pas chargées, Rebirths vaut nil : la barrière reste fermée.
	local open = type(needed) == "number" and type(rebirths) == "number" and rebirths >= needed
	gate.CanCollide = not open
	gate.CanQuery = not open
	gate.LocalTransparencyModifier = if open then 1 else 0 -- ne touche pas à Transparency, réglée par le serveur
end

local function updateAll()
	for _, gate in CollectionService:GetTagged(GATE_TAG) do
		update(gate)
	end
end

CollectionService:GetInstanceAddedSignal(GATE_TAG):Connect(update)
player:GetAttributeChangedSignal("Rebirths"):Connect(updateAll)
updateAll()
