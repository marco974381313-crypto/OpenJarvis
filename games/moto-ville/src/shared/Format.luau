-- ReplicatedStorage/Shared/Format (ModuleScript)
-- Affichage des nombres, de l'argent et des temps.
local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T" }

-- 12 500 -> « 12 500 », avec une espace entre les milliers comme en français.
function Format.thousands(n: number): string
	if n ~= n then
		return "0"
	end
	local negative = n < 0
	local digits = tostring(math.floor(math.abs(n)))
	local out = digits:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
	return if negative then "-" .. out else out
end

-- Grands montants abrégés : 1.25M.
function Format.abbreviate(n: number): string
	if n ~= n then
		return "0"
	end
	if n < 100000 then
		return Format.thousands(n)
	end
	local tier = math.min(math.floor(math.log10(n) / 3), #SUFFIXES - 1)
	local scaled = math.floor(n / 10 ^ (tier * 3) * 100) / 100
	local text = string.format("%.2f", scaled):gsub("%.?0+$", "")
	return text .. SUFFIXES[tier + 1]
end

function Format.money(n: number): string
	return Format.abbreviate(n) .. " €"
end

-- 83.4 -> « 1:23.4 ».
function Format.time(seconds: number): string
	if seconds ~= seconds or seconds < 0 then
		seconds = 0
	end
	local minutes = math.floor(seconds / 60)
	local rest = seconds - minutes * 60
	return string.format("%d:%04.1f", minutes, math.floor(rest * 10) / 10)
end

-- Distance en studs affichée en mètres (1 stud ≈ 0,28 m), arrondie.
function Format.distance(studs: number): string
	local meters = studs * 0.28
	if meters >= 1000 then
		return string.format("%.1f km", meters / 1000)
	end
	return string.format("%d m", math.floor(meters / 10 + 0.5) * 10)
end

return Format
