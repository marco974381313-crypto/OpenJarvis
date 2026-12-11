-- ServerScriptService/Server/Services/Daily (ModuleScript)
-- Cadeau du jour : un cadeau par jour (UTC), de plus en plus gros sur 7 jours de suite, puis ça
-- recommence. Un jour manqué remet la série à 1. Le serveur seul décide : le client demande, et le
-- serveur vérifie la date de la dernière récupération, enregistrée dans les données du joueur.
-- Attributs pour le client : DailyReady (cadeau disponible), DailyDay (jour 1 à 7 de la série :
-- celui à récupérer, ou celui récupéré aujourd'hui), DailyNext (heure du prochain, en temps Unix).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rules"))
local Economy = require(script.Parent.Economy)
local PlayerData = require(script.Parent.PlayerData)
local RemoteGuard = require(script.Parent.RemoteGuard)
local Remotes = require(script.Parent.Remotes)

local DAY = 86400

local Daily = {}

local function today(): number
	return math.floor(os.time() / DAY)
end

-- Série si le joueur récupère aujourd'hui : +1 s'il l'a fait hier, sinon on repart de 1.
local function nextStreak(data, day: number): number
	return if data.daily.last == day - 1 then data.daily.streak + 1 else 1
end

function Daily.refresh(player: Player, data)
	local day = today()
	local ready = data.daily.last < day
	local streak = if ready then nextStreak(data, day) else data.daily.streak
	player:SetAttribute("DailyReady", ready)
	player:SetAttribute("DailyDay", Rules.dailyIndex(streak))
	player:SetAttribute("DailyNext", (day + 1) * DAY)
end

local function claim(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local day = today()
	if data.daily.last >= day then
		Remotes.notify(player, "Cadeau déjà récupéré aujourd'hui. Reviens demain !")
		Daily.refresh(player, data)
		return
	end
	local streak = nextStreak(data, day)
	data.daily.last = day
	data.daily.streak = streak
	Economy.grant(player, Rules.dailyReward(streak), "Gameplay", "Cadeau du jour")
	PlayerData.saveSoon(player)
	Daily.refresh(player, data)
end

function Daily.start()
	RemoteGuard.connect(Remotes.ClaimDaily, 1, 2, claim)
	-- Un joueur encore connecté au changement de jour voit son nouveau cadeau.
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in Players:GetPlayers() do
				local data = PlayerData.get(player)
				if data and player:GetAttribute("DailyReady") == false and data.daily.last < today() then
					Daily.refresh(player, data)
				end
			end
		end
	end)
end

return Daily
