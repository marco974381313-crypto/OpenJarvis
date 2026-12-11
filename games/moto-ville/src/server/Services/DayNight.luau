-- ServerScriptService/Server/Services/DayNight (ModuleScript)
-- Cycle jour-nuit (7 min de jour, 3 min de nuit par défaut) et ambiance : atmosphère, ciel, reflets.
-- La nuit, les lampadaires et une partie des fenêtres s'allument (liste fournie par CityBuilder).
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))

local STEP = 0.25
local NIGHT_START = 18.4
local NIGHT_END = 6.1
local START_CLOCK = 9 -- le serveur démarre en matinée

local DayNight = {}

local function ensure(className: string, name: string): any
	local existing = Lighting:FindFirstChild(name)
	if existing then
		return existing
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = Lighting
	return instance
end

local function setupLighting()
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(70, 70, 82)
	Lighting.OutdoorAmbient = Color3.fromRGB(125, 125, 138)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.7
	Lighting.GeographicLatitude = 43 -- une ville du sud, au bord de la mer

	local atmosphere = ensure("Atmosphere", "Atmosphere")
	atmosphere.Density = 0.28
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(200, 212, 228)
	atmosphere.Decay = Color3.fromRGB(110, 122, 142)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.2

	local sky = ensure("Sky", "Sky")
	sky.StarCount = 3000

	local bloom = ensure("BloomEffect", "Bloom")
	bloom.Intensity = 0.5
	bloom.Size = 24
	bloom.Threshold = 1.4

	local grading = ensure("ColorCorrectionEffect", "Couleurs")
	grading.Saturation = 0.12
	grading.Contrast = 0.06

	local rays = ensure("SunRaysEffect", "Rayons")
	rays.Intensity = 0.06
	rays.Spread = 0.8
end

-- Heure (0-24) au temps t (secondes) : le jour va de 6 h à 18 h, la nuit de 18 h à 6 h.
local function clockAt(t: number): number
	local day = Config.dayNight.dayMinutes * 60
	local night = Config.dayNight.nightMinutes * 60
	local phase = t % (day + night)
	if phase < day then
		return 6 + 12 * phase / day
	end
	return (18 + 12 * (phase - day) / night) % 24
end

local function setNight(lights, night: boolean)
	for _, entry in lights do
		local part = entry.part
		if part.Parent then
			part.Color = if night then entry.nightColor else entry.dayColor
			part.Material = if night then entry.nightMaterial else entry.dayMaterial
		end
	end
end

function DayNight.start(lights)
	setupLighting()
	local day = Config.dayNight.dayMinutes * 60
	local offset = (START_CLOCK - 6) / 12 * day -- temps du cycle qui correspond à 9 h
	local started = os.clock()
	local isNight: boolean? = nil
	task.spawn(function()
		while true do
			local clock = clockAt(os.clock() - started + offset)
			Lighting.ClockTime = clock
			local night = clock >= NIGHT_START or clock < NIGHT_END
			if night ~= isNight then
				isNight = night
				Lighting.OutdoorAmbient = if night then Color3.fromRGB(95, 100, 125) else Color3.fromRGB(125, 125, 138)
				setNight(lights or {}, night)
			end
			task.wait(STEP)
		end
	end)
end

return DayNight
