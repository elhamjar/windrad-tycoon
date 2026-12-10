-- M7-Logiktests: Standorte (Klima, Kosten, Spezialisierungen), Wechsel und abgelegte Parks, Repowering mit
-- Freischaltung, Onshore (Pacht, Nachtdrosselung), Wasserstoff, Schema v7.
local fails = 0
local function check(name, cond)
	if cond then
		print("PASS", name)
	else
		fails += 1
		print("FAIL", name)
	end
end
local function near(a, b, eps)
	return math.abs(a - b) < (eps or 1e-9)
end
local function seq(list)
	local i = 0
	return {
		NextNumber = function(_self)
			i += 1
			return list[(i - 1) % #list + 1]
		end,
	}
end

__mods.WindConfig = __loaders.WindConfig()
__mods.Codes = if __loaders.Codes then __loaders.Codes() else nil
Shared.Config = { WindConfig = __mods.WindConfig }
local C = __mods.WindConfig
__mods.PowerCurve = __loaders.PowerCurve()
__mods.TurbineEconomy = __loaders.TurbineEconomy()
__mods.Tech = __loaders.Tech()
__mods.WindModel = __loaders.WindModel()
__mods.WindSchema = __loaders.WindSchema()
__mods.GoalsLogic = __loaders.GoalsLogic()
__mods.ParkLogic = __loaders.ParkLogic()
__mods.ManagerLogic = __loaders.ManagerLogic()
local P = __mods.PowerCurve
local E = __mods.TurbineEconomy
local T = __mods.Tech
local W = __mods.WindModel
local S = __mods.WindSchema
local G = __mods.GoalsLogic
local K = __mods.ParkLogic
local M = __mods.ManagerLogic
local L = __loaders.TechLogic()

local function park(n, money)
	local d = S.default()
	d.money = money
	for _ = 2, n do
		table.insert(d.turbines, { cond = 100, down = false })
	end
	return d
end
local function at(siteId, n, money)
	local d = park(n or 1, money or 1e9)
	d.sites[siteId] = true
	d.site = siteId
	return d
end
local function env(wind, price, hour, h2Price)
	return { wind = wind, price = price or 1, storm = false, hour = hour, h2Price = h2Price }
end

-- Konfiguration
do
	local ids, sea, land, ok = {}, 0, 0, true
	local SPEC_KEYS = { name = 1, desc = 1, cost = 1, time = 1, stormWear = 1, wear = 1, cutIn = 1, rated = 1, cutOut = 1,
		stormBreak = 1, maint = 1, grid = 1, curtail = 1, turbine = 1, price = 1, dayPrice = 1, out = 1 }
	for _, s in C.SITES do
		ok = ok and not ids[s.id] and s.placeId == 0 and s.spec.cost > 0
		ids[s.id] = true
		if s.land then land += 1 else sea += 1 end
		for key in s.spec do
			ok = ok and SPEC_KEYS[key] ~= nil
		end
	end
	check("15 Standorte (10 See, 5 Land), eindeutig, Place-ID 0, nur bekannte Spezialisierungs-Werte",
		ok and sea == 10 and land == 5 and ids[C.HOME_SITE])
	local fields = {}
	for _, key in C.PARK_FIELDS do
		fields[key] = true
	end
	local def = S.default()
	local allIn = true
	for key in fields do
		allIn = allIn and def[key] ~= nil
	end
	check("Park-Felder existieren im Spielstand", allIn)
end

-- Heimat unverändert, Standortfaktoren
do
	local home = S.default()
	check("Heimat: alle Faktoren 1", T.mw(home, 0) == 3 and T.costMul(home) == 1 and T.saleMul(home, 23) == 1
		and T.wearMul(home) == 1 and T.timeMul(home) == 1 and T.maxTurbines(home) == C.MAX_TURBINES)
	local tx = at("texas")
	check("Texas: Turbine 400 × 0,4", E.turbineCost(1, T.costGrowth(tx), T.costMul(tx)) == 160)
	check("an Land 60 % MW, mit crane 75 %", near(T.mw(tx, 0), 1.8))
	tx.research.done.crane = true
	check("crane: 75 %", near(T.mw(tx, 0), 2.25))
	check("Pacht 0: Platz für 10", T.maxTurbines(tx) == 10)
	tx.area = 2
	check("Pacht 2: 48 (Plot-Deckel)", T.maxTurbines(tx) == 48)
	check("Strompreis Texas ×0,7", near(T.priceMul(tx), 0.7))
	check("nachts an Land ×0,7, tagsüber ×1", near(T.outMul(tx, 23), 0.7) and near(T.outMul(tx, 3), 0.7) and near(T.outMul(tx, 12), 1))
	check("auf See nachts keine Drosselung", T.outMul(home, 23) == 1)
	local pg = at("patag")
	check("Patagonien: Wartung ×1,8, Dauer ×√1,8, Verschleiß ×1,4", near(T.maintMw(pg, 0), 3 * 1.8)
		and near(T.timeMul(pg), math.sqrt(1.8)) and near(T.wearMul(pg), 1.4))
	pg.spec = 1
	check("Spezialisierung Patagonien: Wartung ×0,6", near(T.maintMw(pg, 0), 3 * 1.8 * 0.6))
end

-- Spezialisierungen
do
	local tx = at("texas")
	tx.spec = 1
	check("Texas: Netz ×2", T.gridMw(tx, 0) == 60)
	local ks = at("kast")
	ks.spec = 1
	check("Kastilien: 9–17 Uhr +15 %", near(T.priceMul(ks, 10), 0.9 * 1.15) and near(T.priceMul(ks, 20), 0.9)
		and near(T.priceMul(ks), 0.9))
	local gj = at("gujarat")
	local pf0 = P.turbinePf(2.5, 0, 0, T.cutOut(gj), T.cutIn(gj), T.ratedShift(gj))
	gj.spec = 1
	local pf1 = P.turbinePf(2.5, 0, 0, T.cutOut(gj), T.cutIn(gj), T.ratedShift(gj))
	check("Gujarat: läuft ab 2 m/s, volle Leistung bei 11", pf0 == 0 and pf1 > 0
		and P.turbinePf(11, 0, 0, T.cutOut(gj), T.cutIn(gj), T.ratedShift(gj)) == 1)
	local tw = at("taiwan")
	tw.spec = 1
	check("Taiwan: Cut-out 30,01, Sturmausfälle ×0,2", T.cutOut(tw) == 30.01 and T.stormBreakMul(tw) == 0.2)	tw.research.done.storm = true
	check("Taiwan: Cut-out bleibt das höhere", T.cutOut(tw) == 30.01)
	local dg = at("dogger")
	dg.spec = 1
	check("Doggerbank: Turbinen ×0,8 × 0,75", near(T.costMul(dg), 0.8 * 0.75))
	local rg = at("rgn")
	rg.spec = 1
	check("RGN: +20 % Leistung", near(T.outMul(rg, 12), 1.2))
	local cc = at("capecod")
	cc.spec = 1
	check("Cape Cod: halber Sturmverschleiß", T.stormWearMul(cc) == 0.5)
	-- Cuxhaven-Spezialisierung wirkt überall, auch aus dem abgelegten Park
	local away = at("westkap")
	away.parks.cux = { spec = 1 }
	check("Basis Cuxhaven wirkt in anderen Parks", near(T.timeMul(away), math.sqrt(0.8) * 0.75))
	away.parks.cux = { spec = 0 }
	check("… nur wenn gebaut", near(T.timeMul(away), math.sqrt(0.8)))
end

-- Preise und Angebot je Standort
do
	local tx = at("texas")
	check("Land: kein Hubschrauber, kein Kolkschutz", not K.offered(tx, "heli") and not K.offered(tx, "kolk")
		and K.upgradePrice(tx, "heli") == nil)
	check("Pacht: 6000 × 0,4 × areaMul 0,5", K.upgradePrice(tx, "area") == 1200)
	check("Netz je Park × Baukosten, Rotor global ohne", K.upgradePrice(tx, "cable") == 3200 and K.upgradePrice(tx, "rotor") == 1500)
	check("Schiff (Servicewagen) × Baukosten", K.shipPrice(tx) == 6000)
	local ok, msg = K.upgrade(tx, "heli")
	check("Hubschrauber an Land abgelehnt", not ok and msg == "Not available at this site.")
	local home = S.default()
	check("See: keine Pacht", K.upgradePrice(home, "area") == nil and not K.offered(home, "area"))
	check("Spezialisierung: Preis des Standorts", K.upgradePrice(tx, "spec") == 60000)
	local okSpec = K.upgrade(tx, "spec")
	check("Spezialisierung kaufen, danach nicht mehr", okSpec and tx.spec == 1 and K.upgradePrice(tx, "spec") == nil
		and not (K.upgrade(tx, "spec")))
	local small = at("kast", 10, 1e9)
	check("Land: Kauf endet an der Pachtgrenze", K.buyQuote(small, 10) == 0 and not (K.buy(small, 1)))
	small.area = 1
	check("mehr Pacht: wieder Platz", (K.buyQuote(small, 10)) == 10)
end

-- Standortwechsel
do
	local d = park(5, 1e6)
	d.cable, d.ships, d.pv, d.avgEps = 2, 2, 1, 40
	d.turbines[1].down = true
	local rt = K.newRuntime()
	rt.jobs[1] = { left = 10, active = true }
	local bad, msg = K.enterSite(d, rt, "texas")
	check("nicht freigeschaltet: kein Wechsel", not bad and msg == "This site is not unlocked yet." and d.site == "cux")
	check("unbekannt / schon hier", not (K.enterSite(d, rt, "atlantis")) and not (K.enterSite(d, rt, "cux")))
	d.sites.texas = true
	local busy, why = K.enterSite(d, rt, "texas")
	check("Reparatur läuft: kein Wechsel (sonst sofort fertig)", not busy and d.site == "cux"
		and why == "Your crews are still working. Travel when the repairs are done.")
	rt.jobs[1] = nil
	local okGo = K.enterSite(d, rt, "texas")
	check("Wechsel: neuer Park mit einer Turbine", okGo and d.site == "texas" and #d.turbines == 1 and d.cable == 0
		and d.ships == 1 and d.pv == 0 and d.avgEps == 0)
	check("alter Park abgelegt, wie er war", d.parks.cux ~= nil and #d.parks.cux.turbines == 5
		and d.parks.cux.turbines[1].down == true)
	check("Firmenwerte bleiben", d.money == 1e6)
	d.turbines[1].cond = 70
	K.enterSite(d, rt, "cux")
	check("zurück: alter Park wieder da, Texas abgelegt", d.site == "cux" and #d.turbines == 5 and d.cable == 2
		and d.parks.cux == nil and d.parks.texas.turbines[1].cond == 70)
	d.perk.netz = 2
	local n = park(1, 0)
	n.perk.netz = 2
	n.sites.westkap = true
	K.enterSite(n, K.newRuntime(), "westkap")
	check("neuer Park: Netz nach Perk netz", n.cable == 2)

	-- Parks anderswo laufen mit 50 % weiter, auch offline
	local a = park(1, 0)
	a.parks.texas = { avgEps = 100 }
	a.sites.texas = true
	local eps = K.awayTick(a, 2)
	check("andere Standorte: Durchschnitt × 50 %", eps == 50 and a.money == 100 and a.earned == 100)
	a.avgEps, a.lastSeen = 20, 1000
	local gain = K.offline(a, 1000 + 3600)
	check("Offline: alle Parks", gain == math.floor((20 + 100) * 3600 * C.OFFLINE_RATE))

	-- Bau-Aufgabe zählt Käufe, nicht Wechsel
	local q = at("texas", 1, 1e9)
	q.parks.cux = { turbines = table.create(30, { cond = 100, down = false }) }
	q.quests.list = { { kind = "build", base = 0, need = 3, reward = 1, claimed = false } }
	K.enterSite(q, K.newRuntime(), "cux")
	check("Wechsel zu großem Park zählt nicht als Bauen", G.progress(q, q.quests.list[1]) == 0)
	K.buy(q, 1)
	check("Kauf zählt", G.progress(q, q.quests.list[1]) == 1)
end

-- Repowering schaltet Standorte frei
do
	local d = at("texas", 8, 0)
	d.earned = 4e7
	d.parks.cux = { avgEps = 10 }
	d.spec, d.h2, d.ely, d.area = 1, 500, 2, 1
	check("nächster See-/Land-Standort", L.nextSite(d, false) == "capecod" and L.nextSite(d, true) == "kast")
	check("Autopilot wählt den günstigeren (Kastilien 8 k)", L.autoLine(d) == true)
	local ok, _, gain, unlocked = L.repower(d, false)
	check("Repowering: Cape Cod frei", ok and gain == 6 and unlocked == "capecod" and d.sites.capecod)
	check("alle Parks neu, man bleibt am Standort", d.site == "texas" and #d.turbines == 1 and next(d.parks) == nil
		and d.spec == 0 and d.h2 == 0 and d.ely == 0 and d.area == 0)
	check("Freischaltungen bleiben", d.sites.cux and d.sites.texas)
	local full = S.default()
	for _, s in C.SITES do
		if not s.land then
			full.sites[s.id] = true
		end
	end
	check("See-Reihe voll: die andere", L.nextSite(full, false) == "kast" and L.autoLine(full) == true)
	for _, s in C.SITES do
		full.sites[s.id] = true
	end
	full.earned = 4e7
	local okAll, _, _, none = L.repower(full, true)
	check("alles frei: Repowering geht, nichts Neues", okAll and none == nil and L.nextSite(full, true) == nil)
end

-- Wasserstoff und Energiefluss
do
	local x1, s1, h1, c1 = E.flow(100, 30, 1, false, 0, 0, 0, 1, 10, false)
	check("Fluss: Netz 30, H₂ 10 aus dem Überschuss, Rest abgeregelt", x1 == 30 and s1 == 0 and h1 == 10 and c1 == 60)
	local x2, _, h2, c2 = E.flow(20, 30, 1, false, 0, 0, 0, 1, 10, true)
	check("Fluss: H₂ zuerst, wenn er mehr bringt", h2 == 10 and x2 == 10 and c2 == 0)
	local x3, _, h3 = E.flow(20, 30, 1, false, 0, 0, 0, 1, 0, true)
	check("ohne Elektrolyseur kein H₂", x3 == 20 and h3 == 0)
	local x4, s4, h4, c4 = E.flow(100, 30, 1, false, 0, 40, 0, 25, 10, false)
	check("Fluss mit Batterie: erst speichern, dann H₂", x4 == 30 and near(s4, 9) and h4 == 10 and near(c4, 50))

	local d = park(10, 0)
	d.gen, d.cable, d.ely = 9, 0, 1 -- 300 MW an 30 MW Netz, 10 MW Elektrolyse
	K.tick(d, K.newRuntime(), env(14, 1, 12, 1), 25) -- H₂ billig: nur Überschuss
	check("Takt: Überschuss wird zu H₂ (10 MW × 1 h × 20 kg)", near(d.h2, 200))
	d.research.done.h2 = true
	d.h2 = 0
	K.tick(d, K.newRuntime(), env(14, 1, 12, 1), 25)
	check("Forschung h2: +25 %", near(d.h2, 250))
	local s0 = park(1, 0)
	s0.h2 = 100.7
	local ok, _, gain = K.sellH2(s0, 3)
	check("H₂ verkaufen: ganze kg × Preis × Bonus", ok and gain == 300 and near(s0.h2, 0.7) and s0.money == 300)
	check("leeres Lager: nichts", not (K.sellH2(s0, 3)))

	-- Pumpspeicher (Norwegen): Abgeregeltes zu 50 %
	local nw = at("norw", 10, 0)
	nw.gen = 9
	local plain = K.tick(nw, K.newRuntime(), env(14, 1, 12), 1)
	nw.spec = 1
	local paid = K.tick(nw, K.newRuntime(), env(14, 1, 12), 1)
	check("Norwegen: abgeregelter Strom bringt etwas", paid > plain * 2)
end

-- Bauleiter an Land: Pacht statt Turbine, wenn die Fläche voll ist
do
	local d = at("kast", 10, 1e9)
	d.mgr.build = 1
	local names = {}
	for _, c in M.candidates(d) do
		names[c.name] = c.cost
	end
	check("Fläche voll: Pacht im Angebot, keine Turbine", names["Land lease"] == math.round(6000 * 0.45) and names.Turbine == nil)
	local sea = park(5, 1e9)
	local seaNames = {}
	for _, c in M.candidates(sea) do
		seaNames[c.name] = true
	end
	check("auf See keine Pacht", seaNames["Land lease"] == nil and seaNames.Turbine)
end

-- Wetter je Standort
do
	local st = W.new(seq({ 0.5 }), { wind = 13.5, storm = 1.5, calm = 0.3 })
	check("Startwind = Standortwind", st.wind == 13.5)
	local storms = 0
	local x = 12345 -- einfacher LCG statt Roblox-Random (gibt es in der CLI nicht)
	local rng = {
		NextNumber = function(_self)
			x = (x * 1103515245 + 12345) % 2147483648
			return x / 2147483648
		end,
	}
	for _ = 1, 2000 do
		if W.pickKind(rng, { wind = 10, storm = 2.2, calm = 1 }) == "storm" then
			storms += 1
		end
	end
	local homeStorms = 0
	for _ = 1, 2000 do
		if W.pickKind(rng) == "storm" then
			homeStorms += 1
		end
	end
	check("Taiwan: deutlich mehr Stürme", storms > homeStorms * 1.5)
	local p, okRange = C.H2_PRICE.mid, true
	for _ = 1, 5000 do
		p = W.stepH2(p, 0.25, rng)
		okRange = okRange and p >= C.H2_PRICE.lo and p <= C.H2_PRICE.hi
	end
	check("H₂-Preis bleibt im Rahmen", okRange)
end

-- Schema v7
do
	check("Schema Version >= 7", S.VERSION >= 7)
	local s = S.sanitize({
		version = 7, site = "texas", sites = { texas = true, atlantis = true, kast = "yes" }, h2 = -5,
		parks = {
			cux = { turbines = table.create(60, { cond = 50, down = false }), avgEps = 0 / 0, cable = 99, spec = 3 },
			kast = { avgEps = 5 }, -- nicht freigeschaltet
			texas = { avgEps = 5 }, -- aktueller Standort
		},
		spec = 1, ely = 2, area = 9,
	})
	check("sanitize: nur bekannte, echte Freischaltungen, Heimat immer", s.sites.texas and s.sites.cux
		and s.sites.atlantis == nil and s.sites.kast == nil)
	check("sanitize: Standort bleibt, wenn frei", s.site == "texas" and s.spec == 1 and s.ely == 2 and s.area == 5)
	check("sanitize: abgelegter Park bereinigt", s.parks.cux ~= nil and #s.parks.cux.turbines == C.MAX_TURBINES
		and s.parks.cux.avgEps == 0 and s.parks.cux.cable == #C.CABLE_COST and s.parks.cux.spec == 1)
	check("sanitize: Park für Gesperrtes und den aktuellen Standort weg", s.parks.kast == nil and s.parks.texas == nil)
	check("sanitize: H₂ nicht negativ", s.h2 == 0)
	check("sanitize: gesperrter Standort → Heimat", S.sanitize({ site = "hokk" }).site == "cux")
	local old = S.sanitize({ version = 6, quests = { day = 1, list = { { kind = "build", base = 30, need = 3, reward = 1 } } } })
	check("v6-Stand: Bau-Aufgabe startet bei 0, Standort Heimat", old.quests.list[1].base == 0 and old.site == "cux"
		and old.stats.built == 0 and next(old.parks) == nil)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
