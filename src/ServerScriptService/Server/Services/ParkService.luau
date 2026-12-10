--!strict
-- ParkService: der Heimatpark jedes Spielers auf seinem Plot.
-- * Server-Takt (TICK_HZ): Wind, Ertrag, Verschleiß, Reparatur (ParkLogic) für alle Parks
-- * Remotes BuyTurbines / Repair / BuyUpgrade: Rate-Limit → Typprüfung → Besitz (Park geladen) → Logik, ohne yield
-- * Darstellung: Turbinen-Modelle im Plot, Spieler-Attribute fürs HUD
-- Aktionen gehen erst, wenn der Spielstand geladen ist (Park existiert erst dann).

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService") -- nur JSONEncode, braucht kein HttpEnabled
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PlotLayout = require(Shared.PlotLayout)
local Remotes = require(Shared.Remotes)
local Tech = require(Shared.Tech)
local TurbineEconomy = require(Shared.TurbineEconomy)
local EventClock = require(Shared.EventClock)

local AfkService = require(script.Parent.AfkService)
local DataService = require(script.Parent.DataService)
local GoalsLogic = require(script.Parent.GoalsLogic)
local GullService = require(script.Parent.GullService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local ManagerLogic = require(script.Parent.ManagerLogic)
local MutationLogic = require(script.Parent.MutationLogic)
local WheelLogic = require(script.Parent.WheelLogic)
local ParkLogic = require(script.Parent.ParkLogic)
local ParkVisuals = require(script.Parent.ParkVisuals)
local PlotService = require(script.Parent.PlotService)
local RateLimiter = require(script.Parent.RateLimiter)
local SocialService = require(script.Parent.SocialService)
local TechLogic = require(script.Parent.TechLogic)
local TurbineBuilder = require(script.Parent.TurbineBuilder)
local WeatherService = require(script.Parent.WeatherService)
local WindSchema = require(script.Parent.WindSchema)
local WorldBuilder = require(script.Parent.WorldBuilder)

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
	forecast: string, -- Vorhersage am Standort (mit LiDAR früher; "" = keine)
	forecastIn: number,
	event: string, -- M7: laufendes Ereignis am Standort ("" = keins)
	eventLeft: number,
	away: number, -- M7: Ertrag je s der Parks an anderen Standorten
	pass: boolean, -- M8: Gamepass SKIN_PASS_ID gehört dem Spieler (geprüft beim Laden und nach dem Kauf)
	jsonAt: number, -- M10: os.clock() der letzten JSON-Attribute (publish)
	playStart: number, -- Spielzeit-Geschenke: Serverzeit des Beitritts
	playTier: number, -- nächste Geschenkstufe (ab 1)
	mutSeen: number, -- M16: Turbinenzahl im letzten Takt (−1: neu, für Golden beim Bau)
	friends: number, -- M16: Freunde im Server (Ertragsbonus)
}

local ParkService = {}

local parks: { [Player]: Park } = {}
local travelling: { [Player]: boolean } = {}
local h2Prices: { [string]: number } = {} -- je Standort letzter Wert aus WeatherService (für SellH2; Audit: vorher global)

-- M7: Standort dieses Servers: Place-ID aus WindConfig.SITES; in Studio oder ohne Eintrag nil (dann bleibt jeder
-- Spieler an seinem Standort). Zum Testen in Studio: Workspace-Attribut SiteId.
local function serverSite(): string?
	local override = Workspace:GetAttribute("SiteId")
	if type(override) == "string" and Tech.SITES[override] then
		return override
	end
	for _, s in WindConfig.SITES do
		if s.placeId ~= 0 and s.placeId == game.PlaceId then
			return s.id
		end
	end
	return nil
end
local SERVER_SITE = serverSite()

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
	local skin = GoalsLogic.skinOf(park.data, park.pass)
	for i, t in park.data.turbines do
		if i > WindConfig.RENDER_CAP then
			break -- weitere Turbinen nur in der Park-Übersicht (HUD), nicht als Modell
		end
		local model: Model? = park.models[i]
		if not model or model.Parent ~= folder then
			local x, z = PlotLayout.slot(i)
			model = TurbineBuilder.build(i, CFrame.new(pad.Position.X + x, 0, z), folder)
			park.models[i] = model :: Model
		end
		local job = park.rt.jobs[i]
		TurbineBuilder.setStatus(model :: Model, t.cond, t.down, job ~= nil and job.active)
		TurbineBuilder.paint(model :: Model, skin)
		TurbineBuilder.mutate(model :: Model, MutationLogic.get(t.mut))
	end
end

-- Ereignisse treffen einen Park erst ab EVENTS_MIN_TURBINES (statt calmStart im Original).
local function sheltered(park: Park): boolean
	return #park.data.turbines < WindConfig.EVENTS_MIN_TURBINES
end

local function publish(player: Player, park: Park, ticking: boolean)
	local data = park.data
	-- JSON-Attribute (Quests, Tech, Ppa …) im Takt höchstens 1×/s: sie gehen an alle Clients und ändern sich sonst 4×/s
	local slow = not ticking or os.clock() - park.jsonAt >= 1
	if slow then
		park.jsonAt = os.clock()
	end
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
	setAttr(player, "ShipCost", ParkLogic.shipPrice(data) or -1)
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
	if slow then setAttr(player, "TurbineStates", ParkLogic.statusCodes(data, park.rt)) end
	if slow then setAttr(player, "Quests",HttpService:JSONEncode(GoalsLogic.questView(data))) end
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
	if slow then setAttr(player, "Tech", HttpService:JSONEncode(TechLogic.view(data, os.time()))) end
	-- M6: Ausbaustufen, Batterie, Solar, Versicherung, Liefervertrag, LiDAR-Vorhersage
	local levels = {}
	for _, x in WindConfig.EXTRAS do
		levels[x.kind] = (data :: any)[x.kind]
	end
	if slow then
		setAttr(player, "Levels", HttpService:JSONEncode(levels))
		ParkVisuals.sync(park.plot, { cable = data.cable, pv = levels.pv or 0, bat = levels.bat or 0, ely = levels.ely or 0, port = levels.port or 0, heli = levels.heli or 0 })
	end
	setAttr(player, "BatMax", math.round(Tech.batteryMwh(data)))
	setAttr(player, "BatSoc", math.round(math.min(data.soc, Tech.batteryMwh(data))))
	setAttr(player, "SolarMw", math.round(park.solar * 10) / 10)
	setAttr(player, "Insurance", data.insOn)
	setAttr(player, "InsWait", math.ceil(data.insWait))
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
	if slow then
		setAttr(player, "Ppa", HttpService:JSONEncode({
			cur = if cur then { name = curName, f = cur.f, left = math.max(0, cur.untilAt - now) } else nil,
			offers = offers,
			renew = WindConfig.PPA_WINDOW_S - now % WindConfig.PPA_WINDOW_S,
		}))
	end
	setAttr(player, "Forecast", park.forecast)
	setAttr(player, "ForecastIn", park.forecastIn)
	-- M7: Standort, Freischaltungen, Preise am Standort, Wasserstoff, Parks an anderen Standorten
	setAttr(player, "Event", park.event)
	setAttr(player, "EventLeft", park.eventLeft)
	setAttr(player, "Site", data.site)
	setAttr(player, "Land", Tech.site(data).land)
	setAttr(player, "SitePrice", math.round(Tech.priceMul(data) * 100) / 100)
	setAttr(player, "MaxTurbines", Tech.maxTurbines(data))
	local unlocked = {}
	for _, s in WindConfig.SITES do
		if data.sites[s.id] then
			table.insert(unlocked, s.id)
		end
	end
	if slow then setAttr(player, "Sites", HttpService:JSONEncode(unlocked)) end
	setAttr(player, "NextSea", TechLogic.nextSite(data, false) or "")
	setAttr(player, "NextLand", TechLogic.nextSite(data, true) or "")
	local prices = {}
	for _, kind in { "rotor", "gen", "tower", "cable", "spec" } do
		prices[kind] = ParkLogic.upgradePrice(data, kind) or -1
	end
	for _, x in WindConfig.EXTRAS do
		prices[x.kind] = if ParkLogic.offered(data, x.kind) then ParkLogic.upgradePrice(data, x.kind) or -1 else -2 -- -2: nicht hier
	end
	if slow then setAttr(player, "Prices", HttpService:JSONEncode(prices)) end
	setAttr(player, "Spec", data.spec)
	setAttr(player, "H2", math.floor(data.h2))
	setAttr(player, "ElyMw", TurbineEconomy.elyMw(data.ely))
	setAttr(player, "AwayIncome", math.round(park.away * 10) / 10)
	-- M8: Lackierungen, Adventskalender, Rangliste
	setAttr(player, "Skin", GoalsLogic.skinOf(data, park.pass).id)
	local skinOk = {}
	for _, skin in WindConfig.SKINS do
		if GoalsLogic.skinOk(data, skin, park.pass) then
			table.insert(skinOk, skin.id)
		end
	end
	if slow then setAttr(player, "SkinOk", HttpService:JSONEncode(skinOk)) end
	setAttr(player, "PassId", WindConfig.SKIN_PASS_ID)
	setAttr(player, "HasPass", park.pass)
	local adventDay, adventYear = GoalsLogic.adventDay(now)
	setAttr(player, "AdventOn", adventDay > 0)
	setAttr(player, "AdventOpen", if data.advent.y == adventYear then data.advent.n else 0)
	setAttr(player, "AdventReady", GoalsLogic.doorsReady(data, now))
	setAttr(player, "Worth", GoalsLogic.worth(data))
	-- M16: Mutationen, Index, Boost (Rush/Freunde)
	local running: { WindSchema.Turbine } = {} -- wie im Takt: Turbinen in Arbeit zählen nicht
	for i, t in data.turbines do
		local job = park.rt.jobs[i]
		if not (job and job.active) then
			table.insert(running, t)
		end
	end
	setAttr(player, "MutFactor", math.round(TurbineEconomy.mutFactor(running) * 100) / 100)
	-- M18: Glücksrad
	setAttr(player, "Spins", WheelLogic.ready(data, now))
	setAttr(player, "SpinNext", WheelLogic.nextIn(data))
	setAttr(player, "Friends", park.friends)
	if slow then
		setAttr(player, "Dex", HttpService:JSONEncode(data.dex))
		setAttr(player, "MutCounts", HttpService:JSONEncode(MutationLogic.counts(data)))
	end
end

-- Sitzungsdaten für den Soft-Launch (Abnahme M5); Analytics darf das Spiel nie stören.
local function logEvent(player: Player, name: string, value: number?)
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value)
	end)
end

-- M16: neue Mutation melden; seltene an alle im Server (Hype wie bei Trend-Spielen)
local function announceMutation(player: Player, index: number, id: string)
	local m = MutationLogic.get(id)
	if not m then
		return
	end
	Remotes.event("Notify"):FireClient(player, ("Turbine #%d mutated: %s! (×%s income)"):format(index, string.upper(m.name),
		tostring(m.mul)), "success")
	if WindConfig.MUT_ANNOUNCE[id] then
		for other in parks do
			if other ~= player then
				Remotes.event("Notify"):FireClient(other, ("%s just got a %s turbine!"):format(player.DisplayName,
					string.upper(m.name)), "info")
			end
		end
	end
	logEvent(player, "Mutation_" .. id)
end

-- Park-Laufzeit und Modelle neu (nach Repowering oder Standortwechsel im selben Server)
local function resetPark(park: Park)
	for _, model in park.models do
		model:Destroy()
	end
	park.models, park.rt = {}, ParkLogic.newRuntime()
	park.income, park.mgrLog, park.mgrGoal = 0, "", ""
	park.mutSeen = -1 -- Turbinen am neuen Standort sind nicht „neu gebaut“
end

-- Repowering ausführen (Knopf oder Autopilot): Spielstand zurücksetzen, Park-Laufzeit und Modelle neu.
-- land: Reihe für den nächsten Standort (M7)
local function repower(player: Player, park: Park, auto: boolean, land: boolean): (boolean, string)
	local ok, message, gain, unlocked = TechLogic.repower(park.data, land)
	if not ok then
		return false, message
	end
	resetPark(park)
	Remotes.event("Notify"):FireClient(player, ("%sRepowering complete: +%d points, now +%d%% income · +%d know-how")
		:format(if auto then "Autopilot: " else "", gain, math.round(park.data.prestige * WindConfig.PRESTIGE_BONUS * 100), gain),
		"success")
	if unlocked then
		task.delay(3.5, function() -- nach der ersten Meldung (Toast 3 s)
			if player.Parent == nil then
				return
			end
			Remotes.event("Notify"):FireClient(player, ("New site unlocked: %s. Open Company → Sites to go there.")
				:format(Tech.SITES[unlocked].name), "success")
		end)
	end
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
	local played, nextTier = GoalsLogic.playtime(park.data, Workspace:GetServerTimeNow() - park.playStart, park.playTier)
	if played then
		local mins = GoalsLogic.playtimeTier(park.data, park.playTier)
		Remotes.event("Notify"):FireClient(player, ("Playtime gift: %d minutes in Breezeport, +%d cr!"):format(mins, played), "success")
		park.playTier = nextTier
	end
	local nextMin, nextReward = GoalsLogic.playtimeTier(park.data, park.playTier)
	setAttr(player, "GiftAt", park.playStart + nextMin * 60) -- HUD zählt mit GetServerTimeNow herunter
	setAttr(player, "GiftReward", nextReward)
	for _, name in GoalsLogic.checkAch(park.data) do
		Remotes.event("Notify"):FireClient(player,
			("Achievement unlocked: %s (+%d%% income)"):format(name, math.round(WindConfig.ACH_BONUS * 100)), "success")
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
		repower(player, park, true, TechLogic.autoLine(park.data))
	end
end

-- ticking: aus dem Servertakt (JSON-Attribute dann höchstens 1×/s); sonst nach einer Aktion sofort alles
local function refresh(player: Player, park: Park, ticking: boolean?)
	syncModels(park)
	publish(player, park, ticking == true)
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
		event = "",
		eventLeft = 0,
		away = 0,
		pass = false,
		jsonAt = 0,
		playStart = Workspace:GetServerTimeNow(),
		playTier = 1,
		mutSeen = -1,
		friends = 0,
	}
	parks[player] = park
	if WindConfig.SKIN_PASS_ID ~= 0 then
		task.spawn(function()
			-- bis zu 3 Versuche: ein Fehler beim ersten Abruf darf den gekauften Pass nicht die ganze Sitzung sperren
			for attempt = 1, 3 do
				local ok, owns = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, WindConfig.SKIN_PASS_ID)
				end)
				if parks[player] ~= park then
					return
				end
				if ok then
					if owns then
						park.pass = true
						refresh(player, park)
					end
					return
				end
				warn(("[ParkService] Gamepass-Abfrage fehlgeschlagen (Versuch %d): %s"):format(attempt, tostring(owns)))
				task.wait(attempt * 5)
			end
		end)
	end
	local gain, secs = ParkLogic.offline(data, os.time())
	-- M7: auf dem Server eines Standorts spielt man dessen Park (nach Teleport); nicht freigeschaltet: eigener Standort
	if SERVER_SITE and data.site ~= SERVER_SITE then
		local ok = ParkLogic.enterSite(data, park.rt, SERVER_SITE)
		if not ok then
			Remotes.event("Notify"):FireClient(player, ("%s is not unlocked yet. You are playing your park in %s.")
				:format(Tech.SITES[SERVER_SITE].name, Tech.site(data).name), "error")
		end
	end
	if gain > 0 then
		Remotes.event("Notify"):FireClient(player, ("Welcome back! While you were away (%dh %02dm) your parks earned +%d cr (%d%%).")
			:format(secs // 3600, secs % 3600 // 60, gain, math.round(WindConfig.OFFLINE_RATE * 100)), "success")
	end
	checkGoals(player, park)
	refresh(player, park)
end

function ParkService.init()
	PlotService.onAssigned(onAssigned)
	DataService.onLeaving(function(player: Player)
		local park = parks[player]
		if park and not player:GetAttribute("GuestMode") then
			LeaderboardService.leave({ userId = player.UserId, name = player.Name, worth = GoalsLogic.worth(park.data) })
		end
		parks[player] = nil
		travelling[player] = nil
	end)
	WeatherService.setServerSite(SERVER_SITE or WindConfig.HOME_SITE)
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
		if kind ~= "spec" and not TurbineEconomy.isUpgradeKind(kind) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, ParkLogic.upgrade(park.data, kind :: string))
	end)

	-- M7: Standort wechseln. Mit Place: Teleport (Speichern beim Verlassen, das Ziel wartet auf den Lock);
	-- ohne Place (oder in Studio): im selben Server, Park wird getauscht.
	local travelLimiter = RateLimiter.new(2, 0.2)
	Remotes.event("Travel").OnServerEvent:Connect(function(player: Player, siteId: unknown)
		if not travelLimiter:allow(player) then
			return
		end
		if type(siteId) ~= "string" or Tech.SITES[siteId] == nil then
			return
		end
		local park = parks[player]
		if not park or travelling[player] then
			return
		end
		local site = Tech.SITES[siteId]
		local allowed, why = ParkLogic.canLeave(park.data, park.rt, siteId)
		if not allowed then
			reply(player, false, why)
			return
		end
		if site.placeId ~= 0 and site.placeId ~= game.PlaceId and not RunService:IsStudio() then
			travelling[player] = true
			Remotes.event("Notify"):FireClient(player, ("Travelling to %s …"):format(site.name), "info")
			task.spawn(function()
				local ok, err = pcall(function()
					TeleportService:TeleportAsync(site.placeId, { player })
				end)
				if not ok then
					travelling[player] = nil
					warn("[ParkService] Teleport fehlgeschlagen:", err)
					Remotes.event("Notify"):FireClient(player, "Travel failed. Please try again.", "error")
				end
			end)
			return
		end
		local ok, message = ParkLogic.enterSite(park.data, park.rt, siteId)
		if ok then
			resetPark(park)
			Remotes.event("Notify"):FireClient(player, ("Welcome to %s!"):format(site.name), "success")
		end
		reply(player, ok, message)
	end)
	TeleportService.TeleportInitFailed:Connect(function(player: Player)
		travelling[player] = nil
	end)

	local h2Limiter = RateLimiter.new(4, 2)
	Remotes.event("SellH2").OnServerEvent:Connect(function(player: Player)
		if not h2Limiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		local ok, message, gain = ParkLogic.sellH2(park.data, h2Prices[park.data.site] or WindConfig.H2_PRICE.mid)
		if ok then
			Remotes.event("Notify"):FireClient(player, ("Hydrogen sold: +%d cr"):format(gain), "success")
		end
		reply(player, ok, message)
	end)

	-- M8: Lackierung wählen (nur freigeschaltete; Optik, keine Wirkung aufs Spiel)
	local skinLimiter = RateLimiter.new(4, 2)
	Remotes.event("SetSkin").OnServerEvent:Connect(function(player: Player, id: unknown)
		if not skinLimiter:allow(player) then
			return
		end
		if type(id) ~= "string" then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		for _, skin in WindConfig.SKINS do
			if skin.id == id then
				if not GoalsLogic.skinOk(park.data, skin, park.pass) then
					reply(player, false, ("%s is locked: %s."):format(skin.name, skin.how))
					return
				end
				park.data.skin = skin.id
				reply(player, true, "")
				return
			end
		end
	end)

	-- M8: Gamepass gekauft (der Kauf läuft über Roblox; Pass-Besitz ist dauerhaft, kein ProcessReceipt nötig)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		local park = parks[player]
		if purchased and passId == WindConfig.SKIN_PASS_ID and WindConfig.SKIN_PASS_ID ~= 0 and park then
			park.pass = true
			refresh(player, park)
			Remotes.event("Notify"):FireClient(player, "Paint Shop unlocked! Pick a new paint job under Company → Paint.", "success")
			logEvent(player, "SkinPass")
		end
	end)

	-- M8: Adventstürchen (1.–24. Dezember UTC, verpasste der Reihe nach nachholen)
	local doorLimiter = RateLimiter.new(4, 2)
	Remotes.event("OpenDoor").OnServerEvent:Connect(function(player: Player)
		if not doorLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		local ok, message, door, gift = GoalsLogic.openDoor(park.data, os.time())
		reply(player, ok, message)
		if ok then
			Remotes.event("Notify"):FireClient(player, ("Door %d: +%d cr%s"):format(door, gift,
				if door == 24 then (" and +%d know-how. Merry Christmas!"):format(WindConfig.ADVENT_LAST_KH) else ""), "success")
			checkGoals(player, park) -- Erfolg advent ab 12 Türchen
		end
	end)

	-- M8: globale Rangliste (eigener Takt, liest nur die Werte der geladenen Parks)
	LeaderboardService.start(function()
		local entries = {}
		for player, park in parks do
			table.insert(entries, { userId = player.UserId, name = player.Name, worth = GoalsLogic.worth(park.data) })
		end
		return entries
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
			or type(seenF) ~= "number" or seenF ~= seenF or math.abs(seenF) == math.huge then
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

	local codeLimiter = RateLimiter.new(3, 0.2) -- wenig Versuche: Codes erraten lohnt nicht
	Remotes.event("RedeemCode").OnServerEvent:Connect(function(player: Player, code: unknown)
		if not codeLimiter:allow(player) then
			return
		end
		if type(code) ~= "string" or #code == 0 or #code > 32 then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		local ok, message = GoalsLogic.redeemCode(park.data, code)
		Remotes.event("Notify"):FireClient(player, message, if ok then "success" else "error")
		if ok then
			refresh(player, park)
		end
	end)

	-- M18: Glücksrad drehen (nur gratis Drehs). Ergebnis als Attribut SpinResult "slot:token" für die Rad-Animation.
	local spinLimiter = RateLimiter.new(2, 1)
	Remotes.event("Spin").OnServerEvent:Connect(function(player: Player)
		if not spinLimiter:allow(player) then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		local ok, slot, message, target = WheelLogic.spin(park.data, os.time(), WeatherService.rng())
		if not ok then
			Remotes.event("Notify"):FireClient(player, message, "error")
			return
		end
		player:SetAttribute("SpinResult", ("%d:%d"):format(slot, math.floor(os.clock() * 10)))
		-- Meldung erst nach der Rad-Animation (≈ 4 s), sonst verrät der Toast das Ergebnis
		task.delay(4.2, function()
			if player.Parent then
				Remotes.event("Notify"):FireClient(player, message, "success")
				if target and WindConfig.MUT_ANNOUNCE[WindConfig.WHEEL[slot].mut or ""] then
					for other in parks do
						if other ~= player then
							Remotes.event("Notify"):FireClient(other, ("%s won a %s turbine on the wheel!"):format(player.DisplayName,
								string.upper(WindConfig.WHEEL[slot].label)), "info")
						end
					end
				end
			end
		end)
		logEvent(player, "WheelSpin", slot)
		refresh(player, park)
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
	Remotes.event("Repower").OnServerEvent:Connect(function(player: Player, land: unknown)
		if not repowerLimiter:allow(player) then
			return
		end
		if land ~= nil and type(land) ~= "boolean" then
			return
		end
		local park = parks[player]
		if not park then
			return
		end
		reply(player, repower(player, park, false, land == true))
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

	-- M11: AFK-Lounge und Arcade (Welt steht schon: Main baut sie vor ParkService.init)
	AfkService.init(Workspace:FindFirstChild("World") or Workspace, WorldBuilder.LAND_TOP, function(player: Player)
		return parks[player] ~= nil
	end, function(player: Player, s: number)
		local park = parks[player]
		if park then
			-- ohne Meldung (käme alle 30 s): die Lounge-Pille zeigt den letzten Bonus
			player:SetAttribute("AfkLast", GoalsLogic.afkReward(park.data, s))
			refresh(player, park)
		end
	end, function(player: Player, score: number, elapsed: number)
		local park = parks[player]
		if park then
			local reward, points = GoalsLogic.arcadeReward(park.data, score, elapsed)
			-- Das Spielfenster liegt über den Meldungen: Ergebnis als Attribut, ArcadeController zeigt es an
			player:SetAttribute("ArcadeResult", ("%d:%d:%d"):format(points, reward, math.floor(os.clock() * 10)))
			refresh(player, park)
		end
	end, function(player: Player)
		local park = parks[player]
		local name = park and GoalsLogic.unlockSecret(park.data, "cardio")
		if park and name then
			Remotes.event("Notify"):FireClient(player, ("Secret achievement unlocked: %s (+%d%% income)"):format(name,
				math.round(WindConfig.ACH_BONUS * 100)), "success")
			refresh(player, park)
		end
	end)
	SocialService.init(WorldBuilder.LAND_TOP, function(player: Player)
		local park = parks[player]
		return park and park.data
	end, function(player: Player)
		local park = parks[player]
		if park then
			refresh(player, park)
		end
	end)

	-- M16: Freunde im Server zählen (IsFriendsWith fragt das Web: einmal je Paar, Ergebnis gemerkt), alle 20 s
	task.spawn(function()
		local known: { [string]: boolean } = {}
		local rounds = 0
		while true do
			rounds += 1
			if rounds % 30 == 0 then
				table.clear(known) -- alle 10 min neu fragen: Freundschaften aus dieser Sitzung zählen dann auch
			end
			local present: { Player } = {} -- Schnappschuss: IsFriendsWith wartet, parks kann sich dabei ändern
			for player in parks do
				table.insert(present, player)
			end
			for _, player in present do
				local park = parks[player]
				if not park then
					continue
				end
				local count = 0
				for _, other in present do
					if other ~= player then
						local a, b = math.min(player.UserId, other.UserId), math.max(player.UserId, other.UserId)
						local key = a .. ":" .. b
						if known[key] == nil then
							local ok, friends = pcall(function()
								return player:IsFriendsWithAsync(other.UserId)
							end)
							if ok then
								known[key] = friends == true
							end
						end
						if known[key] then
							count += 1
						end
					end
				end
				if parks[player] == park and park.friends ~= count then
					if count > park.friends then
						Remotes.event("Notify"):FireClient(player, ("Friend boost: +%d%% income with %d friend%s here!")
							:format(math.round(WindConfig.FRIEND_BOOST * math.min(count, WindConfig.FRIEND_MAX) * 100), count,
								if count == 1 then "" else "s"), "success")
					end
					park.friends = count
				end
			end
			task.wait(20)
		end
	end)

	local function stormText(park: Park): string
		return ("Storm! Turbines shut down above %d m/s, wear is high and %s."):format(math.floor(Tech.cutOut(park.data)),
			if park.data.heli > 0 then "the helicopter works at half speed" else "crews stay in port")
	end

	-- Ein Fehler in einem Park (oder im Wetter) darf den Takt der anderen nicht beenden: pcall je Schritt.
	task.spawn(function()
		local last = os.clock()
		local weathers: { [string]: WeatherService.Weather } = {}
		local rng = WeatherService.rng()
		-- M9: Taktdauer messen (Lasttest); Studio meldet jede Minute, live nur Ausreißer über TICK_WARN_MS
		local studio = RunService:IsStudio()
		local statSum, statMax, statN, statAt = 0, 0, 0, os.clock()
		while true do
			task.wait(1 / WindConfig.TICK_HZ)
			local now = os.clock()
			if now - statAt >= 60 and statN > 0 then
				local count = 0
				for _ in parks do
					count += 1
				end
				local line = ("[ParkService] Takt: %d Parks, Schnitt %.2f ms, max %.2f ms"):format(count, statSum / statN * 1000,
					statMax * 1000)
				if statMax * 1000 > WindConfig.TICK_WARN_MS then
					warn(line)
				elseif studio then
					print(line)
				end
				statSum, statMax, statN, statAt = 0, 0, 0, now
			end
			local dt = math.min(now - last, 1) -- Server-Hänger nicht nachholen
			last = now
			local sites: { [string]: boolean } = {}
			for _, park in parks do
				sites[park.data.site] = true
			end
			local okWind, newWeather = pcall(WeatherService.step, dt, sites)
			if okWind then
				weathers = newWeather
			else
				warn("[ParkService] Wetter-Fehler:", newWeather)
				for _, w in weathers do
					w.fired = nil
				end
			end
			local rushOn = MutationLogic.rush(os.time())
			local megaOn = EventClock.mega(os.time()) -- M20: wöchentlicher Mega Storm (×3, Rainbow- und Charged-Chancen)
			local month = (os.date("!*t", os.time()) :: any).month :: number -- Frosty (Dezember, UTC)
			for player, park in parks do
				local ok, err = pcall(function()
					local weather = weathers[park.data.site]
					if weather == nil then
						return nil -- Standort gerade gewechselt: Wetter kommt im nächsten Takt
					end
					h2Prices[park.data.site] = weather.h2Price
					local exposed = not sheltered(park)
					local env: ParkLogic.Env = {
						wind = if exposed then weather.wind else weather.calmWind,
						price = weather.price,
						storm = exposed and weather.storm,
						rng = rng,
						hour = weather.hour,
						h2Price = weather.h2Price,
						boost = MutationLogic.boost(park.friends, rushOn, megaOn),
					}
					local fired = weather.fired
					if exposed and fired == "defect" then
						local index = ParkLogic.defect(park.data, park.rt, rng)
						if index then
							Remotes.event("Notify"):FireClient(player, ("Turbine #%d broke down: technical fault."):format(index), "error")
						end
					elseif exposed and fired == "storm" then
						Remotes.event("Notify"):FireClient(player, stormText(park), "info")
					elseif exposed and fired == "calm" then
						Remotes.event("Notify"):FireClient(player, "Calm: hardly any wind, the rotors stand still.", "info")
					end
					local income, broken, lapsed = ParkLogic.tick(park.data, park.rt, env, dt)
					if lapsed then
						Remotes.event("Notify"):FireClient(player, "Insurance ended: not enough money for the premium.", "error")
					end
					local hits
					hits, park.mutSeen = MutationLogic.step(park.data, park.mutSeen,
						{ storm = env.storm or megaOn, hour = weather.hour, rush = rushOn or megaOn, month = month }, dt, rng,
						ParkLogic.repairing(park.rt))
					-- nur Studio: Spieler-Attribut DebugMut = "<id>" mutiert die erste Turbine ohne Mutation (Test per MCP)
					local debugMut = if studio then player:GetAttribute("DebugMut") else nil
					if type(debugMut) == "string" then
						player:SetAttribute("DebugMut", nil)
						for i, t in park.data.turbines do
							if not t.mut and MutationLogic.apply(park.data, i, debugMut) then
								table.insert(hits, { index = i, id = debugMut })
								break
							end
						end
					end
					for _, hit in hits do
						announceMutation(player, hit.index, hit.id)
					end
					park.away = ParkLogic.awayTick(park.data, dt)
					park.solar = TurbineEconomy.solarMw(park.data.pv, weather.hour, env.storm)
					-- Vorhersage am Standort; mit LiDAR früher (M6)
					local lidarOn = park.data.lidar > 0 and weather.lidar ~= ""
					park.forecast = if not exposed then "" elseif lidarOn then weather.lidar else weather.forecast
					park.forecastIn = if not exposed then 0 elseif lidarOn then weather.lidarIn else weather.forecastIn
					park.event = if exposed then weather.event else ""
					park.eventLeft = if exposed then weather.eventLeft else 0
					park.income, park.wind, park.stalled = income, env.wind, ParkLogic.shipsHeld(park.data, env.storm)
					-- ohne Rush/Freunde: der Durchschnitt zahlt Offline- und Fernpark-Ertrag, ein kurzer Boost soll dort nicht nachwirken
					ParkLogic.trackAverage(park.data, income / (env.boost or 1), dt)
					WheelLogic.tick(park.data, dt)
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
					refresh(player, park, true)
					return nil
				end)
				if not ok then
					warn(("[ParkService] Takt-Fehler bei %s: %s"):format(player.Name, tostring(err)))
				end
			end
			local took = os.clock() - now
			statSum += took
			statMax = math.max(statMax, took)
			statN += 1
		end
	end)
end

return ParkService
