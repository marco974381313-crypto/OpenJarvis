-- ReplicatedStorage/Shared/CarModel (ModuleScript)
-- Modèle de voiture en blocs : le serveur s'en sert pour les voitures garées, chaque client pour sa
-- circulation. Le modèle est construit à l'origine, roues au sol (Y = 0), avant vers -Z.
local CarModel = {}

CarModel.COLORS = {
	Color3.fromRGB(200, 40, 45),
	Color3.fromRGB(235, 235, 240),
	Color3.fromRGB(35, 35, 40),
	Color3.fromRGB(40, 80, 170),
	Color3.fromRGB(150, 155, 165),
	Color3.fromRGB(60, 120, 70),
	Color3.fromRGB(240, 200, 40),
	Color3.fromRGB(110, 70, 50),
}

local GLASS = Color3.fromRGB(35, 45, 60)
local TIRE = Color3.fromRGB(25, 25, 28)

local function add(model: Model, name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material?)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = CFrame.new(position)
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = model
	return part
end

local function wheels(model: Model, halfWidth: number, halfBase: number)
	for _, x in { -halfWidth, halfWidth } do
		for _, z in { -halfBase, halfBase } do
			local wheel = add(model, "Roue", Vector3.new(1, 2.2, 2.2), Vector3.new(x, 1.1, z), TIRE)
			wheel.Shape = Enum.PartType.Cylinder -- l'axe d'un cylindre est X : la roue est de côté
		end
	end
end

local function lights(model: Model, y: number, front: number, back: number)
	for _, x in { -1.9, 1.9 } do
		add(model, "Phare", Vector3.new(1.2, 0.6, 0.2), Vector3.new(x, y, front), Color3.fromRGB(255, 248, 215), Enum.Material.Neon)
		add(model, "Feu", Vector3.new(1.2, 0.5, 0.2), Vector3.new(x, y, back), Color3.fromRGB(220, 30, 30), Enum.Material.Neon)
	end
end

-- kind : "car" (voiture) ou "van" (camionnette). Les pièces sont ancrées ; seule la carrosserie
-- (PrimaryPart) bloque les motos.
function CarModel.build(color: Color3, kind: string?): Model
	local model = Instance.new("Model")
	model.Name = if kind == "van" then "Camionnette" else "Voiture"
	local body
	if kind == "van" then
		body = add(model, "Carrosserie", Vector3.new(6.4, 5, 13), Vector3.new(0, 3.4, 0), color, Enum.Material.Metal)
		add(model, "PareBrise", Vector3.new(5.6, 2, 0.3), Vector3.new(0, 4.6, -6.55), GLASS, Enum.Material.Glass)
		add(model, "Vitre", Vector3.new(6.5, 1.6, 3), Vector3.new(0, 4.6, -4.5), GLASS, Enum.Material.Glass)
		lights(model, 2.2, -6.55, 6.55)
		wheels(model, 2.9, 4.2)
	else
		body = add(model, "Carrosserie", Vector3.new(6, 2.2, 12), Vector3.new(0, 2, 0), color, Enum.Material.Metal)
		add(model, "Habitacle", Vector3.new(5.4, 2, 6), Vector3.new(0, 4.1, 0.8), GLASS, Enum.Material.Glass)
		add(model, "Toit", Vector3.new(5.5, 0.35, 5.2), Vector3.new(0, 5.25, 0.9), color, Enum.Material.Metal)
		lights(model, 2.4, -6.05, 6.05)
		wheels(model, 2.7, 3.9)
	end
	body.CanCollide = true
	body.CastShadow = true
	body.PivotOffset = CFrame.new(0, -body.Position.Y, 0) -- pivot au sol : PivotTo pose la voiture sur la route
	model.PrimaryPart = body
	return model
end

return CarModel
