-- StarterPlayer/StarterPlayerScripts/Client/Hud (LocalScript)
-- Construit toute l'interface en code : pièces, rebirths, boutique de pioches, rebirth, achat en Robux,
-- notifications. Le client affiche les attributs que le serveur pose sur le Player et n'envoie que des
-- intentions (« acheter la pioche Fer ») que le serveur vérifie.
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestPurchase = Remotes:WaitForChild("RequestPurchase") :: RemoteEvent
local requestEquip = Remotes:WaitForChild("RequestEquip") :: RemoteEvent
local requestRebirth = Remotes:WaitForChild("RequestRebirth") :: RemoteEvent
local purchaseGranted = Remotes:WaitForChild("PurchaseGranted") :: RemoteEvent
local notifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local minedRemote = Remotes:WaitForChild("Mined") :: RemoteEvent

local COLORS = {
	panel = Color3.fromRGB(30, 32, 44),
	panelLight = Color3.fromRGB(50, 54, 72),
	text = Color3.fromRGB(255, 255, 255),
	muted = Color3.fromRGB(185, 190, 210),
	gold = Color3.fromRGB(255, 205, 70),
	green = Color3.fromRGB(65, 180, 85),
	blue = Color3.fromRGB(60, 130, 220),
	purple = Color3.fromRGB(145, 85, 225),
	orange = Color3.fromRGB(235, 140, 45),
	red = Color3.fromRGB(215, 65, 65),
	grey = Color3.fromRGB(95, 100, 115),
}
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
		target[key] = value
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	return instance
end

local function corner(scale: number)
	return create("UICorner", { CornerRadius = UDim.new(scale, 0) })
end

local function padding(scale: number)
	local p = UDim.new(scale, 0)
	return create("UIPadding", { PaddingTop = p, PaddingBottom = p, PaddingLeft = p, PaddingRight = p })
end

local function maxText(size: number)
	return create("UITextSizeConstraint", { MaxTextSize = size })
end

local function withDefaults(defaults: { [string]: any }, props: { [string]: any })
	for key, value in props do
		defaults[key] = value
	end
	return defaults
end

local function text(props: { [string]: any }, maxSize: number)
	return create("TextLabel", withDefaults({
		BackgroundTransparency = 1,
		Font = BODY_FONT,
		TextColor3 = COLORS.text,
		TextScaled = true,
		TextStrokeTransparency = 0.6,
	}, props), { maxText(maxSize) })
end

-- Bouton avec un petit effet d'appui (sur un UIScale, pour ne pas gêner les layouts).
local function button(props: { [string]: any }, maxSize: number)
	local scale = create("UIScale", {})
	local b = create("TextButton", withDefaults({
		AutoButtonColor = true,
		BackgroundColor3 = COLORS.grey,
		Font = TITLE_FONT,
		TextColor3 = COLORS.text,
		TextScaled = true,
		TextStrokeTransparency = 0.5,
	}, props), {
		corner(0.25),
		maxText(maxSize),
		padding(0.08),
		create("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Color3.new(0, 0, 0),
			Thickness = 2,
			Transparency = 0.5,
		}),
		scale,
	})
	local press = TweenService:Create(
		scale,
		TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), -- joue puis revient
		{ Scale = 0.92 }
	)
	b.Activated:Connect(function()
		press:Play()
	end)
	return b
end

local function isGamepad(): boolean
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
end

local function ownedSet(): { [string]: boolean }
	local set = {}
	local raw = player:GetAttribute("Owned")
	if type(raw) == "string" then
		for _, id in string.split(raw, ",") do
			if id ~= "" then
				set[id] = true
			end
		end
	end
	return set
end

-- Écran ------------------------------------------------------------------------------------------

local screen = create("ScreenGui", {
	Name = "Hud",
	ResetOnSpawn = false, -- l'interface survit à la mort du personnage
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

-- Compteur de pièces, rebirths et barre de progression vers le prochain rebirth (en haut à gauche).
local statsFrame = create("Frame", {
	Name = "Stats",
	Position = UDim2.fromScale(0.012, 0.02),
	Size = UDim2.fromScale(0.25, 0.16),
	BackgroundColor3 = COLORS.panel,
	BackgroundTransparency = 0.15,
}, {
	corner(0.12),
	padding(0.04),
	create("UIAspectRatioConstraint", { AspectRatio = 2.6 }),
	create("UISizeConstraint", { MinSize = Vector2.new(180, 70), MaxSize = Vector2.new(340, 131) }),
})
statsFrame.Parent = screen

local coinsLabel = text({
	Name = "Coins",
	Size = UDim2.fromScale(1, 0.45),
	Font = TITLE_FONT,
	Text = "Chargement...",
	TextColor3 = COLORS.gold,
	TextXAlignment = Enum.TextXAlignment.Left,
}, 40)
coinsLabel.Parent = statsFrame

local rebirthLabel = text({
	Name = "Rebirths",
	Position = UDim2.fromScale(0, 0.47),
	Size = UDim2.fromScale(1, 0.24),
	Text = "",
	TextColor3 = COLORS.muted,
	TextXAlignment = Enum.TextXAlignment.Left,
}, 22)
rebirthLabel.Parent = statsFrame

local progressBack = create("Frame", {
	Name = "RebirthProgress",
	Position = UDim2.fromScale(0, 0.76),
	Size = UDim2.fromScale(1, 0.24),
	BackgroundColor3 = COLORS.panelLight,
}, { corner(0.5) })
progressBack.Parent = statsFrame
local progressFill = create("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = COLORS.purple,
}, { corner(0.5) })
progressFill.Parent = progressBack
local progressText = text({ Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 2 }, 18)
progressText.Parent = progressBack

-- Boutons du menu (à gauche, au milieu de l'écran).
local menu = create("Frame", {
	Name = "Menu",
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.fromScale(0.012, 0.5),
	Size = UDim2.fromScale(0.14, 0.36),
	BackgroundTransparency = 1,
}, {
	create("UIListLayout", {
		Padding = UDim.new(0.04, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}),
	create("UISizeConstraint", { MinSize = Vector2.new(110, 120), MaxSize = Vector2.new(220, 250) }),
})
menu.Parent = screen

local shopButton = button({
	Name = "Shop",
	LayoutOrder = 1,
	Size = UDim2.fromScale(1, 0.29),
	BackgroundColor3 = COLORS.orange,
	Text = "Pioches",
}, 30)
shopButton.Parent = menu

local rebirthButton = button({
	Name = "Rebirth",
	LayoutOrder = 2,
	Size = UDim2.fromScale(1, 0.29),
	BackgroundColor3 = COLORS.purple,
	Text = "Rebirth",
}, 30)
rebirthButton.Parent = menu

local product = Config.products[1]
if product then
	local robuxButton = button({
		Name = "BuyCoins",
		LayoutOrder = 3,
		Size = UDim2.fromScale(1, 0.29),
		BackgroundColor3 = COLORS.green,
		Text = `{product.label}\n{product.robux} R$`,
	}, 24)
	robuxButton.Parent = menu
	robuxButton.Activated:Connect(function()
		-- La fenêtre d'achat de Roblox s'ouvre ; c'est le serveur (ProcessReceipt) qui accorde les pièces.
		MarketplaceService:PromptProductPurchase(player, product.id)
	end)
end

-- Fenêtres (une seule ouverte à la fois) ----------------------------------------------------------

local panels = {}
local panelScales = {}
local firstButtons = {}
local openPanel = nil

local function setOpen(target)
	for _, frame in panels do
		frame.Visible = frame == target
	end
	openPanel = target
	if target then
		local scale = panelScales[target]
		scale.Scale = 0.85
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		if isGamepad() and firstButtons[target] then
			GuiService.SelectedObject = firstButtons[target]
		end
	end
end

local function toggle(target)
	setOpen(if openPanel == target then nil else target)
end

local function makePanel(name: string, title: string, aspect: number)
	local scale = create("UIScale", {})
	local frame = create("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.7, 0.8), -- plafonné par UISizeConstraint sur grand écran
		BackgroundColor3 = COLORS.panel,
		Visible = false,
	}, {
		corner(0.05),
		create("UIAspectRatioConstraint", { AspectRatio = aspect }),
		create("UISizeConstraint", { MaxSize = Vector2.new(640, 480) }),
		create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = COLORS.panelLight, Thickness = 3 }),
		scale,
	})
	local titleLabel = text({
		Position = UDim2.fromScale(0.05, 0.04),
		Size = UDim2.fromScale(0.75, 0.12),
		Font = TITLE_FONT,
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, 36)
	titleLabel.Parent = frame
	local close = button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.96, 0.04),
		Size = UDim2.fromScale(0.12, 0.12),
		BackgroundColor3 = COLORS.red,
		Text = "X",
	}, 28)
	create("UIAspectRatioConstraint", { AspectRatio = 1 }).Parent = close
	close.Parent = frame
	close.Activated:Connect(function()
		setOpen(nil)
	end)
	local content = create("Frame", {
		Name = "Content",
		Position = UDim2.fromScale(0.05, 0.2),
		Size = UDim2.fromScale(0.9, 0.75),
		BackgroundTransparency = 1,
	})
	content.Parent = frame
	frame.Parent = screen
	table.insert(panels, frame)
	panelScales[frame] = scale
	return frame, content
end

-- Boutique de pioches : une ligne par pioche, dans l'ordre de GameConfig.
local shopPanel, shopContent = makePanel("ShopPanel", "Pioches", 1.35)
create("UIListLayout", { Padding = UDim.new(0.03, 0), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = shopContent

local rowButtons: { [string]: TextButton } = {}
for index, pickaxe in Config.pickaxes do
	local row = create("Frame", {
		Name = pickaxe.id,
		LayoutOrder = index,
		Size = UDim2.fromScale(1, 0.22),
		BackgroundColor3 = COLORS.panelLight,
	}, { corner(0.2) })
	local swatch = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.02, 0.5),
		Size = UDim2.fromScale(0.12, 0.7),
		BackgroundColor3 = Rules.color(pickaxe.color),
	}, { corner(0.3), create("UIAspectRatioConstraint", { AspectRatio = 1 }) })
	swatch.Parent = row
	local nameLabel = text({
		Position = UDim2.fromScale(0.16, 0.08),
		Size = UDim2.fromScale(0.48, 0.5),
		Text = pickaxe.name,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, 26)
	nameLabel.Parent = row
	local infoLabel = text({
		Position = UDim2.fromScale(0.16, 0.56),
		Size = UDim2.fromScale(0.48, 0.36),
		Font = Enum.Font.GothamMedium,
		Text = `Puissance {pickaxe.power}`,
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, 18)
	infoLabel.Parent = row
	local action = button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.98, 0.5),
		Size = UDim2.fromScale(0.32, 0.72),
		Text = "",
	}, 24)
	action.Parent = row
	action.Activated:Connect(function()
		if not ownedSet()[pickaxe.id] then
			requestPurchase:FireServer(pickaxe.id)
		elseif player:GetAttribute("Equipped") ~= pickaxe.id then
			requestEquip:FireServer(pickaxe.id)
		end
	end)
	rowButtons[pickaxe.id] = action
	if index == 1 then
		firstButtons[shopPanel] = action
	end
	row.Parent = shopContent
end

-- Fenêtre de rebirth.
local rebirthPanel, rebirthContent = makePanel("RebirthPanel", "Rebirth", 1.5)
local rebirthInfo = text({
	Size = UDim2.fromScale(1, 0.62),
	Font = Enum.Font.GothamMedium,
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, 26)
rebirthInfo.Parent = rebirthContent
local rebirthConfirm = button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromScale(0.6, 0.28),
	BackgroundColor3 = COLORS.purple,
	Text = "Faire un rebirth",
}, 30)
rebirthConfirm.Parent = rebirthContent
firstButtons[rebirthPanel] = rebirthConfirm
rebirthConfirm.Activated:Connect(function()
	local coins = player:GetAttribute("Coins") or 0
	local rebirths = player:GetAttribute("Rebirths") or 0
	if coins >= Rules.rebirthCost(rebirths) then
		requestRebirth:FireServer() -- le serveur revérifie le prix
		setOpen(nil)
	end
end)

shopButton.Activated:Connect(function()
	toggle(shopPanel)
end)
rebirthButton.Activated:Connect(function()
	toggle(rebirthPanel)
end)

-- Notifications (au-dessus de la barre d'outils) -----------------------------------------------

local toastHolder = create("Frame", {
	Name = "Toasts",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 0.85),
	Size = UDim2.fromScale(0.42, 0.22),
	BackgroundTransparency = 1,
}, {
	create("UIListLayout", {
		Padding = UDim.new(0.04, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}),
})
toastHolder.Parent = screen

local toasts = {}
local toastOrder = 0
local function toast(message: string, kind: string?)
	toastOrder += 1
	local label = text({
		LayoutOrder = toastOrder,
		Size = UDim2.fromScale(1, 0.3),
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.2,
		Text = message,
		TextColor3 = KIND_COLORS[kind or "info"] or COLORS.text,
	}, 24)
	corner(0.3).Parent = label
	create("UIPadding", { PaddingLeft = UDim.new(0.03, 0), PaddingRight = UDim.new(0.03, 0) }).Parent = label
	label.Parent = toastHolder
	table.insert(toasts, label)
	while #toasts > MAX_TOASTS do
		table.remove(toasts, 1):Destroy()
	end
	task.delay(3, function()
		if not label.Parent then
			return
		end
		local fade = TweenService:Create(label, TweenInfo.new(0.4), {
			BackgroundTransparency = 1,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		fade:Play()
		fade.Completed:Wait()
		local index = table.find(toasts, label)
		if index then
			table.remove(toasts, index)
		end
		label:Destroy()
	end)
end

-- Bandeau affiché quand la progression n'est pas sauvegardée (Studio sans accès aux API).
local banner = text({
	Name = "NotSavedBanner",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.01),
	Size = UDim2.fromScale(0.5, 0.045),
	BackgroundColor3 = COLORS.red,
	BackgroundTransparency = 0.25,
	Text = "Mode test : la progression n'est pas sauvegardée (voir le README)",
	Visible = false,
}, 20)
corner(0.3).Parent = banner
banner.Parent = screen

-- Affichage à partir des attributs du serveur ----------------------------------------------------

local function render()
	local coins = player:GetAttribute("Coins")
	if type(coins) ~= "number" then
		coinsLabel.Text = "Chargement..."
		return
	end
	local rebirths = player:GetAttribute("Rebirths") or 0
	local equipped = player:GetAttribute("Equipped")
	local owned = ownedSet()
	local multiplier = Rules.multiplier(rebirths)
	local cost = Rules.rebirthCost(rebirths)
	local progress = math.clamp(coins / cost, 0, 1)
	local ready = coins >= cost

	coinsLabel.Text = `{Format.abbreviate(coins)} pièces`
	rebirthLabel.Text = `Rebirths : {rebirths}  ·  gains ×{Format.multiplier(multiplier)}`
	progressFill.Size = UDim2.fromScale(progress, 1)
	progressText.Text = if ready then "Rebirth prêt !" else `Rebirth : {math.floor(progress * 100)} %`
	rebirthButton.Text = if ready then "Rebirth !" else "Rebirth"

	for _, pickaxe in Config.pickaxes do
		local action = rowButtons[pickaxe.id]
		if equipped == pickaxe.id then
			action.Text = "Équipée"
			action.BackgroundColor3 = COLORS.grey
		elseif owned[pickaxe.id] then
			action.Text = "Équiper"
			action.BackgroundColor3 = COLORS.blue
		elseif coins >= pickaxe.price then
			action.Text = `Acheter : {Format.abbreviate(pickaxe.price)}`
			action.BackgroundColor3 = COLORS.green
		else
			action.Text = `{Format.abbreviate(pickaxe.price)} pièces`
			action.BackgroundColor3 = COLORS.grey
		end
	end

	local nextMultiplier = Format.multiplier(Rules.multiplier(rebirths + 1))
	rebirthInfo.Text = `Rebirth n°{rebirths + 1}\nPrix : {Format.abbreviate(cost)} pièces\n`
		.. `Gains : ×{nextMultiplier} au lieu de ×{Format.multiplier(multiplier)}\n`
		.. "Tes pièces et tes pioches repartent de zéro."
	if ready then
		rebirthConfirm.Text = "Faire un rebirth"
		rebirthConfirm.BackgroundColor3 = COLORS.purple
	else
		rebirthConfirm.Text = `Encore {Format.abbreviate(math.ceil(cost - coins))} pièces`
		rebirthConfirm.BackgroundColor3 = COLORS.grey
	end
end

local function renderBanner()
	banner.Visible = player:GetAttribute("DataNotSaved") == true
end

for _, attribute in { "Coins", "Rebirths", "Equipped", "Owned" } do
	player:GetAttributeChangedSignal(attribute):Connect(render)
end
player:GetAttributeChangedSignal("DataNotSaved"):Connect(renderBanner)

notifyRemote.OnClientEvent:Connect(function(message: string, kind: string?)
	toast(message, kind)
end)

purchaseGranted.OnClientEvent:Connect(function(productId: number)
	local granted = Rules.product(productId)
	toast(if granted then `Merci ! {granted.label}` else "Merci pour ton achat !", "success")
end)

-- « +12 » qui s'envole à côté du compteur à chaque coup de pioche réussi.
minedRemote.OnClientEvent:Connect(function(_rock, amount: number)
	if type(amount) ~= "number" then
		return
	end
	local pop = text({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(1.04, 0.25),
		Size = UDim2.fromScale(0.45, 0.35),
		Font = TITLE_FONT,
		Text = `+{Format.gain(amount)}`,
		TextColor3 = COLORS.gold,
		TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, 30)
	pop.Parent = statsFrame
	local rise = TweenService:Create(pop, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(1.04, -0.15),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	rise:Play()
	rise.Completed:Once(function()
		pop:Destroy()
	end)
end)

render()
renderBanner()
screen.Parent = playerGui -- en dernier : l'interface apparaît d'un coup, déjà remplie
