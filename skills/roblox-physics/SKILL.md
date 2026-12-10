---
name: roblox-physics
description: "Travailler avec le moteur physique de Roblox. Couvre les propriétés des pièces (Anchored, CanCollide, CanTouch, CanQuery, Massless, CustomPhysicalProperties), les assemblages et vitesses, ApplyImpulse, les contraintes de mouvement (LinearVelocity, AlignPosition, AlignOrientation, VectorForce) à la place des BodyMovers dépréciés, les contraintes mécaniques (charnières, moteurs, ressorts, cordes, soudures), les groupes de collision, la propriété réseau, les raycasts, shapecasts et requêtes spatiales, les pièges de Touched, CFrame, plateformes mobiles, véhicules, projectiles, gravité et performances. Utilise cette skill dès que l'utilisateur crée quelque chose qui bouge, entre en collision, tombe, est propulsé, tourne ou doit être détecté dans un jeu Roblox (trampolines, tapis roulants, portes, ascenseurs, voitures, bateaux, armes, grenades, ragdolls, hitboxes), ou signale des pièces éjectées, qui tremblent, qui traversent le sol, des PNJ saccadés ou des événements Touched peu fiables."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.2.0"
    tags: [roblox, luau, physics, constraints, raycast, gamedev]
---

# Physique Roblox

Objectif : un comportement physique stable, peu coûteux, fluide pour tous les joueurs, et impossible à détourner par le client qui le simule.

Les noms de menus et réglages de Studio sont donnés tels qu'ils apparaissent dans l'interface en anglais.

## 1. Les propriétés de pièce qui comptent

| Propriété | Effet |
|---|---|
| `Anchored` | Non simulée : fixe, ne bouge qu'en modifiant `CFrame`/`Position`. Ancre tout ce qui est statique (cartes, décor), c'est beaucoup moins coûteux |
| `CanCollide` | Solide ou non. Les raycasts et `Touched` la voient quand même, sauf si leurs propres propriétés disent le contraire |
| `CanTouch` | Déclenche ou non `Touched` et `TouchEnded`. Désactive-la sur le décor |
| `CanQuery` | Visible ou non par les raycasts et requêtes spatiales (ne peut passer à false que si `CanCollide` vaut false) |
| `Massless` | N'ajoute pas de masse quand elle est soudée à un assemblage plus lourd : pour les accessoires et les outils |
| `CustomPhysicalProperties` | `PhysicalProperties.new(densité, friction, élasticité, poidsFriction, poidsÉlasticité)` |
| `CollisionGroup` | Nom du groupe de collision de la pièce (section 5) |

Unités : les longueurs sont en studs. La masse vaut densité × volume. La `Workspace.Gravity` par défaut, 196,2 studs/s², est volontairement « arcade », rapide et aérienne. Avec la conversion de Roblox, 1 stud = 0,28 m, la gravité réelle correspond à environ 35 studs/s². Pour annuler la gravité d'un assemblage, applique une force vers le haut de `masse de l'assemblage × workspace.Gravity`.

## 2. Assemblages et mouvement

- Des pièces reliées par des soudures ou des joints rigides forment un **assemblage**, simulé comme un seul corps rigide. Lis et modifie `AssemblyLinearVelocity` et `AssemblyAngularVelocity` sur n'importe quelle pièce de l'assemblage. `AssemblyMass` et `AssemblyRootPart` le décrivent.
- Poussées ponctuelles : `part:ApplyImpulse(direction * force)` et `part:ApplyAngularImpulse(v)`. Elles doivent s'exécuter sur la machine **propriétaire** de l'assemblage (section 6). Les appeler côté serveur sur le personnage d'un joueur ne sert à rien, car c'est le client qui simule le personnage.
- Déplacer un modèle entier : `model:PivotTo(cframe)`. Utilise des `WeldConstraint` (ou `RigidConstraint`) pour qu'une seule racine entraîne tout.

### Contraintes de mouvement

Les anciens `BodyVelocity`, `BodyPosition`, `BodyGyro` et `BodyForce` sont dépréciés. Utilise les versions sous forme de contraintes, qui prennent un `Attachment` :

| Besoin | Contrainte | Propriétés clés |
|---|---|---|
| Maintenir une vitesse | `LinearVelocity` | `VectorVelocity`, `MaxForce`, `RelativeTo`, `VelocityConstraintMode` (Vector, Line ou Plane) |
| Maintenir une vitesse de rotation | `AngularVelocity` | `AngularVelocity`, `MaxTorque` |
| Aller vers un point | `AlignPosition` | `Mode = OneAttachment` avec `Position`, `Responsiveness`, `MaxForce`, `RigidityEnabled` |
| S'orienter dans une direction | `AlignOrientation` | `Mode = OneAttachment` avec `CFrame`, `Responsiveness`, `MaxTorque` |
| Poussée constante | `VectorForce` | `Force`, `RelativeTo`, `ApplyAtCenterOfMass` |
| Torsion constante | `Torque` | `Torque` |

### Contraintes mécaniques

`HingeConstraint` (portes, roues ; `ActuatorType = Motor` pour les roues motrices, `Servo` pour viser un angle), `PrismaticConstraint` (ascenseurs et portes coulissantes, avec un actionneur Servo), `CylindricalConstraint` (essieux avec suspension), `SpringConstraint`, `RopeConstraint`, `RodConstraint`, `BallSocketConstraint` (ragdolls), `PlaneConstraint`, `NoCollisionConstraint` (empêche deux pièces précises de se heurter).

Active **Constraint Details** et **Show Welds** dans les outils de contraintes de Studio pour vérifier l'alignement. La plupart des bugs « la contrainte ne fait rien » viennent d'attachments mal placés ou mal orientés, ou d'un `MaxForce`/`MaxTorque` trop faible pour la masse.

## 3. Plateformes mobiles, portes et tapis roulants

- Une pièce **ancrée** déplacée en modifiant `CFrame` (ou par tween) **n'emporte pas** les joueurs qui sont dessus : elle n'a pas de vitesse physique, donc la friction n'agit pas. Pour les plateformes sur lesquelles les joueurs montent, utilise une plateforme **non ancrée** entraînée par une `PrismaticConstraint` (Servo) ou par `AlignPosition` et `AlignOrientation`, avec une base ancrée comme référence pour son attachment.
- Animer une pièce ancrée par tween convient pour les portes et le décor sur lesquels les joueurs ne montent pas.
- Tapis roulant : une pièce ancrée avec `AssemblyLinearVelocity` définie déplace ce qui la touche, tout en restant immobile.

## 4. Raycasts, shapecasts et requêtes spatiales

```lua
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { character } -- ignore le tireur

-- La LONGUEUR de la direction est la distance maximale. Un vecteur unitaire ne teste qu'1 stud.
local result = workspace:Raycast(origin, direction.Unit * 300, params)
if result then
	print(result.Instance, result.Position, result.Normal, result.Material, result.Distance)
end
```

- Volumes balayés (balles épaisses, détection du sol, arcs de mêlée) : `workspace:Spherecast(position, rayon, direction, params)`, `workspace:Blockcast(cframe, taille, direction, params)`, `workspace:Shapecast(part, direction, params)`.
- Chevauchements (hitboxes, zones, explosions) : `workspace:GetPartBoundsInBox(cframe, taille, overlapParams)`, `GetPartBoundsInRadius(position, rayon, overlapParams)`, `GetPartsInPart(part, overlapParams)`. Elles renvoient des pièces : remonte jusqu'au personnage avec `part:FindFirstAncestorOfClass("Model")` et un test de `Humanoid`, et dédoublonne par personnage.
- `FilterType = Include` avec une liste de dossiers est le moyen le moins coûteux de ne toucher qu'un ensemble précis d'objets.
- Les pièces avec `CanQuery = false` sont invisibles pour toutes ces fonctions.

## 5. Groupes de collision

```lua
-- Script serveur, exécuté une fois au démarrage
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

PhysicsService:RegisterCollisionGroup("Players")
PhysicsService:CollisionGroupSetCollidable("Players", "Players", false) -- les joueurs se traversent

local function setGroup(part: Instance)
	if part:IsA("BasePart") then
		part.CollisionGroup = "Players"
	end
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		for _, d in character:GetDescendants() do
			setGroup(d)
		end
		character.DescendantAdded:Connect(setGroup) -- les accessoires arrivent plus tard
	end)
end)
```

`SetPartCollisionGroup` et `CreateCollisionGroup` sont dépréciés au profit de la propriété `CollisionGroup` et de `RegisterCollisionGroup`. Les groupes se modifient aussi dans l'éditeur Collision Groups de Studio.

## 6. Propriété réseau

Chaque assemblage non ancré est simulé par une seule machine : le serveur ou un client. Par défaut, le moteur donne la propriété au joueur le plus proche, ce qui rend réactifs les objets physiques proches d'un joueur.

- `part:SetNetworkOwner(nil)` : le serveur simule. L'objet est identique pour tout le monde et les exploiteurs ne peuvent pas le déplacer, mais il réagit avec un temps de retard pour le joueur qui interagit. À utiliser pour les PNJ (cela corrige les saccades quand des joueurs s'approchent), les objets importants du jeu, et tout ce que les exploiteurs adoreraient projeter.
- `part:SetNetworkOwner(player)` : ce client simule. Réactif pour lui, mais il peut déplacer l'objet n'importe où. À utiliser pour les véhicules qu'il conduit et les objets qu'il porte, en validant les résultats côté serveur.
- `part:SetNetworkOwnershipAuto()` rétablit le comportement par défaut. `part:CanSetNetworkOwnership()` explique les échecs : les pièces ancrées, soudées à une pièce ancrée ou hors du Workspace ne peuvent pas être attribuées.
- Le personnage de chaque joueur appartient toujours au client de ce joueur.
- Le réglage physique **Are Owners Shown** de Studio colore les pièces selon leur propriétaire pendant les tests.

## 7. Les événements Touched

- `Touched` se déclenche une fois par pièce en contact : un seul personnage produit donc de nombreux événements (chaque membre, chaque accessoire). Applique l'anti-rebond par personnage, pas par pièce.
- Il ne se déclenche que lors d'un contact physique, sur des pièces avec `CanTouch = true`. Des pièces ancrées qu'on fait se chevaucher en modifiant leur CFrame ne le déclenchent pas. Les objets rapides peuvent passer à travers sans le déclencher (effet tunnel).
- `TouchEnded` n'est pas fiable pour savoir si un joueur a quitté une zone. Pour les zones, interroge `GetPartsInPart` ou `GetPartBoundsInBox` à intervalle court, ou compare la position de la pièce racine aux limites de la zone.

```lua
local touchedRecently: { [Model]: boolean } = {}
pad.Touched:Connect(function(hit)
	local character = hit:FindFirstAncestorOfClass("Model")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or touchedRecently[character] then
		return
	end
	touchedRecently[character] = true
	-- ... effet ...
	task.delay(1, function()
		touchedRecently[character] = nil
	end)
end)
```

## 8. Projectiles

- Balles rapides : ne simule pas de pièces pour les balles, elles traversent les obstacles et consomment de la bande passante. Lance des rayons (ou des spherecasts) par étapes à chaque image le long de la trajectoire, et dessine une traînée purement visuelle sur les clients.
- Projectiles lents et visibles (roquettes, grenades) : des pièces appartenant au serveur avec `ApplyImpulse` ou `LinearVelocity`, ou un visuel côté client et des rayons par étapes côté serveur pour l'impact réel.
- Décide toujours des dégâts côté serveur (`roblox-networking`).

## 9. L'essentiel des CFrame

- `CFrame.new(pos)`, `CFrame.lookAt(depuis, vers)`, `CFrame.Angles(rx, ry, rz)` (en radians : utilise `math.rad`), `cf * CFrame.new(0, 0, -5)` (5 studs vers l'avant dans le repère de l'objet).
- `a:ToObjectSpace(b)` donne b relativement à a. `a:ToWorldSpace(rel)` fait l'inverse. `cf.LookVector`, `cf.RightVector`, `cf.UpVector`.
- `cf:Lerp(objectif, alpha)` pour une interpolation fluide, par exemple dans une boucle `RunService`.

## 10. Le timing des images

- `RunService.PreSimulation` (anciennement `Stepped`) : définir forces et vitesses avant le pas de physique.
- `RunService.PostSimulation` (anciennement `Heartbeat`) : lire les résultats après la physique. C'est le point d'accroche habituel à chaque image côté serveur.
- `RunService.PreRender` (anciennement `RenderStepped`, client uniquement) : caméra et mises à jour purement visuelles. Garde-le léger.
- Multiplie les déplacements par image par l'argument `deltaTime`, ne suppose jamais 60 images par seconde.

## 11. Performances et stabilité

- Ancre la géométrie statique. Désactive `CanTouch` et `CanQuery` sur le décor, et `CanCollide` sur ce que personne ne doit heurter.
- Règle `CollisionFidelity` sur les meshes : `Box` ou `Hull` sauf si une collision précise compte. `PreciseConvexDecomposition` est coûteux. Le réglage **Show Decomposition Geometry** de Studio affiche les formes de collision.
- Moins d'assemblages, mais plus gros, vaut mieux que beaucoup de petits : soude ensemble les pièces décoratives.
- Les éjections et tremblements viennent en général de pièces qui apparaissent les unes dans les autres, de `MaxForce` énormes avec une `Responsiveness` élevée, de minuscules pièces avec des écarts de densité énormes, ou de deux systèmes (un script qui modifie le CFrame et une contrainte) qui se disputent la même pièce.
- Objets qui traversent le sol : sols trop fins face à des objets rapides (épaissis le sol, ou lance des rayons par étapes), ou `CanCollide` désactivé par un script.

## 12. Comment répondre

- Indique ce qui est ancré, qui possède la physique, et de quel côté s'exécute le script.
- Préfère les contraintes et la vitesse physique aux écritures de CFrame à chaque image pour tout ce qui interagit avec les joueurs.
- Donne les valeurs à régler (forces, réactivité, densités) sous forme de constantes nommées, avec une indication pour les ajuster.
