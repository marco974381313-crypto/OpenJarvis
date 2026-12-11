-- StarterPlayer/StarterPlayerScripts/Client/BikeController (LocalScript)
-- Pilotage de sa propre moto. Le serveur donne au joueur la physique de sa moto quand il s'assoit
-- dessus ; ce script règle alors, à chaque image, les trois contraintes du châssis (voir BikeBuilder) :
-- vitesse dans le plan horizontal, orientation (cap, inclinaison dans les virages, roue arrière) et
-- portance. Les commandes viennent du VehicleSeat (clavier ZQSD/WASD, flèches, manette, joystick
-- tactile), plus le turbo et la roue arrière (touches ou boutons à l'écran).
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Rules = require(Shared:WaitForChild("Rules"))

local D = Config.driving
local GROUND_RAY = 4.5
local BASE_FOV = 70
local REPORT_EVERY = 0.1

type Drive = {
	model: Model,
	seat: VehicleSeat,
	chassis: BasePart,
	align: AlignOrientation,
	motor: LinearVelocity,
	lift: VectorForce,
	bike: any,
	params: RaycastParams,
	heading: number,
	speed: number,
	lean: number,
	pitch: number,
	up: Vector3,
	boost: number,
	blocked: number,
	report: number,
}

local drive: Drive? = nil
local turboHeld, wheelieHeld = false, false

-- Boutons tactiles ---------------------------------------------------------------------------------

local controls = Instance.new("ScreenGui")
controls.Name = "Pilotage"
controls.ResetOnSpawn = false
controls.Enabled = false
controls.Parent = playerGui

local function holdButton(textValue: string, color: Color3, offsetX: number, setter: (boolean) -> ())
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, offsetX, 1, -24)
	button.Size = UDim2.fromOffset(84, 84)
	button.BackgroundColor3 = color
	button.BackgroundTransparency = 0.15
	button.Font = Enum.Font.FredokaOne
	button.TextScaled = true
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = textValue
	button.AutoButtonColor = false
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = button
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.14, 0)
	pad.PaddingRight = UDim.new(0.14, 0)
	pad.Parent = button
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Thickness = 3
	outline.Color = Color3.new(1, 1, 1)
	outline.Transparency = 0.4
	outline.Parent = button
	button.Parent = controls

	local held: InputObject? = nil
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			held = input
			button.BackgroundTransparency = 0
			setter(true)
		end
	end)
	-- Le doigt peut quitter le bouton avant d'être levé : on écoute la fin du même contact partout.
	UserInputService.InputEnded:Connect(function(input)
		if held and input == held then
			held = nil
			button.BackgroundTransparency = 0.15
			setter(false)
		end
	end)
	return button
end

holdButton("TURBO", Color3.fromRGB(235, 120, 30), -190, function(on)
	turboHeld = on
end)
holdButton("ROUE AR.", Color3.fromRGB(60, 130, 220), -284, function(on)
	wheelieHeld = on
end)

local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 1)
hint.Position = UDim2.new(0.5, 0, 1, -118)
hint.Size = UDim2.fromOffset(520, 22)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.GothamBold
hint.TextScaled = true
hint.TextColor3 = Color3.new(1, 1, 1)
hint.TextStrokeTransparency = 0.5
hint.Text = "Maj : turbo   ·   E : roue arrière   ·   Espace : descendre"
hint.Parent = controls

-- À la manette : les boutons de la manette (images de la plateforme) avec leur action.
local padHint = Instance.new("Frame")
padHint.AnchorPoint = Vector2.new(0.5, 1)
padHint.Position = UDim2.new(0.5, 0, 1, -118)
padHint.Size = UDim2.fromOffset(820, 30)
padHint.BackgroundTransparency = 1
padHint.Visible = false
padHint.Parent = controls
local padLayout = Instance.new("UIListLayout")
padLayout.FillDirection = Enum.FillDirection.Horizontal
padLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
padLayout.VerticalAlignment = Enum.VerticalAlignment.Center
padLayout.SortOrder = Enum.SortOrder.LayoutOrder
padLayout.Padding = UDim.new(0, 6)
padLayout.Parent = padHint
for index, entry in {
	{ Enum.KeyCode.ButtonR2, "accélérer" },
	{ Enum.KeyCode.ButtonL2, "freiner" },
	{ Enum.KeyCode.ButtonX, "turbo" },
	{ Enum.KeyCode.ButtonY, "roue arrière" },
	{ Enum.KeyCode.ButtonA, "descendre" },
} do
	local ok, image = pcall(function()
		return UserInputService:GetImageForKeyCode(entry[1])
	end)
	local icon = Instance.new("ImageLabel")
	icon.Size = UDim2.fromOffset(28, 28)
	icon.BackgroundTransparency = 1
	icon.Image = if ok and type(image) == "string" then image else ""
	icon.LayoutOrder = index * 2
	icon.Parent = padHint
	local label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 28)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	label.Text = entry[2] .. "   "
	label.LayoutOrder = index * 2 + 1
	label.Parent = padHint
end

local function refreshControls()
	local gamepad = string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
	local touch = not gamepad and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	for _, child in controls:GetChildren() do
		if child:IsA("TextButton") then
			child.Visible = touch
		end
	end
	hint.Visible = not touch and not gamepad
	padHint.Visible = gamepad
end
UserInputService.LastInputTypeChanged:Connect(refreshControls)

-- Touches ------------------------------------------------------------------------------------------

local function onTurbo(_, inputState: Enum.UserInputState)
	turboHeld = inputState == Enum.UserInputState.Begin
	return Enum.ContextActionResult.Sink
end

local function onWheelie(_, inputState: Enum.UserInputState)
	wheelieHeld = inputState == Enum.UserInputState.Begin
	return Enum.ContextActionResult.Sink
end

-- Conduite -----------------------------------------------------------------------------------------

local function yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function report(speed: number, boost: number)
	player:SetAttribute("DriveSpeed", speed)
	player:SetAttribute("DriveBoost", boost)
end

local function stopDriving()
	local current = drive
	if not current then
		return
	end
	drive = nil
	-- Remet à zéro nos valeurs locales : si on garde un instant la physique de la moto, elle s'arrête.
	current.motor.PlaneVelocity = Vector2.zero
	current.lift.Force = Vector3.zero
	current.align.CFrame = CFrame.Angles(0, current.heading, 0)
	ContextActionService:UnbindAction("MotoTurbo")
	ContextActionService:UnbindAction("MotoRoueArriere")
	turboHeld, wheelieHeld = false, false
	controls.Enabled = false
	player:SetAttribute("Driving", false)
	report(0, 1)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = BASE_FOV
	end
end

local function startDriving(seat: VehicleSeat)
	local model = seat.Parent :: Model
	local chassis = model.PrimaryPart
	if not chassis then
		return
	end
	local align = chassis:WaitForChild("Equilibre", 5) :: AlignOrientation?
	local motor = chassis:WaitForChild("Moteur", 5) :: LinearVelocity?
	local lift = chassis:WaitForChild("Portance", 5) :: VectorForce?
	if not align or not motor or not lift then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model, player.Character :: Instance }
	params.IgnoreWater = false

	local heading = yawOf(chassis.CFrame)
	local velocity = chassis.AssemblyLinearVelocity
	local forward = Vector3.new(-math.sin(heading), 0, -math.cos(heading))
	drive = {
		model = model,
		seat = seat,
		chassis = chassis,
		align = align,
		motor = motor,
		lift = lift,
		bike = Rules.bike(model:GetAttribute("BikeId")) or Rules.firstBike(),
		params = params,
		heading = heading,
		speed = Vector3.new(velocity.X, 0, velocity.Z):Dot(forward),
		lean = 0,
		pitch = 0,
		up = Vector3.yAxis,
		boost = D.boostSeconds,
		blocked = 0,
		report = 0,
	}
	ContextActionService:BindAction("MotoTurbo", onTurbo, false, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonX)
	ContextActionService:BindAction("MotoRoueArriere", onWheelie, false, Enum.KeyCode.E, Enum.KeyCode.ButtonY)
	refreshControls()
	controls.Enabled = true
	player:SetAttribute("Driving", true)
end

local function onSeatChanged(humanoid: Humanoid)
	local seat = humanoid.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Name == "Selle" and seat.Parent and seat.Parent:GetAttribute("Owner") == player.UserId then
		if not drive or drive.seat ~= seat then
			stopDriving()
			startDriving(seat)
		end
		return
	end
	stopDriving()
end

local function onCharacter(character: Model)
	stopDriving()
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		onSeatChanged(humanoid)
	end)
	onSeatChanged(humanoid)
end

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * math.min(1, rate * dt)
end

local function step(dt: number)
	local d = drive
	if not d then
		return
	end
	if not d.chassis:IsDescendantOf(Workspace) then
		stopDriving()
		return
	end
	local bike = d.bike
	local throttle = d.seat.ThrottleFloat
	local steer = d.seat.SteerFloat

	-- Turbo : une réserve qui se vide en roulant et se recharge doucement.
	local boosting = turboHeld and d.boost > 0 and throttle > 0.05
	if boosting then
		d.boost = math.max(0, d.boost - dt)
	else
		-- Le pass VIP recharge le turbo 2 fois plus vite.
		local recharge = D.boostRecharge / (if player:GetAttribute("Pass_VIP") == true then 2 else 1)
		d.boost = math.min(D.boostSeconds, d.boost + dt * D.boostSeconds / recharge)
	end
	local maxSpeed = bike.speed * (if boosting then D.boostSpeed else 1)
	local accel = bike.accel * (if boosting then D.boostAccel else 1)

	-- Sol sous la moto : sa pente oriente la moto (rampes, trottoirs).
	local hit = Workspace:Raycast(d.chassis.Position, Vector3.new(0, -GROUND_RAY, 0), d.params)
	local grounded = hit ~= nil
	local groundUp = if hit and hit.Normal.Y > 0.5 then hit.Normal else Vector3.yAxis
	d.up = d.up:Lerp(groundUp, math.min(1, dt * 10)).Unit

	if grounded then
		if throttle > 0.05 then
			if d.speed < 0 then
				d.speed = math.min(0, d.speed + D.brake * dt)
			elseif d.speed < maxSpeed then
				local fade = 1 - 0.6 * (d.speed / maxSpeed) -- l'accélération faiblit près de la vitesse maximale
				d.speed = math.min(maxSpeed, d.speed + accel * throttle * fade * dt)
			else
				d.speed = math.max(maxSpeed, d.speed - D.coast * 2 * dt) -- fin du turbo
			end
		elseif throttle < -0.05 then
			if d.speed > 0 then
				d.speed = math.max(0, d.speed + D.brake * throttle * dt)
			else
				d.speed = math.max(-D.reverse, d.speed + accel * 0.5 * throttle * dt)
			end
		else
			local drop = D.coast * dt
			d.speed = if math.abs(d.speed) <= drop then 0 else d.speed - math.sign(d.speed) * drop
		end
	end

	-- Virages : serrés à petite vitesse, plus larges à pleine vitesse, presque rien en l'air.
	local absSpeed = math.abs(d.speed)
	local turn = bike.handling * steer * math.clamp(absSpeed / 12, 0, 1) * (1 - 0.35 * math.clamp(absSpeed / bike.speed, 0, 1))
	if not grounded then
		turn *= 0.4
	end
	if d.speed < 0 then
		turn = -turn
	end
	d.heading -= turn * dt

	local targetLean = -steer * math.rad(D.maxLean) * math.clamp(absSpeed / 40, 0, 1)
	d.lean = approach(d.lean, targetLean, 6, dt)
	local wheelie = wheelieHeld and grounded and d.speed > 10
	d.pitch = approach(d.pitch, if wheelie then math.rad(D.wheelieAngle) else 0, 5, dt)

	-- Orientation : cap, collée à la pente au sol, puis roue arrière et inclinaison.
	local flatForward = Vector3.new(-math.sin(d.heading), 0, -math.cos(d.heading))
	local up = if grounded then d.up else Vector3.yAxis
	local forward = (flatForward - up * flatForward:Dot(up)).Unit
	d.align.CFrame = CFrame.lookAt(Vector3.zero, forward, up) * CFrame.Angles(d.pitch, 0, 0) * CFrame.Angles(0, 0, d.lean)

	-- Vitesse : imposée au sol ; en l'air, la moto garde son élan.
	if grounded then
		local v = flatForward * d.speed
		d.motor.PlaneVelocity = Vector2.new(v.X, v.Z)
	end
	d.lift.Force = Vector3.new(0, d.chassis.AssemblyMass * Workspace.Gravity * D.lowGravity, 0)

	-- Contre un mur ou une voiture, la moto n'avance plus : on cale la vitesse sur la réalité.
	local actual = d.chassis.AssemblyLinearVelocity
	local flatActual = Vector3.new(actual.X, 0, actual.Z)
	local along = flatActual:Dot(flatForward)
	if grounded and absSpeed > 8 and math.abs(along) < absSpeed * 0.5 then
		d.blocked += dt
		if d.blocked > 0.2 then
			d.speed = along
			d.blocked = 0
		end
	else
		d.blocked = 0
	end

	local camera = Workspace.CurrentCamera
	if camera then
		local fov = BASE_FOV + 18 * math.clamp(flatActual.Magnitude / 140, 0, 1) + (if boosting then 6 else 0)
		camera.FieldOfView = approach(camera.FieldOfView, fov, 4, dt)
	end

	d.report -= dt
	if d.report <= 0 then
		d.report = REPORT_EVERY
		report(flatActual.Magnitude, d.boost / D.boostSeconds)
		player:SetAttribute("DriveBoosting", boosting)
	end
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end
player.CharacterRemoving:Connect(stopDriving)
UserInputService.LastInputTypeChanged:Connect(function()
	if drive then
		refreshControls()
	end
end)
RunService.PreSimulation:Connect(step)
