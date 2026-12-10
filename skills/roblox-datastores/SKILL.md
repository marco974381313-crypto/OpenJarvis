---
name: roblox-datastores
description: "Sauvegarder et charger en toute sécurité les données persistantes des joueurs Roblox avec DataStoreService. Couvre le chargement avec réessais, valeurs par défaut et migrations, UpdateAsync, la sauvegarde automatique avec PlayerRemoving et BindToClose, le verrouillage de session contre la duplication, les budgets de requêtes et limites, la sérialisation de Vector3, Color3 et autres types, les classements OrderedDataStore, MemoryStoreService, l'historique des versions et ProfileStore. Utilise cette skill dès que l'utilisateur veut sauvegarder des pièces, stats, inventaires, pets ou réglages dans un jeu Roblox, mentionne DataStore, GetAsync, SetAsync, UpdateAsync, ProfileService ou ProfileStore, les classements globaux, ou signale des pertes de données, des remises à zéro, des duplications d'objets ou des avertissements « DataStore request was added to queue »."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.2.0"
    tags: [roblox, luau, datastore, persistence, gamedev]
---

# DataStores Roblox

Objectif : des données de joueurs qui ne s'effacent jamais, ne se dupliquent jamais, et survivent aux arrêts de serveur et au bridage des requêtes. La perte de données est le bug le plus grave qu'un jeu Roblox puisse livrer : privilégie la sécurité à l'astuce.

## 1. Choisir le bon stockage

| Besoin | Utiliser |
|---|---|
| Progression par joueur (pièces, inventaire, réglages) | `DataStoreService:GetDataStore(name)` : une clé par joueur contenant une seule table |
| Classement global « top 100 » | `GetOrderedDataStore(name)` : valeurs entières uniquement, lues avec `GetSortedAsync` |
| État temporaire partagé entre serveurs (files de matchmaking, événements en direct, verrous) | `MemoryStoreService` (`SortedMap`, `Queue`, `HashMap`) : rapide, avec une expiration sur chaque élément |
| Signaux entre serveurs (annonces, « le joueur X a rejoint le serveur Y ») | `MessagingService` (voir `roblox-networking`) |
| Échanges, achats, ou tout ce qui ne doit jamais se dupliquer | Un stockage avec verrou de session : la bibliothèque ProfileStore, ou le verrou de la section 6 |

Les DataStores sont **réservés au serveur**. Un client ne peut jamais les lire ni les écrire directement : il passe par un remote, et le serveur valide la demande.

## 2. Mise en place et tests

- Publie le place, puis active dans Studio **Game Settings → Security → Enable Studio Access to API Services** (les noms de menus peuvent changer selon la version de Studio).
- Les tests dans Studio lisent et écrivent les mêmes données que le jeu en ligne. Teste sur un autre nom de stockage (par exemple `PlayerData_dev` quand `RunService:IsStudio()`) ou sur un place de test séparé, pour que les tests ne puissent pas corrompre les données des vrais joueurs.
- Ne renomme jamais le stockage de production à la légère. Un nouveau nom, c'est un stockage vide : tous les joueurs repartent de zéro. Migre les données à la place (section 5).

## 3. Ce qu'on peut stocker

- Uniquement des données compatibles JSON : chaînes, nombres, booléens, et tables qui sont soit des tableaux (1..n, sans trous), soit des dictionnaires à clés **texte**.
- Impossible à stocker tel quel : Instances, `Vector3`, `CFrame`, `Color3`, `EnumItem`, fonctions, métatables, NaN et l'infini. Sérialise-les :

```lua
local function encodeVector3(v: Vector3) return { v.X, v.Y, v.Z } end
local function decodeVector3(t) return Vector3.new(t[1], t[2], t[3]) end
local function encodeColor3(c: Color3) return c:ToHex() end
local function decodeColor3(s: string) return Color3.fromHex(s) end
-- EnumItem : stocke item.Name, restaure avec Enum.Material[name]
```

- Les clés de dictionnaire numériques (`items[1001] = true`) sont converties ou refusées. Utilise `items["1001"]`.
- Limites à prévoir : environ 4 Mo par valeur, et 50 caractères par nom de clé et par nom de stockage. Les quotas de stockage par expérience augmentent avec le nombre total de joueurs. Vérifie les chiffres actuels dans la Creator Documentation et dans le Data Stores Manager du Creator Hub, car Roblox les révise.
- Indexe par `UserId`, jamais par pseudo, car les pseudos changent : `` `player_{player.UserId}` ``.

## 4. Le système de sauvegarde de base

Le script ci-dessous est une base complète et sûre pour un jeu sans échanges entre joueurs. Il charge avec réessais, refuse de sauvegarder des données qui n'ont pas pu être chargées (la cause la plus fréquente des remises à zéro), complète les nouveaux champs avec leurs valeurs par défaut, sauvegarde automatiquement, au départ du joueur et à l'arrêt du serveur, et ne lance jamais deux sauvegardes en même temps pour un même joueur.

```lua
-- ServerScriptService/PlayerData (ModuleScript), chargé une fois par un Script serveur
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local STORE_NAME = if RunService:IsStudio() then "PlayerData_dev" else "PlayerData_v1"
local SCHEMA_VERSION = 1
local AUTOSAVE_INTERVAL = 120 -- secondes
local MAX_ATTEMPTS = 4

local store = DataStoreService:GetDataStore(STORE_NAME)

local DEFAULT_DATA = {
	schema = SCHEMA_VERSION,
	coins = 0,
	inventory = {},
	purchaseIds = {}, -- reçus de produits développeur déjà accordés (voir roblox-simulator-economy)
}

type Session = { data: { [string]: any }, saving: boolean }
local sessions: { [Player]: Session } = {}

local PlayerData = {}

local function deepCopy(t)
	local copy = {}
	for k, v in t do
		copy[k] = if type(v) == "table" then deepCopy(v) else v
	end
	return copy
end

-- Ajoute les champs apparus après la première sauvegarde de ce joueur.
local function reconcile(data, defaults)
	for k, v in defaults do
		if data[k] == nil then
			data[k] = if type(v) == "table" then deepCopy(v) else v
		end
	end
	return data
end

local function migrate(data)
	-- Exemple : if data.schema < 2 then data.gems = data.diamonds; data.diamonds = nil; data.schema = 2 end
	return data
end

local function withRetries(fn)
	local lastErr
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		warn(`Échec DataStore, tentative {attempt}/{MAX_ATTEMPTS} : {result}`)
		if attempt < MAX_ATTEMPTS then
			task.wait(math.min(2 ^ attempt, 8))
		end
	end
	return false, lastErr
end

local function keyFor(player: Player): string
	return `player_{player.UserId}`
end

function PlayerData.load(player: Player): boolean
	local ok, stored = withRetries(function()
		return store:GetAsync(keyFor(player))
	end)
	if not player.Parent then
		return false -- le joueur est parti pendant le chargement
	end
	if not ok then
		-- Ne PAS créer de session : sauvegarder les valeurs par défaut écraserait les vraies données.
		player:Kick("Impossible de charger tes données. Reviens dans une minute.")
		return false
	end
	local data = if stored then migrate(reconcile(stored, DEFAULT_DATA)) else deepCopy(DEFAULT_DATA)
	sessions[player] = { data = data, saving = false }
	return true
end

-- Renvoie true une fois les dernières données écrites en sécurité.
function PlayerData.save(player: Player, release: boolean?): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	while session.saving do
		task.wait()
	end
	if sessions[player] ~= session then
		return true -- un autre appel a déjà sauvegardé et libéré cette session
	end
	session.saving = true
	local ok, err = withRetries(function()
		return store:UpdateAsync(keyFor(player), function(_old)
			-- Ne doit pas bloquer. Renvoyer nil annulerait l'écriture.
			return session.data, { player.UserId } -- la liste d'UserId sert aux demandes d'effacement RGPD
		end)
	end)
	session.saving = false
	if not ok then
		warn(`Échec de la sauvegarde de {player.UserId} : {err}`)
	end
	if release then
		sessions[player] = nil
	end
	return ok
end

function PlayerData.get(player: Player)
	local session = sessions[player]
	return session and session.data -- nil tant que le chargement n'est pas fini : l'appelant doit le gérer
end

Players.PlayerAdded:Connect(PlayerData.load)
for _, player in Players:GetPlayers() do
	task.spawn(PlayerData.load, player)
end

Players.PlayerRemoving:Connect(function(player)
	PlayerData.save(player, true)
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		for player in sessions do
			task.spawn(PlayerData.save, player, false)
		end
	end
end)

-- Le serveur dispose d'environ 30 secondes après le début de l'arrêt. On sauvegarde tout le monde en parallèle.
game:BindToClose(function()
	for player in sessions do
		task.spawn(PlayerData.save, player, true)
	end
	local deadline = os.clock() + 25
	while next(sessions) and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return PlayerData
```

Utilisation :

- Charge le module depuis un seul Script serveur au démarrage : `require(game.ServerScriptService.PlayerData)`.
- Le code de jeu modifie `PlayerData.get(player).coins` et recopie la valeur pour le client (une valeur leaderstats ou un attribut du Player). Les clients n'envoient jamais les valeurs à sauvegarder.
- Tout code qui lit les données doit gérer le cas où `get` renvoie `nil` parce que le joueur charge encore.

## 5. API de lecture et d'écriture : laquelle utiliser

- **`UpdateAsync(key, transform)`** : à utiliser pour toutes les écritures. Elle lit la dernière valeur, exécute ta transformation et écrit de façon atomique. La transformation peut s'exécuter plusieurs fois, ne doit pas bloquer, et peut renvoyer `nil` pour annuler.
- **`SetAsync`** : écrase sans lire. Acceptable seulement si la valeur précédente n'a vraiment aucune importance.
- **`GetAsync`** : le résultat est mis en cache quelques secondes sur ce serveur. Passe des `DataStoreGetOptions` avec `UseCache = false` quand tu as besoin d'une lecture fraîche.
- **`IncrementAsync`** : compteur atomique pour des valeurs entières (statistiques globales).
- **`RemoveAsync`** : supprime la clé ; les versions restent disponibles pour une restauration.
- **Historique des versions** : `ListVersionsAsync` et `GetVersionAsync` permettent de restaurer les données d'un joueur d'avant une mauvaise mise à jour. Mentionne-le chaque fois qu'un utilisateur signale une remise à zéro : la récupération est souvent possible.
- **Migrations** : stocke un numéro `schema` et mets à niveau les anciennes données au chargement, dans `migrate`. Ne suppose jamais que chaque table sauvegardée contient tes champs les plus récents.

## 6. Verrouillage de session (contre la duplication)

Le problème : un joueur quitte le serveur A et rejoint le serveur B avant la fin de la sauvegarde de A. Le serveur B charge des données périmées. La dernière sauvegarde arrivée l'emporte : des objets disparaissent ou se dupliquent. Avec les échanges entre joueurs, cela devient exploitable.

Solutions, de la meilleure à la moins bonne :

1. **Utiliser ProfileStore** (par loleris, le successeur de ProfileService). Elle gère les verrous de session, la sauvegarde automatique, l'arrêt du serveur et le suivi des reçus. Consulte sa documentation actuelle pour l'installation.
2. **Implémenter un verrou soi-même.** Dans la transformation d'`UpdateAsync` au chargement, stocke `lock = { jobId = game.JobId, time = os.time() }`. Si le verrou d'un autre serveur est récent (quelques minutes) et n'est pas le tien, attends et réessaie, puis expulse le joueur avec un message après plusieurs tentatives. Rafraîchis l'heure du verrou à chaque sauvegarde automatique, et efface-le lors de la sauvegarde finale au départ. Chaque sauvegarde suivante doit vérifier que le verrou t'appartient toujours, et annuler (renvoyer `nil`) sinon.

Sans échanges, la base de la section 4 avec des sauvegardes automatiques fréquentes suffit en général. Avec des échanges ou des achats de valeur, utilise un verrou.

## 7. Budgets de requêtes et bridage

- Chaque type de requête a un budget par serveur qui augmente avec le nombre de joueurs, à peu près « 60 + 10 × joueurs » requêtes par minute et par type. Les écritures sur une même clé doivent être espacées de quelques secondes. Vérifie les limites actuelles dans la Creator Documentation.
- Vérifie le budget avant les écritures facultatives : `DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)`.
- « DataStore request was added to queue » signifie que tu dépasses le budget. Causes habituelles : sauvegarder à chaque pièce gagnée, ou une clé par objet au lieu d'une table par joueur. Regroupe les changements en mémoire, puis sauvegarde automatiquement, au départ et à l'arrêt.
- N'écris pas dans les stockages ordonnés (classements) à chaque changement. Mets-les à jour toutes les quelques minutes et au départ du joueur.

## 8. Classement global avec OrderedDataStore

```lua
local leaderboard = DataStoreService:GetOrderedDataStore("Coins_v1")

-- Écrire de temps en temps (au départ ou toutes les quelques minutes), avec une valeur entière uniquement.
pcall(function()
	leaderboard:SetAsync(`player_{player.UserId}`, math.floor(coins))
end)

-- Lire le top 50, garder le résultat en cache et le rafraîchir toutes les une ou deux minutes.
local ok, pages = pcall(function()
	return leaderboard:GetSortedAsync(false, 50) -- false = ordre décroissant
end)
if ok then
	for rank, entry in pages:GetCurrentPage() do
		local userId = tonumber(string.match(entry.key, "%d+"))
		print(rank, userId, entry.value)
	end
end
```

Les valeurs doivent être des entiers. Pour des nombres de simulateur (au-delà d'environ 1e15), stocke plutôt un logarithme encodé (voir `roblox-simulator-economy`). Récupère les pseudos avec `Players:GetNameFromUserIdAsync` dans un `pcall`, et garde-les en cache.

## 9. MemoryStoreService en bref

- Les données expirent : indique une expiration à chaque écriture (le maximum se compte en jours). C'est pour un état qu'on peut perdre, pas pour la progression.
- `SortedMap` convient aux classements en direct entre serveurs et aux tables de verrous. `Queue` convient au matchmaking. `HashMap` convient à un état clé-valeur partagé.
- Il a son propre quota, qui dépend du nombre de joueurs connectés. Utilise aussi `UpdateAsync` pour les changements atomiques.

## 10. Diagnostiquer les problèmes de données

| Symptôme | Cause probable |
|---|---|
| Les données de tout le monde sont remises à zéro | Nom du stockage modifié, ou Studio a écrit dans le stockage de production |
| Les données d'un seul joueur sont remises à zéro | Un chargement raté suivi d'une sauvegarde des valeurs par défaut (il manque la protection de la section 4) |
| Les données se sauvegardent en ligne mais pas dans Studio | Accès aux API non activé, ou la session Studio s'est fermée avant la fin de `BindToClose` |
| Objets dupliqués après des échanges | Pas de verrou de session (section 6) |
| Erreurs « attempt to index nil » aléatoires | Du code lit les données avant la fin de `load` |
| Erreurs « Cannot store ... in data store », ou champs sauvegardés manquants | Table mixte, clés numériques, ou Instance ou Vector3 sauvegardé directement |

## 11. Comment répondre

- Pars par défaut du pattern de la section 4 (ou de ProfileStore pour les jeux avec échanges). Explique en une phrase la protection « ne pas sauvegarder ce qui n'a pas été chargé », car c'est la partie que les utilisateurs suppriment le plus souvent.
- Indique le type et l'emplacement de chaque script, et mentionne le réglage API Services.
- Garde toutes les lectures et écritures côté serveur. Si le design de l'utilisateur fait envoyer par le client les valeurs à sauvegarder, refais-le pour que le client envoie des intentions et que le serveur décide (voir `roblox-networking`).
