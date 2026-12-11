-- ServerScriptService/Server/Services/Passes (ModuleScript)
-- Passes achetés en Robux : Argent ×2 et VIP. Ce sont des produits développeur achetés une fois ;
-- Purchases appelle Passes.grant, et le pass est gardé pour toujours dans les données du joueur.
-- Effets : Economy double les gains de jeu (Argent ×2) ; Garage ouvre les peintures VIP ; le client
-- recharge le turbo 2 fois plus vite (VIP) ; ce module pose le badge VIP au-dessus de la tête.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))
local PlayerData = require(script.Parent.PlayerData)
local PlayerState = require(script.Parent.PlayerState)
local Remotes = require(script.Parent.Remotes)

local BADGE_NAME = "BadgeVIP"

local Passes = {}

local function addBadge(character: Model)
	local head = character:WaitForChild("Head", 10)
	if not head or head:FindFirstChild(BADGE_NAME) then
		return
	end
	local badge = Instance.new("BillboardGui")
	badge.Name = BADGE_NAME
	badge.Size = UDim2.fromScale(3, 1)
	badge.StudsOffset = Vector3.new(0, 2.4, 0)
	badge.MaxDistance = 120
	badge.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = "VIP"
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 205, 70)
	label.TextStrokeTransparency = 0
	label.Parent = badge
	badge.Parent = head
end

local function owns(player: Player, key: string): boolean
	local data = PlayerData.get(player)
	return data ~= nil and data.passes[key] == true
end

-- Effets visibles du pass, à chaque apparition du personnage.
function Passes.apply(player: Player)
	if owns(player, "VIP") and player.Character then
		task.spawn(addBadge, player.Character)
	end
end

-- Appelé par Purchases quand le reçu du produit arrive. Renvoie false si les données ne sont pas prêtes,
-- pour que Roblox renvoie le reçu plus tard. Déjà possédé : rien de plus, mais le reçu est confirmé.
function Passes.grant(player: Player, key: string): boolean
	local data = PlayerData.get(player)
	local pass = Rules.pass(key)
	if not data or not pass then
		return false
	end
	if data.passes[key] ~= true then
		data.passes[key] = true
		PlayerState.passes(player, data)
		Passes.apply(player)
		Remotes.notify(player, `Pass {pass.name} activé, pour toujours !`, "success")
	end
	return true
end

function Passes.start()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			Passes.apply(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return Passes
