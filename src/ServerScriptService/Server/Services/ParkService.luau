--!strict
-- ParkService: der Heimatpark jedes Spielers auf seinem Plot.
-- * Server-Takt (TICK_HZ): Wind, Ertrag, Verschleiß, Reparatur (ParkLogic) für alle Parks
-- * Remotes BuyTurbines / Repair / BuyUpgrade: Rate-Limit → Typprüfung → Besitz (Park geladen) → Logik, ohne yield
-- * Darstellung: Turbinen-Modelle im Plot, Spieler-Attribute fürs HUD
-- Aktionen gehen erst, wenn der Spielstand geladen ist (Park existiert erst dann).

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService") -- nur JSONEncode, braucht kein HttpEnabled

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PlotLayout = require(Shared.PlotLayout)
local Remotes = require(Shared.Remotes)
local Tech = require(Shared.Tech)
local TurbineEconomy = require(Shared.TurbineEconomy)

local DataService = require(script.Parent.DataService)
local GoalsLogic = require(script.Parent.GoalsLogic)
local GullService = require(script.Parent.GullService)
local ManagerLogic = require(script.Parent.ManagerLogic)
local ParkLogic = require(script.Parent.ParkLogic)
local PlotService = require(script.Parent.PlotService)
local RateLimiter = require(script.Parent.RateLimiter)
local TechLogic = require(script.Parent.TechLogic)
local TurbineBuilder = require(script.Parent.TurbineBuilder)
local WeatherService = require(script.Parent.WeatherService)
local WindSchema = require(script.Parent.WindSchema)

type Park = {
	data: WindSchema.Data,
	rt: ParkLogic.Runtime,
	plot: Model,
	models: { Model },
	income: number,
	wind: number, -- Wind am Park im letzten Takt
	stalled: boolean, -- Sturm hält die Schiffe im Hafen
	mgrClock: number, -- s seit dem letzten Manager-Schritt
	mgrLog: string, -- letzte Manager-Aktion (HUD)
	mgrGoal: string, -- worauf der Bauleiter spart (HUD)
	solar: number, -- Solar-MW im letzten Takt (HUD)
	forecast: string, -- Vorhersage mit LiDAR ("" ohne LiDAR oder ohne Vorhersage)
	forecastIn: number,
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
		local job = park.rt.jobs[i]
		TurbineBuilder.setStatus(model :: Model, t.cond, t.down, job ~= nil and job.active)
	end
end

-- Ereignisse treffen einen Park erst ab EVENTS_MIN_TURBINES (statt calmStart im Original).
local function sheltered(park: Park): boolean
	return #park.data.turbines < WindConfig.EVENTS_MIN_TURBINES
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
	local active, queued, soonest = ParkLogic.jobSummary(park.rt)
	setAttr(player, "ParkWind", math.round(park.wind * 10) / 10)
	setAttr(player, "Sheltered", sheltered(park))
	setAttr(player, "Ships", data.ships)
	setAttr(player, "ShipCost", TurbineEconomy.shipCost(data.ships) or -1)
	setAttr(player, "Jobs", active)
	setAttr(player, "Queued", queued)
	setAttr(player, "Stalled", park.stalled and active + queued > 0)
	setAttr(player, "Contract", if not data.contract then "none" elseif data.contractOn then "on" else "paused")
	setAttr(player, "Money", math.floor(data.money))
	setAttr(player, "Income", math.round(park.income * 10) / 10)
	setAttr(player, "Turbines", #data.turbines)
	setAttr(player, "Broken", broken)
	setAttr(player, "Rotor", data.rotor)
	setAttr(player, "Gen", data.gen)
	setAttr(player, "Tower", data.tower)
	setAttr(player, "Cable", data.cable)
	setAttr(player, "Tutorial", data.tutorial)
	setAttr(player, "RepairLeft", math.ceil(soonest))
	setAttr(player, "RepairCost", if repairIndex then repairCost else -1)
	setAttr(player, "Quests", HttpService:JSONEncode(GoalsLogic.questView(data)))
	setAttr(player, "Streak", data.daily.streak)
	setAttr(player, "Achievements", GoalsLogic.achCount(data))
	setAttr(player, "AchTotal", GoalsLogic.ACH_TOTAL)
	setAttr(player, "Bonus", math.round((GoalsLogic.bonus(data) - 1) * 100))
	setAttr(player, "MgrBuild", data.mgr.build)
	setAttr(player, "MgrRepair", data.mgr.repair)
	setAttr(player, "MgrBuildCost", WindConfig.MGR_COST.build)
	setAttr(player, "MgrRepairCost", WindConfig.MGR_COST.repair)
	setAttr(player, "MgrLog", park.mgrLog)
	setAttr(player, "MgrGoal", park.mgrGoal)
	setAttr(player, "Saving", data.saving.on)
	setAttr(player, "SavingTarget", math.floor(data.saving.target))
	-- M5: Preise und Werte mit Forschung/Perks (der Client rechnet sie nicht nach)
	local _, cost1 = ParkLogic.buyQuote(data, 1)
	local n10, cost10 = ParkLogic.buyQuote(data, 10)
	setAttr(player, "BuyCost1", if n10 > 0 then cost1 else -1)
	setAttr(player, "BuyCost10", if n10 > 0 then cost10 else -1)
	setAttr(player, "BuyCount10", n10)
	setAttr(player, "MwPer", Tech.mw(data, data.gen))
	setAttr(player, "GridMw", Tech.gridMw(data, data.cable))
	setAttr(player, "GridFull", park.rt.gridFull)
	setAttr(player, "CutOut", Tech.cutOut(data))
	setAttr(player, "Prestige", data.prestige)
	setAttr(player, "KnowHow", data.kh)
	setAttr(player, "RepowerGain", Tech.prestigeGain(data.earned))
	setAttr(player, "Earned", math.floor(data.earned))
	setAttr(player, "Autopilot", data.autoOn)
	setAttr(player, "Tech", HttpService:JSONEncode(TechLogic.view(data, os.time())))
	-- M6: Ausbaustufen, Batterie, Solar, Versicherung, Liefervertrag, LiDAR-Vorhersage
	local levels = {}
	for _, x in WindConfig.EXTRAS do
		levels[x.kind] = (data :: any)[x.kind]
	end
	setAttr(player, "Levels", HttpService:JSONEncode(levels))
	setAttr(player, "BatMax", math.round(Tech.batteryMwh(data)))
	setAttr(player, "BatSoc", math.round(math.min(data.soc, Tech.batteryMwh(data))))
	setAttr(player, "SolarMw", math.round(park.solar * 10) / 10)
	setAttr(player, "Insurance", data.insOn)
	setAttr(player, "InsPremium", math.round(ParkLogic.insPremium(data) * 10) / 10)
	local now = os.time()
	local offers = {}
	for _, o in ParkLogic.ppaOffers(now) do
		table.insert(offers, { name = o.name, f = o.f, mins = o.secs / 60, fee = ParkLogic.ppaFee(data, o) })
	end
	local cur = data.ppa
	local curName = ""
	if cur then
		for _, k in WindConfig.PPA_KINDS do
			if k.id == cur.kind then
				curName = k.name
			end
		end
	end
	setAttr(player, "Ppa", HttpService:JSONEncode({
		cur = if cur then { name = curName, f = cur.f, left = math.max(0, cur.untilAt - now) } else nil,
		offers = offers,
		renew = WindConfig.PPA_WINDOW_S - now % WindConfig.PPA_WINDOW_S,
	}))
	setAttr(player, "Forecast", park.forecast)
	setAttr(player, "ForecastIn", park.forecastIn)
end

-- Sitzungsdaten für den Soft-Launch (Abnahme M5); Analytics darf das Spiel nie stören.
local function logEvent(player: Player, name: string, value: number?)
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value)
	end)
end

-- Repowering ausführen (Knopf oder Autopilot): Spielstand zurücksetzen, Park-Laufzeit und Modelle neu.
local function repower(player: Player, park: Park, auto: boolean): (boolean, string)
	local ok, message, gain = TechLogic.repower(park.data)
	if not ok then
		return false, message
	end
	for _, model in park.models do
		model:Destroy()
	end
	park.models, park.rt = {}, ParkLogic.newRuntime()
	park.income, park.mgrLog, park.mgrGoal = 0, "", ""
	Remotes.event("Notify"):FireClient(player, ("%sRepowering complete: +%d points, now +%d %% income · +%d know-how")
		:format(if auto then "Autopilot: " else "", gain, math.round(park.data.prestige * WindConfig.PRESTIGE_BONUS * 100), gain),
		"success")
	logEvent(player, if auto then "RepowerAuto" else "Repower", gain)
	return true, ""
end

-- Neuer UTC-Tag (Aufgaben, Tagesbonus) und neue Erfolge, mit Meldung. Bei jedem Laden und in jedem Takt.
local function checkGoals(player: Player, park: Park)
	local gift = GoalsLogic.daily(park.data, os.time(), WeatherService.rng())
	if gift then
		Remotes.event("Notify"):FireClient(player,
			("Daily bonus (day %d in a row): +%d cr"):format(park.data.daily.streak, gift), "success")
	end
	for _, name in GoalsLogic.checkAch(park.data) do
		Remotes.event("Notify"):FireClient(player,
			("Achievement unlocked: %s (+%d %% income)"):format(name, math.round(WindConfig.ACH_BONUS * 100)), "success")
	end
	local research = TechLogic.finishResearch(park.data, os.time())
	if research then
		Remotes.event("Notify"):FireClient(player, ("Research complete: %s"):format(research), "success")
		logEvent(player, "ResearchDone")
	end
	local ppa = ParkLogic.ppaEnd(park.data, os.time())
	if ppa then
		Remotes.event("Notify"):FireClient(player, ("Power contract with %s has ended."):format(ppa), "info")
	end
	if TechLogic.autoDue(park.data) then
		repower(player, park, true)
	end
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
	local park: Park = {
		data = data,
		rt = ParkLogic.newRuntime(),
		plot = plot,
		models = {},
		income = 0,
		wind = WindConfig.HOME_WIND,
		stalled = false,
		mgrClock = math.random() / WindConfig.MGR_HZ, -- gestaffelt, damit nicht alle Parks im selben Takt planen
		mgrLog = "",
		mgrGoal = "",
		solar = 0,
		forecast = "",
		forecastIn = 0,
	}
	parks[player] = park
	local gain, secs = ParkLogic.offline(data, os.time())
	if gain > 0 then
		Remotes.event("Notify"):FireClient(player, ("Welcome back! While you were away (%dh %02dm) your park earned +%d cr (%d %%).")
			:format(secs // 3600, secs % 3600 // 60, gain, math.round(WindConfig.OFFLINE_RATE * 100)), "success")
	end
	checkGoals(player, park)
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
		if not TurbineEconomy.isUpgradeKind(kind) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.upgrade(park.data, kind :: TurbineEconomy.UpgradeKind))
	end)

	local insuranceLimiter = RateLimiter.new(4, 2)
	Remotes.event("ToggleInsurance").OnServerEvent:Connect(function(player: Player)
		if not insuranceLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.toggleInsurance(park.data))
	end)

	local ppaLimiter = RateLimiter.new(4, 2)
	Remotes.event("SignPpa").OnServerEvent:Connect(function(player: Player, index: unknown, seenF: unknown)
		if not ppaLimiter:allow(player) then
			return
		end
		if type(index) ~= "number" or index ~= math.floor(index) or index < 1 or index > #WindConfig.PPA_KINDS
			or type(seenF) ~= "number" then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.signPpa(park.data, index, os.time(), seenF))
	end)

	local shipLimiter = RateLimiter.new(4, 2)
	Remotes.event("BuyShip").OnServerEvent:Connect(function(player: Player)
		if not shipLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.buyShip(park.data))
	end)

	local contractLimiter = RateLimiter.new(4, 2)
	Remotes.event("ToggleContract").OnServerEvent:Connect(function(player: Player)
		if not contractLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.toggleContract(park.data))
	end)

	local questLimiter = RateLimiter.new(4, 2)
	Remotes.event("ClaimQuest").OnServerEvent:Connect(function(player: Player, index: unknown)
		if not questLimiter:allow(player) then
			return
		end
		if type(index) ~= "number" or index ~= math.floor(index) or index < 1 or index > WindConfig.QUEST_COUNT then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		local ok, message, reward = GoalsLogic.claimQuest(park.data, index)
		if ok then
			Remotes.event("Notify"):FireClient(player, ("Daily task completed: +%d cr"):format(reward), "success")
		end
		reply(player, ok, message)
	end)

	local managerLimiter = RateLimiter.new(4, 2)
	Remotes.event("ToggleManager").OnServerEvent:Connect(function(player: Player, kind: unknown)
		if not managerLimiter:allow(player) then
			return
		end
		if kind ~= "build" and kind ~= "repair" then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.toggleManager(park.data, kind))
	end)

	local savingLimiter = RateLimiter.new(4, 2)
	Remotes.event("ToggleSaving").OnServerEvent:Connect(function(player: Player)
		if not savingLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.toggleSaving(park.data))
	end)

	local researchLimiter = RateLimiter.new(4, 2)
	Remotes.event("StartResearch").OnServerEvent:Connect(function(player: Player, id: unknown)
		if not researchLimiter:allow(player) then
			return
		end
		if type(id) ~= "string" or Tech.RESEARCH[id] == nil then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, TechLogic.startResearch(park.data, id, os.time()))
	end)

	local perkLimiter = RateLimiter.new(4, 2)
	Remotes.event("BuyPerk").OnServerEvent:Connect(function(player: Player, id: unknown)
		if not perkLimiter:allow(player) then
			return
		end
		if type(id) ~= "string" or Tech.PERKS[id] == nil then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, TechLogic.buyPerk(park.data, id))
	end)

	local repowerLimiter = RateLimiter.new(2, 0.2) -- seltene Aktion; Bestätigung macht der Client
	Remotes.event("Repower").OnServerEvent:Connect(function(player: Player)
		if not repowerLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, repower(player, park, false))
	end)

	local autoLimiter = RateLimiter.new(4, 2)
	Remotes.event("ToggleAutopilot").OnServerEvent:Connect(function(player: Player)
		if not autoLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, TechLogic.toggleAutopilot(park.data))
	end)

	GullService.init(function(player: Player)
		return parks[player] ~= nil
	end, function(player: Player)
		local park = parks[player]
		if park then
			local reward = GoalsLogic.catchGull(park.data)
			Remotes.event("Notify"):FireClient(player, ("Golden gull caught: +%d cr"):format(reward), "success")
			refresh(player, park)
		end
	end, function(player: Player)
		local park = parks[player]
		return park ~= nil and Tech.perk(park.data, "gull") > 0
	end)

	local EVENT_TEXT = {
		storm = "Storm! Turbines shut down above 25 m/s, wear is high and ships stay in port.",
		calm = "Calm: hardly any wind, the rotors stand still.",
	}

	-- Ein Fehler in einem Park (oder im Wetter) darf den Takt der anderen nicht beenden: pcall je Schritt.
	task.spawn(function()
		local last = os.clock()
		local weather: WeatherService.Weather = {
			calmWind = WindConfig.HOME_WIND,
			wind = WindConfig.HOME_WIND,
			storm = false,
			calm = false,
			stormSoon = false,
			price = 1,
			hour = 0,
			lidar = "",
			lidarIn = 0,
			fired = nil,
		}
		local rng = WeatherService.rng()
		while true do
			task.wait(1 / WindConfig.TICK_HZ)
			local now = os.clock()
			local dt = math.min(now - last, 1) -- Server-Hänger nicht nachholen
			last = now
			local okWind, newWeather = pcall(WeatherService.step, dt)
			if okWind then
				weather = newWeather
			else
				warn("[ParkService] Wetter-Fehler:", newWeather)
				weather.fired = nil
			end
			for player, park in parks do
				local ok, err = pcall(function()
					local exposed = not sheltered(park)
					local env: ParkLogic.Env = {
						wind = if exposed then weather.wind else weather.calmWind,
						price = weather.price,
						storm = exposed and weather.storm,
						rng = rng,
						hour = weather.hour,
					}
					local fired = weather.fired
					if exposed and fired == "defect" then
						local index = ParkLogic.defect(park.data, park.rt, rng)
						if index then
							Remotes.event("Notify"):FireClient(player, ("Turbine #%d broke down: technical fault."):format(index), "error")
						end
					elseif exposed and fired and EVENT_TEXT[fired] then
						Remotes.event("Notify"):FireClient(player, EVENT_TEXT[fired], "info")
					end
					local income, broken, lapsed = ParkLogic.tick(park.data, park.rt, env, dt)
					if lapsed then
						Remotes.event("Notify"):FireClient(player, "Insurance ended: not enough money for the premium.", "error")
					end
					park.solar = TurbineEconomy.solarMw(park.data.pv, weather.hour, env.storm)
					local lidarOn = exposed and park.data.lidar > 0 and weather.lidar ~= ""
					park.forecast, park.forecastIn = if lidarOn then weather.lidar else "", if lidarOn then weather.lidarIn else 0
					park.income, park.wind, park.stalled = income, env.wind, ParkLogic.shipsHeld(park.data, env.storm)
					ParkLogic.trackAverage(park.data, income, dt)
					park.mgrClock += dt
					if park.mgrClock >= 1 / WindConfig.MGR_HZ then
						park.mgrClock = 0
						local log, goal = ManagerLogic.run(park.data, park.rt, {
							wind = env.wind,
							price = env.price,
							storm = env.storm,
							calm = exposed and weather.calm,
							stormSoon = exposed and weather.stormSoon,
						})
						park.mgrLog = log or park.mgrLog
						park.mgrGoal = goal or ""
					end
					for _, index in broken do
						Remotes.event("Notify"):FireClient(player, ("Turbine #%d broke down in the storm."):format(index), "error")
					end
					checkGoals(player, park)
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
