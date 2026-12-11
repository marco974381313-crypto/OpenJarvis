---
name: roblox-networking
description: "Concevoir une communication client-serveur sécurisée dans Roblox. Couvre le modèle de réplication et les conteneurs répliqués, RemoteEvent, UnreliableRemoteEvent, RemoteFunction, BindableEvent, les attributs comme état répliqué, la validation côté serveur et la limitation de fréquence de chaque remote contre les exploiteurs, la détection des coups au corps à corps, ce qui passe ou non par un remote, StreamingEnabled, la latence et la prédiction côté client, MessagingService entre serveurs, les données de TeleportService, et les secrets à garder hors du client. Utilise cette skill dès que l'utilisateur relie un LocalScript à un Script serveur, crée ou déclenche des remotes (FireServer, OnServerEvent, InvokeServer), demande pourquoi un changement fait sur le client n'apparaît pas pour les autres joueurs, s'inquiète des exploiteurs ou de l'anti-triche, ou rencontre des problèmes de « nil côté client » ou d'« infinite yield » dus à la réplication ou au streaming."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.3.1"
    tags: [roblox, luau, networking, security, multiplayer, gamedev]
---

# Réseau Roblox

Objectif : des clients réactifs, avec le serveur comme seule autorité. Traite chaque RemoteEvent comme un point d'accès public que des exploiteurs appelleront avec n'importe quels arguments, aussi souvent qu'ils le veulent, depuis n'importe quel état.

Les noms de menus de Studio sont donnés tels qu'ils apparaissent dans l'interface en anglais.

## 1. Le modèle

- Le **serveur** possède le jeu. Chaque **client** en détient une copie répliquée. Les changements faits par le serveur sont répliqués vers les clients. Ceux faits par un client restent sur ce client, à quelques exceptions près :
  - la physique des pièces dont le client a la propriété réseau, ce qui inclut **la position de son propre personnage** ;
  - les animations jouées sur son propre personnage via son Animator ;
  - quelques autres comportements gérés par le client (certains sons et propriétés liés à la saisie).
- Un exploiteur peut exécuter n'importe quel code client : téléporter son personnage, lire tous les objets répliqués et déclencher tous les remotes avec n'importe quels arguments. Rien sur le client n'est secret, et rien de ce qu'il rapporte n'est fiable.

| Conteneur | Répliqué vers les clients ? | Usage |
|---|---|---|
| `ReplicatedStorage` | Oui | Remotes, modules partagés, assets dont les clients ont besoin |
| `ReplicatedFirst` | Oui, en premier | Écran de chargement |
| `Workspace` | Oui (selon le streaming) | Le monde |
| `ServerScriptService`, `ServerStorage` | **Non** | Logique serveur, configuration secrète, modèles clonés par le serveur |
| `StarterPlayerScripts`, `StarterCharacterScripts`, `StarterGui`, `StarterPack` | Copiés vers chaque client | Code client et interface |

## 2. Choisir la bonne primitive

| Besoin | Utiliser |
|---|---|
| Le client demande au serveur de faire quelque chose | `RemoteEvent` : `FireServer(...)`, géré par `OnServerEvent(player, ...)` |
| Le serveur informe un, plusieurs ou tous les clients | `RemoteEvent` : `FireClient(player, ...)` ou `FireAllClients(...)`, géré par `OnClientEvent` |
| Mises à jour fréquentes, perdables, sans ordre (effets, direction de visée, curseur) | `UnreliableRemoteEvent` : garde des messages petits (bien moins de 1 Ko) ; des paquets peuvent se perdre ou arriver dans le désordre |
| Le client a besoin d'une réponse du serveur | `RemoteFunction` : `InvokeServer(...)`, géré par `OnServerInvoke` |
| Le serveur a besoin d'une réponse d'un client | **Évite `InvokeClient`**. Un client peut bloquer indéfiniment, planter ou partir, ce qui bloque le thread serveur. Utilise un RemoteEvent dans chaque sens, avec un délai maximal |
| État permanent visible de tous (pièces, minuteur de manche, équipe) | Attributs ou objets Value définis par le serveur ; les clients écoutent avec `GetAttributeChangedSignal` |
| Scripts qui communiquent du même côté | `BindableEvent` / `BindableFunction`, ou de simples appels de fonctions de modules |
| Autres serveurs de la même expérience | `MessagingService` (section 8) |
| Déplacer des joueurs entre places | `TeleportService` (section 8) |

Range les remotes dans un seul dossier, `ReplicatedStorage.Remotes`, créé dans Studio ou par le serveur au démarrage (les clients utilisent alors `WaitForChild`). Un remote par action est plus facile à valider qu'un remote fourre-tout avec un nom d'action en texte. Si tu utilises un remote fourre-tout, valide le nom d'action contre une liste autorisée.

## 3. Liste de validation côté serveur

Applique les six vérifications dans chaque handler `OnServerEvent` et `OnServerInvoke` :

1. **Identité** : le premier paramètre est le `Player` appelant, fourni par le moteur et impossible à usurper. N'accepte jamais un joueur ou un UserId en argument pour décider qui agit.
2. **Types** : vérifie chaque argument avec `typeof`. Rejette NaN (`x ~= x`) et l'infini (`math.abs(x) == math.huge`), limite la longueur des chaînes et vérifie la forme des tables. Une Instance peut être n'importe quel objet répliqué ou `nil` : vérifie `IsA` et `IsDescendantOf` le conteneur attendu.
3. **Autorité** : ce joueur possède-t-il cet objet, ce terrain, ce pet ? Est-il vivant ? La cible est-elle à portée (distance depuis son `HumanoidRootPart`, avec une marge pour la latence) ? L'action est-elle permise dans l'état actuel du jeu ?
4. **Fréquence** : une limite par joueur sur **chaque** remote, sans exception, avec le module `RemoteGuard` ci-dessous. Même un remote qui semble inoffensif (équiper un outil, ouvrir un menu) peut être spammé pour recréer des objets en boucle ou épuiser les budgets DataStore.
5. **Le serveur calcule les résultats** : le client envoie une intention (« acheter SpeedUpgrade », « frapper la cible X »), jamais des montants ni des résultats (« donne-moi 500 pièces », « j'ai infligé 100 dégâts »). Le serveur lit les prix, dégâts et récompenses dans sa propre configuration.
6. **Échouer en silence** : ignore les demandes invalides, et compte-les avec `RemoteGuard.reject` pour repérer les récidivistes dans les logs. N'expulse pas à la première anomalie : la latence crée des faux positifs.

### Le module RemoteGuard : une limite de fréquence pour tous les remotes

```lua
-- ServerScriptService/RemoteGuard (ModuleScript)
local Players = game:GetService("Players")

local RemoteGuard = {}

type Bucket = { tokens: number, last: number }
local buckets: { [Player]: { [string]: Bucket } } = {}
local rejections: { [Player]: number } = {}

-- « Token bucket » : en moyenne `rate` demandes par seconde, avec des rafales jusqu'à `burst`.
function RemoteGuard.allow(player: Player, name: string, rate: number, burst: number): boolean
	local now = os.clock()
	local perPlayer = buckets[player]
	if not perPlayer then
		perPlayer = {}
		buckets[player] = perPlayer
	end
	local bucket = perPlayer[name]
	if not bucket then
		bucket = { tokens = burst, last = now }
		perPlayer[name] = bucket
	end
	bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.last) * rate)
	bucket.last = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- Compte les demandes refusées : un journal pour repérer les tricheurs, pas une sanction automatique.
function RemoteGuard.reject(player: Player, reason: string)
	local count = (rejections[player] or 0) + 1
	rejections[player] = count
	if count == 20 or count % 100 == 0 then
		warn(`{player.Name} ({player.UserId}) : {count} demandes refusées, dernière raison : {reason}`)
	end
end

-- Branche un handler derrière la limite de fréquence. Le handler fait ensuite sa propre validation.
function RemoteGuard.connect(remote: RemoteEvent, rate: number, burst: number, handler: (Player, ...any) -> ())
	remote.OnServerEvent:Connect(function(player: Player, ...)
		if not RemoteGuard.allow(player, remote.Name, rate, burst) then
			RemoteGuard.reject(player, `fréquence de {remote.Name}`)
			return
		end
		handler(player, ...)
	end)
end

Players.PlayerRemoving:Connect(function(player)
	buckets[player] = nil
	rejections[player] = nil
end)

return RemoteGuard
```

- Branche **tous** les `RemoteEvent` avec `RemoteGuard.connect`. Pour un `RemoteFunction`, appelle `RemoteGuard.allow` au début de `OnServerInvoke` et renvoie une valeur neutre si la demande est refusée.
- Choisis `rate` un peu au-dessus de l'usage normal : 5 à 10 par seconde pour une action de combat, 2 à 4 pour un achat ou un équipement, 12 pour des clics.
- La limite de fréquence ne remplace pas les règles du jeu : la cadence d'une arme (délai entre deux coups) se vérifie en plus, dans le handler.

### Exemple : handler d'achat validé

```lua
-- ServerScriptService/ShopServer (Script)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RemoteGuard = require(script.Parent.RemoteGuard)

local requestPurchase = ReplicatedStorage.Remotes.RequestPurchase :: RemoteEvent

local ITEMS = table.freeze({
	SpeedUpgrade = { price = 100 },
	JumpUpgrade = { price = 250 },
})

RemoteGuard.connect(requestPurchase, 4, 4, function(player: Player, itemId: unknown)
	if typeof(itemId) ~= "string" then
		RemoteGuard.reject(player, "achat : type invalide")
		return
	end
	local item = ITEMS[itemId]
	if not item then
		RemoteGuard.reject(player, "achat : objet inconnu")
		return
	end

	local coins = player:GetAttribute("Coins") or 0
	if coins < item.price then
		return
	end
	player:SetAttribute("Coins", coins - item.price)
	-- Enregistre l'amélioration dans les données serveur du joueur (voir roblox-datastores).
end)
```

Dans un vrai jeu, le solde vit dans la table de données du serveur et est recopié dans l'attribut. Voir `roblox-simulator-economy` pour un module central de gain et de dépense.

## 4. Ce qui survit au passage par un remote

- Autorisé : `nil`, booléens, nombres, chaînes, tables, types de données Roblox (`Vector3`, `CFrame`, `Color3`, `EnumItem` et autres) et Instances.
- Perdu ou modifié :
  - les fonctions sont supprimées, et les métatables retirées ;
  - les tables mixtes perdent leur partie non tableau ;
  - les tableaux à trous sont coupés au premier `nil` ;
  - les clés de dictionnaire non textuelles sont converties.
- Une Instance arrive à `nil` si le destinataire ne peut pas la voir : tout ce qui est dans `ServerStorage` ou `ServerScriptService`, ou une pièce retirée par le streaming sur ce client.
- Envoie des identifiants et de petites valeurs, pas des objets entiers. Regroupe les mises à jour au lieu de déclencher à chaque image. Pour des données denses (beaucoup de positions), compacte-les avec la bibliothèque `buffer`.

## 5. StreamingEnabled

Les nouveaux places utilisent le streaming par défaut : un client n'a que les parties du Workspace proches de son personnage.

- Ne code pas en dur, côté client, des chemins vers des pièces éloignées avec `WaitForChild` (l'attente peut être infinie). Tague les objets avec CollectionService et réagis avec `GetInstanceAddedSignal` et `GetInstanceRemovedSignal` côté client.
- `Model.ModelStreamingMode` : `Atomic` transmet tout le modèle d'un coup ; `Persistent` le garde toujours sur le client (avec parcimonie, pour les modèles essentiels).
- Avant de déplacer un joueur loin côté serveur, appelle `player:RequestStreamAroundAsync(position)` pour que la destination existe sur son client.
- Le code serveur n'est pas concerné : le serveur a toujours tout.

## 6. Réactivité : latence et prédiction

- Joue le retour (son, animation, changement d'interface, projectile visuel) immédiatement sur le client, envoie l'intention, et laisse le serveur confirmer ou corriger. S'il refuse, annule l'effet visuel.
- Détection des coups : le client peut lancer un rayon pour choisir une cible et rester réactif, puis le serveur revérifie (ligne de vue, distance, cadence de tir, munitions) avant d'appliquer les dégâts. Exemple complet ci-dessous.
- `player:GetNetworkPing()` donne la latence en secondes, utile pour régler les tolérances.
- N'attends jamais un aller-retour de remote dans du code exécuté à chaque image.

### Exemple : un coup d'épée validé par le serveur

Le client envoie seulement « j'ai frappé ce personnage ». Le serveur décide de tout le reste, avec ses propres positions et sa propre configuration.

```lua
-- StarterPack/Sword/SwordClient (LocalScript dans le Tool)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local tool = script.Parent
local meleeHit = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MeleeHit") :: RemoteEvent
local player = Players.LocalPlayer

local function rootOf(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function closestEnemyCharacter(range: number): Model?
	local myRoot = rootOf(player.Character)
	if not myRoot then
		return nil
	end
	local best, bestDistance = nil, range
	for _, other in Players:GetPlayers() do
		local root = if other ~= player then rootOf(other.Character) else nil
		if root then
			local distance = (root.Position - myRoot.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = other.Character, distance
			end
		end
	end
	return best
end

tool.Activated:Connect(function()
	-- Joue ici l'animation et le son du coup, tout de suite, pour la réactivité.
	local target = closestEnemyCharacter(8)
	if target then
		meleeHit:FireServer(target) -- une intention : aucune valeur de dégâts
	end
end)
```

```lua
-- ServerScriptService/CombatServer (Script)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RemoteGuard = require(script.Parent.RemoteGuard)

local meleeHit = ReplicatedStorage.Remotes.MeleeHit :: RemoteEvent

local WEAPONS = table.freeze({ -- clé = nom exact du Tool
	Sword = { damage = 25, range = 8, cooldown = 0.5 },
})
local RANGE_MARGIN = 4 -- studs tolérés en plus pour la latence
local COOLDOWN_MARGIN = 0.1 -- secondes tolérées en moins, pour ne pas refuser les vrais coups
-- Valeurs réellement acceptées par le serveur, donc ce qu'un tricheur peut atteindre :
-- portée = range + RANGE_MARGIN (12 studs pour l'épée), un coup toutes les cooldown - COOLDOWN_MARGIN (0,4 s).
local DEBUG = false -- true : affiche la raison de chaque refus pendant les tests

local lastHit: { [Player]: number } = {}

local function debugLog(player: Player, reason: string)
	if DEBUG then
		print(`Coup refusé pour {player.Name} : {reason}`)
	end
end

-- Refus suspect : compté pour repérer les tricheurs, et affiché en mode DEBUG.
local function refuse(player: Player, reason: string)
	RemoteGuard.reject(player, reason)
	debugLog(player, reason)
end

local function aliveHumanoid(character: Model?): Humanoid?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

-- Ligne de vue sans obstacle solide. Le rayon ignore tous les personnages (un joueur placé
-- entre les deux ne bloque pas le coup) et les pièces non solides (effets, zones invisibles).
local function clearLine(from: Vector3, to: Vector3): boolean
	local ignore = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true -- sinon toute pièce avec CanQuery activé bloque, même si CanCollide est désactivé
	return workspace:Raycast(from, to - from, params) == nil
end

RemoteGuard.connect(meleeHit, 6, 3, function(attacker: Player, target: unknown)
	-- Types et identité : la cible doit être le personnage d'un autre joueur.
	if typeof(target) ~= "Instance" or not target:IsA("Model") then
		refuse(attacker, "cible invalide")
		return
	end
	local victim = Players:GetPlayerFromCharacter(target)
	if not victim or victim == attacker then
		refuse(attacker, "cible invalide")
		return
	end
	-- Ajoute ici tes règles de jeu, par exemple : if victim.Team == attacker.Team then return end

	-- Attaquant vivant, arme équipée (le Tool est dans son personnage), cadence de l'arme.
	local character = attacker.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local weapon = tool and WEAPONS[tool.Name]
	if not aliveHumanoid(character) or not weapon then
		-- Mort ou désarmé à cause de la latence : fréquent et pas forcément de la triche, donc pas compté.
		debugLog(attacker, if weapon then "attaquant mort" else "aucune arme connue en main")
		return
	end
	local now = os.clock()
	if now - (lastHit[attacker] or 0) < weapon.cooldown - COOLDOWN_MARGIN then
		refuse(attacker, "cadence")
		return
	end

	-- Portée et obstacles, calculés avec les positions du serveur, jamais avec celles du client.
	local victimHumanoid = aliveHumanoid(target)
	local fromRoot = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local toRoot = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not victimHumanoid or not fromRoot or not toRoot then
		return
	end
	if (fromRoot.Position - toRoot.Position).Magnitude > weapon.range + RANGE_MARGIN then
		refuse(attacker, "distance")
		return
	end
	if not clearLine(fromRoot.Position, toRoot.Position) then
		refuse(attacker, "obstacle")
		return
	end

	lastHit[attacker] = now
	victimHumanoid:TakeDamage(weapon.damage) -- respecte le ForceField, contrairement à Health -= …
end)

Players.PlayerRemoving:Connect(function(player)
	lastHit[player] = nil
end)
```

- **Ce que cette version n'empêche pas** : un exploiteur contrôle la position de son personnage. Il peut se téléporter près d'une cible, puis frapper à la cadence maximale acceptée. Seul un contrôle des déplacements côté serveur (section 9) réduit ce risque. Ne promets jamais qu'un exploit est devenu « impossible » : dis ce qui est bloqué et ce qui reste.
- **Les marges profitent aussi aux tricheurs.** Avec les valeurs ci-dessus, un tricheur frappe jusqu'à 12 studs au lieu de 8 (+50 % de portée) et toutes les 0,4 s au lieu de 0,5 (+25 % de cadence). Quand tu décris le résultat, annonce ces valeurs réellement acceptées, jamais celles de l'arme seule. Garde les marges petites. Pour les resserrer sans gêner les joueurs honnêtes, le serveur peut garder un court historique des positions (une par Heartbeat sur environ 1 s) et vérifier la distance au moment du coup, en remontant de la latence de l'attaquant (`player:GetNetworkPing()`).
- **Rester jouable** : garde quand même des marges pour la latence. Un serveur plus strict que le client refuse de vrais coups, et les joueurs honnêtes le sentent tout de suite. Active `DEBUG` pendant les tests pour voir chaque refus, y compris ceux qui ne sont pas comptés (attaquant mort ou désarmé).
- **Migration** : supprime l'ancien remote qui acceptait des dégâts, ou vide son handler. Sinon les exploiteurs continuent de l'utiliser.
- Option plus stricte : relier chaque coup à un vrai coup d'épée. Le serveur note l'heure de `tool.Activated` (cet événement se déclenche aussi côté serveur pour un Tool tenu par un joueur), et refuse un coup qui ne suit pas un coup d'épée récent.

## 7. Secrets et services externes

- Seul le serveur peut utiliser `HttpService` (active **Allow HTTP Requests** dans Game Settings → Security).
- Ne mets jamais de clés d'API ni d'URL de webhook dans ReplicatedStorage, des LocalScripts ou des attributs : les exploiteurs peuvent les lire. Garde-les dans des modules serveur, ou mieux, dans le stockage de Secrets de l'expérience, lus avec `HttpService:GetSecret`.
- Le texte qu'un joueur envoie pour que d'autres le voient doit être filtré côté serveur avec `TextService:FilterStringAsync` (voir `roblox-ui`).

## 8. Entre serveurs et entre places

- **MessagingService** : `SubscribeAsync(topic, callback)` et `PublishAsync(topic, message)`. Les messages sont petits (environ 1 Ko), la livraison n'est pas garantie, et il y a des limites de fréquence par serveur. Entoure les appels de `pcall`. Utilise-le pour des signaux, pas pour un état qui doit persister (celui-ci va dans les DataStores ou MemoryStores).
- **TeleportService** : `TeleportAsync(placeId, players, teleportOptions)` côté serveur. Les données de téléportation définies dans `TeleportOptions` passent par le client : considère-les comme non fiables. Recalcule tout ce qui compte à partir des DataStores à l'arrivée. Gère toujours les échecs de téléportation (`TeleportInitFailed`) avec un nouvel essai.

## 9. Patterns de conception face aux exploits

- **Déplacements** : les personnages appartiennent à leur client, donc les hacks de vitesse, de vol et de téléportation sont possibles. Échantillonne les positions côté serveur environ une fois par seconde et compare la distance parcourue à `WalkSpeed × temps écoulé × tolérance`. Tiens compte des chutes, des véhicules et des téléportations faites par ton propre code. Corrige le joueur (ramène-le en arrière) plutôt que de le bannir sur un seul échantillon.
- **Objets physiques** : garde les objets importants sous l'autorité du serveur avec `SetNetworkOwner(nil)` (voir `roblox-physics`).
- **Économie** : le serveur décide de chaque changement de monnaie (`roblox-simulator-economy`).
- **L'anti-triche dans des LocalScripts** n'est au mieux qu'un ralentisseur, car les exploiteurs peuvent le désactiver. Les vraies défenses sont les vérifications serveur ci-dessus.

## 10. Débogage

- Teste avec **Test → Clients and Servers → Local Server avec 2 joueurs ou plus** (les noms exacts varient selon la version de Studio). Le mode Play en solo exécute bien un serveur et un client, et suffit pour vérifier qu'un remote arrive et que son handler tourne. Il ne montre pas ce que voient les autres joueurs : pour tout ce qui implique un deuxième joueur (une cible, la réplication vers les autres), il faut Local Server.
- En Play solo, bascule la vue Current Client/Server pour voir ce que chaque côté possède réellement.
- La Developer Console (F9) affiche les statistiques réseau, et le MicroProfiler montre les pics réseau.
- « Ça marche pour moi mais pas pour les autres joueurs » signifie presque toujours qu'un client a changé quelque chose qui n'est pas répliqué. Déplace ce changement côté serveur.

## 11. Comment répondre

- Toute fonctionnalité qui traverse la frontière client-serveur a deux scripts : le client (avec son emplacement) et le handler serveur (avec la validation de la section 3). Nomme le remote et indique où il se trouve.
- Rends la frontière de confiance explicite : ce que le client envoie, ce que le serveur vérifie, et ce que le serveur décide.
- Si le code existant de l'utilisateur fait confiance aux valeurs du client, explique l'exploit en une phrase et montre la version corrigée.
- Branche chaque remote derrière `RemoteGuard` (section 3), y compris ceux que l'utilisateur n'a pas mentionnés mais que ton code ajoute.
- Sois honnête sur ce qui reste exploitable (téléportation, cadence maximale) et garde la version corrigée jouable pour les joueurs honnêtes (marges de latence).
- Quand tu proposes des tests, donne pour chacun les préconditions (outil en main, nombre de joueurs, mode de test) et le résultat attendu, en suivant l'ordre réel des vérifications du code.
- N'affirme pas un comportement du moteur que tu n'as pas vérifié (par exemple l'effet exact de NaN sur `Health`) : dis plutôt que la valeur est refusée. Ne présente pas comme un fait une supposition sur du code que l'utilisateur n'a pas montré.
