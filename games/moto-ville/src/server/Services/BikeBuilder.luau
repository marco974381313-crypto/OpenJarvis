-- ServerScriptService/Server/Services/BikeBuilder (ModuleScript)
-- Construit le modèle d'une moto en blocs. Repère : origine au sol entre les deux roues, avant vers -Z.
--
-- La physique tient dans quelques pièces invisibles : un châssis (« Chassis », PrimaryPart) qui touche
-- les murs, et deux boules (les roues) sans frottement qui roulent sur le sol et montent les trottoirs.
-- Le pilote (BikeController, côté client) pilote trois contraintes du châssis :
--   - Equilibre (AlignOrientation) garde la moto droite, penchée dans les virages ;
--   - Moteur (LinearVelocity, plan horizontal) donne la vitesse ; la gravité reste libre, d'où les sauts ;
--   - Portance (VectorForce) allège un peu la moto pour des sauts plus longs.
-- Tout le reste est décoratif : sans masse, sans collision, soudé au châssis.
local BikeBuilder = {}

local DARK = Color3.fromRGB(32, 32, 36)
local CHROME = Color3.fromRGB(200, 202, 208)
local TIRE = Color3.fromRGB(22, 22, 25)
local GLASS = Color3.fromRGB(120, 160, 190)
local WHITE = Color3.fromRGB(240, 240, 240)

-- r : rayon des roues ; wb : demi-empattement ; seat : hauteur de la selle.
local STYLES = {
	scooter = { r = 1.05, wb = 2.0, seat = 2.7 },
	city = { r = 1.3, wb = 2.3, seat = 3.1 },
	trail = { r = 1.45, wb = 2.4, seat = 3.5 },
	roadster = { r = 1.3, wb = 2.4, seat = 3.1 },
	sport = { r = 1.3, wb = 2.5, seat = 3.2 },
	superbike = { r = 1.3, wb = 2.6, seat = 3.25 },
}

local FRICTIONLESS = PhysicalProperties.new(0.7, 0, 0, 100, 100)

type Ctx = { model: Model, root: BasePart?, color: Color3, material: Enum.Material, reflectance: number, display: boolean }

local function add(ctx: Ctx, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, className: string?): BasePart
	local part = Instance.new(className or "Part") :: BasePart
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	part.Anchored = ctx.display
	part.Parent = ctx.model
	if ctx.root and not ctx.display then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = ctx.root
		weld.Part1 = part
		weld.Parent = part
	end
	return part
end

-- Pièce peinte de la couleur choisie par le joueur (repeinte par Bikes.recolor).
local function paint(ctx: Ctx, name: string, size: Vector3, cf: CFrame, className: string?): BasePart
	local part = add(ctx, name, size, cf, ctx.color, ctx.material, className)
	part.Reflectance = ctx.reflectance
	part:SetAttribute("Paint", true)
	return part
end

-- Barre droite entre deux points.
local function beam(ctx: Ctx, name: string, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?)
	local length = (b - a).Magnitude
	return add(ctx, name, Vector3.new(thickness, thickness, length), CFrame.lookAt((a + b) / 2, b), color, material)
end

local function wheel(ctx: Ctx, z: number, r: number, knobby: boolean)
	local tire = add(ctx, "Pneu", Vector3.new(0.9, r * 2, r * 2), CFrame.new(0, r, z), TIRE, if knobby then Enum.Material.Slate else Enum.Material.SmoothPlastic)
	tire.Shape = Enum.PartType.Cylinder -- axe X : la roue est de côté
	local rim = add(ctx, "Jante", Vector3.new(0.95, r * 1.2, r * 1.2), CFrame.new(0, r, z), CHROME, Enum.Material.Metal)
	rim.Shape = Enum.PartType.Cylinder
end

local function headlight(ctx: Ctx, position: Vector3, size: Vector3)
	local light = add(ctx, "Phare", size, CFrame.new(position), Color3.fromRGB(255, 250, 225), Enum.Material.Neon)
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Brightness = 3
	spot.Range = 45
	spot.Angle = 70
	spot.Shadows = false
	spot.Parent = light
end

local function taillight(ctx: Ctx, position: Vector3)
	add(ctx, "FeuArriere", Vector3.new(0.8, 0.3, 0.2), CFrame.new(position), Color3.fromRGB(220, 25, 25), Enum.Material.Neon)
end

-- Fourche, guidon et phare : communs à toutes les motos.
local function front(ctx: Ctx, s, headHeight: number)
	local axle = Vector3.new(0, s.r, -s.wb)
	local head = Vector3.new(0, headHeight, -s.wb + 0.9)
	for _, x in { -0.45, 0.45 } do
		beam(ctx, "Fourche", axle + Vector3.new(x, 0, 0), head + Vector3.new(x, 0, 0), 0.3, CHROME, Enum.Material.Metal)
	end
	add(ctx, "Guidon", Vector3.new(2.4, 0.22, 0.22), CFrame.new(head + Vector3.new(0, 0.25, 0.15)), DARK)
	for _, x in { -1.15, 1.15 } do
		add(ctx, "Poignee", Vector3.new(0.4, 0.32, 0.32), CFrame.new(head + Vector3.new(x, 0.25, 0.15)), TIRE)
	end
	return head
end

local BODIES = {}

function BODIES.scooter(ctx: Ctx, s)
	local head = front(ctx, s, s.seat + 1.0)
	paint(ctx, "Plancher", Vector3.new(1.3, 0.35, 2.2), CFrame.new(0, s.r + 0.15, -0.1))
	paint(ctx, "Tablier", Vector3.new(1.5, 2.2, 0.35), CFrame.new(0, s.r + 1.3, -s.wb + 0.75) * CFrame.Angles(math.rad(-12), 0, 0))
	paint(ctx, "Coque", Vector3.new(1.4, 1.1, 2.1), CFrame.new(0, s.seat - 0.75, 0.9))
	paint(ctx, "GardeBoue", Vector3.new(0.8, 0.2, 1.4), CFrame.new(0, s.r * 2 + 0.1, -s.wb))
	add(ctx, "Moteur", Vector3.new(0.9, 0.8, 1.4), CFrame.new(0.3, s.r + 0.1, s.wb - 0.6), DARK, Enum.Material.Metal)
	headlight(ctx, head + Vector3.new(0, -0.2, -0.45), Vector3.new(0.8, 0.6, 0.3))
	taillight(ctx, Vector3.new(0, s.seat - 0.4, 1.95))
end

local function engine(ctx: Ctx, s, chromed: boolean)
	add(ctx, "Moteur", Vector3.new(1.2, 1.2, 1.5), CFrame.new(0, s.r + 0.55, -0.2), if chromed then CHROME else DARK, Enum.Material.Metal)
	beam(ctx, "BrasOscillant", Vector3.new(0, s.r, s.wb), Vector3.new(0, s.r + 0.6, 0.4), 0.35, DARK, Enum.Material.Metal)
	beam(ctx, "Echappement", Vector3.new(0.6, s.r, -0.2), Vector3.new(0.6, s.r + 0.6, s.wb + 0.5), 0.4, CHROME, Enum.Material.Metal)
end

function BODIES.city(ctx: Ctx, s)
	local head = front(ctx, s, s.seat + 0.9)
	engine(ctx, s, false)
	paint(ctx, "Reservoir", Vector3.new(1.3, 0.8, 1.5), CFrame.new(0, s.seat + 0.2, -0.75))
	paint(ctx, "GardeBoueAvant", Vector3.new(0.7, 0.18, 1.6), CFrame.new(0, s.r * 2 + 0.15, -s.wb))
	paint(ctx, "Arriere", Vector3.new(1.0, 0.45, 1.5), CFrame.new(0, s.seat - 0.1, s.wb - 0.4))
	headlight(ctx, head + Vector3.new(0, -0.45, -0.4), Vector3.new(0.8, 0.8, 0.4))
	taillight(ctx, Vector3.new(0, s.seat - 0.1, s.wb + 0.4))
end

function BODIES.trail(ctx: Ctx, s)
	local head = front(ctx, s, s.seat + 1.0)
	engine(ctx, s, false)
	paint(ctx, "Reservoir", Vector3.new(1.3, 0.8, 1.4), CFrame.new(0, s.seat + 0.15, -0.8))
	paint(ctx, "GardeBoueHaut", Vector3.new(0.8, 0.2, 1.8), CFrame.new(0, head.Y - 0.6, -s.wb + 0.6))
	add(ctx, "Plaque", Vector3.new(1.2, 1.0, 0.15), CFrame.new(head + Vector3.new(0, -0.3, -0.3)), WHITE)
	paint(ctx, "Arriere", Vector3.new(0.9, 0.35, 2.0), CFrame.new(0, s.seat + 0.05, s.wb - 0.3) * CFrame.Angles(math.rad(8), 0, 0))
	add(ctx, "SabotMoteur", Vector3.new(1.0, 0.25, 1.8), CFrame.new(0, s.r - 0.1, -0.2), CHROME, Enum.Material.Metal)
	headlight(ctx, head + Vector3.new(0, -0.3, -0.45), Vector3.new(0.6, 0.6, 0.3))
	taillight(ctx, Vector3.new(0, s.seat + 0.1, s.wb + 0.7))
end

function BODIES.roadster(ctx: Ctx, s)
	local head = front(ctx, s, s.seat + 0.8)
	engine(ctx, s, true)
	beam(ctx, "Echappement2", Vector3.new(-0.6, s.r, -0.2), Vector3.new(-0.6, s.r + 0.6, s.wb + 0.5), 0.4, CHROME, Enum.Material.Metal)
	paint(ctx, "Reservoir", Vector3.new(1.5, 0.95, 1.8), CFrame.new(0, s.seat + 0.25, -0.8))
	paint(ctx, "GardeBoueAvant", Vector3.new(0.7, 0.18, 1.5), CFrame.new(0, s.r * 2 + 0.15, -s.wb))
	paint(ctx, "Arriere", Vector3.new(0.9, 0.4, 1.4), CFrame.new(0, s.seat, s.wb - 0.3) * CFrame.Angles(math.rad(10), 0, 0))
	local light = add(ctx, "Optique", Vector3.new(0.3, 1.0, 1.0), CFrame.new(head + Vector3.new(0, -0.45, -0.35)), DARK, Enum.Material.Metal)
	light.Shape = Enum.PartType.Cylinder
	headlight(ctx, head + Vector3.new(0, -0.45, -0.55), Vector3.new(0.75, 0.75, 0.2))
	taillight(ctx, Vector3.new(0, s.seat + 0.2, s.wb + 0.4))
end

local function fairing(ctx: Ctx, s, length: number)
	paint(ctx, "Carenage", Vector3.new(1.5, 1.3, 2.4), CFrame.new(0, s.r + 1.0, -0.6))
	paint(ctx, "Nez", Vector3.new(1.5, 1.3, length), CFrame.new(0, s.seat + 0.15, -s.wb + 0.4 + length / 2), "WedgePart")
	add(ctx, "BulleAvant", Vector3.new(1.1, 0.7, 0.15), CFrame.new(0, s.seat + 1.0, -s.wb + 1.25) * CFrame.Angles(math.rad(35), 0, 0), GLASS, Enum.Material.Glass).Transparency = 0.3
	paint(ctx, "Reservoir", Vector3.new(1.3, 0.7, 1.3), CFrame.new(0, s.seat + 0.15, -0.5))
	paint(ctx, "Queue", Vector3.new(1.0, 0.6, 1.8), CFrame.new(0, s.seat + 0.2, s.wb - 0.2), "WedgePart")
end

function BODIES.sport(ctx: Ctx, s)
	front(ctx, s, s.seat + 0.6)
	engine(ctx, s, false)
	fairing(ctx, s, 1.6)
	headlight(ctx, Vector3.new(0, s.seat + 0.05, -s.wb + 0.35), Vector3.new(1.0, 0.35, 0.2))
	taillight(ctx, Vector3.new(0, s.seat + 0.45, s.wb + 0.72))
end

function BODIES.superbike(ctx: Ctx, s)
	front(ctx, s, s.seat + 0.55)
	engine(ctx, s, false)
	fairing(ctx, s, 1.9)
	add(ctx, "Bande", Vector3.new(0.3, 0.05, 2.5), CFrame.new(0, s.r + 1.67, -0.6), WHITE)
	for _, x in { -0.85, 0.85 } do
		add(ctx, "Aileron", Vector3.new(0.5, 0.12, 0.6), CFrame.new(x, s.r + 1.3, -s.wb + 1.0), DARK, Enum.Material.Metal)
	end
	headlight(ctx, Vector3.new(0, s.seat + 0.05, -s.wb + 0.15), Vector3.new(1.1, 0.3, 0.2))
	taillight(ctx, Vector3.new(0, s.seat + 0.45, s.wb + 0.82))
end

-- Physique : châssis invisible, deux roues-boules et les trois contraintes du pilote.
local function physics(ctx: Ctx, s): BasePart
	local root = ctx.root :: BasePart
	for _, z in { -s.wb, s.wb } do
		local ball = add(ctx, if z < 0 then "RoueAvant" else "RoueArriere", Vector3.one * (s.r * 2), CFrame.new(0, s.r, z), TIRE)
		ball.Shape = Enum.PartType.Ball
		ball.Transparency = 1
		ball.CanCollide = true
		ball.CanQuery = true
		ball.Massless = false
		ball.CustomPhysicalProperties = FRICTIONLESS
	end

	local center = Instance.new("Attachment")
	center.Name = "Centre"
	center.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Name = "Equilibre"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = center
	align.RigidityEnabled = false
	align.MaxTorque = 400000
	align.Responsiveness = 30
	align.Parent = root

	local motor = Instance.new("LinearVelocity")
	motor.Name = "Moteur"
	motor.Attachment0 = center
	motor.RelativeTo = Enum.ActuatorRelativeTo.World
	motor.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	motor.PrimaryTangentAxis = Vector3.xAxis
	motor.SecondaryTangentAxis = Vector3.zAxis
	motor.PlaneVelocity = Vector2.zero
	motor.MaxForce = 40000
	motor.Parent = root

	local lift = Instance.new("VectorForce")
	lift.Name = "Portance"
	lift.Attachment0 = center
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.ApplyAtCenterOfMass = true
	lift.Force = Vector3.zero
	lift.Parent = root
	return root
end

-- bike : entrée de GameConfig.bikes. display = true : moto d'exposition, ancrée et sans physique.
-- material et reflectance : aspect de la peinture (Metal sans reflet par défaut, voir Rules.paint).
function BikeBuilder.build(bike, color: Color3, display: boolean?, material: Enum.Material?, reflectance: number?): Model
	local s = STYLES[bike.style] or STYLES.city
	local model = Instance.new("Model")
	model.Name = bike.id
	local ctx: Ctx = {
		model = model,
		root = nil,
		color = color,
		material = material or Enum.Material.Metal,
		reflectance = reflectance or 0,
		display = display == true,
	}

	local chassisY = s.r + 0.95
	local root = add(ctx, "Chassis", Vector3.new(1.5, 1.2, s.wb * 2 - 0.4), CFrame.new(0, chassisY, 0), DARK)
	root.Transparency = 1
	root.Massless = false
	root.CanQuery = true
	root.CustomPhysicalProperties = FRICTIONLESS
	root.CanCollide = not ctx.display
	root.PivotOffset = CFrame.new(0, -chassisY, 0) -- pivot au sol : PivotTo pose la moto sur ses roues
	model.PrimaryPart = root
	ctx.root = root

	local seat
	if ctx.display then
		seat = add(ctx, "Selle", Vector3.new(1.1, 0.35, 2.0), CFrame.new(0, s.seat, 0.5), DARK)
	else
		seat = Instance.new("VehicleSeat")
		seat.Name = "Selle"
		seat.Size = Vector3.new(1.1, 0.35, 2.0)
		seat.CFrame = CFrame.new(0, s.seat, 0.5)
		seat.Color = DARK
		seat.Material = Enum.Material.Fabric
		seat.TopSurface = Enum.SurfaceType.Smooth
		seat.BottomSurface = Enum.SurfaceType.Smooth
		seat.CanCollide = false
		seat.CanQuery = false
		seat.Massless = true
		seat.MaxSpeed = 0 -- la moto n'utilise pas le moteur intégré du VehicleSeat
		seat.Torque = 0
		seat.TurnSpeed = 0
		seat.HeadsUpDisplay = false
		seat.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = seat
		weld.Parent = seat
	end

	wheel(ctx, -s.wb, s.r, bike.style == "trail")
	wheel(ctx, s.wb, s.r, bike.style == "trail")
	local body = BODIES[bike.style] or BODIES.city
	body(ctx, s)

	if not ctx.display then
		physics(ctx, s)
	end
	model:SetAttribute("BikeId", bike.id)
	return model
end

-- Repeint une moto existante.
function BikeBuilder.recolor(model: Model, color: Color3, material: Enum.Material?, reflectance: number?)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("Paint") then
			part.Color = color
			part.Material = material or Enum.Material.Metal
			part.Reflectance = reflectance or 0
		end
	end
end

return BikeBuilder
