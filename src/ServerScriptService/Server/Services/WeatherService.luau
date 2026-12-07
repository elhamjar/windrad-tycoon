--!strict
-- WeatherService: ein gemeinsamer Wind je Server (WindModel, ohne Ereignisse).
-- ParkService ruft step() im Server-Takt; der Wert geht als Workspace-Attribut „Wind“ an alle Clients.

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindModel = require(Shared.WindModel)

local WeatherService = {}

local state = WindModel.new()
local rng = Random.new()

function WeatherService.step(dt: number): number
	WindModel.step(state, dt, rng)
	local shown = math.round(state.wind * 10) / 10
	if Workspace:GetAttribute("Wind") ~= shown then
		Workspace:SetAttribute("Wind", shown)
	end
	return state.wind
end

return WeatherService
