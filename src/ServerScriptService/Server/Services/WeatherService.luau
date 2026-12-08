--!strict
-- WeatherService: Wetter je Standort (WindModel), für alle Spieler dieses Standorts auf dem Server gleich:
-- Grundwind, Ereignisse mit Vorhersage. Dazu für den ganzen Server Spieluhr, Strompreis-Tageskurve und H₂-Preis.
-- ParkService ruft step() im Server-Takt mit den Standorten, an denen gerade jemand spielt (M7).
-- Workspace-Attribute: Hour, Price (Tageskurve), H2Price; Wind/Event/Forecast für den Standort dieses Servers
-- (Fallback, falls ein Client die Spieler-Attribute noch nicht hat).

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Tech = require(Shared.Tech)
local WindModel = require(Shared.WindModel)

export type Weather = {
	calmWind: number, -- Grundwind ohne Ereignisse (für Parks, die Ereignisse noch nicht treffen)
	wind: number, -- Wind mit Ereignis
	storm: boolean,
	calm: boolean,
	event: string, -- laufendes Ereignis ("" = keins)
	eventLeft: number,
	forecast: string, -- Vorhersage ("" = keine)
	forecastIn: number,
	stormSoon: boolean, -- Sturm vorhergesagt in weniger als MGR_SOON_S (für den Werkstattleiter)
	price: number, -- Tageskurve (ohne Standortfaktor)
	hour: number, -- Spielstunde 0..24 (Solar)
	h2Price: number, -- cr je kg
	lidar: string, -- Vorhersage mit LiDAR-Vorlauf ("" = keine; Spieler-Attribut, M6)
	lidarIn: number,
	fired: WindModel.Kind?, -- in diesem Schritt fällig gewordenes Ereignis
}

local WeatherService = {}

local rng = Random.new()
local states: { [string]: WindModel.State } = {}
local h2Price = WindConfig.H2_PRICE.mid
local serverSite = WindConfig.HOME_SITE

local function setAttr(name: string, value: any)
	if Workspace:GetAttribute(name) ~= value then
		Workspace:SetAttribute(name, value)
	end
end

local function stateFor(siteId: string): WindModel.State
	local state = states[siteId]
	if not state then
		local site = Tech.SITES[siteId] or Tech.SITES[WindConfig.HOME_SITE]
		state = WindModel.new(rng, { wind = site.wind, storm = site.storm, calm = site.calm })
		states[siteId] = state
	end
	return state
end

-- Standort dieses Servers (für die Workspace-Attribute)
function WeatherService.setServerSite(siteId: string)
	serverSite = siteId
end

-- Ein Schritt für jeden Standort in `sites` (Set) und den des Servers; Standorte ohne Spieler ruhen.
function WeatherService.step(dt: number, sites: { [string]: boolean }): { [string]: Weather }
	local hour = WindModel.hourAt(Workspace:GetServerTimeNow())
	local price = WindModel.dayPrice(hour)
	h2Price = WindModel.stepH2(h2Price, dt, rng)
	local out: { [string]: Weather } = {}
	local all = table.clone(sites)
	all[serverSite] = true
	for siteId in all do
		local state = stateFor(siteId)
		WindModel.step(state, dt, rng)
		local fired: WindModel.Kind? = WindModel.stepEvents(state, dt, rng)
		local forecast, forecastIn = WindModel.forecast(state)
		local lidar, lidarIn = WindModel.forecast(state, WindConfig.LIDAR_FORECAST_S)
		out[siteId] = {
			calmWind = state.wind,
			wind = state.live,
			storm = state.event == "storm",
			calm = state.event == "calm",
			event = state.event or "",
			eventLeft = math.ceil(state.eventLeft),
			forecast = if forecast then forecast :: string else "",
			forecastIn = forecastIn,
			stormSoon = forecast == "storm" and forecastIn < WindConfig.MGR_SOON_S,
			price = price,
			hour = hour,
			h2Price = h2Price,
			lidar = if lidar then lidar :: string else "",
			lidarIn = lidarIn,
			fired = fired,
		}
	end

	local here = out[serverSite]
	setAttr("Wind", math.round(here.wind * 10) / 10)
	setAttr("Hour", math.floor(hour * 10) / 10)
	setAttr("Price", math.round(price * 100) / 100)
	setAttr("H2Price", math.round(h2Price * 100) / 100)
	setAttr("Event", here.event)
	setAttr("EventLeft", here.eventLeft)
	setAttr("Forecast", here.forecast)
	setAttr("ForecastIn", here.forecastIn)
	return out
end

-- Zufall für Defekte und Sturmschäden (ein Generator je Server).
function WeatherService.rng(): Random
	return rng
end

return WeatherService
