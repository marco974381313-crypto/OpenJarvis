-- ServerScriptService/Server/Services/RemoteGuard (ModuleScript)
-- Limite de fréquence par joueur pour chaque remote (skill roblox-networking).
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
