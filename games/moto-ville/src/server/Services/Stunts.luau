-- ServerScriptService/Server/Services/Stunts (ModuleScript)
-- Cascades payées : temps passé en l'air après un tremplin, et roue arrière (wheelie).
-- Le serveur les mesure lui-même sur la moto répliquée (rayon vers le sol, angle du châssis) et
-- plafonne les gains par minute : un tricheur ne peut pas en tirer plus qu'un bon joueur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameConfig"))
local Bikes = require(script.Parent.Bikes)
local Economy = require(script.Parent.Economy)

local TICK = 0.1
local GROUND_RAY = 4.5 -- le châssis est à environ 2,3 studs du sol
local MAX_AIR = 4 -- au-delà, c'est une chute (ou une triche), pas un saut
local MIN_SPEED = 15

local Stunts = {}

type State = { air: number, wheelie: number, budget: number }
local states: { [Player]: State } = {}

local cfg = Config.stunts

-- Paie au plus ce qui reste dans le budget de la minute.
local function reward(player: Player, state: State, amount: number, reason: string)
	local paid = math.floor(math.min(amount, state.budget))
	if paid <= 0 then
		return
	end
	state.budget -= paid
	Economy.grant(player, paid, "Gameplay", reason)
end

local function update()
	local refill = cfg.capPerMinute / 60 * TICK
	for _, state in states do
		state.budget = math.min(cfg.capPerMinute, state.budget + refill)
	end
	for _, entry in Bikes.riders() do
		local player, model = entry.player, entry.model
		local chassis = model.PrimaryPart
		if not chassis then
			continue
		end
		local state = states[player]
		if not state then
			state = { air = 0, wheelie = 0, budget = cfg.capPerMinute }
			states[player] = state
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { model, player.Character :: Instance }
		local hit = Workspace:Raycast(chassis.Position, Vector3.new(0, -GROUND_RAY, 0), params)
		local velocity = chassis.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude

		if not hit then
			if speed > MIN_SPEED or state.air > 0 then
				state.air += TICK
			end
			state.wheelie = 0
			continue
		end
		if state.air >= cfg.airMin then
			local air = math.min(state.air, MAX_AIR)
			reward(player, state, air * cfg.airPerSecond, `Saut de {string.format("%.1f", air)} s`)
		end
		state.air = 0

		-- Roue arrière : le nez pointe au-dessus du sol (mesuré par rapport à la pente, pas à l'horizontale).
		local nose = chassis.CFrame.LookVector:Dot(hit.Normal)
		if nose > 0.2 and speed > MIN_SPEED then
			state.wheelie += TICK
		else
			if state.wheelie >= cfg.wheelieMin then
				reward(player, state, state.wheelie * cfg.wheeliePerSecond, `Roue arrière {string.format("%.1f", state.wheelie)} s`)
			end
			state.wheelie = 0
		end
	end
end

function Stunts.start()
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(update)
			if not ok then
				warn(`Cascades : {err}`)
			end
		end
	end)
end

return Stunts
