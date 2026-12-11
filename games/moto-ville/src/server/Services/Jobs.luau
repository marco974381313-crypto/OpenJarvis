-- ServerScriptService/Server/Services/Jobs (ModuleScript)
-- Missions : livraisons (récupérer une commande dans un commerce, la livrer à une adresse avant la fin du
-- chrono) et courses contre la montre à travers la ville.
-- Le serveur suit la position du joueur et décide seul qu'un point est atteint ; il refuse les temps
-- impossibles. Le client affiche ce que le serveur pose en attributs (Mission*).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local City = require(Shared:WaitForChild("City"))
local Config = require(Shared:WaitForChild("GameConfig"))
local Format = require(Shared:WaitForChild("Format"))
local Rules = require(Shared:WaitForChild("Rules"))
local Economy = require(script.Parent.Economy)
local PlayerData = require(script.Parent.PlayerData)
local PlayerState = require(script.Parent.PlayerState)
local RemoteGuard = require(script.Parent.RemoteGuard)
local Remotes = require(script.Parent.Remotes)

local TICK = 0.1
local MAX_STEP = 60 -- au-delà, c'est une téléportation (ou une réapparition) : le passage ne compte pas
local MEDAL_RANK = { Or = 1, Argent = 2, Bronze = 3 }
local MEDAL_TEXT = { Or = "médaille d'or", Argent = "médaille d'argent", Bronze = "médaille de bronze" }

type Mission = {
	kind: string,
	stage: string,
	target: Vector3,
	radius: number,
	text: string,
	progress: string,
	deadline: number,
	raceStart: number,
	-- livraison
	shop: any?,
	distance: number,
	startedAt: number,
	-- course
	race: any?,
	points: { Vector3 },
	index: number,
}

local Jobs = {}

local missions: { [Player]: Mission } = {}
local lastPosition: { [Player]: Vector3 } = {}
local chaining: { [Player]: boolean } = {}
local random = Random.new()

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function publish(player: Player)
	local m = missions[player]
	player:SetAttribute("MissionKind", if m then m.kind else "")
	player:SetAttribute("MissionText", if m then m.text else "")
	player:SetAttribute("MissionTarget", if m then m.target else Vector3.zero)
	player:SetAttribute("MissionDeadline", if m then m.deadline else 0)
	player:SetAttribute("MissionStart", if m then m.raceStart else 0)
	player:SetAttribute("MissionProgress", if m then m.progress else "")
	local nextPoint = m and m.kind == "race" and m.stage == "racing" and m.points[m.index + 1]
	player:SetAttribute("MissionNext", if nextPoint then nextPoint else nil)
end

local function newMission(kind: string): Mission
	return {
		kind = kind,
		stage = "",
		target = Vector3.zero,
		radius = 16,
		text = "",
		progress = "",
		deadline = 0,
		raceStart = 0,
		distance = 0,
		startedAt = 0,
		points = {},
		index = 0,
	}
end

local function stop(player: Player)
	missions[player] = nil
	publish(player)
end

-- Livraisons -------------------------------------------------------------------------------------------

local function startDelivery(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	-- Un des deux commerces les plus proches, pour ne pas traverser toute la ville à vide.
	local shops = City.shops()
	table.sort(shops, function(a, b)
		return (a.pickup - root.Position).Magnitude < (b.pickup - root.Position).Magnitude
	end)
	local shop = shops[random:NextInteger(1, math.min(2, #shops))]
	local m = newMission("delivery")
	m.stage = "pickup"
	m.shop = shop
	m.target = shop.pickup
	m.radius = Config.delivery.radius
	m.text = `Récupère la commande chez {shop.name}`
	m.progress = "Commande à récupérer"
	missions[player] = m
	publish(player)
end

local function onPickup(player: Player, m: Mission)
	local d = Config.delivery
	local candidates = {}
	for _, address in City.addresses() do
		local distance = Rules.routeDistance(address.position, m.shop.pickup)
		if distance >= d.minDistance and distance <= d.maxDistance then
			table.insert(candidates, { address = address, distance = distance })
		end
	end
	if #candidates == 0 then
		stop(player)
		return
	end
	local choice = candidates[random:NextInteger(1, #candidates)]
	m.stage = "drop"
	m.distance = choice.distance
	m.startedAt = now()
	m.deadline = now() + Rules.deliveryTime(choice.distance)
	m.target = choice.address.position
	m.text = `Livre la commande au {choice.address.label}`
	m.progress = Format.distance(choice.distance)
	publish(player)
	Remotes.notify(player, "Commande récupérée ! Livre-la avant la fin du chrono.", "success")
end

local function onDrop(player: Player, m: Mission)
	local data = PlayerData.get(player)
	local elapsed = now() - m.startedAt
	stop(player)
	if not data then
		return
	end
	if elapsed < Rules.deliveryMinTime(m.distance) then
		RemoteGuard.reject(player, "livraison impossible si vite")
		Remotes.notify(player, "Livraison refusée.", "warning")
		return
	end
	local onTime = now() <= m.deadline
	local reward = Rules.deliveryReward(m.distance, onTime)
	data.deliveries += 1
	PlayerState.deliveries(player, data)
	Economy.grant(player, reward, "Gameplay", if onTime then "Livraison à l'heure" else "Livraison")
	if onTime then
		Remotes.notify(player, `Livrée à l'heure : +{Format.money(reward)} (bonus compris) !`, "success")
	else
		Remotes.notify(player, `Livrée en retard : +{Format.money(reward)}.`, "info")
	end
	-- Le service continue : une nouvelle commande arrive tant que le joueur n'arrête pas.
	task.delay(Config.delivery.nextDelay, function()
		if player.Parent and chaining[player] and not missions[player] then
			startDelivery(player)
		end
	end)
end

-- Courses ----------------------------------------------------------------------------------------------

local function startRace(player: Player, race)
	local m = newMission("race")
	m.stage = "start"
	m.race = race
	m.points = Rules.racePoints(race)
	m.index = 1
	m.target = m.points[1]
	m.radius = Config.race.radius
	m.text = `Va au départ : {race.name}`
	m.progress = "Départ"
	missions[player] = m
	publish(player)
end

local function finishRace(player: Player, m: Mission)
	local race = m.race
	local time = now() - m.raceStart
	local data = PlayerData.get(player)
	stop(player)
	if not data then
		return
	end
	if time < Rules.raceMinTime(race) then
		RemoteGuard.reject(player, "course impossible si vite")
		Remotes.notify(player, "Temps refusé.", "warning")
		return
	end
	local medal, reward = Rules.raceResult(race, time)
	local best = data.records[race.id]
	local record = not best or time < best
	if record then
		data.records[race.id] = math.floor(time * 10) / 10
	end
	local previous = data.medals[race.id]
	if medal and (not previous or MEDAL_RANK[medal] < (MEDAL_RANK[previous] or 99)) then
		data.medals[race.id] = medal
	end
	PlayerState.records(player, data)
	PlayerData.saveSoon(player)
	Economy.grant(player, reward, "Gameplay", race.name)
	local medalText = if medal then MEDAL_TEXT[medal] else "pas de médaille"
	local recordText = if record then " Nouveau record !" else ""
	Remotes.notify(player, `{race.name} : {Format.time(time)}, {medalText}. +{Format.money(reward)}.{recordText}`, if medal then "success" else "info")
end

local function advanceRace(player: Player, m: Mission)
	if m.stage == "start" then
		m.stage = "racing"
		m.raceStart = now()
		m.index = 2
		Remotes.notify(player, "C'est parti !", "success")
	elseif m.index >= #m.points then
		finishRace(player, m)
		return
	else
		m.index += 1
	end
	m.target = m.points[m.index]
	m.text = m.race.name
	m.progress = if m.index == #m.points then "Arrivée" else `Point {m.index - 1}/{#m.points - 1}`
	publish(player)
end

-- Suivi des positions ------------------------------------------------------------------------------------

-- Distance (à plat) entre le point visé et le trajet parcouru depuis le dernier tour de boucle :
-- un joueur rapide qui traverse le point entre deux mesures le valide quand même.
local function passedNear(target: Vector3, a: Vector3, b: Vector3, radius: number): boolean
	if math.abs(b.Y - target.Y) > 30 then
		return false
	end
	local p = Vector3.new(target.X, 0, target.Z)
	local a2, b2 = Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z)
	local ab = b2 - a2
	local t = if ab.Magnitude > 0.001 then math.clamp((p - a2):Dot(ab) / ab:Dot(ab), 0, 1) else 0
	return (a2 + ab * t - p).Magnitude <= radius
end

local function update()
	for player, m in missions do
		local root = rootOf(player)
		if not root then
			lastPosition[player] = nil
			continue
		end
		local position = root.Position
		local last = lastPosition[player] or position
		lastPosition[player] = position
		if m.kind == "race" and m.stage == "racing" and now() - m.raceStart > Config.race.timeLimit then
			stop(player)
			Remotes.notify(player, "Temps écoulé : course abandonnée.", "warning")
			continue
		end
		if (position - last).Magnitude > MAX_STEP or not passedNear(m.target, last, position, m.radius) then
			continue
		end
		if m.kind == "delivery" then
			if m.stage == "pickup" then
				onPickup(player, m)
			else
				onDrop(player, m)
			end
		else
			advanceRace(player, m)
		end
	end
end

local function onRequest(player: Player, kind: any, id: any)
	if not PlayerData.get(player) then
		return
	end
	if kind == "delivery" then
		chaining[player] = true
		startDelivery(player)
		Remotes.notify(player, "Service de livraison commencé !", "success")
	elseif kind == "race" then
		local race = Rules.race(id)
		if not race then
			RemoteGuard.reject(player, "course inconnue")
			return
		end
		chaining[player] = false
		startRace(player, race)
	else
		RemoteGuard.reject(player, "mission inconnue")
	end
end

function Jobs.start()
	RemoteGuard.connect(Remotes.RequestMission, 1, 3, onRequest)
	RemoteGuard.connect(Remotes.CancelMission, 1, 3, function(player: Player)
		chaining[player] = false
		if missions[player] then
			stop(player)
			Remotes.notify(player, "Mission arrêtée.")
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		publish(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		missions[player] = nil
		lastPosition[player] = nil
		chaining[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(update)
			if not ok then
				warn(`Missions : {err}`)
			end
		end
	end)
end

return Jobs
