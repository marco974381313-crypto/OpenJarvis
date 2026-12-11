-- ServerScriptService/Server/Services/Pickaxes (ModuleScript)
-- Fabrique l'outil de la pioche équipée et le met dans les mains du personnage.
-- Les outils sont construits en code : il n'y a aucun modèle à importer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))
local Mining = require(script.Parent.Mining)
local PlayerData = require(script.Parent.PlayerData)

local HANDLE_COLOR = Color3.fromRGB(115, 80, 50)

local Pickaxes = {}

local function toolPart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	return part
end

local function buildTool(pickaxe): Tool
	local tool = Instance.new("Tool")
	tool.Name = pickaxe.name
	tool.ToolTip = `Puissance {pickaxe.power}`
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	-- Le manche dépasse d'un stud sous la main, le fer est en haut.
	tool.Grip = CFrame.new(0, -1, 0)
	tool:SetAttribute("PickaxeId", pickaxe.id)

	local handle = toolPart("Handle", Vector3.new(0.35, 3, 0.35), HANDLE_COLOR, Enum.Material.Wood)
	local head = toolPart(
		"Head",
		Vector3.new(0.45, 0.5, 2.6),
		Rules.color(pickaxe.color),
		Rules.material(pickaxe.material, Enum.Material.SmoothPlastic)
	)
	-- Un Weld avec C0 explicite : la position du fer ne dépend pas du moment où l'outil entre dans le Workspace.
	local weld = Instance.new("Weld")
	weld.Part0 = handle
	weld.Part1 = head
	weld.C0 = CFrame.new(0, 1.35, 0)
	weld.Parent = handle
	head.Parent = tool
	handle.Parent = tool
	return tool
end

local function removePickaxes(player: Player)
	local containers = {}
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		table.insert(containers, backpack)
	end
	if player.Character then
		table.insert(containers, player.Character)
	end
	for _, container in containers do
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("PickaxeId") ~= nil then
				child:Destroy()
			end
		end
	end
end

-- Donne au joueur (vivant, données chargées) la pioche équipée, et retire les autres.
function Pickaxes.equip(player: Player)
	local data = PlayerData.get(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not data or not humanoid or humanoid.Health <= 0 then
		return
	end
	removePickaxes(player)
	local pickaxe = Rules.pickaxe(data.equipped) or Rules.firstPickaxe()
	local tool = buildTool(pickaxe)
	tool.Activated:Connect(function()
		Mining.swing(player, tool)
	end)
	tool.Parent = character -- mettre l'outil dans le personnage l'équipe directement
end

return Pickaxes
