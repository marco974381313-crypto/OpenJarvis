-- ServerScriptService/Server/Services/PlayerData (ModuleScript)
-- Sauvegarde des joueurs avec verrou de session, d'après la skill roblox-datastores :
--   - réessais au chargement, et jamais de sauvegarde de données qui n'ont pas pu être chargées ;
--   - un seul serveur à la fois écrit les données d'un joueur (verrou repris de force après 45 s) ;
--   - sauvegarde automatique, au départ, à l'arrêt du serveur, et peu après un achat (saveSoon).
-- Dans Studio sans accès aux API, le jeu marche quand même avec des données de test non sauvegardées.
-- Main appelle PlayerData.onLoaded(...) puis PlayerData.start().
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))

local IS_STUDIO = RunService:IsStudio()
local STORE_NAME = if IS_STUDIO then "MotoVille_dev" else "MotoVille_v1" -- les tests de Studio ne touchent pas aux vraies données
local SCHEMA_VERSION = 1
local AUTOSAVE_INTERVAL = 120 -- secondes ; chaque sauvegarde rafraîchit aussi le verrou
local MAX_ATTEMPTS = 4
-- Dans Studio sans accès aux API, inutile d'attendre 14 s de réessais : on passe tout de suite en mode test.
local LOAD_ATTEMPTS = if IS_STUDIO then 1 else MAX_ATTEMPTS
local LOCK_STALE_AFTER = 3 * AUTOSAVE_INTERVAL -- verrou non rafraîchi depuis 6 min : son serveur est mort
-- Temps laissé à l'ancien serveur pour finir sa sauvegarde. Dans Studio, le magasin _dev n'est utilisé
-- par aucun serveur en ligne : un verrou restant vient d'un test arrêté brutalement, on le reprend aussitôt.
local LOCK_MAX_WAIT = if IS_STUDIO then 0 else 45
local LOCK_RETRY_DELAY = 5
local SAVE_SOON_DELAY = 10 -- regroupe les sauvegardes demandées après un achat

-- GetDataStore échoue dans un place jamais publié, ou sans accès aux API dans Studio.
local storeOk, storeOrErr = pcall(DataStoreService.GetDataStore, DataStoreService, STORE_NAME)
local store = if storeOk then storeOrErr else nil
if not storeOk then
	warn(`DataStores indisponibles : {storeOrErr}. Publie le place et active l'accès aux API (voir le README).`)
end

local FIRST_BIKE = Rules.firstBike().id
local DEFAULT_DATA = {
	schema = SCHEMA_VERSION,
	money = 0,
	bikes = { [FIRST_BIKE] = true }, -- motos achetées
	equipped = FIRST_BIKE,
	color = Rules.firstColor().id,
	records = {}, -- meilleur temps de chaque course, en secondes
	medals = {}, -- meilleure médaille de chaque course
	deliveries = 0,
	purchaseIds = {}, -- reçus de produits développeur déjà accordés
	passes = {}, -- passes achetés en Robux : [clé] = true, pour toujours
	daily = { last = -1, streak = 0 }, -- cadeau du jour : dernier jour récupéré (jours UTC depuis 1970) et série
}

type Session = { data: { [string]: any }, token: string, saving: boolean, saveQueued: boolean, memoryOnly: boolean }
local sessions: { [Player]: Session } = {}
local loadedCallbacks: { (Player, { [string]: any }) -> () } = {}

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
	-- Exemple pour plus tard : if data.schema < 2 then ... data.schema = 2 end
	return data
end

local function withRetries(fn, attempts: number)
	local lastErr
	for attempt = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		warn(`Échec DataStore, tentative {attempt}/{attempts} : {result}`)
		if attempt < attempts then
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

local function memorySession(): Session
	return { data = deepCopy(DEFAULT_DATA), token = "", saving = false, saveQueued = false, memoryOnly = true }
end

function PlayerData.load(player: Player): boolean
	if not store then
		if IS_STUDIO then
			sessions[player] = memorySession()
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
				lockedElsewhere = lock ~= nil and lock.token ~= token and os.time() - lock.time < LOCK_STALE_AFTER
				if lockedElsewhere and not force then
					return nil -- annule l'écriture : un autre serveur sauvegarde encore ce joueur
				end
				local data = if stored then migrate(reconcile(stored, DEFAULT_DATA)) else deepCopy(DEFAULT_DATA)
				data.lock = newLock(token) -- cette session devient la seule à pouvoir écrire ces données
				return data, { player.UserId }
			end)
		end, LOAD_ATTEMPTS)
		if not ok then
			if IS_STUDIO then
				warn(`DataStores injoignables dans Studio ({result}) : données de test non sauvegardées.`)
				sessions[player] = memorySession()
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
		-- Session fermée pendant l'attente : rien ne garantit que nos derniers changements sont écrits.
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
			session.data.lock = if release then nil else newLock(session.token)
			return session.data, { player.UserId }
		end)
	end, MAX_ATTEMPTS)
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

-- Après un changement important (achat d'une moto, record) : sauvegarde dans quelques secondes,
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

-- nil tant que le chargement n'est pas fini : l'appelant doit le gérer.
function PlayerData.get(player: Player)
	local session = sessions[player]
	return session and session.data
end

-- true dans Studio sans DataStores : rien n'est sauvegardé pour ce joueur.
function PlayerData.isMemoryOnly(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.memoryOnly
end

-- Appelé une fois par joueur, quand ses données sont prêtes.
function PlayerData.onLoaded(callback: (Player, { [string]: any }) -> ())
	table.insert(loadedCallbacks, callback)
end

local function onPlayerAdded(player: Player)
	if not PlayerData.load(player) then
		return
	end
	local data = PlayerData.get(player)
	if data then
		for _, callback in loadedCallbacks do
			task.spawn(callback, player, data)
		end
	end
end

local started = false
function PlayerData.start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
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

	-- Le serveur dispose d'environ 30 s après le début de l'arrêt : on sauvegarde tout le monde
	-- en parallèle, puis on attend la fin des écritures.
	game:BindToClose(function()
		for player in sessions do
			task.spawn(PlayerData.save, player, true)
		end
		local deadline = os.clock() + 25
		while next(sessions) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerData
