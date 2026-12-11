---
name: roblox-datastores
description: "Sauvegarder et charger en toute sécurité les données persistantes des joueurs Roblox avec DataStoreService. Couvre le chargement avec réessais, valeurs par défaut et migrations, UpdateAsync, la sauvegarde automatique avec PlayerRemoving et BindToClose, le verrouillage de session contre la duplication, les budgets de requêtes et limites, la sérialisation de Vector3, Color3 et autres types, les classements OrderedDataStore, MemoryStoreService, l'historique des versions et ProfileStore. Utilise cette skill dès que l'utilisateur veut sauvegarder des pièces, stats, inventaires, pets ou réglages dans un jeu Roblox, mentionne DataStore, GetAsync, SetAsync, UpdateAsync, ProfileService ou ProfileStore, les classements globaux, ou signale des pertes de données, des remises à zéro, des duplications d'objets ou des avertissements « DataStore request was added to queue »."
license: Apache-2.0
metadata:
  openjarvis:
    version: "0.3.1"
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
- Ce réglage ne concerne que Studio. Dans le jeu en ligne, les DataStores sont toujours accessibles : il n'y a rien à activer.
- Dans Studio, si les DataStores ne répondent pas (place jamais publié, ou accès aux API désactivé), le module de la section 4 joue avec des données neuves qui ne sont jamais sauvegardées, et l'écrit dans la sortie. En ligne, un chargement raté expulse le joueur pour protéger ses vraies données.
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

Le script ci-dessous est une base complète et sûre, sans dépendance. Il :

- charge avec réessais, et refuse de sauvegarder des données qui n'ont pas pu être chargées (la cause la plus fréquente des remises à zéro) ;
- pose un **verrou de session** (section 6) : un seul serveur à la fois peut écrire les données d'un joueur, et un verrou abandonné par un serveur planté est repris de force après au plus 45 s d'attente ;
- continue de fonctionner dans Studio si les DataStores sont indisponibles (`GetDataStore` dans un `pcall`), sans rien sauvegarder ;
- complète les nouveaux champs avec leurs valeurs par défaut ;
- sauvegarde automatiquement, au départ du joueur, à l'arrêt du serveur (en attendant la fin des écritures), et quelques secondes après un changement important avec `saveSoon` ;
- ne lance jamais deux sauvegardes en même temps pour un même joueur.

Pour un jeu en production, ProfileStore (section 6) fait tout cela et plus. Ce module convient quand l'utilisateur ne veut pas de dépendance ou veut comprendre chaque ligne.

```lua
-- ServerScriptService/PlayerData (ModuleScript), chargé une fois par un Script serveur
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local STORE_NAME = if RunService:IsStudio() then "PlayerData_dev" else "PlayerData_v1"
local SCHEMA_VERSION = 1
local AUTOSAVE_INTERVAL = 120 -- secondes ; chaque sauvegarde rafraîchit aussi le verrou
local MAX_ATTEMPTS = 4
local LOCK_STALE_AFTER = 3 * AUTOSAVE_INTERVAL -- verrou non rafraîchi depuis 6 min : son serveur est mort
local LOCK_MAX_WAIT = 45 -- secondes laissées à l'ancien serveur pour finir sa sauvegarde, avant de reprendre le verrou de force
local LOCK_RETRY_DELAY = 5
local SAVE_SOON_DELAY = 10 -- regroupe les sauvegardes demandées après un achat (6 s minimum entre deux écritures d'une clé)

-- GetDataStore échoue dans un place jamais publié, ou sans accès aux API dans Studio.
local storeOk, storeOrErr = pcall(DataStoreService.GetDataStore, DataStoreService, STORE_NAME)
local store: DataStore? = if storeOk then storeOrErr else nil
if not storeOk then
	warn(`DataStores indisponibles : {storeOrErr}. Publie le place et active l'accès aux API (section 2).`)
end

local DEFAULT_DATA = {
	schema = SCHEMA_VERSION,
	coins = 0,
	inventory = {},
	purchaseIds = {}, -- reçus de produits développeur déjà accordés (voir roblox-simulator-economy)
}

type Session = { data: { [string]: any }, token: string, saving: boolean, saveQueued: boolean, memoryOnly: boolean }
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

-- Un jeton par chargement : même un retour rapide sur le même serveur ne partage pas le verrou.
local function newLock(token: string)
	return { token = token, jobId = game.JobId, time = os.time() }
end

function PlayerData.load(player: Player): boolean
	if not store then
		if RunService:IsStudio() then
			-- Studio sans DataStores : on joue avec des données neuves, jamais sauvegardées.
			sessions[player] = { data = deepCopy(DEFAULT_DATA), token = "", saving = false, saveQueued = false, memoryOnly = true }
			return true
		end
		player:Kick("Impossible de charger tes données. Reviens dans une minute.")
		return false
	end

	local token = HttpService:GenerateGUID(false)
	local started = os.clock()
	while player.Parent do
		local force = os.clock() - started >= LOCK_MAX_WAIT
		local lockedElsewhere = false
		local ok, result = withRetries(function()
			return store:UpdateAsync(keyFor(player), function(stored)
				local lock = stored and stored.lock
				lockedElsewhere = lock ~= nil
					and lock.token ~= token
					and os.time() - lock.time < LOCK_STALE_AFTER
				if lockedElsewhere and not force then
					return nil -- annule l'écriture : un autre serveur sauvegarde encore ce joueur
				end
				local data = if stored then migrate(reconcile(stored, DEFAULT_DATA)) else deepCopy(DEFAULT_DATA)
				data.lock = newLock(token) -- cette session devient la seule à pouvoir écrire ces données
				return data, { player.UserId } -- la liste d'UserId sert aux demandes d'effacement RGPD
			end)
		end)
		if not ok then
			if RunService:IsStudio() then
				-- Test dans Studio sans accès aux DataStores : données neuves, jamais sauvegardées.
				warn(`DataStores injoignables dans Studio ({result}) : données de test non sauvegardées.`)
				sessions[player] = { data = deepCopy(DEFAULT_DATA), token = "", saving = false, saveQueued = false, memoryOnly = true }
				return true
			end
			-- En ligne : ne PAS créer de session, sauvegarder les valeurs par défaut écraserait les vraies données.
			player:Kick("Impossible de charger tes données. Reviens dans une minute.")
			return false
		end
		if not lockedElsewhere or force then
			if lockedElsewhere then
				warn(`Verrou de {player.UserId} repris de force après {LOCK_MAX_WAIT} s d'attente`)
			end
			sessions[player] = { data = result, token = token, saving = false, saveQueued = false, memoryOnly = false }
			if not player.Parent then
				PlayerData.save(player, true) -- parti pendant le chargement : libère le verrou posé
				return false
			end
			return true
		end
		task.wait(LOCK_RETRY_DELAY)
	end
	return false
end

-- Renvoie true une fois les dernières données écrites en sécurité.
function PlayerData.save(player: Player, release: boolean?): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	if session.memoryOnly then
		if release then
			sessions[player] = nil
		end
		return true -- Studio sans DataStores : rien à écrire
	end
	while session.saving do
		task.wait()
	end
	if sessions[player] ~= session then
		-- La session a été fermée pendant l'attente : rien ne garantit que nos derniers changements
		-- sont écrits. L'appelant réessaiera (ProcessReceipt le fera au retour du joueur).
		return false
	end
	session.saving = true
	local lockLost = false
	local ok, err = withRetries(function()
		return store:UpdateAsync(keyFor(player), function(stored)
			local lock = stored and stored.lock
			lockLost = lock == nil or lock.token ~= session.token
			if lockLost then
				return nil -- une autre session a repris ces données : ne jamais les écraser
			end
			-- Ne doit pas bloquer. Renvoyer nil annulerait l'écriture.
			session.data.lock = if release then nil else newLock(session.token)
			return session.data, { player.UserId }
		end)
	end)
	session.saving = false
	if ok and lockLost then
		warn(`Verrou perdu pour {player.UserId} : sauvegarde annulée`)
		sessions[player] = nil
		if player.Parent then
			player:Kick("Tes données ont été ouvertes sur un autre serveur. Reconnecte-toi.")
		end
		return false
	end
	if not ok then
		warn(`Échec de la sauvegarde de {player.UserId} : {err}`)
	end
	if release then
		sessions[player] = nil
	end
	return ok
end

-- Après un changement important (achat d'outil, pet rare, rebirth) : sauvegarde dans quelques secondes,
-- en regroupant les demandes rapprochées. Ne remplace pas la sauvegarde avant PurchaseGranted.
function PlayerData.saveSoon(player: Player)
	local session = sessions[player]
	if not session or session.saveQueued then
		return
	end
	session.saveQueued = true
	task.delay(SAVE_SOON_DELAY, function()
		session.saveQueued = false
		if sessions[player] == session then
			PlayerData.save(player)
		end
	end)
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

-- Le serveur dispose d'environ 30 secondes après le début de l'arrêt. On sauvegarde tout le monde en parallèle,
-- puis on attend que toutes les écritures soient finies.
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
- Après un achat ou un gain important, appelle `PlayerData.saveSoon(player)`. Pour un achat en Robux, appelle `PlayerData.save(player)` et attends son résultat avant de confirmer (voir `roblox-simulator-economy`).
- Si un joueur est expulsé avec « Tes données ont été ouvertes sur un autre serveur », c'est qu'une autre session a repris le verrou : ce serveur arrête d'écrire, ce qui évite une duplication.

## 5. API de lecture et d'écriture : laquelle utiliser

- **`UpdateAsync(key, transform)`** : à utiliser pour toutes les écritures. Elle lit la dernière valeur, exécute ta transformation et écrit de façon atomique. La transformation peut s'exécuter plusieurs fois, ne doit pas bloquer, et peut renvoyer `nil` pour annuler.
- **`SetAsync`** : écrase sans lire. Acceptable seulement si la valeur précédente n'a vraiment aucune importance.
- **`GetAsync`** : le résultat est mis en cache quelques secondes sur ce serveur. Passe des `DataStoreGetOptions` avec `UseCache = false` quand tu as besoin d'une lecture fraîche.
- **`IncrementAsync`** : compteur atomique pour des valeurs entières (statistiques globales).
- **`RemoveAsync`** : supprime la clé ; les versions restent disponibles pour une restauration.
- **Historique des versions** : `ListVersionsAsync` et `GetVersionAsync` permettent de restaurer les données d'un joueur d'avant une mauvaise mise à jour. Mentionne-le chaque fois qu'un utilisateur signale une remise à zéro : la récupération est souvent possible.
- **Migrations** : stocke un numéro `schema` et mets à niveau les anciennes données au chargement, dans `migrate`. Ne suppose jamais que chaque table sauvegardée contient tes champs les plus récents.

## 6. Verrouillage de session (contre la duplication)

Le problème : un joueur quitte le serveur A et rejoint le serveur B avant la fin de la sauvegarde de A. Le serveur B charge des données périmées. La dernière sauvegarde arrivée l'emporte : des objets disparaissent ou se dupliquent. Avec les échanges entre joueurs ou les achats en Robux, cela devient exploitable.

Solutions, de la meilleure à la moins bonne :

1. **ProfileStore** (par loleris, le successeur de ProfileService). Elle gère les verrous de session, leur reprise quand un serveur ne répond plus, la sauvegarde automatique et l'arrêt du serveur. C'est le choix à recommander en premier pour un jeu en production. Esquisse, avec les noms de la version 1 (vérifie-les dans sa documentation avant de les donner comme définitifs) :

```lua
local ProfileStore = require(game.ServerScriptService.ProfileStore) -- installé depuis sa page officielle
local PlayerStore = ProfileStore.New("PlayerData_v1", DEFAULT_DATA)
local profiles: { [Player]: any } = {}

Players.PlayerAdded:Connect(function(player)
	local profile = PlayerStore:StartSessionAsync(`{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players -- abandonne si le joueur part pendant l'attente
		end,
	})
	if not profile then
		player:Kick("Impossible de charger tes données. Reviens dans une minute.")
		return
	end
	profile:AddUserId(player.UserId) -- RGPD
	profile:Reconcile() -- ajoute les champs manquants depuis DEFAULT_DATA
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Ta session a été ouverte ailleurs. Reconnecte-toi.")
	end)
	if player.Parent == Players then
		profiles[player] = profile -- les données sont dans profile.Data
	else
		profile:EndSession()
	end
end)

Players.PlayerRemoving:Connect(function(player)
	local profile = profiles[player]
	if profile then
		profile:EndSession()
	end
end)
```

2. **Le verrou du module de la section 4**, sans dépendance. Son fonctionnement, à expliquer quand tu le fournis :
   - Au chargement, la transformation d'`UpdateAsync` pose `lock = { token, jobId, time }`, avec un jeton unique par chargement.
   - Si une autre session détient un verrou récent, le chargement annule l'écriture (`return nil`) et réessaie toutes les 5 s. L'ancien serveur a ainsi le temps de finir sa sauvegarde de départ.
   - **Reprise forcée** : un verrou qui n'a pas été rafraîchi depuis `LOCK_STALE_AFTER` (3 sauvegardes automatiques manquées) est repris tout de suite. Sinon, il l'est après `LOCK_MAX_WAIT` (45 s) d'attente. Sans cette reprise, un joueur dont le serveur a planté serait expulsé à chaque connexion pendant de longues minutes.
   - Chaque sauvegarde rafraîchit l'heure du verrou, et vérifie qu'il appartient toujours à la session. Sinon, elle annule l'écriture et expulse le joueur de ce serveur : la session qui a repris le verrou fait foi.
   - La sauvegarde finale au départ efface le verrou.
   - Compromis : une reprise forcée alors que l'ancien serveur vit encore lui fait perdre ses changements non sauvegardés (au plus l'intervalle de sauvegarde automatique), mais ne duplique jamais rien.

Un verrou est indispensable dès qu'il y a des échanges ou des achats de valeur. Sans eux, il reste fortement recommandé : le coût est faible.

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
| Après le crash d'un serveur, un joueur est expulsé à chaque connexion pendant des minutes | Verrou de session sans reprise forcée (section 6) |
| Erreur au `require` du module dans un place jamais publié | `GetDataStore` appelé sans `pcall` (section 4) |
| Erreurs « Cannot store ... in data store », ou champs sauvegardés manquants | Table mixte, clés numériques, ou Instance ou Vector3 sauvegardé directement |

## 11. Comment répondre

- Pour un jeu destiné à la production, recommande d'abord ProfileStore (section 6), surtout avec des achats en Robux ou des échanges. Donne le module de la section 4 comme alternative sans dépendance, ou quand l'utilisateur veut le code complet. Ne livre jamais de sauvegarde sans verrou de session ni reprise forcée d'un verrou abandonné.
- Explique en une phrase la protection « ne pas sauvegarder ce qui n'a pas été chargé », car c'est la partie que les utilisateurs suppriment le plus souvent.
- Sépare les données de test : stockage `_dev` dans Studio, comme dans le module.
- Ne dis pas qu'un jeu « fonctionne sans accès aux API » en général : c'est seulement le mode test de Studio, sans sauvegarde. En ligne, les API sont toujours accessibles.
- Indique le type et l'emplacement de chaque script, et mentionne le réglage API Services.
- Garde toutes les lectures et écritures côté serveur. Si le design de l'utilisateur fait envoyer par le client les valeurs à sauvegarder, refais-le pour que le client envoie des intentions et que le serveur décide (voir `roblox-networking`).
