---
name: roblox-networking
description: "Concevoir une communication client-serveur sécurisée dans Roblox. Couvre le modèle de réplication et les conteneurs répliqués, RemoteEvent, UnreliableRemoteEvent, RemoteFunction, BindableEvent, les attributs comme état répliqué, la validation côté serveur et la limitation de fréquence contre les exploiteurs, ce qui passe ou non par un remote, StreamingEnabled, la latence et la prédiction côté client, MessagingService entre serveurs, les données de TeleportService, et les secrets à garder hors du client. Utilise cette skill dès que l'utilisateur relie un LocalScript à un Script serveur, crée ou déclenche des remotes (FireServer, OnServerEvent, InvokeServer), demande pourquoi un changement fait sur le client n'apparaît pas pour les autres joueurs, s'inquiète des exploiteurs ou de l'anti-triche, ou rencontre des problèmes de « nil côté client » ou d'« infinite yield » dus à la réplication ou au streaming."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.2.0"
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
4. **Fréquence** : un délai minimal ou un « token bucket » par joueur sur chaque remote.
5. **Le serveur calcule les résultats** : le client envoie une intention (« acheter SpeedUpgrade », « frapper la cible X »), jamais des montants ni des résultats (« donne-moi 500 pièces », « j'ai infligé 100 dégâts »). Le serveur lit les prix, dégâts et récompenses dans sa propre configuration.
6. **Échouer en silence** : ignore les demandes invalides. Tu peux journaliser ou signaler les récidivistes, mais n'expulse pas à la première anomalie : la latence crée des faux positifs.

### Exemple : handler d'achat validé

```lua
-- ServerScriptService/ShopServer (Script)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local requestPurchase = ReplicatedStorage.Remotes.RequestPurchase :: RemoteEvent

local ITEMS = table.freeze({
	SpeedUpgrade = { price = 100 },
	JumpUpgrade = { price = 250 },
})
local COOLDOWN = 0.25
local lastRequest: { [Player]: number } = {}

requestPurchase.OnServerEvent:Connect(function(player: Player, itemId: unknown)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < COOLDOWN then
		return
	end
	lastRequest[player] = now

	if typeof(itemId) ~= "string" then
		return
	end
	local item = ITEMS[itemId]
	if not item then
		return
	end

	local coins = player:GetAttribute("Coins") or 0
	if coins < item.price then
		return
	end
	player:SetAttribute("Coins", coins - item.price)
	-- Enregistre l'amélioration dans les données serveur du joueur (voir roblox-datastores).
end)

Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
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
- Détection des coups : le client peut lancer un rayon pour choisir une cible et rester réactif, puis le serveur revérifie (ligne de vue, distance, cadence de tir, munitions) avant d'appliquer les dégâts.
- `player:GetNetworkPing()` donne la latence en secondes, utile pour régler les tolérances.
- N'attends jamais un aller-retour de remote dans du code exécuté à chaque image.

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

- Teste avec **Test → Clients and Servers → Local Server avec 2 joueurs ou plus** (les noms exacts varient selon la version de Studio). Le mode Play en solo cache de nombreux bugs de réplication.
- En Play solo, bascule la vue Current Client/Server pour voir ce que chaque côté possède réellement.
- La Developer Console (F9) affiche les statistiques réseau, et le MicroProfiler montre les pics réseau.
- « Ça marche pour moi mais pas pour les autres joueurs » signifie presque toujours qu'un client a changé quelque chose qui n'est pas répliqué. Déplace ce changement côté serveur.

## 11. Comment répondre

- Toute fonctionnalité qui traverse la frontière client-serveur a deux scripts : le client (avec son emplacement) et le handler serveur (avec la validation de la section 3). Nomme le remote et indique où il se trouve.
- Rends la frontière de confiance explicite : ce que le client envoie, ce que le serveur vérifie, et ce que le serveur décide.
- Si le code existant de l'utilisateur fait confiance aux valeurs du client, explique l'exploit en une phrase et montre la version corrigée.
