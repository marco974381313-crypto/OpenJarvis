-- StarterPlayer/StarterPlayerScripts/Client/Objective (LocalScript)
-- Repère 3D de la mission en cours : une colonne de lumière visible de loin au point à atteindre,
-- avec la distance au-dessus. Pendant une course, le point suivant est montré en plus petit.
-- Tout est local : le serveur publie seulement la cible (attributs MissionTarget / MissionNext).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local Format = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Format"))

local COLORS = {
	delivery = Color3.fromRGB(255, 190, 40),
	race = Color3.fromRGB(60, 200, 255),
}

local function beacon(name: string, height: number, width: number): (BasePart, BasePart)
	local column = Instance.new("Part")
	column.Name = name
	column.Anchored = true
	column.CanCollide = false
	column.CanQuery = false
	column.CanTouch = false
	column.CastShadow = false
	column.Material = Enum.Material.Neon
	column.Shape = Enum.PartType.Cylinder
	column.Size = Vector3.new(height, width, width)
	column.Transparency = 0.55
	local ring = Instance.new("Part")
	ring.Name = name .. "Sol"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.3, width * 4, width * 4)
	ring.Transparency = 0.5
	return column, ring
end

local mainColumn, mainRing = beacon("Objectif", 160, 3)
local nextColumn, nextRing = beacon("ObjectifSuivant", 60, 1.6)

local billboard = Instance.new("BillboardGui")
billboard.Name = "Distance"
billboard.AlwaysOnTop = true
billboard.Size = UDim2.fromOffset(150, 40)
billboard.StudsOffsetWorldSpace = Vector3.new(0, 14, 0)
billboard.LightInfluence = 0
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 1)
label.BackgroundTransparency = 1
label.Font = Enum.Font.FredokaOne
label.TextScaled = true
label.TextColor3 = Color3.new(1, 1, 1)
label.TextStrokeTransparency = 0.2
label.Parent = billboard

local anchor = Instance.new("Attachment")
anchor.Name = "ObjectifRepere"
billboard.Adornee = anchor
billboard.Parent = player:WaitForChild("PlayerGui")

local function place(column: BasePart, ring: BasePart, position: Vector3?, color: Color3)
	if not position then
		column.Parent = nil
		ring.Parent = nil
		return
	end
	column.Color = color
	ring.Color = color
	-- Cylindre debout : son axe X devient vertical.
	column.CFrame = CFrame.new(position + Vector3.new(0, column.Size.X / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	column.Parent = Workspace
	ring.Parent = Workspace
end

local function refresh()
	local kind = player:GetAttribute("MissionKind")
	local target = player:GetAttribute("MissionTarget")
	local color = COLORS[kind] or COLORS.delivery
	if (kind == "delivery" or kind == "race") and typeof(target) == "Vector3" then
		place(mainColumn, mainRing, target, color)
		anchor.Parent = Workspace.Terrain
		anchor.WorldPosition = target
		billboard.Enabled = true
	else
		place(mainColumn, mainRing, nil, color)
		billboard.Enabled = false
	end
	local nextPoint = player:GetAttribute("MissionNext")
	place(nextColumn, nextRing, if typeof(nextPoint) == "Vector3" then nextPoint else nil, color)
end

for _, name in { "MissionKind", "MissionTarget", "MissionNext" } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
refresh()

RunService.Heartbeat:Connect(function()
	if not billboard.Enabled then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		label.Text = Format.distance((root.Position - anchor.WorldPosition).Magnitude)
	end
end)
