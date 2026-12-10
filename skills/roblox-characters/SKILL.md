---
name: roblox-characters
description: "Programmer les personnages des joueurs et les PNJ dans Roblox. Couvre le cycle de vie du personnage (CharacterAdded, CharacterAppearanceLoaded, Died, réapparition et LoadCharacter), les propriétés et états du Humanoid, la vie et les dégâts, R6 ou R15, les animations avec Animator (priorités, propriété des assets, remplacement des animations par défaut), HumanoidDescription et les transformations, StarterCharacter, les déplacements personnalisés et ControllerManager, le pathfinding des PNJ avec PathfindingService, la caméra, et les contrôles de déplacement côté serveur. Utilise cette skill dès que l'utilisateur change la vitesse de marche ou la puissance de saut, crée un sprint, un double saut, une ruée, un étourdissement ou un ragdoll, joue ou remplace des animations, crée des PNJ, ennemis, pets qui suivent ou marchands, change l'avatar des joueurs, gère la mort et la réapparition, ou signale « Failed to load animation », des PNJ saccadés ou des scripts qui cassent après la mort du joueur."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.2.0"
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

```lua
-- Script serveur qui fait marcher un PNJ vers un but et recalcule le chemin s'il est bloqué
local PathfindingService = game:GetService("PathfindingService")

local npc = workspace.NPCs.Guard
local humanoid = npc:WaitForChild("Humanoid") :: Humanoid
local root = npc:WaitForChild("HumanoidRootPart") :: BasePart
root:SetNetworkOwner(nil) -- le serveur simule : pas de saccades quand des joueurs approchent

local path = PathfindingService:CreatePath({
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = true,
	Costs = { Water = 20 }, -- noms de matériaux ou étiquettes de PathfindingModifier
})

local function walkTo(goal: Vector3): boolean
	local ok, err = pcall(function()
		path:ComputeAsync(root.Position, goal)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		warn("Échec du calcul de chemin :", err or path.Status)
		return false
	end

	local blocked = false
	local blockedConn = path.Blocked:Connect(function()
		blocked = true
	end)

	for _, waypoint in path:GetWaypoints() do
		if blocked then
			break
		end
		if waypoint.Action == Enum.PathWaypointAction.Jump then
			humanoid.Jump = true
		end
		humanoid:MoveTo(waypoint.Position)
		if not humanoid.MoveToFinished:Wait() then
			blocked = true -- coincé ou délai dépassé
			break
		end
	end
	blockedConn:Disconnect()

	if blocked then
		return walkTo(goal) -- recalcule ; ajoute une limite d'essais en production
	end
	return true
end
```

- Poursuivre une cible mobile : recalcule le chemin toutes les 0,5 à 1 s, ou marche droit vers la cible avec `MoveTo` quand un raycast montre une ligne de vue dégagée.
- `PathfindingModifier` (sur des pièces, avec une étiquette utilisée dans `Costs`) et `PathfindingLink` (échelles, téléporteurs, sauts au-dessus de trous) orientent les trajets.
- Nombreux PNJ : décale leurs mises à jour, réduis le travail quand aucun joueur n'est proche, et envisage un `AnimationController` sans Humanoid complet pour les foules purement décoratives.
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
- Pour les animations, mentionne toujours la propriété de l'asset et la priorité. Pour les PNJ, attribue toujours la propriété réseau au serveur.
- Pour tout ce qui accorde des dégâts, des récompenses ou de la vitesse, garde la décision côté serveur.
