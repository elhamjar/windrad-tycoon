-- M4-Logiktests: Manager (Bauleiter, Werkstattleiter), Sparmodus, Offline-Ertrag als Formel, Schema v4.
local fails = 0
local function check(name, cond)
	if cond then
		print("PASS", name)
	else
		fails += 1
		print("FAIL", name)
	end
end

__mods.WindConfig = __loaders.WindConfig()
__mods.Codes = if __loaders.Codes then __loaders.Codes() else nil
Shared.Config = { WindConfig = __mods.WindConfig }
local C = __mods.WindConfig
__mods.PowerCurve = __loaders.PowerCurve()
__mods.TurbineEconomy = __loaders.TurbineEconomy()
__mods.Tech = __loaders.Tech()
__mods.WindSchema = __loaders.WindSchema()
__mods.GoalsLogic = __loaders.GoalsLogic()
__mods.ParkLogic = __loaders.ParkLogic()
local E = __mods.TurbineEconomy
local S = __mods.WindSchema
local K = __mods.ParkLogic
local M = __loaders.ManagerLogic()
local GOOD = { wind = 10, price = 1, storm = false, calm = false, stormSoon = false }
local function park(n, money)
	local d = S.default()
	d.money = money
	for _ = 2, n do
		table.insert(d.turbines, { cond = 100, down = false })
	end
	return d
end

-- Manager einstellen und schalten
do
	local d = park(1, C.MGR_COST.build - 1)
	local ok, msg = K.toggleManager(d, "build")
	check("Einstellen ohne Geld scheitert", not ok and msg == "Not enough money." and d.mgr.build == 0)
	d.money = C.MGR_COST.build
	check("Einstellen kostet MGR_COST", (K.toggleManager(d, "build")) and d.money == 0 and d.mgr.build == 1)
	K.toggleManager(d, "build")
	check("zweiter Aufruf pausiert, kostenlos", d.mgr.build == 2 and d.money == 0)
	K.toggleManager(d, "build")
	check("dritter Aufruf setzt fort", d.mgr.build == 1)
	check("pausierter Manager tut nichts", (function()
		local p = park(1, 1e6)
		p.mgr.build = 2
		M.run(p, K.newRuntime(), GOOD)
		return #p.turbines == 1 and p.money == 1e6
	end)())
end

-- Bauleiter
do
	local d = park(1, 10000)
	d.mgr.build = 1
	local c = M.bestBuild(d)
	check("bester Kauf am Start: Turbine", c ~= nil and c.name == "Turbine" and c.cost == E.turbineCost(1))
	local log = M.run(d, K.newRuntime(), GOOD)
	check("Bauleiter kauft mit 50 % Reserve", #d.turbines == 2 and d.money == 10000 - E.turbineCost(1) and log ~= nil)
	local poor = park(1, E.turbineCost(1) * 2 - 1)
	poor.mgr.build = 1
	local log2, goal = M.run(poor, K.newRuntime(), GOOD)
	check("unter 2 × Preis: kein Kauf, spart (Ziel)", #poor.turbines == 1 and log2 == nil and goal ~= nil)
	-- Netz voll: keine Turbine, sondern Netzanschluss
	local full = park(10, 1e9) -- 10 × 3 MW = 30 MW = Netzgrenze Stufe 0
	full.mgr.build = 1
	local names = {}
	for _, cand in M.candidates(full) do
		names[cand.name] = true
	end
	check("Netz am Limit: Netzanschluss angeboten, keine Turbine", names["Grid connection"] and not names.Turbine)
	-- nächste Turbine passt nicht ins Netz, Netz aber unter 90 %: trotzdem Netzanschluss (sonst Stillstand)
	local stuck = park(6, 1e12)
	stuck.gen, stuck.rotor, stuck.tower, stuck.cable = #C.GEN_COST, #C.ROTOR_COST, #C.TOWER_COST, 2
	stuck.mgr.build = 1
	check("6 × 30 MW an 200 MW: Werte wie gedacht", E.ratedMw(stuck.gen) == 30 and E.gridMw(2) == 200)
	local c2 = M.bestBuild(stuck)
	check("Netz fast voll, Turbine passt nicht: Netzanschluss statt Stillstand", c2 ~= nil and c2.name == "Grid connection")
	-- Plot-Deckel
	local cap = park(C.MAX_TURBINES, 1e15)
	cap.cable = #C.CABLE_COST
	for _, cand in M.candidates(cap) do
		check("voller Plot: keine Turbine angeboten", cand.name ~= "Turbine")
	end
	-- Schiff bei mehr als 12 Turbinen je Schiff
	local busy = park(13, 1e9)
	busy.cable = 3
	local hasShip = false
	for _, cand in M.candidates(busy) do
		hasShip = hasShip or cand.name == "Maintenance ship"
	end
	check("13 Turbinen, 1 Schiff: Schiff angeboten", hasShip)
	-- Langlauf: Geld nie negativ, Obergrenzen eingehalten
	local long = park(1, 500)
	long.mgr.build = 1
	local rt = K.newRuntime()
	local neg = false
	for _ = 1, 20000 do
		K.tick(long, rt, { wind = 12, price = 1, storm = false }, 1)
		M.run(long, rt, GOOD)
		neg = neg or long.money < 0
	end
	check("Langlauf: Geld nie negativ", not neg)
	check("Langlauf: Bauleiter hat gebaut und ausgebaut", #long.turbines > 10 and long.cable > 0)
	check("Langlauf: Obergrenzen", #long.turbines <= C.MAX_TURBINES and long.ships <= C.MAX_SHIPS)
end

-- Sparmodus
do
	local d = park(1, 10000)
	d.mgr.build = 1
	K.toggleSaving(d)
	check("Sparmodus: Ziel = Kontostand", d.saving.on and d.saving.target == 10000 and K.spendable(d) == 0)
	M.run(d, K.newRuntime(), GOOD)
	check("Sparmodus: Bauleiter kauft nicht", #d.turbines == 1 and d.money == 10000)
	d.money = 10000 + E.turbineCost(1) * 2
	M.run(d, K.newRuntime(), GOOD)
	check("Sparmodus: kauft nur vom Überschuss", #d.turbines == 2 and d.money >= 10000)
	K.toggleSaving(d)
	check("Sparmodus aus", not d.saving.on and d.saving.target == 0)
end

-- Werkstattleiter
do
	check("Zeitpunkt: Sturm → nie", M.repairMoment({ wind = 26, price = 1, storm = true, calm = false, stormSoon = false }) == nil)
	check("Zeitpunkt: Sturm bald → nie", M.repairMoment({ wind = 10, price = 1, storm = false, calm = false, stormSoon = true }) == nil)
	check("Zeitpunkt: Flaute", M.repairMoment({ wind = 1, price = 1, storm = false, calm = false, stormSoon = false }) == "calm")
	check("Zeitpunkt: billiger Strom", M.repairMoment({ wind = 10, price = 0.5, storm = false, calm = false, stormSoon = false }) == "cheap power")
	check("Zeitpunkt: normal → nur Nötiges", M.repairMoment(GOOD) == "broken")

	local d = park(4, 1e6)
	d.mgr.repair = 1
	d.turbines[1].cond = 70 -- optional
	d.turbines[2].cond = 40 -- nötig
	d.turbines[3].down = true -- defekt
	local rt = K.newRuntime()
	M.run(d, rt, GOOD)
	check("normal: nur ein Auftrag je freies Schiff, defekt zuerst", rt.jobs[3] ~= nil and rt.jobs[2] == nil and rt.jobs[1] == nil)
	d.ships = 3
	M.run(d, rt, GOOD)
	check("mehr Schiffe: auch stark abgenutzte, keine optionale Wartung", rt.jobs[2] ~= nil and rt.jobs[1] == nil)
	M.run(d, rt, { wind = 1, price = 1, storm = false, calm = true, stormSoon = false })
	check("Flaute: optionale Wartung unter 75 %", rt.jobs[1] ~= nil and rt.jobs[4] == nil)

	local s = park(2, 1e6)
	s.mgr.repair = 1
	s.turbines[1].down = true
	s.turbines[2].cond = 60
	s.ships = 2
	K.toggleSaving(s)
	local rt2 = K.newRuntime()
	M.run(s, rt2, { wind = 1, price = 1, storm = false, calm = true, stormSoon = false })
	check("Sparmodus: Defekt wird repariert, optionale Wartung nicht", rt2.jobs[1] ~= nil and rt2.jobs[2] == nil)

	local broke = park(1, 5)
	broke.mgr.repair = 1
	broke.turbines[1].down = true
	M.run(broke, K.newRuntime(), GOOD)
	check("ohne Geld: kein Auftrag, Geld nicht negativ", broke.money == 5)
	local storm = park(1, 1e6)
	storm.mgr.repair = 1
	storm.turbines[1].down = true
	local rt3 = K.newRuntime()
	M.run(storm, rt3, { wind = 26, price = 1, storm = true, calm = false, stormSoon = false })
	check("im Sturm stellt die Werkstatt nichts ein", next(rt3.jobs) == nil and storm.money == 1e6)
end

-- Offline-Ertrag
do
	local d = S.default()
	check("neuer Spielstand: kein Offline-Ertrag", (K.offline(d, 1e9)) == 0 and d.lastSeen == 1e9)
	d.avgEps = 10
	d.lastSeen = 1e9
	local gain, secs = K.offline(d, 1e9 + 3600)
	check("1 h weg: 10/s × 3600 × 50 %", gain == 18000 and secs == 3600 and d.money == C.START_MONEY + 18000)
	check("lastSeen auf jetzt", d.lastSeen == 1e9 + 3600)
	check("zweites Laden gibt nichts", (K.offline(d, 1e9 + 3600)) == 0)
	d.lastSeen = 1e9
	local g2, s2 = K.offline(d, 1e9 + 48 * 3600)
	check("Deckel 8 h", s2 == C.OFFLINE_MAX_S and g2 == 10 * C.OFFLINE_MAX_S * 0.5)
	d.lastSeen = 1e9
	check("unter 60 s: nichts", (K.offline(d, 1e9 + 30)) == 0)
	d.lastSeen = 2e9
	local m = d.money
	check("Zukunfts-lastSeen: nichts, bleibt", (K.offline(d, 1e9)) == 0 and d.lastSeen == 2e9 and d.money == m)
	local a = S.default()
	for _ = 1, 600 * 4 * 5 do
		K.trackAverage(a, 20, 0.25)
	end
	check("Durchschnitt nähert sich den Einnahmen", math.abs(a.avgEps - 20) < 0.2)
end

-- Schema v4
do
	check("Schema Version ≥ 4", S.VERSION >= 4)
	local old = S.sanitize({ version = 3, ships = 2, stats = { gulls = 3 } })
	check("v3-Stand: Standardwerte für M4", old.ships == 2 and old.stats.gulls == 3 and old.mgr.build == 0
		and not old.saving.on and old.avgEps == 0)
	local s = S.sanitize({ mgr = { build = 3, repair = 1.5 }, saving = { on = true, target = -5 }, avgEps = 0 / 0 })
	check("sanitize: Managerzustand geklemmt auf 0..2, Komma → 0", s.mgr.build == 2 and s.mgr.repair == 0)
	check("sanitize: Sparziel ≥ 0, avgEps endlich", s.saving.on and s.saving.target == 0 and s.avgEps == 0)
	local g = S.sanitize({ mgr = { build = 2, repair = 1 }, saving = { on = false, target = 1e20 }, avgEps = 12.5 })
	check("sanitize: gültige Werte bleiben", g.mgr.build == 2 and g.mgr.repair == 1 and g.saving.target == C.SAVING_MAX
		and g.avgEps == 12.5)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
