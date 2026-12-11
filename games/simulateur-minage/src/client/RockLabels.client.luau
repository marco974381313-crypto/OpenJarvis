-- StarterPlayer/StarterPlayerScripts/Client/RockLabels (LocalScript)
-- Affiche au-dessus de chaque rocher son nom, ses points de vie, et ce qui manque pour le miner :
-- des rebirths si sa zone est verrouillée, sinon une meilleure pioche. Le serveur ne pose que des attributs (Hp, MaxHp, Broken, RockType) ;
-- les étiquettes sont créées ici, côté client. Marche aussi avec StreamingEnabled : les rochers qui
-- arrivent ou repartent sont suivis par leurs tags.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))

local ROCK_TAG = "Rock"
local OK_COLOR = Color3.fromRGB(255, 255, 255)
local LOCKED_COLOR = Color3.fromRGB(255, 110, 110)

type Label = { update: () -> (), connections: { RBXScriptConnection }, gui: BillboardGui }
local labels: { [Instance]: Label } = {}

local function detach(instance: Instance)
	local label = labels[instance]
	if not label then
		return
	end
	labels[instance] = nil
	for _, connection in label.connections do
		connection:Disconnect()
	end
	label.gui:Destroy()
end

local function attach(instance: Instance)
	if labels[instance] or not instance:IsA("BasePart") then
		return
	end
	local rock = instance
	local info = Rules.rock(rock:GetAttribute("RockType"))
	if not info then
		return
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "RockLabel"
	gui.Adornee = rock
	gui.Size = UDim2.fromScale(5, 1.5) -- en studs pour un BillboardGui : l'étiquette rapetisse avec la distance
	gui.StudsOffset = Vector3.new(0, rock.Size.Y / 2 + 1.5, 0)
	gui.MaxDistance = 50
	gui.LightInfluence = 0

	local nameLabel = Instance.new("TextLabel")
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.fromScale(1, 0.5)
	nameLabel.Font = Enum.Font.FredokaOne
	nameLabel.TextScaled = true
	nameLabel.TextStrokeTransparency = 0.3
	nameLabel.Parent = gui

	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.fromScale(0.5, 0.58)
	bar.Size = UDim2.fromScale(0.8, 0.36)
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	bar.BackgroundTransparency = 0.2
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0.5, 0)
	barCorner.Parent = bar
	bar.Parent = gui

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Rules.color(info.color):Lerp(Color3.new(1, 1, 1), 0.35)
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill
	fill.Parent = bar

	local hpLabel = Instance.new("TextLabel")
	hpLabel.BackgroundTransparency = 1
	hpLabel.Size = UDim2.fromScale(1, 1)
	hpLabel.ZIndex = 2
	hpLabel.Font = Enum.Font.GothamBold
	hpLabel.TextColor3 = Color3.new(1, 1, 1)
	hpLabel.TextScaled = true
	hpLabel.TextStrokeTransparency = 0.4
	hpLabel.Parent = bar

	local fillTween: Tween? = nil
	local function update()
		local hp = rock:GetAttribute("Hp") or 0
		local maxHp = rock:GetAttribute("MaxHp") or info.hp
		gui.Enabled = rock:GetAttribute("Broken") ~= true
		local ratio = if maxHp > 0 then math.clamp(hp / maxHp, 0, 1) else 0
		if fillTween then
			fillTween:Cancel()
		end
		fillTween = TweenService:Create(fill, TweenInfo.new(0.12), { Size = UDim2.fromScale(ratio, 1) })
		fillTween:Play()
		hpLabel.Text = `{Format.abbreviate(math.ceil(hp))} / {Format.abbreviate(maxHp)}`

		local rebirths = player:GetAttribute("Rebirths") or 0
		if Rules.canMine(player:GetAttribute("Equipped"), info.id, rebirths) then
			nameLabel.Text = info.name
			nameLabel.TextColor3 = OK_COLOR
		elseif not Rules.unlocked(info, rebirths) then
			nameLabel.Text = `{info.name} · {Format.rebirths(Rules.rebirthsNeeded(info))} requis`
			nameLabel.TextColor3 = LOCKED_COLOR
		else
			local needed = Rules.pickaxe(info.minPickaxe)
			nameLabel.Text = if needed then `{info.name} · {needed.name} requise` else info.name
			nameLabel.TextColor3 = LOCKED_COLOR
		end
	end

	labels[rock] = {
		update = update,
		gui = gui,
		connections = {
			rock:GetAttributeChangedSignal("Hp"):Connect(update),
			rock:GetAttributeChangedSignal("Broken"):Connect(update),
		},
	}
	update()
	gui.Parent = rock
end

for _, rock in CollectionService:GetTagged(ROCK_TAG) do
	attach(rock)
end
CollectionService:GetInstanceAddedSignal(ROCK_TAG):Connect(attach)
CollectionService:GetInstanceRemovedSignal(ROCK_TAG):Connect(detach)

-- Changer de pioche ou faire un rebirth change les rochers « verrouillés ».
local function updateAll()
	for _, label in labels do
		label.update()
	end
end
player:GetAttributeChangedSignal("Equipped"):Connect(updateAll)
player:GetAttributeChangedSignal("Rebirths"):Connect(updateAll)
