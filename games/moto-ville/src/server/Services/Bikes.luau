-- ServerScriptService/Server/Services/Bikes (ModuleScript)
-- Une moto par joueur. Le bouton « Moto » la fait venir et met le joueur dessus ; s'il est déjà dessus,
-- il en descend. Seul le propriétaire peut s'asseoir : les autres sont remis debout.
-- Pendant qu'il roule, le joueur est « propriétaire réseau » de sa moto : son client calcule la physique
-- (BikeController), ce qui donne un pilotage sans retard. Garée, la moto revient au serveur, arrêtée et droite.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Rules = require(Shared:WaitForChild("Rules"))
local BikeBuilder = require(script.Parent.BikeBuilder)
local PlayerData = require(script.Parent.PlayerData)
local RemoteGuard = require(script.Parent.RemoteGuard)
local Remotes = require(script.Parent.Remotes)

local Bikes = {}

local folder = Workspace:FindFirstChild("Motos")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Motos"
	folder.Parent = Workspace
end

local active: { [Player]: Model } = {}
local lastCall: { [Player]: number } = {}

local function humanoidOf(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid and root and humanoid.Health > 0 then
		return humanoid, root
	end
	return nil, nil
end

local function isAlive(model: Model?): boolean
	local chassis = model and model.PrimaryPart
	return chassis ~= nil and chassis:IsDescendantOf(Workspace)
end

-- La moto du joueur, si elle existe encore (elle disparaît si elle tombe hors du monde).
function Bikes.get(player: Player): Model?
	local model = active[player]
	if model and isAlive(model) then
		return model
	end
	return nil
end

function Bikes.isRiding(player: Player): boolean
	local model = Bikes.get(player)
	local seat = model and model:FindFirstChild("Selle") :: VehicleSeat?
	local humanoid = humanoidOf(player)
	return seat ~= nil and humanoid ~= nil and seat.Occupant == humanoid
end

-- Joueurs en train de rouler, avec leur moto (pour les cascades).
function Bikes.riders(): { { player: Player, model: Model } }
	local list = {}
	for player, model in active do
		if Bikes.isRiding(player) then
			table.insert(list, { player = player, model = model })
		end
	end
	return list
end

-- Moto garée : le serveur la reprend, vitesse nulle, bien droite dans sa direction actuelle.
local function park(model: Model)
	local chassis = model.PrimaryPart
	if not chassis then
		return
	end
	local look = chassis.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(0, 0, -1)
	end
	local align = chassis:FindFirstChild("Equilibre") :: AlignOrientation?
	local motor = chassis:FindFirstChild("Moteur") :: LinearVelocity?
	local lift = chassis:FindFirstChild("Portance") :: VectorForce?
	if align then
		align.CFrame = CFrame.lookAt(Vector3.zero, flat.Unit)
	end
	if motor then
		motor.PlaneVelocity = Vector2.zero
	end
	if lift then
		lift.Force = Vector3.zero
	end
	pcall(chassis.SetNetworkOwner, chassis, nil)
end

local function standUp(humanoid: Humanoid, seat: VehicleSeat)
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	humanoid.Sit = false
end

local function watchSeat(owner: Player, model: Model)
	local seat = model:FindFirstChild("Selle") :: VehicleSeat
	local chassis = model.PrimaryPart :: BasePart
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local humanoid = seat.Occupant
		if not humanoid then
			park(model)
			return
		end
		local rider = Players:GetPlayerFromCharacter(humanoid.Parent)
		if rider ~= owner then
			task.defer(standUp, humanoid, seat)
			if rider then
				Remotes.notify(rider, "Ce n'est pas ta moto : appuie sur « Moto » pour appeler la tienne.", "warning")
			end
			return
		end
		pcall(chassis.SetNetworkOwner, chassis, owner)
	end)
end

local function despawn(player: Player)
	local model = active[player]
	active[player] = nil
	if model then
		model:Destroy()
	end
end

-- Pose une moto neuve en `where` (au sol) ; sans `where`, devant le joueur. Puis assoit le joueur dessus.
local function spawnBike(player: Player, where: CFrame?): Model?
	local data = PlayerData.get(player)
	local humanoid, root = humanoidOf(player)
	if not data or not humanoid or not root then
		return nil
	end
	local placement = where
	if not placement then
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.1 then
			flat = Vector3.new(0, 0, -1)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character :: Instance, folder }
		local hit = Workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), params)
		local ground = if hit then hit.Position else root.Position - Vector3.new(0, 3, 0)
		local at = ground + Vector3.new(0, 0.2, 0)
		placement = CFrame.lookAt(at, at + flat.Unit)
	end
	local placed = placement :: CFrame

	despawn(player)
	local bike = Rules.bike(data.equipped) or Rules.firstBike()
	local color, material, reflectance = Rules.paint(data.color)
	local model = BikeBuilder.build(bike, color, false, material, reflectance)
	model.Name = `Moto_{player.Name}`
	model:SetAttribute("Owner", player.UserId)
	model:PivotTo(placed)
	local align = (model.PrimaryPart :: BasePart):FindFirstChild("Equilibre") :: AlignOrientation
	align.CFrame = placed.Rotation
	watchSeat(player, model)
	model.Parent = folder
	active[player] = model

	if humanoid.SeatPart then
		humanoid.Sit = false
	end
	local seat = model:FindFirstChild("Selle") :: VehicleSeat
	seat:Sit(humanoid)
	return model
end

-- Après un achat ou un changement de moto : remplace la moto sortie, au même endroit.
function Bikes.refresh(player: Player)
	local model = Bikes.get(player)
	if not model then
		return
	end
	local riding = Bikes.isRiding(player)
	local pivot = model:GetPivot()
	local look = pivot.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local where = CFrame.lookAt(pivot.Position, pivot.Position + (if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)))
	if riding then
		spawnBike(player, where)
	else
		despawn(player)
	end
end

function Bikes.recolor(player: Player)
	local model = Bikes.get(player)
	local data = PlayerData.get(player)
	if model and data then
		BikeBuilder.recolor(model, Rules.paint(data.color))
	end
end

local function onRequest(player: Player)
	local data = PlayerData.get(player)
	local humanoid, root = humanoidOf(player)
	if not data or not humanoid or not root then
		return
	end
	local model = Bikes.get(player)
	if model and Bikes.isRiding(player) then
		standUp(humanoid, model:FindFirstChild("Selle") :: VehicleSeat) -- déjà dessus : il descend
		return
	end
	local now = os.clock()
	if lastCall[player] and now - lastCall[player] < Config.driving.callCooldown then
		Remotes.notify(player, "Attends un instant avant de rappeler ta moto.", "warning")
		return
	end
	lastCall[player] = now
	if model and ((model.PrimaryPart :: BasePart).Position - root.Position).Magnitude <= Config.driving.callRange then
		-- Elle est tout près : on la remet droite et on monte dessus.
		local seat = model:FindFirstChild("Selle") :: VehicleSeat
		if humanoid.SeatPart then
			humanoid.Sit = false
		end
		seat:Sit(humanoid)
		return
	end
	spawnBike(player, nil)
end

function Bikes.start()
	RemoteGuard.connect(Remotes.RequestBike, 2, 3, onRequest)
	Players.PlayerRemoving:Connect(function(player)
		despawn(player)
		lastCall[player] = nil
	end)
end

return Bikes
