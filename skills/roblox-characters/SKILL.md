---
name: roblox-characters
description: "Programmer les personnages des joueurs et les PNJ dans Roblox. Couvre le cycle de vie du personnage (CharacterAdded, CharacterAppearanceLoaded, Died, réapparition et LoadCharacter), les propriétés et états du Humanoid, la vie et les dégâts, R6 ou R15, les animations avec Animator (priorités, propriété des assets, remplacement des animations par défaut), HumanoidDescription et les transformations, StarterCharacter, les déplacements personnalisés et ControllerManager, le pathfinding des PNJ avec PathfindingService, la caméra, et les contrôles de déplacement côté serveur. Utilise cette skill dès que l'utilisateur change la vitesse de marche ou la puissance de saut, crée un sprint, un double saut, une ruée, un étourdissement ou un ragdoll, joue ou remplace des animations, crée des PNJ, ennemis, pets qui suivent ou marchands, change l'avatar des joueurs, gère la mort et la réapparition, ou signale « Failed to load animation », des PNJ saccadés ou des scripts qui cassent après la mort du joueur."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.3.1"
    tags: [roblox, luau, characters, humanoid, animation, npc, pathfinding, gamedev]
---

# Personnages et PNJ Roblox

Objectif : du code de personnage qui survit à la mort et à la réapparition, des animations qui se chargent vraiment, et une autorité claire sur les déplacements entre client et serveur.

Les noms de menus de Studio sont donnés tels qu'ils apparaissent dans l'interface en anglais.

## 1. Le cycle de vie

Le `Character` d'un joueur est un Model reconstruit à chaque apparition. Du code qui récupère `player.Character` une seule fois au démarrage casse après la première mort.

```lua
-- ServerScriptService/CharacterSetup (Script)
local Players = game:GetService("Players")

local function onCharacterAdded(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.WalkSpeed = 20
	humanoid.Died:Connect(function()
		-- récompenser le tueur, faire tomber du butin, etc.
	end)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then -- apparu avant que cette connexion existe
		task.spawn(onCharacterAdded, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
```

- `CharacterAdded` se déclenche avant la fin du chargement des accessoires et vêtements. Utilise `CharacterAppearanceLoaded` quand tu en as besoin, et `WaitForChild` pour toute pièce enfant.
- Côté client : `local character = player.Character or player.CharacterAdded:Wait()`, à récupérer de nouveau à chaque `CharacterAdded`. Les LocalScripts de `StarterCharacterScripts` sont recréés à chaque apparition : ils peuvent simplement utiliser `script.Parent`.
- Réapparition : `Players.RespawnTime` (5 s par défaut). Pour contrôler toi-même l'apparition, mets `Players.CharacterAutoLoads = false` et appelle `player:LoadCharacter()` côté serveur (l'appel bloque).
- Les personnages ne sont pas toujours détruits quand le joueur part, ce qui peut provoquer des fuites de mémoire. Les places récents peuvent activer `Workspace.PlayerCharacterDestroyBehavior`. Sinon, détruis le personnage dans `PlayerRemoving` si ton code garde des références vers lui.
- `Humanoid.RootPart` (normalement `HumanoidRootPart`) est la référence de position. Téléporte avec `character:PivotTo(CFrame.new(position))` côté serveur.

## 2. L'essentiel du Humanoid

| Propriété ou API | Remarques |
|---|---|
| `WalkSpeed` | 16 studs/s par défaut |
| `UseJumpPower`, `JumpPower` / `JumpHeight` | Choisis un seul modèle : `JumpHeight` 7,2 studs ou `JumpPower` 50 sont les valeurs par défaut. Les mélanger explique les « mes changements de saut ne font rien » |
| `Health`, `MaxHealth` | À modifier uniquement côté serveur |
| `TakeDamage(n)` | Respecte le `ForceField`. Modifier `Health` directement l'ignore |
| `HipHeight` | Doit convenir au rig, sinon le personnage flotte ou s'enfonce |
| `Died`, `HealthChanged`, `StateChanged`, `Running` | Événements de cycle de vie et d'état |
| `MoveTo(pos)` + `MoveToFinished` | Marche vers un point. Abandonne au bout d'environ 8 s (renvoie `false`) : rappelle-le pour les longs trajets |
| `ChangeState`, `SetStateEnabled` | Doivent s'exécuter sur la machine **propriétaire** du personnage : le client du joueur pour un personnage joueur, le serveur pour un PNJ appartenant au serveur |
| `BreakJointsOnDeath`, `RequiresNeck` | À régler pour les ragdolls, ou pour autoriser des rigs sans tête |

- La régénération naturelle vient du script `Health` par défaut. Mets ton propre script nommé `Health` dans `StarterCharacterScripts` pour la remplacer ou la désactiver.
- `WalkSpeed` défini par le serveur est répliqué, mais un exploiteur peut changer le sien localement. Fais respecter la vitesse côté serveur (section 7).

## 3. Types de rig

- **R15** : 15 pièces (`UpperTorso`, `LowerTorso`, `LeftUpperArm`, etc.), des animations plus fluides et la mise à l'échelle du corps. **R6** : 6 pièces (`Torso`, `Left Arm`, etc.).
- Du code qui cherche `Torso` casse en R15, et du code qui cherche `UpperTorso` casse en R6. Préfère `HumanoidRootPart` et les API du `Humanoid`, ou distingue les cas avec `humanoid.RigType`.
- Le type de rig, les proportions du corps, le comportement des collisions et les vêtements autorisés se règlent dans les Avatar Settings de Studio (dans Game Settings sur les anciennes versions).

## 4. Animations

```lua
-- LocalScript dans StarterCharacterScripts : joue un salut sur appui de touche, répliqué à tous
local ContextActionService = game:GetService("ContextActionService")

local character = script.Parent
local humanoid = character:WaitForChild("Humanoid") :: Humanoid
local animator = humanoid:WaitForChild("Animator") :: Animator

local waveAnimation = Instance.new("Animation")
waveAnimation.AnimationId = "rbxassetid://0000000000" -- l'ID de ton animation importée
local waveTrack = animator:LoadAnimation(waveAnimation) -- charger UNE fois et réutiliser la piste
waveTrack.Priority = Enum.AnimationPriority.Action

ContextActionService:BindAction("Wave", function(_, state)
	if state == Enum.UserInputState.Begin then
		waveTrack:Play()
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.KeyCode.G, Enum.KeyCode.ButtonY)
```

- **La propriété de l'asset est la cause d'échec n°1** : une animation ne se joue que si l'asset appartient au propriétaire de l'expérience (le même utilisateur, ou le même groupe pour un jeu de groupe). Sinon, tu obtiens « Failed to load animation », ou rien du tout. Réimporte l'animation sous le bon propriétaire.
- Les animations jouées sur **ton propre personnage depuis un LocalScript** sont répliquées automatiquement aux autres joueurs. Joue les animations des PNJ côté serveur, ou sur chaque client pour les foules gourmandes en ressources.
- Ordre des priorités, la plus haute l'emporte : `Action4` > `Action3` > `Action2` > `Action` > `Movement` > `Idle` > `Core`. Une animation personnalisée de faible priorité est écrasée par la marche.
- Charge chaque piste une fois et réutilise-la. Charger à chaque lecture accumule les pistes, et l'Animator avertit au-delà d'un certain nombre.
- `track:GetMarkerReachedSignal("Hit")` synchronise le jeu (moments des dégâts, bruits de pas) avec les marqueurs des images clés.
- **Remplacer les animations par défaut de marche, course, attente ou saut** : copie le LocalScript `Animate` d'un personnage en test dans `StarterCharacterScripts` et change les ID de ses `StringValue > Animation`, ou définis les champs d'animation d'une `HumanoidDescription` (section 5) côté serveur.

## 5. Apparence et transformations

- `HumanoidDescription` contient les parties du corps, les proportions, les accessoires, les vêtements et les animations. Côté serveur : `local desc = humanoid:GetAppliedDescription()`, modifie les champs (`desc.HeadScale = 1.2`, `desc.Shirt = id`), puis `humanoid:ApplyDescription(desc)` (l'appel bloque, entoure-le d'un `pcall`).
- `Players:GetHumanoidDescriptionFromUserId(userId)` copie l'apparence d'un autre utilisateur. `player:LoadCharacterWithHumanoidDescription(desc)` fait apparaître le joueur avec une apparence donnée.
- Un rig personnalisé pour tout le monde : place un Model nommé **`StarterCharacter`** dans `StarterPlayer`, contenant un `Humanoid`, un `HumanoidRootPart` et un `Animator` dans le Humanoid, avec des pièces correctement reliées.
- Transformation en cours de partie : construis le nouveau modèle côté serveur, place-le avec `PivotTo` là où se trouvait l'ancien, définis `player.Character = newModel`, puis détruis l'ancien modèle. Réapplique ensuite le sujet de la caméra et les scripts d'animation si besoin.

## 6. PNJ et pathfinding

Le garde ci-dessous est un modèle complet pour tout PNJ qui patrouille et poursuit les joueurs. Il prend **une décision toutes les 0,1 s, y compris pendant la marche**. Un script construit sur `MoveToFinished:Wait()` ne détecte rien tant que le PNJ n'est pas arrivé au point suivant. Ce garde :

- donne sa physique au serveur, ce qui supprime les saccades (`SetNetworkOwner(nil)`, revérifié à chaque tour et après chaque réapparition) ;
- contourne les murs avec PathfindingService, avec `ComputeAsync` dans un `pcall` et un repli explicite : ligne droite en attendant, puis point de patrouille suivant si un point reste inaccessible ;
- rappelle `MoveTo` à chaque tour, donc son délai d'environ 8 s ne s'écoule jamais, et saute puis recalcule son chemin s'il reste coincé ;
- poursuit sous 30 studs et lâche au-delà de 45 : l'écart évite d'hésiter à la limite ;
- **abandonne une cible inaccessible** (sur un rebord, derrière une grille) quand il ne s'en rapproche plus, puis l'ignore 5 s, au lieu de poursuivre sans fin. Il mesure ce progrès le long du chemin, pas en ligne droite, pour ne pas lâcher une cible accessible pendant un long détour ;
- reste en laisse : il ne se laisse pas attirer à plus de 80 studs de sa patrouille, et s'arrête au contact au lieu de pousser le joueur ;
- réapparaît après sa mort, et gère autant de gardes que tu veux grâce à CollectionService.

```lua
-- ServerScriptService/GuardAI (Script)
-- Chaque garde : un Model avec Humanoid et HumanoidRootPart, le tag CollectionService « Guard »,
-- et un ObjectValue « PatrolPoints » dont Value pointe vers un Folder de parts (P1, P2, P3…).
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")

local DETECT_RANGE = 30 -- commence la poursuite sous cette distance
local LOSE_RANGE = 45 -- lâche la cible au-delà
local CONTACT_RANGE = 4 -- au contact : c'est ici qu'une attaque infligerait ses dégâts, côté serveur
local LEASH_RANGE = 80 -- distance maximale à son prochain point de patrouille pendant une poursuite
local PATROL_SPEED = 8
local CHASE_SPEED = 18 -- au-dessus des 16 d'un joueur, sinon le garde est toujours semé
local TICK = 0.1 -- une décision toutes les 0,1 s
local REPATH_INTERVAL = 0.5 -- délai minimal entre deux calculs de chemin
local GIVE_UP_AFTER = 4 -- secondes sans se rapprocher de la cible, ou sans atteindre un point de patrouille
local IGNORE_FOR = 5 -- secondes pendant lesquelles une cible abandonnée est ignorée
local STUCK_AFTER = 1.5 -- secondes sans bouger : saut puis nouveau chemin
local PATROL_TIMEOUT = 60 -- secondes au plus pour atteindre un point de patrouille
local RESPAWN_DELAY = 5

local function aliveRoot(character: Model?): BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function patrolPoints(guard: Model): { BasePart }
	local link = guard:FindFirstChild("PatrolPoints")
	local folder = if link and link:IsA("ObjectValue") then link.Value else nil
	local points = {}
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") then
				table.insert(points, child)
			end
		end
		table.sort(points, function(a, b) -- P1, P2, P3, P4 (au-delà de 9 points, nomme-les P01, P02…)
			return a.Name < b.Name
		end)
	end
	return points
end

local function runGuard(guard: Model, template: Model)
	local humanoid = guard:WaitForChild("Humanoid") :: Humanoid
	local root = guard:WaitForChild("HumanoidRootPart") :: BasePart
	local points = patrolPoints(guard)
	if #points == 0 then
		warn(`{guard:GetFullName()} : aucun point de patrouille (ObjectValue « PatrolPoints » manquant ou vide)`)
		return
	end

	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
	local waypoints: { PathWaypoint } = {}
	local waypointIndex = 1
	local jumpedAt = 0
	local goal: Vector3? = nil
	local lastPathTime = -math.huge
	local pathFailedSince: number? = nil
	local lastPosition, lastMoveCheck = root.Position, os.clock()

	local state = "patrol"
	local patrolIndex = 1
	local patrolStarted = os.clock()
	local target: Player? = nil
	local checkpointTime, checkpointDistance = 0, 0
	local ignoredUntil: { [Player]: number } = {}

	local blockedConn = path.Blocked:Connect(function(blockedIndex)
		if blockedIndex >= waypointIndex then
			waypoints = {} -- un obstacle est apparu sur la suite du chemin : on recalcule
		end
	end)

	local function computePath(to: Vector3)
		lastPathTime = os.clock()
		local ok = pcall(path.ComputeAsync, path, root.Position, to)
		if ok and path.Status == Enum.PathStatus.Success then
			waypoints, waypointIndex, goal, pathFailedSince = path:GetWaypoints(), 2, to, nil
		else
			waypoints, goal = {}, nil
			pathFailedSince = pathFailedSince or os.clock()
		end
	end

	local function checkStuck()
		local now = os.clock()
		if now - lastMoveCheck < STUCK_AFTER then
			return
		end
		if (root.Position - lastPosition).Magnitude < 1 then
			humanoid.Jump = true -- coincé contre un mur ou une marche : saute
			waypoints = {} -- puis recalcule le chemin
		end
		lastPosition, lastMoveCheck = root.Position, now
	end

	-- Un pas vers `to` : suit le chemin calculé, ou marche droit (repli) s'il n'y a pas de chemin.
	local function stepToward(to: Vector3)
		local stale = #waypoints == 0 or goal == nil or (goal - to).Magnitude > 4
		if stale and os.clock() - lastPathTime >= REPATH_INTERVAL then
			computePath(to)
		end
		checkStuck()
		local waypoint = waypoints[waypointIndex]
		if waypoint and flatDistance(waypoint.Position, root.Position) < 2.5 then
			waypointIndex += 1
			waypoint = waypoints[waypointIndex]
		end
		if not waypoint then
			humanoid:MoveTo(to) -- repli : ligne droite
			return
		end
		if waypoint.Action == Enum.PathWaypointAction.Jump and jumpedAt ~= waypointIndex then
			jumpedAt = waypointIndex
			humanoid.Jump = true
		end
		humanoid:MoveTo(waypoint.Position) -- rappelé à chaque tour : le délai de 8 s de MoveTo ne s'écoule jamais
	end

	-- Longueur du trajet restant vers `to` : le long du chemin s'il existe, sinon en ligne droite.
	-- Mesurer le progrès ainsi évite d'abandonner une cible accessible pendant un long détour.
	local function remainingRoute(to: Vector3): number
		if waypointIndex > #waypoints then
			return (to - root.Position).Magnitude
		end
		local length, from = 0, root.Position
		for i = waypointIndex, #waypoints do
			length += (waypoints[i].Position - from).Magnitude
			from = waypoints[i].Position
		end
		return length + (to - from).Magnitude
	end

	local function nearestTarget(): (Player?, number)
		local best, bestDistance = nil, DETECT_RANGE
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local r = aliveRoot(player.Character)
			if r and (ignoredUntil[player] or 0) < now then
				local distance = (r.Position - root.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = player, distance
				end
			end
		end
		return best, bestDistance
	end

	local function backToPatrol(ignore: boolean)
		if ignore and target then
			ignoredUntil[target] = os.clock() + IGNORE_FOR
		end
		state, target = "patrol", nil
		humanoid.WalkSpeed = PATROL_SPEED
		waypoints, patrolStarted = {}, os.clock()
	end

	-- Le serveur simule le garde : plus de saccades quand un joueur s'approche.
	-- Échoue si HumanoidRootPart est ancrée : elle ne doit pas l'être.
	local ownerOk, ownerErr = pcall(root.SetNetworkOwner, root, nil)
	if not ownerOk then
		warn(`{guard.Name} : propriété réseau impossible à fixer : {ownerErr}`)
	end

	humanoid.WalkSpeed = PATROL_SPEED
	while guard.Parent and humanoid.Health > 0 do
		local readOk, owner = pcall(root.GetNetworkOwner, root)
		if readOk and owner ~= nil then
			root:SetNetworkOwner(nil) -- revérifié à chaque tour : le serveur garde la main
		end
		local now = os.clock()

		if state == "patrol" then
			local found = nearestTarget()
			if found then
				state, target = "chase", found
				humanoid.WalkSpeed = CHASE_SPEED
				-- Premier point de mesure « infini » : la première fenêtre sert à calculer un vrai chemin.
				waypoints, checkpointTime, checkpointDistance = {}, now, math.huge
			end
		end

		if state == "chase" then
			local targetRoot = if target and target.Parent then aliveRoot(target.Character) else nil
			local distance = if targetRoot then (targetRoot.Position - root.Position).Magnitude else math.huge
			if not targetRoot or distance > LOSE_RANGE then
				backToPatrol(false) -- cible perdue, morte ou partie
			elseif flatDistance(points[patrolIndex].Position, root.Position) > LEASH_RANGE then
				backToPatrol(true) -- trop loin de sa zone : on ne se laisse pas attirer n'importe où
			elseif distance <= CONTACT_RANGE then
				checkpointTime, checkpointDistance = now, distance
				humanoid:MoveTo(root.Position) -- s'arrête au contact au lieu de pousser le joueur
				-- Attaque ici, avec un délai entre deux coups (voir roblox-networking pour les dégâts côté serveur).
			else
				local route = remainingRoute(targetRoot.Position)
				if now - checkpointTime >= GIVE_UP_AFTER and route > checkpointDistance - 2 then
					backToPatrol(true) -- ne se rapproche plus : cible inaccessible, on l'ignore un moment
				else
					if now - checkpointTime >= GIVE_UP_AFTER then
						checkpointTime, checkpointDistance = now, route
					end
					stepToward(targetRoot.Position)
				end
			end
		end

		if state == "patrol" then
			local point = points[patrolIndex]
			local reached = flatDistance(point.Position, root.Position) < 3
			local noPath = now - patrolStarted > GIVE_UP_AFTER
				and pathFailedSince ~= nil
				and now - pathFailedSince > GIVE_UP_AFTER
			local unreachable = noPath or now - patrolStarted > PATROL_TIMEOUT
			if unreachable then
				warn(`{guard.Name} : {point.Name} inaccessible, passage au point suivant`)
			end
			if reached or unreachable then
				patrolIndex = patrolIndex % #points + 1
				waypoints, pathFailedSince, patrolStarted = {}, nil, now
			else
				stepToward(point.Position)
			end
		end

		task.wait(TICK)
	end

	blockedConn:Disconnect()
	if guard.Parent and humanoid.Health <= 0 then
		task.wait(RESPAWN_DELAY)
		guard:Destroy()
		local newGuard = template:Clone()
		newGuard.Parent = workspace
		task.spawn(runGuard, newGuard, template) -- nouvelle boucle : propriété réseau reprise par le serveur
	end
end

for _, guard in CollectionService:GetTagged("Guard") do
	if guard:IsA("Model") and guard:IsDescendantOf(workspace) then
		local template = guard:Clone() -- copie intacte, prise avant tout mouvement (Archivable doit rester activé)
		task.spawn(runGuard, guard, template)
	end
end
```

Mise en place et tests :

- Ajoute le tag `Guard` au modèle (Properties → Tags, ou le Tag Editor), et un `ObjectValue` nommé `PatrolPoints` dont `Value` est le dossier des points (par exemple `workspace.Waypoints`). Ancre les points, et désactive `CanCollide` et `CanQuery` pour qu'ils ne gênent ni le garde ni les raycasts.
- Le clone de réapparition porte aussi le tag. Si tu ajoutes des gardes en cours de partie, appelle toi-même `runGuard(guard, guard:Clone())` plutôt que d'écouter `GetInstanceAddedSignal`, sinon chaque réapparition lancerait deux boucles.
- **Animations** : un rig créé avec le Rig Builder n'a pas de script `Animate` et glisse sans bouger les jambes. La méthode courante : lance Play, copie le script `Animate` de ton personnage (avec ses `StringValue`), colle-le dans le garde, et transforme-le en Script serveur (ou règle `RunContext`). Vérifie le résultat en jeu.
- Vérifie la propriété réseau avec **Studio Settings → Physics → Are Owners Shown** : le garde doit rester de la couleur du serveur quand tu t'approches. Affiche la navigation avec l'option **Show Navigation Mesh** des Studio Settings. Teste à plusieurs avec **Test → Local Server**.
- Coûts de chemin : `CreatePath({ Costs = { Water = 20 } })` (noms de matériaux ou étiquettes de `PathfindingModifier`). `PathfindingLink` relie des zones (échelles, téléporteurs, sauts au-dessus de trous).

Autres conseils :

- `humanoid:MoveTo(point)` suivi de `MoveToFinished:Wait()` convient pour une marche scriptée simple (une cinématique), pas pour un PNJ qui doit réagir en chemin.
- Nombreux PNJ : décale leurs mises à jour, réduis le travail quand aucun joueur n'est proche, et envisage un `AnimationController` sans Humanoid complet pour les foules purement décoratives. `ComputeAsync` bloque la boucle d'un garde pendant le calcul : négligeable pour quelques gardes, mais avec beaucoup de PNJ, calcule les chemins dans un thread à part (`task.spawn`) et garde la dernière décision en attendant.
- Les pets qui suivent un joueur ne sont généralement pas des Humanoids. Ce sont des modèles ancrés ou pilotés par `AlignPosition`, décalés par rapport à la pièce racine du propriétaire, mis à jour côté client pour la fluidité ; le serveur ne garde que la liste des pets équipés.

## 7. Autorité sur les déplacements et contrôles de cohérence

Le client de chaque joueur possède la physique de son personnage : hacks de vitesse, de vol et de téléportation sont donc possibles. Le serveur doit :

- définir lui-même les valeurs de jeu (`WalkSpeed`, `JumpHeight`) et garder sa propre trace des valeurs attendues ;
- échantillonner la position racine de chaque personnage environ une fois par seconde, et signaler un déplacement plus rapide que `vitesseAttendue × temps écoulé × 1,5` (avec de la marge pour les chutes, les reculs, les véhicules et les téléportations faites par le serveur). Corrige le joueur en le ramenant à sa dernière position valide, et ne sanctionne qu'après des infractions répétées ;
- ne jamais faire confiance aux coups, positions ou distances rapportés par le client pour les récompenses (`roblox-networking`).

Les fonctions de déplacement côté client (sprint, ruée, double saut) peuvent être codées dans un LocalScript pour la réactivité. Signale au serveur le changement de mode (« sprint ») pour que son contrôle de vitesse utilise la bonne limite.

## 8. Déplacements personnalisés

- Petits ajustements : modifie `WalkSpeed` et `JumpHeight`, utilise `SetStateEnabled`, et `humanoid:Move(direction)` ou `LinearVelocity` pour les ruées, sur le client propriétaire.
- Contrôleurs entièrement personnalisés : `ControllerManager` avec `GroundController`, `AirController`, `ClimbController` et `SwimController` remplace la physique intégrée du Humanoid par des contrôleurs physiques réglables. Propose-le quand l'utilisateur a besoin de déplacements que le Humanoid ne permet pas (course sur les murs, gravité personnalisée), et renvoie-le à la Creator Documentation actuelle, car c'est plus récent et en évolution.

## 9. Bases de la caméra (client)

- `workspace.CurrentCamera`. Pour les cinématiques, mets `CameraType = Scriptable` et anime `CFrame` par tween. Rétablis ensuite `CameraType = Custom` et `CameraSubject = humanoid`.
- Bloque la première personne avec `player.CameraMode = Enum.CameraMode.LockFirstPerson`. Limite le zoom avec `player.CameraMaxZoomDistance` et `CameraMinZoomDistance`.
- Après une transformation ou une réapparition, redirige `CameraSubject` vers le nouveau Humanoid si la caméra semble bloquée.

## 10. Comment répondre

- Branche-toi sur `CharacterAdded` (jamais seulement sur le personnage actuel), et précise si chaque script est côté serveur, côté client, ou dans `StarterCharacterScripts`.
- Pour les animations, mentionne toujours la propriété de l'asset et la priorité. Pour les PNJ, attribue toujours la propriété réseau au serveur, et rappelle qu'un rig du Rig Builder n'a pas de script `Animate`.
- Pour un PNJ qui patrouille ou poursuit, pars du garde de la section 6 : décisions pendant la marche, repli quand le chemin échoue, abandon d'une cible inaccessible, réapparition. Respecte la demande à la lettre (distance de détection, pas de ligne de vue imposée si l'utilisateur n'en a pas parlé : propose-la en option).
- Donne une vitesse de poursuite supérieure à celle des joueurs (16 par défaut), sauf si l'utilisateur veut qu'on puisse semer le PNJ, et dis-le.
- Pour tout ce qui accorde des dégâts, des récompenses ou de la vitesse, garde la décision côté serveur.
