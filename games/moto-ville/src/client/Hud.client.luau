-- StarterPlayer/StarterPlayerScripts/Client/Hud (LocalScript)
-- Toute l'interface, construite en code : argent, boutons Moto / Garage / Missions, nom de la rue,
-- objectif avec chrono, compteur de vitesse et turbo, mini-carte, garage (motos, couleurs, euros en
-- Robux), panneau des missions et messages. Le client affiche les attributs que le serveur pose sur le
-- Player et n'envoie que des intentions (« acheter la Trail ») que le serveur vérifie.
-- À la manette (console) : croix directionnelle pour Moto / Garage / Missions / carte, L1 pour le cadeau
-- du jour, A pour valider dans les panneaux, B pour les fermer.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local City = require(Shared:WaitForChild("City"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestBike = Remotes:WaitForChild("RequestBike") :: RemoteEvent
local requestBuyBike = Remotes:WaitForChild("RequestBuyBike") :: RemoteEvent
local requestEquipBike = Remotes:WaitForChild("RequestEquipBike") :: RemoteEvent
local requestColor = Remotes:WaitForChild("RequestColor") :: RemoteEvent
local requestMission = Remotes:WaitForChild("RequestMission") :: RemoteEvent
local claimDaily = Remotes:WaitForChild("ClaimDaily") :: RemoteEvent
local cancelMission = Remotes:WaitForChild("CancelMission") :: RemoteEvent
local purchaseGranted = Remotes:WaitForChild("PurchaseGranted") :: RemoteEvent
local notifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local earnedRemote = Remotes:WaitForChild("Earned") :: RemoteEvent
local openGarageRemote = Remotes:WaitForChild("OpenGarage") :: RemoteEvent

local COLORS = {
	panel = Color3.fromRGB(28, 30, 40),
	panelLight = Color3.fromRGB(48, 52, 68),
	text = Color3.fromRGB(255, 255, 255),
	muted = Color3.fromRGB(185, 190, 210),
	gold = Color3.fromRGB(255, 205, 70),
	silver = Color3.fromRGB(205, 210, 220),
	bronze = Color3.fromRGB(210, 140, 80),
	green = Color3.fromRGB(60, 175, 85),
	blue = Color3.fromRGB(55, 125, 220),
	orange = Color3.fromRGB(240, 125, 35),
	red = Color3.fromRGB(215, 65, 65),
	grey = Color3.fromRGB(95, 100, 115),
}
local MEDAL_COLORS = { Or = COLORS.gold, Argent = COLORS.silver, Bronze = COLORS.bronze }
local KIND_COLORS = {
	info = COLORS.text,
	success = Color3.fromRGB(130, 235, 130),
	warning = Color3.fromRGB(255, 195, 95),
}
local TITLE_FONT = Enum.Font.FredokaOne
local BODY_FONT = Enum.Font.GothamBold
local MAX_TOASTS = 3

-- Petits outils de construction ---------------------------------------------------------------

local function create(className: string, props: { [string]: any }, children: { Instance }?): any
	local instance = Instance.new(className)
	local target: any = instance
	for key, value in props do
		if key ~= "Parent" then
			target[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if props.Parent then
		instance.Parent = props.Parent
	end
	return instance
end

local function corner(scale: number)
	return create("UICorner", { CornerRadius = UDim.new(scale, 0) })
end

local function cornerPx(pixels: number)
	return create("UICorner", { CornerRadius = UDim.new(0, pixels) })
end

local function padding(pixels: number)
	local p = UDim.new(0, pixels)
	return create("UIPadding", { PaddingTop = p, PaddingBottom = p, PaddingLeft = p, PaddingRight = p })
end

local function stroke(transparency: number?)
	return create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = Color3.new(0, 0, 0),
		Thickness = 2,
		Transparency = transparency or 0.5,
	})
end

local function withDefaults(defaults: { [string]: any }, props: { [string]: any })
	for key, value in props do
		defaults[key] = value
	end
	return defaults
end

local function text(props: { [string]: any })
	return create("TextLabel", withDefaults({
		BackgroundTransparency = 1,
		Font = BODY_FONT,
		TextColor3 = COLORS.text,
		TextScaled = true,
		TextStrokeTransparency = 0.6,
	}, props))
end

-- Bouton avec un petit effet d'appui (sur un UIScale, pour ne pas gêner les layouts).
local function button(props: { [string]: any })
	local scale = create("UIScale", {})
	local b = create("TextButton", withDefaults({
		AutoButtonColor = true,
		BackgroundColor3 = COLORS.grey,
		Font = TITLE_FONT,
		TextColor3 = COLORS.text,
		TextScaled = true,
		TextStrokeTransparency = 0.5,
	}, props), { cornerPx(10), padding(6), stroke(), scale })
	local press = TweenService:Create(scale, TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { Scale = 0.92 })
	b.Activated:Connect(function()
		press:Play()
	end)
	return b
end

local function panelFrame(props: { [string]: any })
	return create("Frame", withDefaults({
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.12,
	}, props), { cornerPx(14), stroke(0.4) })
end

local function ownedSet(): { [string]: boolean }
	local set = {}
	local raw = player:GetAttribute("Bikes")
	if type(raw) == "string" then
		for _, id in string.split(raw, ",") do
			if id ~= "" then
				set[id] = true
			end
		end
	end
	return set
end

local function money(): number
	local value = player:GetAttribute("Money")
	return if type(value) == "number" then value else 0
end

-- Écran et mise à l'échelle -------------------------------------------------------------------
-- L'interface est dessinée pour un écran de 1100 x 640 ; chaque bloc a son UIScale, ajusté à l'écran.

local gui = create("ScreenGui", {
	Name = "Hud",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

local scales: { UIScale } = {}
local function scaled(frame: GuiObject)
	local s = create("UIScale", { Parent = frame })
	table.insert(scales, s)
end

local function updateScale()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local v = camera.ViewportSize
	local s = math.clamp(math.min(v.X / 1100, v.Y / 640), 0.55, 1.2)
	for _, u in scales do
		u.Scale = s
	end
end

-- Haut à gauche : argent et boutons ---------------------------------------------------------------

local topLeft = create("Frame", {
	Position = UDim2.fromOffset(12, 12),
	Size = UDim2.fromOffset(320, 124),
	BackgroundTransparency = 1,
	Parent = gui,
})
scaled(topLeft)

local moneyPill = panelFrame({ Size = UDim2.fromOffset(250, 54), Parent = topLeft })
moneyPill:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
create("TextLabel", {
	Position = UDim2.fromOffset(5, 5),
	Size = UDim2.fromOffset(44, 44),
	BackgroundColor3 = COLORS.gold,
	Font = TITLE_FONT,
	Text = "€",
	TextScaled = true,
	TextColor3 = Color3.fromRGB(90, 60, 10),
	Parent = moneyPill,
}, { corner(0.5) })
local moneyText = text({
	Position = UDim2.fromOffset(58, 7),
	Size = UDim2.fromOffset(184, 40),
	Font = TITLE_FONT,
	Text = "0 €",
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = moneyPill,
})

-- Cadeau du jour, à droite de l'argent ; le point rouge dit qu'il est prêt.
local giftButton = button({
	Position = UDim2.fromOffset(258, 0),
	Size = UDim2.fromOffset(54, 54),
	BackgroundColor3 = COLORS.gold,
	Text = "🎁",
	Parent = topLeft,
})
local giftDot = create("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(1, 0, 0, 0),
	Size = UDim2.fromOffset(16, 16),
	BackgroundColor3 = COLORS.red,
	Visible = false,
	ZIndex = 3,
	Parent = giftButton,
}, { corner(0.5), create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }) })

local buttonRow = create("Frame", {
	Position = UDim2.fromOffset(0, 64),
	Size = UDim2.fromOffset(300, 52),
	BackgroundTransparency = 1,
	Parent = topLeft,
}, { create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }) })
local bikeButton = button({ Text = "Moto", Size = UDim2.fromOffset(94, 52), BackgroundColor3 = COLORS.orange, LayoutOrder = 1, Parent = buttonRow })
local garageButton = button({ Text = "Garage", Size = UDim2.fromOffset(94, 52), BackgroundColor3 = COLORS.blue, LayoutOrder = 2, Parent = buttonRow })
local missionsButton = button({ Text = "Missions", Size = UDim2.fromOffset(94, 52), BackgroundColor3 = COLORS.green, LayoutOrder = 3, Parent = buttonRow })

-- Gains qui montent au-dessus du compteur d'argent.
local function showEarned(amount: number, reason: string)
	local popup = text({
		Position = UDim2.fromOffset(60, 130),
		Size = UDim2.fromOffset(260, 30),
		Font = TITLE_FONT,
		Text = `+{Format.money(amount)}  {reason}`,
		TextColor3 = COLORS.gold,
		TextStrokeTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = topLeft,
	})
	local tween = TweenService:Create(popup, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(60, 150),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	tween:Play()
	tween.Completed:Connect(function()
		popup:Destroy()
	end)
end

-- Haut au centre : lieu, objectif, messages -----------------------------------------------------------

local topCenter = create("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.fromOffset(460, 230),
	BackgroundTransparency = 1,
	Parent = gui,
})
scaled(topCenter)

local locationLabel = text({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 0),
	Size = UDim2.fromOffset(440, 24),
	Text = City.NAME,
	TextStrokeTransparency = 0.3,
	Parent = topCenter,
})

local objective = panelFrame({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 30),
	Size = UDim2.fromOffset(440, 86),
	Visible = false,
	Parent = topCenter,
})
local objectiveText = text({
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.fromOffset(330, 30),
	Font = TITLE_FONT,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = objective,
})
local objectiveInfo = text({
	Position = UDim2.fromOffset(14, 44),
	Size = UDim2.fromOffset(250, 30),
	TextColor3 = COLORS.muted,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = objective,
})
local objectiveTimer = text({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 40),
	Size = UDim2.fromOffset(150, 36),
	Font = TITLE_FONT,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = objective,
})
local stopButton = button({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 8),
	Size = UDim2.fromOffset(86, 30),
	BackgroundColor3 = COLORS.red,
	Text = "Arrêter",
	Parent = objective,
})
stopButton.Activated:Connect(function()
	cancelMission:FireServer()
end)

local toastHolder = create("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 124),
	Size = UDim2.fromOffset(460, 104),
	BackgroundTransparency = 1,
	Parent = topCenter,
}, {
	create("UIListLayout", {
		Padding = UDim.new(0, 4),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local toastCount = 0

local function toast(message: string, kind: string?)
	toastCount += 1
	local frame = panelFrame({
		Size = UDim2.fromOffset(460, 32),
		LayoutOrder = toastCount,
		Parent = toastHolder,
	})
	text({
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 1, -8),
		Text = message,
		TextColor3 = KIND_COLORS[kind or "info"] or COLORS.text,
		Parent = frame,
	})
	local frames = {}
	for _, child in toastHolder:GetChildren() do
		if child:IsA("Frame") then
			table.insert(frames, child)
		end
	end
	table.sort(frames, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for k = 1, #frames - MAX_TOASTS do
		frames[k]:Destroy()
	end
	task.delay(4, function()
		if frame.Parent then
			frame:Destroy()
		end
	end)
end

-- Bas au centre : compteur de vitesse et turbo ----------------------------------------------------------

local speedo = panelFrame({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(230, 92),
	Visible = false,
	Parent = gui,
})
scaled(speedo)
local speedText = text({
	Position = UDim2.fromOffset(12, 4),
	Size = UDim2.fromOffset(130, 60),
	Font = TITLE_FONT,
	Text = "0",
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = speedo,
})
text({
	Position = UDim2.fromOffset(148, 28),
	Size = UDim2.fromOffset(70, 30),
	Text = "km/h",
	TextColor3 = COLORS.muted,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = speedo,
})
local boostBack = create("Frame", {
	Position = UDim2.fromOffset(14, 70),
	Size = UDim2.fromOffset(202, 12),
	BackgroundColor3 = COLORS.panelLight,
	Parent = speedo,
}, { corner(0.5) })
local boostFill = create("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = COLORS.orange,
	Parent = boostBack,
}, { corner(0.5) })

-- Droite : mini-carte ------------------------------------------------------------------------------------
-- La carte est en coordonnées relatives (échelle 0-1) : on peut l'agrandir d'un simple changement de taille.

local MAP_MIN_X, MAP_MAX_X = City.MIN_X, City.MAX_X
local MAP_MIN_Z = City.MIN_Z
local MAP_MAX_Z = MAP_MIN_Z + (MAP_MAX_X - MAP_MIN_X) -- carte carrée : le bas montre un peu de mer
local MAP_SMALL, MAP_BIG = 190, 420

local function mapPoint(position: Vector3): UDim2
	local u = (position.X - MAP_MIN_X) / (MAP_MAX_X - MAP_MIN_X)
	local v = (position.Z - MAP_MIN_Z) / (MAP_MAX_Z - MAP_MIN_Z)
	return UDim2.fromScale(math.clamp(u, 0, 1), math.clamp(v, 0, 1))
end

local function mapRect(minX: number, minZ: number, maxX: number, maxZ: number, color: Color3, parent: Instance, z: number?)
	local width = MAP_MAX_X - MAP_MIN_X
	local depth = MAP_MAX_Z - MAP_MIN_Z
	return create("Frame", {
		Position = UDim2.fromScale((minX - MAP_MIN_X) / width, (minZ - MAP_MIN_Z) / depth),
		Size = UDim2.fromScale((maxX - minX) / width, (maxZ - minZ) / depth),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z or 1,
		Parent = parent,
	})
end

local mapHolder = create("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(MAP_SMALL, MAP_SMALL),
	BackgroundTransparency = 1,
	Parent = gui,
})
scaled(mapHolder)
local map = create("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(88, 140, 70),
	AutoButtonColor = false,
	ClipsDescendants = true,
	Text = "",
	Parent = mapHolder,
}, { cornerPx(12), create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 3, Transparency = 0.3 }) })

local DISTRICT_COLORS = {
	towers = Color3.fromRGB(135, 150, 170),
	commercial = Color3.fromRGB(190, 175, 155),
	seafront = Color3.fromRGB(225, 215, 195),
	residential = Color3.fromRGB(150, 185, 125),
	industrial = Color3.fromRGB(150, 140, 130),
	park = Color3.fromRGB(80, 160, 70),
	plaza = Color3.fromRGB(235, 215, 165),
	garage = COLORS.orange,
	stunts = COLORS.red,
	station = Color3.fromRGB(40, 150, 80),
}
mapRect(-City.HALF, -City.HALF, City.HALF, City.HALF, Color3.fromRGB(70, 70, 76), map)
mapRect(MAP_MIN_X, City.HALF, MAP_MAX_X, City.HALF + 12, Color3.fromRGB(175, 172, 165), map)
mapRect(MAP_MIN_X, City.HALF + 12, MAP_MAX_X, City.MAX_Z, Color3.fromRGB(226, 208, 155), map)
mapRect(MAP_MIN_X, City.MAX_Z, MAP_MAX_X, MAP_MAX_Z, Color3.fromRGB(40, 120, 175), map)
for bx = 0, City.N - 1 do
	for bz = 0, City.N - 1 do
		local minX, minZ, maxX, maxZ = City.blockBounds(bx, bz)
		local kind = City.district(bx, bz)
		local color = DISTRICT_COLORS[kind] or DISTRICT_COLORS.commercial
		if City.shopAt(bx, bz) then
			color = color:Lerp(COLORS.gold, 0.35)
		end
		mapRect(minX, minZ, maxX, maxZ, color, map)
	end
end

local function mapDot(color: Color3, size: number, z: number): Frame
	return create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		ZIndex = z,
		Visible = false,
		Parent = map,
	}, { corner(0.5), create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1.5 }) })
end

local targetDot = mapDot(COLORS.gold, 12, 4)
local otherDots: { [Player]: Frame } = {}
local arrow = text({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(20, 20),
	Font = Enum.Font.GothamBlack,
	Text = "▲",
	TextColor3 = COLORS.text,
	TextStrokeTransparency = 0,
	ZIndex = 5,
	Parent = map,
})
local mapBig = false
local function toggleMap()
	mapBig = not mapBig
	local size = if mapBig then MAP_BIG else MAP_SMALL
	mapHolder.Size = UDim2.fromOffset(size, size)
end
map.Activated:Connect(toggleMap)

-- Panneaux (garage, missions) ---------------------------------------------------------------------------

local panels: { Frame } = {}

local function modal(title: string): (Frame, ScrollingFrame)
	local frame = panelFrame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(700, 470),
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 10,
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
		Parent = gui,
	})
	scaled(frame)
	text({
		Position = UDim2.fromOffset(20, 10),
		Size = UDim2.fromOffset(500, 40),
		Font = TITLE_FONT,
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 11,
		Parent = frame,
	})
	local close = button({
		Name = "Fermer",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(44, 40),
		BackgroundColor3 = COLORS.red,
		Text = "X",
		ZIndex = 11,
		Parent = frame,
	})
	close.Activated:Connect(function()
		frame.Visible = false
	end)
	local list = create("ScrollingFrame", {
		Position = UDim2.fromOffset(14, 60),
		Size = UDim2.new(1, -28, 1, -72),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		Selectable = false,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 11,
		Parent = frame,
	}, { create("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })
	table.insert(panels, frame)
	return frame, list
end

local function toggle(frame: Frame)
	local show = not frame.Visible
	for _, other in panels do
		other.Visible = false
	end
	frame.Visible = show
end

-- Garage ---------------------------------------------------------------------------------------------------

local garagePanel, garageList = modal("Garage")

local function statBar(parent: Instance, y: number, name: string, value: number)
	text({
		Position = UDim2.fromOffset(150, y),
		Size = UDim2.fromOffset(110, 18),
		Text = name,
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = parent,
	})
	local back = create("Frame", {
		Position = UDim2.fromOffset(262, y + 3),
		Size = UDim2.fromOffset(170, 12),
		BackgroundColor3 = COLORS.panelLight,
		ZIndex = 12,
		Parent = parent,
	}, { corner(0.5) })
	create("Frame", {
		Size = UDim2.fromScale(math.clamp(value, 0.05, 1), 1),
		BackgroundColor3 = COLORS.orange,
		ZIndex = 13,
		Parent = back,
	}, { corner(0.5) })
end

type BikeCard = { bike: any, action: TextButton }
local bikeCards: { BikeCard } = {}
local fastest, quickest, nimblest = 0, 0, 0
for _, bike in Config.bikes do
	fastest = math.max(fastest, bike.speed)
	quickest = math.max(quickest, bike.accel)
	nimblest = math.max(nimblest, bike.handling)
end

for index, bike in Config.bikes do
	local card = create("Frame", {
		Size = UDim2.new(1, -12, 0, 96),
		BackgroundColor3 = COLORS.panelLight,
		LayoutOrder = index,
		ZIndex = 11,
		Parent = garageList,
	}, { cornerPx(10) })
	text({
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.fromOffset(130, 30),
		Font = TITLE_FONT,
		Text = bike.name,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = card,
	})
	text({
		Position = UDim2.fromOffset(14, 48),
		Size = UDim2.fromOffset(130, 22),
		Text = `{bike.speed} km/h max`,
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = card,
	})
	statBar(card, 12, "Vitesse", bike.speed / fastest)
	statBar(card, 38, "Accélération", bike.accel / quickest)
	statBar(card, 64, "Maniabilité", (bike.handling - 1.8) / (nimblest - 1.8))
	local action = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(170, 52),
		ZIndex = 12,
		Parent = card,
	})
	action.Activated:Connect(function()
		local owned = ownedSet()
		if owned[bike.id] then
			requestEquipBike:FireServer(bike.id)
		elseif money() >= bike.price then
			requestBuyBike:FireServer(bike.id)
		else
			toast(`Il te manque {Format.money(bike.price - money())}.`, "warning")
		end
	end)
	table.insert(bikeCards, { bike = bike, action = action })
end

-- Achat d'un pass (produit Robux acheté une fois).
local function promptPass(key: string)
	local pass = Rules.pass(key)
	if pass and pass.id > 0 then
		MarketplaceService:PromptProductPurchase(player, pass.id)
	else
		toast("Achat pas encore disponible.", "warning")
	end
end

-- Couleurs.
local colorCard = create("Frame", {
	Size = UDim2.new(1, -12, 0, 118),
	BackgroundColor3 = COLORS.panelLight,
	LayoutOrder = 100,
	ZIndex = 11,
	Parent = garageList,
}, { cornerPx(10) })
text({
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.fromOffset(300, 26),
	Font = TITLE_FONT,
	Text = "Couleur de la moto",
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 12,
	Parent = colorCard,
})
local swatchRow = create("Frame", {
	Position = UDim2.fromOffset(14, 42),
	Size = UDim2.new(1, -28, 0, 70),
	BackgroundTransparency = 1,
	ZIndex = 12,
	Parent = colorCard,
}, { create("UIGridLayout", { CellSize = UDim2.fromOffset(44, 30), CellPadding = UDim2.fromOffset(8, 8) }) })
local swatches: { [string]: TextButton } = {}
for _, color in Config.colors do
	local swatch = create("TextButton", {
		BackgroundColor3 = Color3.fromRGB(color.rgb[1], color.rgb[2], color.rgb[3]),
		Text = if color.vip then "VIP" else "",
		Font = TITLE_FONT,
		TextScaled = true,
		TextColor3 = COLORS.text,
		TextStrokeTransparency = 0.2,
		AutoButtonColor = true,
		ZIndex = 13,
		Parent = swatchRow,
	}, {
		cornerPx(8),
		padding(5),
		create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 3, Color = Color3.new(1, 1, 1), Transparency = 1 }),
	})
	swatch.Activated:Connect(function()
		if color.vip and player:GetAttribute("Pass_VIP") ~= true then
			toast(`La peinture {color.id} est réservée aux VIP.`, "warning")
			promptPass("VIP")
			return
		end
		requestColor:FireServer(color.id)
	end)
	swatches[color.id] = swatch
end

-- Passes : achetés une fois, gardés pour toujours.
local PASS_ROW = 80
local passCard = create("Frame", {
	Size = UDim2.new(1, -12, 0, 44 + PASS_ROW * #Config.passes),
	BackgroundColor3 = COLORS.panelLight,
	LayoutOrder = 150,
	ZIndex = 11,
	Parent = garageList,
}, { cornerPx(10) })
text({
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.fromOffset(460, 26),
	Font = TITLE_FONT,
	Text = "Passes : achetés une fois, gardés pour toujours",
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 12,
	Parent = passCard,
})
local passButtons: { [string]: TextButton } = {}
for index, pass in Config.passes do
	local y = 42 + (index - 1) * PASS_ROW
	text({
		Position = UDim2.fromOffset(14, y),
		Size = UDim2.fromOffset(440, 28),
		Font = TITLE_FONT,
		Text = pass.name,
		TextColor3 = COLORS.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = passCard,
	})
	text({
		Position = UDim2.fromOffset(14, y + 30),
		Size = UDim2.new(1, -200, 0, 40),
		Text = pass.short,
		TextColor3 = COLORS.muted,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = passCard,
	})
	local buy = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, y + 10),
		Size = UDim2.fromOffset(160, 52),
		BackgroundColor3 = COLORS.orange,
		Text = `{pass.robux} R$`,
		ZIndex = 12,
		Parent = passCard,
	})
	buy.Activated:Connect(function()
		if player:GetAttribute(`Pass_{pass.key}`) ~= true then
			promptPass(pass.key)
		end
	end)
	passButtons[pass.key] = buy
end

-- Euros contre des Robux.
local shopCard = create("Frame", {
	Size = UDim2.new(1, -12, 0, 76),
	BackgroundColor3 = COLORS.panelLight,
	LayoutOrder = 200,
	ZIndex = 11,
	Parent = garageList,
}, {
	cornerPx(10),
	padding(12),
	create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), VerticalAlignment = Enum.VerticalAlignment.Center }),
})
for order, product in Config.products do
	local offer = button({
		Size = UDim2.fromOffset(250, 50),
		BackgroundColor3 = COLORS.green,
		Text = `{product.label}  ·  {product.robux} R$`,
		LayoutOrder = order,
		ZIndex = 12,
		Parent = shopCard,
	})
	offer.Activated:Connect(function()
		if product.id > 0 then
			MarketplaceService:PromptProductPurchase(player, product.id)
		else
			toast("Achat pas encore disponible.", "warning")
		end
	end)
end

local function refreshGarage()
	local owned = ownedSet()
	local equipped = player:GetAttribute("Equipped")
	for _, card in bikeCards do
		local bike, action = card.bike, card.action
		if equipped == bike.id then
			action.Text = "Équipée"
			action.BackgroundColor3 = COLORS.grey
		elseif owned[bike.id] then
			action.Text = "Choisir"
			action.BackgroundColor3 = COLORS.blue
		elseif bike.price == 0 then
			action.Text = "Offerte"
			action.BackgroundColor3 = COLORS.green
		else
			action.Text = `Acheter {Format.money(bike.price)}`
			action.BackgroundColor3 = if money() >= bike.price then COLORS.green else COLORS.grey
		end
	end
	for key, buy in passButtons do
		local hasPass = player:GetAttribute(`Pass_{key}`) == true
		local pass = Rules.pass(key)
		buy.Text = if hasPass then "Acquis ✓" elseif pass then `{pass.robux} R$` else ""
		buy.BackgroundColor3 = if hasPass then COLORS.grey else COLORS.orange
	end
	local current = player:GetAttribute("Color")
	for id, swatch in swatches do
		local outline = swatch:FindFirstChildOfClass("UIStroke")
		if outline then
			outline.Transparency = if id == current then 0 else 1
		end
	end
end

-- Missions ---------------------------------------------------------------------------------------------------

local missionsPanel, missionsList = modal("Missions")

local function missionCard(order: number, height: number): Frame
	return create("Frame", {
		Size = UDim2.new(1, -12, 0, height),
		BackgroundColor3 = COLORS.panelLight,
		LayoutOrder = order,
		ZIndex = 11,
		Parent = missionsList,
	}, { cornerPx(10) })
end

local activeCard = missionCard(0, 64)
activeCard.Visible = false
local activeText = text({
	Position = UDim2.fromOffset(14, 12),
	Size = UDim2.fromOffset(440, 40),
	Font = TITLE_FONT,
	Text = "Mission en cours",
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 12,
	Parent = activeCard,
})
local activeStop = button({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(150, 46),
	BackgroundColor3 = COLORS.red,
	Text = "Arrêter",
	ZIndex = 12,
	Parent = activeCard,
})
activeStop.Activated:Connect(function()
	cancelMission:FireServer()
	missionsPanel.Visible = false
end)

local deliveryCard = missionCard(1, 96)
text({
	Position = UDim2.fromOffset(14, 10),
	Size = UDim2.fromOffset(420, 30),
	Font = TITLE_FONT,
	Text = "Livraisons",
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 12,
	Parent = deliveryCard,
})
text({
	Position = UDim2.fromOffset(14, 44),
	Size = UDim2.fromOffset(440, 44),
	Text = "Récupère des commandes dans les commerces et livre-les dans toute la ville. +50 % si tu arrives à l'heure.",
	TextColor3 = COLORS.muted,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 12,
	Parent = deliveryCard,
})
local deliveryButton = button({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(150, 52),
	BackgroundColor3 = COLORS.green,
	Text = "Commencer",
	ZIndex = 12,
	Parent = deliveryCard,
})
deliveryButton.Activated:Connect(function()
	requestMission:FireServer("delivery")
	missionsPanel.Visible = false
end)

type RaceCard = { race: any, record: TextLabel, medal: TextLabel }
local raceCards: { RaceCard } = {}
for index, race in Config.races do
	local length, turns = Rules.raceShape(race)
	local medals = Rules.medalTimes(race)
	local card = missionCard(10 + index, 112)
	text({
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.fromOffset(330, 30),
		Font = TITLE_FONT,
		Text = race.name,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = card,
	})
	local targets = {}
	for _, medal in medals do
		table.insert(targets, `{medal.id} {Format.time(medal.time)}`)
	end
	text({
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.fromOffset(440, 20),
		Text = `{Format.distance(length)} · {turns} virages · jusqu'à {Format.money(race.reward)}`,
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = card,
	})
	text({
		Position = UDim2.fromOffset(14, 62),
		Size = UDim2.fromOffset(440, 20),
		Text = table.concat(targets, "   ·   "),
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = card,
	})
	local record = text({
		Position = UDim2.fromOffset(14, 84),
		Size = UDim2.fromOffset(240, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = card,
	})
	local medal = text({
		Position = UDim2.fromOffset(260, 84),
		Size = UDim2.fromOffset(200, 20),
		Font = TITLE_FONT,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = card,
	})
	local start = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(150, 52),
		BackgroundColor3 = COLORS.blue,
		Text = "Lancer",
		ZIndex = 12,
		Parent = card,
	})
	start.Activated:Connect(function()
		requestMission:FireServer("race", race.id)
		missionsPanel.Visible = false
	end)
	table.insert(raceCards, { race = race, record = record, medal = medal })
end

local tips = missionCard(50, 96)
text({
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.new(1, -28, 1, -16),
	Text = "Cascades : les sauts (tremplins de la Zone de cascades, des parcs et de la plage) et les roues arrière rapportent aussi de l'argent. "
		.. "Le turbo se recharge tout seul.",
	TextColor3 = COLORS.muted,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 12,
	Parent = tips,
})

local function refreshMissions()
	local kind = player:GetAttribute("MissionKind")
	activeCard.Visible = kind == "delivery" or kind == "race"
	activeText.Text = if kind == "race" then "Course en cours" else "Livraison en cours"
	for _, card in raceCards do
		local best = player:GetAttribute(`Record_{card.race.id}`)
		local medal = player:GetAttribute(`Medal_{card.race.id}`)
		card.record.Text = if type(best) == "number" and best > 0 then `Record : {Format.time(best)}` else "Pas encore de temps"
		if type(medal) == "string" and medal ~= "" then
			card.medal.Text = `Médaille : {medal}`
			card.medal.TextColor3 = MEDAL_COLORS[medal] or COLORS.text
		else
			card.medal.Text = ""
		end
	end
end

-- Cadeau du jour -------------------------------------------------------------------------------------------------
-- Le serveur décide (DailyReady, DailyDay, DailyNext) ; le client affiche les 7 jours et demande le cadeau.

local dailyPanel, dailyList = modal("Cadeau du jour")
dailyPanel.Size = UDim2.fromOffset(640, 330)
local dailyRow = create("Frame", {
	Size = UDim2.new(1, -12, 0, 108),
	BackgroundTransparency = 1,
	LayoutOrder = 1,
	ZIndex = 11,
	Parent = dailyList,
}, {
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
type DayTile = { tile: Frame, value: TextLabel, check: TextLabel, outline: UIStroke }
local dayTiles: { DayTile } = {}
for index in Config.daily.rewards do
	local outline = create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 3, Color = COLORS.gold, Transparency = 1 })
	local tile = create("Frame", {
		Size = UDim2.fromOffset(76, 104),
		BackgroundColor3 = COLORS.panelLight,
		LayoutOrder = index,
		ZIndex = 12,
		Parent = dailyRow,
	}, { cornerPx(10), outline })
	text({ Position = UDim2.fromOffset(4, 6), Size = UDim2.new(1, -8, 0, 22), Text = `Jour {index}`, ZIndex = 13, Parent = tile })
	local value = text({
		Position = UDim2.fromOffset(4, 34),
		Size = UDim2.new(1, -8, 0, 28),
		Font = TITLE_FONT,
		TextColor3 = COLORS.gold,
		ZIndex = 13,
		Parent = tile,
	})
	local check = text({
		Position = UDim2.fromOffset(4, 68),
		Size = UDim2.new(1, -8, 0, 28),
		Font = TITLE_FONT,
		Text = "",
		TextColor3 = KIND_COLORS.success,
		ZIndex = 13,
		Parent = tile,
	})
	table.insert(dayTiles, { tile = tile, value = value, check = check, outline = outline })
end
local dailyStatus = text({
	Size = UDim2.new(1, -12, 0, 26),
	LayoutOrder = 2,
	Text = "",
	TextColor3 = COLORS.muted,
	ZIndex = 12,
	Parent = dailyList,
})
local claimButton = button({
	Size = UDim2.new(1, -12, 0, 56),
	LayoutOrder = 3,
	BackgroundColor3 = COLORS.green,
	Text = "Récupérer",
	ZIndex = 12,
	Parent = dailyList,
})

local function dailyAmount(index: number): number
	local amount = Config.daily.rewards[index] or 0
	return if player:GetAttribute("Pass_DoubleMoney") == true then amount * 2 else amount
end

local function duration(seconds: number): string
	local hours = math.floor(seconds / 3600)
	local minutes = math.floor((seconds % 3600) / 60)
	if hours > 0 then
		return `{hours} h {minutes} min`
	end
	return if minutes > 0 then `{minutes} min` else "moins d'une minute"
end

local function refreshDaily()
	local ready = player:GetAttribute("DailyReady") == true
	local rawDay = player:GetAttribute("DailyDay")
	local day = if type(rawDay) == "number" then rawDay else 1
	local count = #Config.daily.rewards
	local upcoming = if ready then day else (day % count) + 1
	for index, t in dayTiles do
		local claimed = index < day or (index == day and not ready)
		t.value.Text = Format.money(dailyAmount(index))
		t.check.Text = if claimed then "✓" else ""
		t.tile.BackgroundColor3 = if claimed then COLORS.grey else COLORS.panelLight
		t.outline.Transparency = if index == upcoming then 0 else 1
	end
	if ready then
		claimButton.Text = `Récupérer {Format.money(dailyAmount(day))}`
		claimButton.BackgroundColor3 = COLORS.green
		dailyStatus.Text = "Reviens chaque jour : le cadeau grossit jusqu'au jour 7. Un jour manqué, la série repart à 1."
	else
		local nextAt = player:GetAttribute("DailyNext")
		local left = if type(nextAt) == "number" then math.max(0, nextAt - Workspace:GetServerTimeNow()) else 0
		claimButton.Text = `Prochain cadeau dans {duration(left)}`
		claimButton.BackgroundColor3 = COLORS.grey
		dailyStatus.Text = `Jour {day} récupéré. Reviens demain pour le jour {upcoming} !`
	end
	giftDot.Visible = ready
end

claimButton.Activated:Connect(function()
	if player:GetAttribute("DailyReady") == true then
		claimDaily:FireServer()
		task.delay(1.5, function()
			if player:GetAttribute("DailyReady") ~= true then
				dailyPanel.Visible = false
			end
		end)
	end
end)
giftButton.Activated:Connect(function()
	refreshDaily()
	toggle(dailyPanel)
end)

-- Une fois par session, le cadeau s'ouvre tout seul quelques secondes après l'arrivée s'il est prêt.
local dailyShown = false
local function maybeShowDaily()
	if dailyShown or player:GetAttribute("DailyReady") ~= true then
		return
	end
	dailyShown = true
	task.delay(4, function()
		for _, frame in panels do
			if frame.Visible then
				return
			end
		end
		if player:GetAttribute("DailyReady") == true then
			refreshDaily()
			dailyPanel.Visible = true
		end
	end)
end
for _, name in { "DailyReady", "DailyDay", "DailyNext", "Pass_DoubleMoney" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		refreshDaily()
		maybeShowDaily()
	end)
end
task.spawn(function()
	while true do
		task.wait(1)
		if dailyPanel.Visible then
			refreshDaily()
		end
	end
end)
refreshDaily()
maybeShowDaily()

-- Mises à jour ------------------------------------------------------------------------------------------------

local function refreshMoney()
	moneyText.Text = Format.money(money())
end

local function refreshObjective()
	local kind = player:GetAttribute("MissionKind")
	local active = kind == "delivery" or kind == "race"
	objective.Visible = active
	if active then
		objectiveText.Text = tostring(player:GetAttribute("MissionText") or "")
		objective.BackgroundColor3 = if kind == "race" then Color3.fromRGB(25, 45, 70) else Color3.fromRGB(60, 45, 20)
	end
	refreshMissions()
end

local function refreshBikeButton()
	bikeButton.Text = if player:GetAttribute("Driving") then "Descendre" else "Moto"
	speedo.Visible = player:GetAttribute("Driving") == true
end

bikeButton.Activated:Connect(function()
	requestBike:FireServer()
end)
garageButton.Activated:Connect(function()
	refreshGarage()
	toggle(garagePanel)
end)
missionsButton.Activated:Connect(function()
	refreshMissions()
	toggle(missionsPanel)
end)

for _, name in { "Money" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		refreshMoney()
		refreshGarage()
	end)
end
for _, name in { "Bikes", "Equipped", "Color" } do
	player:GetAttributeChangedSignal(name):Connect(refreshGarage)
end
for _, pass in Config.passes do
	player:GetAttributeChangedSignal(`Pass_{pass.key}`):Connect(refreshGarage)
end
for _, name in { "MissionKind", "MissionText" } do
	player:GetAttributeChangedSignal(name):Connect(refreshObjective)
end
player:GetAttributeChangedSignal("Driving"):Connect(refreshBikeButton)
player.AttributeChanged:Connect(function(name)
	if string.sub(name, 1, 7) == "Record_" or string.sub(name, 1, 6) == "Medal_" then
		refreshMissions()
	end
end)

notifyRemote.OnClientEvent:Connect(function(message: string, kind: string?)
	toast(message, kind)
end)
earnedRemote.OnClientEvent:Connect(function(amount: number, reason: string)
	showEarned(amount, reason)
end)
openGarageRemote.OnClientEvent:Connect(function()
	refreshGarage()
	for _, other in panels do
		other.Visible = false
	end
	garagePanel.Visible = true
end)
purchaseGranted.OnClientEvent:Connect(function()
	toast("Merci pour ton achat !", "success")
end)

-- Manette ------------------------------------------------------------------------------------------------------
-- Hors des panneaux, la croix directionnelle sert de raccourci ; dans un panneau, la sélection de Roblox
-- prend la main (stick ou croix pour choisir, A pour valider) et B ferme le panneau.

local function usingGamepad(): boolean
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
end

local badges: { ImageLabel } = {}
local function badge(target: GuiObject, keyCode: Enum.KeyCode, position: UDim2, z: number)
	local ok, image = pcall(function()
		return UserInputService:GetImageForKeyCode(keyCode)
	end)
	if not ok or type(image) ~= "string" or image == "" then
		return
	end
	table.insert(badges, create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(28, 28),
		BackgroundTransparency = 1,
		Image = image,
		ZIndex = z,
		Visible = false,
		Parent = target,
	}))
end
local topRight = UDim2.new(1, 0, 0, 0)
badge(bikeButton, Enum.KeyCode.DPadUp, topRight, 3)
badge(garageButton, Enum.KeyCode.DPadLeft, topRight, 3)
badge(missionsButton, Enum.KeyCode.DPadRight, topRight, 3)
badge(mapHolder, Enum.KeyCode.DPadDown, UDim2.fromOffset(0, 0), 8)
badge(giftButton, Enum.KeyCode.ButtonL1, UDim2.new(1, 0, 1, 0), 3)
for _, frame in panels do
	local close = frame:FindFirstChild("Fermer")
	if close then
		badge(close, Enum.KeyCode.ButtonB, UDim2.new(0, 0, 1, 0), 13)
	end
end

local function refreshBadges()
	local show = usingGamepad()
	for _, image in badges do
		image.Visible = show
	end
end

local function onShortcut(_, state: Enum.UserInputState, input: InputObject)
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.DPadUp then
		requestBike:FireServer()
	elseif key == Enum.KeyCode.DPadLeft then
		refreshGarage()
		toggle(garagePanel)
	elseif key == Enum.KeyCode.DPadRight then
		refreshMissions()
		toggle(missionsPanel)
	elseif key == Enum.KeyCode.DPadDown then
		toggleMap()
	elseif key == Enum.KeyCode.ButtonL1 then
		refreshDaily()
		toggle(dailyPanel)
	end
	return Enum.ContextActionResult.Sink
end

local function onClose(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		for _, frame in panels do
			frame.Visible = false
		end
	end
	return Enum.ContextActionResult.Sink
end

local function visibleChain(object: Instance, root: Instance): boolean
	local current: Instance? = object
	while current and current ~= root do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end
	return true
end

-- Le bouton le plus haut du panneau (puis le plus à gauche), sans compter la croix de fermeture.
local function firstButton(root: Instance): GuiObject?
	local best: GuiObject? = nil
	for _, object in root:GetDescendants() do
		if object:IsA("GuiButton") and object.Name ~= "Fermer" and object.Selectable and visibleChain(object, root) then
			local pos = object.AbsolutePosition
			if not best then
				best = object
			else
				local bestPos = best.AbsolutePosition
				if pos.Y < bestPos.Y - 2 or (math.abs(pos.Y - bestPos.Y) <= 2 and pos.X < bestPos.X) then
					best = object
				end
			end
		end
	end
	return best
end

local function onPanelsChanged()
	local open: Frame? = nil
	for _, frame in panels do
		if frame.Visible then
			open = frame
		end
	end
	if open then
		ContextActionService:UnbindAction("HudRaccourcis")
		ContextActionService:BindActionAtPriority("HudFermer", onClose, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
		if usingGamepad() then
			local list = open:FindFirstChildOfClass("ScrollingFrame")
			if list then
				list.CanvasPosition = Vector2.zero
			end
			task.defer(function()
				if open.Visible then
					GuiService.SelectedObject = firstButton(open)
				end
			end)
		end
	else
		ContextActionService:UnbindAction("HudFermer")
		ContextActionService:BindActionAtPriority(
			"HudRaccourcis",
			onShortcut,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.DPadUp,
			Enum.KeyCode.DPadLeft,
			Enum.KeyCode.DPadRight,
			Enum.KeyCode.DPadDown,
			Enum.KeyCode.ButtonL1
		)
		local selected = GuiService.SelectedObject
		if selected then
			for _, frame in panels do
				if selected:IsDescendantOf(frame) then
					GuiService.SelectedObject = nil
				end
			end
		end
	end
end

for _, frame in panels do
	frame:GetPropertyChangedSignal("Visible"):Connect(onPanelsChanged)
end
UserInputService.LastInputTypeChanged:Connect(refreshBadges)
onPanelsChanged()
refreshBadges()

-- Bandeau quand rien n'est sauvegardé (Studio sans accès aux API).
local notSaved = text({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -146),
	Size = UDim2.fromOffset(520, 22),
	Text = "Mode test : tes données ne sont pas sauvegardées.",
	TextColor3 = KIND_COLORS.warning,
	Visible = false,
	Parent = gui,
})
local function refreshNotSaved()
	notSaved.Visible = player:GetAttribute("DataNotSaved") == true
end
player:GetAttributeChangedSignal("DataNotSaved"):Connect(refreshNotSaved)

-- Boucle d'affichage : chrono, distance, compteur, carte, nom de la rue (10 fois par seconde suffit).
local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.1 then
		return
	end
	elapsed = 0
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local now = Workspace:GetServerTimeNow()

	if speedo.Visible then
		local speed = player:GetAttribute("DriveSpeed")
		local boost = player:GetAttribute("DriveBoost")
		speedText.Text = tostring(math.floor(if type(speed) == "number" then speed else 0))
		boostFill.Size = UDim2.fromScale(math.clamp(if type(boost) == "number" then boost else 1, 0, 1), 1)
		boostFill.BackgroundColor3 = if player:GetAttribute("DriveBoosting") then COLORS.gold else COLORS.orange
	end

	if objective.Visible then
		local target = player:GetAttribute("MissionTarget")
		local progress = tostring(player:GetAttribute("MissionProgress") or "")
		local distance = if root and typeof(target) == "Vector3" then Format.distance((root.Position - target).Magnitude) else ""
		objectiveInfo.Text = if progress ~= "" then `{progress}  ·  à {distance}` else distance
		local deadline = player:GetAttribute("MissionDeadline")
		local start = player:GetAttribute("MissionStart")
		if type(deadline) == "number" and deadline > 0 then
			local left = deadline - now
			objectiveTimer.Text = Format.time(math.max(0, left))
			objectiveTimer.TextColor3 = if left > 15 then COLORS.text elseif left > 0 then KIND_COLORS.warning else COLORS.red
		elseif type(start) == "number" and start > 0 then
			objectiveTimer.Text = Format.time(now - start)
			objectiveTimer.TextColor3 = COLORS.text
		else
			objectiveTimer.Text = ""
		end
	end

	if root then
		locationLabel.Text = City.locate(root.Position)
		arrow.Position = mapPoint(root.Position)
		local look = root.CFrame.LookVector
		arrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
	end
	local target = player:GetAttribute("MissionTarget")
	local kind = player:GetAttribute("MissionKind")
	targetDot.Visible = (kind == "delivery" or kind == "race") and typeof(target) == "Vector3"
	if targetDot.Visible then
		targetDot.Position = mapPoint(target)
		targetDot.BackgroundColor3 = if kind == "race" then Color3.fromRGB(60, 200, 255) else COLORS.gold
	end

	for _, other in Players:GetPlayers() do
		if other ~= player then
			local dot = otherDots[other]
			if not dot then
				dot = mapDot(Color3.fromRGB(240, 240, 240), 8, 3)
				otherDots[other] = dot
			end
			local otherCharacter = other.Character
			local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
			dot.Visible = otherRoot ~= nil
			if otherRoot then
				dot.Position = mapPoint(otherRoot.Position)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(other)
	local dot = otherDots[other]
	if dot then
		dot:Destroy()
		otherDots[other] = nil
	end
end)

local camera = Workspace.CurrentCamera
if camera then
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
end
updateScale()
refreshMoney()
refreshGarage()
refreshObjective()
refreshBikeButton()
refreshNotSaved()

task.delay(2, function()
	toast(`Bienvenue à {City.NAME} ! Appuie sur « Moto » pour faire venir ta moto.`, "success")
	task.wait(1.5)
	toast("Ouvre « Missions » pour gagner de l'argent : livraisons et courses.", "info")
end)
