-- ServerScriptService/Server/Services/Mining (ModuleScript)
-- Le minage est décidé par le serveur : Tool.Activated se déclenche aussi côté serveur quand le joueur
-- clique, donc le client n'a aucun remote à appeler et ne peut pas annoncer de dégâts ni de gains.
-- Le serveur vérifie le délai entre deux coups, la pioche équipée, la distance, le niveau de pioche
-- et les rebirths demandés par la zone : les barrières des zones ne sont qu'une aide visuelle côté client.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GameConfig"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))
local Economy = require(script.Parent.Economy)
local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)

local ROCK_TAG = "Rock"
local COOLDOWN = Config.mining.cooldown
local COOLDOWN_TOLERANCE = 0.05 -- les clics arrivent avec un peu de gigue réseau
local RANGE = Config.mining.range -- distance au bord du rocher, en studs
local RESPAWN_SECONDS = Config.mining.respawnSeconds
local HINT_INTERVAL = 2.5 -- au plus un message « il te faut... » toutes les 2,5 s

local lastSwing: { [Player]: number } = {}
local lastHint: { [Player]: number } = {}

local Mining = {}

-- Le script Animate par défaut des personnages joue l'animation de coup d'outil
-- quand un StringValue « toolanim » valant « Slash » apparaît dans l'outil tenu.
local function playSwing(tool: Tool)
	local anim = Instance.new("StringValue")
	anim.Name = "toolanim"
	anim.Value = "Slash"
	anim.Parent = tool
	Debris:AddItem(anim, 1)
end

-- Renvoie le meilleur rocher minable à portée, et sinon le rocher à portée qui demande une meilleure
-- pioche ou plus de rebirths.
local function findTarget(root: BasePart, pickaxeId: string, rebirths: number): (BasePart?, BasePart?)
	local best, bestScore = nil, math.huge
	local blocked, blockedScore = nil, math.huge
	local look = root.CFrame.LookVector
	for _, rock in CollectionService:GetTagged(ROCK_TAG) do
		if not rock:IsA("BasePart") or rock:GetAttribute("Broken") then
			continue
		end
		local offset = rock.Position - root.Position
		local distance = offset.Magnitude
		if distance > RANGE + math.max(rock.Size.X, rock.Size.Z) / 2 then
			continue
		end
		-- Les rochers devant le joueur passent avant ceux qui sont derrière lui.
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local facing = if flat.Magnitude > 0.01 then look:Dot(flat.Unit) else 1
		local score = distance - facing * 4
		if Rules.canMine(pickaxeId, rock:GetAttribute("RockType"), rebirths) then
			if score < bestScore then
				best, bestScore = rock, score
			end
		elseif score < blockedScore then
			blocked, blockedScore = rock, score
		end
	end
	return best, blocked
end

local function breakRock(rock: BasePart)
	rock:SetAttribute("Broken", true)
	rock.Transparency = 1
	rock.CanCollide = false
	rock.CanQuery = false
	task.delay(RESPAWN_SECONDS, function()
		if rock.Parent then
			rock:SetAttribute("Hp", rock:GetAttribute("MaxHp"))
			rock.Transparency = 0
			rock.CanCollide = true
			rock.CanQuery = true
			rock:SetAttribute("Broken", false)
		end
	end)
end

local function hint(player: Player, rock: BasePart, rebirths: number, now: number)
	if now - (lastHint[player] or -math.huge) < HINT_INTERVAL then
		return
	end
	lastHint[player] = now
	local rockInfo = Rules.rock(rock:GetAttribute("RockType"))
	if not rockInfo then
		return
	end
	if not Rules.unlocked(rockInfo, rebirths) then
		local needed = Format.rebirths(Rules.rebirthsNeeded(rockInfo))
		Remotes.notify(player, `Il te faut {needed} pour miner dans cette zone.`, "warning")
		return
	end
	local needed = Rules.pickaxe(rockInfo.minPickaxe)
	if needed then
		Remotes.notify(player, `Il te faut la {string.lower(needed.name)} pour ce rocher.`, "warning")
	end
end

-- Appelé par Pickaxes quand un joueur clique avec sa pioche.
function Mining.swing(player: Player, tool: Tool)
	local now = os.clock()
	if now - (lastSwing[player] or -math.huge) < COOLDOWN - COOLDOWN_TOLERANCE then
		return
	end
	local data = PlayerData.get(player)
	local character = player.Character
	if not data or not character or tool.Parent ~= character then
		return
	end
	local pickaxeId = tool:GetAttribute("PickaxeId")
	local pickaxe = Rules.pickaxe(pickaxeId)
	if not pickaxe or pickaxeId ~= data.equipped then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end

	lastSwing[player] = now
	playSwing(tool)

	local rock, blocked = findTarget(root, pickaxe.id, data.rebirths)
	if not rock then
		if blocked then
			hint(player, blocked, data.rebirths, now)
		end
		return
	end
	local rockInfo = Rules.rock(rock:GetAttribute("RockType"))
	local hp = rock:GetAttribute("Hp")
	if not rockInfo or type(hp) ~= "number" or hp <= 0 then
		return
	end

	-- Chaque coup rapporte ses dégâts complets, même s'il casse le rocher : sinon la Force de frappe
	-- ne servirait plus à rien dès qu'un coup suffit à casser un rocher. Les PV ne fixent que le nombre de coups.
	local damage = pickaxe.power * Rules.damageMultiplier(data.upgrades)
	local reward = damage * rockInfo.coinsPerDamage * Rules.multiplier(data.rebirths)
	hp = math.max(hp - damage, 0)
	rock:SetAttribute("Hp", hp)
	Economy.grant(player, reward)
	Remotes.Mined:FireClient(player, rock, reward)
	if hp <= 0 then
		breakRock(rock)
	end
end

function Mining.start()
	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
		lastHint[player] = nil
	end)
end

return Mining
