--!strict
-- ParkService: der Heimatpark jedes Spielers auf seinem Plot.
-- * Server-Takt (TICK_HZ): Wind, Ertrag, Verschleiß, Reparatur (ParkLogic) für alle Parks
-- * Remotes BuyTurbines / Repair / BuyUpgrade: Rate-Limit → Typprüfung → Besitz (Park geladen) → Logik, ohne yield
-- * Darstellung: Turbinen-Modelle im Plot, Spieler-Attribute fürs HUD
-- Aktionen gehen erst, wenn der Spielstand geladen ist (Park existiert erst dann).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PlotLayout = require(Shared.PlotLayout)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local ParkLogic = require(script.Parent.ParkLogic)
local PlotService = require(script.Parent.PlotService)
local RateLimiter = require(script.Parent.RateLimiter)
local TurbineBuilder = require(script.Parent.TurbineBuilder)
local WeatherService = require(script.Parent.WeatherService)
local WindSchema = require(script.Parent.WindSchema)

type Park = {
	data: WindSchema.Data,
	rt: ParkLogic.Runtime,
	plot: Model,
	models: { Model },
	income: number,
}

local ParkService = {}

local parks: { [Player]: Park } = {}

local function setAttr(instance: Instance, name: string, value: any)
	if instance:GetAttribute(name) ~= value then
		instance:SetAttribute(name, value)
	end
end

-- Fehlende (oder von außen zerstörte) Modelle anlegen und den Zustand aller Turbinen zeigen.
local function syncModels(park: Park)
	local folder = park.plot:FindFirstChild("Turbines")
	if not folder then
		return
	end
	local pad = park.plot.PrimaryPart :: BasePart
	for i, t in park.data.turbines do
		local model: Model? = park.models[i]
		if not model or model.Parent ~= folder then
			local x, z = PlotLayout.slot(i)
			model = TurbineBuilder.build(i, CFrame.new(pad.Position.X + x, 0, z), folder)
			park.models[i] = model :: Model
		end
		TurbineBuilder.setStatus(model :: Model, t.cond, t.down, park.rt.repairIndex == i)
	end
end

local function publish(player: Player, park: Park)
	local data = park.data
	local broken = 0
	for _, t in data.turbines do
		if t.down then
			broken += 1
		end
	end
	local repairIndex, repairCost = ParkLogic.repairQuote(data, park.rt)
	setAttr(player, "Money", math.floor(data.money))
	setAttr(player, "Income", math.round(park.income * 10) / 10)
	setAttr(player, "Turbines", #data.turbines)
	setAttr(player, "Broken", broken)
	setAttr(player, "Rotor", data.rotor)
	setAttr(player, "Gen", data.gen)
	setAttr(player, "Tower", data.tower)
	setAttr(player, "Cable", data.cable)
	setAttr(player, "Tutorial", data.tutorial)
	setAttr(player, "RepairLeft", math.ceil(park.rt.repairLeft))
	setAttr(player, "RepairCost", if repairIndex then repairCost else -1)
end

local function refresh(player: Player, park: Park)
	syncModels(park)
	publish(player, park)
end

local function reply(player: Player, ok: boolean, message: string)
	local park = parks[player]
	if ok and park then
		refresh(player, park)
	elseif not ok then
		Remotes.event("Notify"):FireClient(player, message, "error")
	end
end

local function onAssigned(player: Player, plot: Model)
	local data = DataService.waitForData(player)
	if not data or PlotService.getPlot(player) ~= plot or parks[player] then
		return
	end
	local park: Park = { data = data, rt = ParkLogic.newRuntime(), plot = plot, models = {}, income = 0 }
	parks[player] = park
	refresh(player, park)
end

function ParkService.init()
	PlotService.onAssigned(onAssigned)
	DataService.onLeaving(function(player: Player)
		parks[player] = nil
	end)
	DataService.registerCollector(function(player: Player, data: WindSchema.Data)
		local park = parks[player]
		if park then
			data.turbines = WindSchema.forSave(data, ParkLogic.repairing(park.rt)).turbines
		end
		data.lastSeen = os.time()
	end)

	local buyLimiter = RateLimiter.new(6, 4)
	Remotes.event("BuyTurbines").OnServerEvent:Connect(function(player: Player, count: unknown)
		if not buyLimiter:allow(player) then
			return
		end
		if count ~= 1 and count ~= 10 then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.buy(park.data, count :: number))
	end)

	local repairLimiter = RateLimiter.new(4, 2)
	Remotes.event("Repair").OnServerEvent:Connect(function(player: Player)
		if not repairLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.repair(park.data, park.rt))
	end)

	local upgradeLimiter = RateLimiter.new(6, 4)
	Remotes.event("BuyUpgrade").OnServerEvent:Connect(function(player: Player, kind: unknown)
		if not upgradeLimiter:allow(player) then
			return
		end
		if kind ~= "rotor" and kind ~= "gen" and kind ~= "tower" and kind ~= "cable" then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.upgrade(park.data, kind))
	end)

	-- Ein Fehler in einem Park (oder im Wetter) darf den Takt der anderen nicht beenden: pcall je Schritt.
	task.spawn(function()
		local last = os.clock()
		local wind = WindConfig.HOME_WIND
		while true do
			task.wait(1 / WindConfig.TICK_HZ)
			local now = os.clock()
			local dt = math.min(now - last, 1) -- Server-Hänger nicht nachholen
			last = now
			local okWind, newWind = pcall(WeatherService.step, dt)
			if okWind then
				wind = newWind
			else
				warn("[ParkService] Wetter-Fehler:", newWind)
			end
			for player, park in parks do
				local ok, err = pcall(function()
					park.income = ParkLogic.tick(park.data, park.rt, wind, dt)
					refresh(player, park)
				end)
				if not ok then
					warn(("[ParkService] Takt-Fehler bei %s: %s"):format(player.Name, tostring(err)))
				end
			end
		end
	end)
end

return ParkService
