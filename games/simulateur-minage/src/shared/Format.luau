-- ReplicatedStorage/Shared/Format (ModuleScript)
-- Affichage des nombres : 1.25K, 3.4M...
local Format = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function Format.abbreviate(n: number): string
	if n ~= n then
		return "0"
	end
	if n < 1000 then
		return tostring(math.floor(n))
	end
	local tier = math.min(math.floor(math.log10(n) / 3), #SUFFIXES - 1)
	local scaled = math.floor(n / 10 ^ (tier * 3) * 100) / 100 -- tronqué : 999 999 n'affiche jamais « 1000K »
	local text = string.format("%.2f", scaled):gsub("%.?0+$", "")
	return text .. SUFFIXES[tier + 1]
end

-- Petits gains avec une décimale (« +2.7 »), les autres abrégés.
function Format.gain(n: number): string
	if n < 100 then
		local text = string.format("%.1f", math.floor(n * 10) / 10):gsub("%.0$", "")
		return text
	end
	return Format.abbreviate(n)
end

-- Multiplicateur avec au plus deux décimales : « 2.75 », « 7.56 », puis abrégé.
function Format.multiplier(m: number): string
	if m < 1000 then
		local text = string.format("%.2f", math.floor(m * 100) / 100):gsub("%.?0+$", "")
		return text
	end
	return Format.abbreviate(m)
end

-- « 1 rebirth », « 3 rebirths ».
function Format.rebirths(n: number): string
	return if n == 1 then "1 rebirth" else `{n} rebirths`
end

return Format
