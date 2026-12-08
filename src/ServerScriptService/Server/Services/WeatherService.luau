--!strict
-- WeatherService: ein gemeinsames Wetter je Server (WindModel): Grundwind, Ereignisse mit Vorhersage,
-- Spieluhr und Strompreis. ParkService ruft step() im Server-Takt.
-- Workspace-Attribute für alle Clients: Wind (mit Ereignis), Hour, Price, Event, EventLeft, Forecast, ForecastIn.

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local WindModel = require(Shared.WindModel)

export type Weather = {
	calmWind: number, -- Grundwind ohne Ereignisse (für Parks, die Ereignisse noch nicht treffen)
	wind: number, -- Wind mit Ereignis
	storm: boolean,
	calm: boolean,
	stormSoon: boolean, -- Sturm vorhergesagt in weniger als MGR_SOON_S (für den Werkstattleiter)
	price: number,
	hour: number, -- Spielstunde 0..24 (Solar)
	lidar: string, -- Vorhersage mit LiDAR-Vorlauf ("" = keine; Spieler-Attribut, M6)
	lidarIn: number,
	fired: WindModel.Kind?, -- in diesem Schritt fällig gewordenes Ereignis
}

local WeatherService = {}

local rng = Random.new()
local state = WindModel.new(rng)

local function setAttr(name: string, value: any)
	if Workspace:GetAttribute(name) ~= value then
		Workspace:SetAttribute(name, value)
	end
end

function WeatherService.step(dt: number): Weather
	WindModel.step(state, dt, rng)
	local fired: WindModel.Kind? = WindModel.stepEvents(state, dt, rng)
	local hour = WindModel.hourAt(Workspace:GetServerTimeNow())
	local price = WindModel.dayPrice(hour)
	local forecast, forecastIn = WindModel.forecast(state)
	local lidar, lidarIn = WindModel.forecast(state, WindConfig.LIDAR_FORECAST_S)

	setAttr("Wind", math.round(state.live * 10) / 10)
	setAttr("Hour", math.floor(hour * 10) / 10)
	setAttr("Price", math.round(price * 100) / 100)
	setAttr("Event", state.event or "")
	setAttr("EventLeft", math.ceil(state.eventLeft))
	setAttr("Forecast", forecast or "")
	setAttr("ForecastIn", forecastIn)

	return {
		calmWind = state.wind,
		wind = state.live,
		storm = state.event == "storm",
		calm = state.event == "calm",
		stormSoon = forecast == "storm" and forecastIn < WindConfig.MGR_SOON_S,
		price = price,
		hour = hour,
		lidar = if lidar then lidar :: string else "",
		lidarIn = lidarIn,
		fired = fired,
	}
end

-- Zufall für Defekte und Sturmschäden (ein Generator je Server).
function WeatherService.rng(): Random
	return rng
end

return WeatherService
