-- M6-Logiktests: weitere Ausbauten, Solar, Batterie, Versicherung (ohne Minus), Stromlieferverträge, Schema v6.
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
-- Zufall aus einer festen Folge (für Defekt/Sturm)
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
__mods.WindSchema = __loaders.WindSchema()
__mods.GoalsLogic = __loaders.GoalsLogic()
__mods.ParkLogic = __loaders.ParkLogic()
__mods.ManagerLogic = __loaders.ManagerLogic()
local P = __mods.PowerCurve
local E = __mods.TurbineEconomy
local T = __mods.Tech
local S = __mods.WindSchema
local G = __mods.GoalsLogic
local K = __mods.ParkLogic
local M = __mods.ManagerLogic
local L = __loaders.TechLogic()
local NOW = 1.8e9

local function park(n, money)
	local d = S.default()
	d.money = money
	for _ = 2, n do
		table.insert(d.turbines, { cond = 100, down = false })
	end
	return d
end
local function env(wind, price, hour, storm, rng)
	return { wind = wind, price = price or 1, storm = storm or false, rng = rng, hour = hour }
end

-- Konfiguration
do
	local ok = true
	for _, x in C.EXTRAS do
		ok = ok and E.isUpgradeKind(x.kind) and E.maxLevel(x.kind) == #x.cost and S.default()[x.kind] == 0
	end
	check("jede Ausbau-Art ist kaufbar und hat ein Feld im Spielstand", ok)
	check("isUpgradeKind lehnt Fremdes ab", not E.isUpgradeKind("money") and not E.isUpgradeKind(5) and not E.isUpgradeKind(nil)
		and E.isUpgradeKind("rotor"))
	check("Solar-/Batteriestufen passen zu den Preisen", #C.PV_MW == #C.EXTRAS[10].cost + 1 and #C.BAT_MWH == #C.EXTRAS[11].cost + 1)
	local mean = 0
	for _, k in C.PPA_KINDS do
		mean += (k.lo + k.hi) / 2 / #C.PPA_KINDS
		check("Vertrag " .. k.id .. ": Mittel ≤ 0,95", (k.lo + k.hi) / 2 <= 0.95 + 1e-9)
	end
	check("Verträge im Mittel unter dem Tagesmittel", mean <= 0.95)
end

-- Kauf und Höchststufe
do
	local d = park(1, 1e6)
	check("Erosionsschutz kaufen", (K.upgrade(d, "lep")) and d.lep == 1 and d.money == 1e6 - 10000)
	d.heli = 1
	local ok, msg = K.upgrade(d, "heli")
	check("Hubschrauber nur einmal", not ok and msg == "Already at max level." and d.heli == 1)
	d.money = 0
	check("ohne Geld kein Kauf", not (K.upgrade(d, "cms")) and d.cms == 0)
end

-- Wirkungen der Ausbauten
do
	local d = S.default()
	d.lep, d.kolk = 3, 3
	check("Verschleiß: Erosion 3 × Kolk 3 = 0,4 · 0,55", near(T.wearMul(d), 0.4 * 0.55))
	local a, b = S.default(), S.default()
	b.lep = 2
	K.tick(a, K.newRuntime(), env(12), 10)
	K.tick(b, K.newRuntime(), env(12), 10)
	check("Erosionsschutz 2: 60 % weniger Verschleiß im Takt", near(100 - b.turbines[1].cond, (100 - a.turbines[1].cond) * 0.6))

	local c = park(2, 0)
	c.cms = 3
	c.turbines[2].cond = 0
	check("Zustandsüberwachung 3: Chance × 0,25", K.defect(c, K.newRuntime(), seq({ 0.6, 0.31 })) == nil
		and K.defect(c, K.newRuntime(), seq({ 0.6, 0.29 })) == 2)

	local p = park(1, 1e6)
	p.port = 2
	p.turbines[1].cond = 50
	local rt = K.newRuntime()
	K.repair(p, rt)
	check("Wartungshafen 2: Dauer × 0,7", near(rt.jobs[1].left, E.repairTime(50, false) * 0.7))

	check("Wake-Steering 5 hebt den Parkeffekt auf", P.wakeLoss(58, 5) == 0 and near(P.wakeLoss(58, 1), 0.16))
	local w0, w5 = park(40, 0), park(40, 0)
	w0.cable, w5.cable = 3, 3
	w5.wake = 5
	check("Wake-Steering im Takt: mehr Ertrag", K.tick(w5, K.newRuntime(), env(12), 1) > K.tick(w0, K.newRuntime(), env(12), 1))

	local o = S.default()
	o.lidar, o.tune = 1, 2
	check("LiDAR + Feintuning 2: × 1,03 · 1,1", near(T.outMul(o), 1.03 * 1.1))
	check("im Takt: 6 cr/s × 1,133", near(K.tick(o, K.newRuntime(), env(12), 1), 6 * 1.03 * 1.1))
	local s = S.default()
	s.soft = 3
	check("Handelssoftware 3: Erlös × 1,12", near(K.tick(s, K.newRuntime(), env(12), 1), 6 * 1.12))
end

-- Hubschrauber: im Sturm halbes Tempo, ohne bleibt alles stehen
do
	local function stormJob(heli)
		local d = park(1, 1e6)
		d.heli = heli
		d.turbines[1].cond = 50
		local rt = K.newRuntime()
		K.repair(d, rt)
		K.tick(d, rt, env(0), 0) -- Schiff zuteilen
		local before = rt.jobs[1].left
		K.tick(d, rt, env(26, 1, nil, true, seq({ 0.99 })), 2)
		return before - rt.jobs[1].left, d
	end
	local none, d0 = stormJob(0)
	local half, d1 = stormJob(1)
	check("ohne Hubschrauber: im Sturm keine Arbeit", none == 0 and K.shipsHeld(d0, true))
	check("mit Hubschrauber: halbes Tempo", near(half, 1) and not K.shipsHeld(d1, true))
	local ctx = { wind = 26, price = 0.5, storm = true, calm = false, stormSoon = false }
	check("Werkstattleiter: Sturm ohne Heli nie, mit Heli nur Nötiges", M.repairMoment(ctx) == nil
		and M.repairMoment(ctx, true) == "broken")
end

-- Solar
do
	check("Sonne: Mittag 1, Mitternacht 0, Sturm 0,3", near(P.sun(12, false), 1) and P.sun(0, false) == 0
		and near(P.sun(12, true), 0.3))
	local d = S.default()
	d.pv = 1
	d.turbines[1].down = true
	check("Solar Stufe 1 mittags ohne Wind: 5 MW = 10 cr/s", near(K.tick(d, K.newRuntime(), env(0, 1, 12), 1), 10))
	check("Solar nachts: nichts", K.tick(d, K.newRuntime(), env(0, 1, 2), 1) == 0)
	check("ohne Stunde (alte Aufrufer): keine Sonne", K.tick(d, K.newRuntime(), env(0, 1, nil), 1) == 0)
end

-- Batterie (Energiefluss)
do
	local H = C.HOUR_S
	-- billig: lädt aus der Erzeugung, Rest ins Netz
	local ex, soc = E.flow(10, 100, 0.5, false, 0, 40, 0, H)
	check("billig: lädt mit Rate 10 MW (×0,9), nichts verkauft", near(ex, 0) and near(soc, 9))
	-- teuer: entlädt in die freie Netzkapazität
	ex, soc = E.flow(10, 15, 1.5, false, 20, 40, 0, H)
	check("teuer: entlädt bis zur Netzgrenze", near(ex, 15) and near(soc, 15))
	-- Überschuss über der Netzgrenze wird gespeichert, nie über die Kapazität
	ex, soc = E.flow(100, 30, 1, false, 39, 40, 0, H)
	check("Überschuss: Netz voll, Batterie bis Kapazität", near(ex, 30) and near(soc, 40))
	-- Handelssoftware verschiebt die Schwellen
	_, soc = E.flow(10, 100, 0.9, false, 0, 40, 3, H)
	check("Handelssoftware 3: lädt schon bei 0,9", soc > 0)
	-- Festpreis: kein Laden nach Preis, Entladen bei freiem Netz
	ex, soc = E.flow(10, 100, 0.5, true, 20, 40, 0, H)
	check("Festpreis: lädt nicht nach Preis, verkauft Gespeichertes", near(ex, 20) and near(soc, 10))
	check("ohne Batterie: wie vorher", E.flow(50, 30, 0.5, false, 0, 0, 0, 1) == 30)
	check("dt 0: keine Division durch null", E.flow(5, 30, 0.5, false, 3, 40, 0, 0) == 5)
	-- Langlauf: Ladestand bleibt in den Grenzen, Geld steigt
	local d = park(10, 0)
	d.bat, d.pv = 2, 2
	d.research.done.storage = true
	check("Speicherforschung: 60 × 1,5 = 90 MWh", T.batteryMwh(d) == 90)
	local rt = K.newRuntime()
	local okRange = true
	for i = 1, 4000 do
		local h = (i * 0.25 / H) % 24
		K.tick(d, rt, env(8 + (i % 7), 0.5 + (i % 11) / 10, h), 0.25)
		okRange = okRange and d.soc >= 0 and d.soc <= 90 + 1e-6 and d.money >= 0
	end
	check("Langlauf: Ladestand 0..90, Geld nie negativ", okRange)
end

-- Versicherung
do
	local d = park(10, 1000)
	d.insOn = true
	local premium = K.insPremium(d)
	check("Prämie = 10 × 3 MW × 2 × 0,03", near(premium, 1.8))
	local _, _, lapsed = K.tick(d, K.newRuntime(), env(0), 1)
	check("Prämie wird abgezogen", near(d.money, 1000 - 1.8) and d.insOn and not lapsed)
	d.money = 1
	local _, _, lapsed2 = K.tick(d, K.newRuntime(), env(0), 1)
	check("zu wenig Geld: Schutz endet, kein Minus", lapsed2 and not d.insOn and d.money == 1)

	-- Wartezeit: Einschalten → erst nach INS_WAIT_S versichert; Prämie läuft schon
	local w = park(2, 1e6)
	K.toggleInsurance(w)
	check("Einschalten startet Wartezeit", w.insOn and w.insWait == C.INS_WAIT_S)
	w.turbines[1].cond = 40
	K.defect(w, K.newRuntime(), seq({ 0, 0 }))
	check("Ausfall in der Wartezeit: nicht versichert", w.turbines[1].down and w.turbines[1].ins == nil)
	K.tick(w, K.newRuntime(), env(0), C.INS_WAIT_S - 1)
	check("Wartezeit läuft mit der Prämie ab", near(w.insWait, 1))
	K.tick(w, K.newRuntime(), env(0), 2)
	check("Wartezeit nicht unter 0", w.insWait == 0)
	K.toggleInsurance(w)
	K.toggleInsurance(w)
	check("Aus und wieder an: Wartezeit neu", w.insWait == C.INS_WAIT_S)
	check("sanitize: Wartezeit geklemmt, alter Stand mit Schutz wartet neu",
		S.sanitize({ insOn = true, insWait = 999 }).insWait == C.INS_WAIT_S
		and S.sanitize({ insOn = true }).insWait == C.INS_WAIT_S
		and S.sanitize({ insOn = false, insWait = 30 }).insWait == 0)

	local v = park(2, 1e6)
	v.insOn = true
	v.turbines[1].cond = 40
	K.defect(v, K.newRuntime(), seq({ 0, 0 }))
	check("Ausfall mit Schutz ist versichert", v.turbines[1].down and v.turbines[1].ins == true)
	local mw = T.maintMw(v, v.gen)
	local full = E.maintCost(40, true, mw)
	local idx, price = K.repairQuote(v, K.newRuntime())
	check("versicherter Ausfall kostet 25 %", idx == 1 and price == math.ceil(full * C.INS_PAY))
	v.insOn = false
	v.turbines[2].cond = 0
	K.tick(v, K.newRuntime(), env(0), 0)
	check("Ausfall ohne Schutz: nicht versichert", v.turbines[2].down and v.turbines[2].ins == nil)
	local rt = K.newRuntime()
	K.repair(v, rt)
	K.tick(v, rt, env(0), 0)
	K.tick(v, rt, env(0), rt.jobs[1].left + 0.01)
	check("nach der Reparatur ist die Markierung weg", not v.turbines[1].down and v.turbines[1].ins == nil)
	check("Schalter an/aus", (K.toggleInsurance(v)) and v.insOn and (K.toggleInsurance(v)) and not v.insOn)
end

-- Stromlieferverträge
do
	local offers = K.ppaOffers(NOW)
	local inRange = #offers == #C.PPA_KINDS
	for i, o in offers do
		local k = C.PPA_KINDS[i]
		inRange = inRange and o.f >= k.lo - 1e-9 and o.f <= k.hi + 1e-9 and o.secs == k.days * 24 * C.HOUR_S
	end
	check("drei Angebote im Preisrahmen", inRange)
	local same = K.ppaOffers(NOW + 1)
	check("im selben Fenster gleich", same[1].f == offers[1].f and same[3].f == offers[3].f)
	local differ = false
	for w = 1, 5 do
		differ = differ or K.ppaOffers(NOW + w * C.PPA_WINDOW_S)[1].f ~= offers[1].f
	end
	check("in späteren Fenstern andere Preise", differ)

	local d = park(10, 1e6)
	local fee = K.ppaFee(d, offers[1])
	check("Gebühr mindestens PPA_FEE_MIN", fee >= C.PPA_FEE_MIN)
	check("Vertrag abschließen", (K.signPpa(d, 1, NOW)) and d.money == 1e6 - fee and d.ppa ~= nil and d.ppa.f == offers[1].f
		and d.ppa.untilAt == NOW + offers[1].secs)
	local ok, msg = K.signPpa(d, 2, NOW)
	check("zweiter Vertrag abgelehnt", not ok and msg == "You already have a power contract.")
	check("unbekanntes Angebot", select(2, K.signPpa(park(1, 1e9), 4, NOW)) == "Unknown offer.")
	local stale = park(1, 1e9)
	check("angezeigter Preis veraltet: nichts unterschrieben", not (K.signPpa(stale, 1, NOW, offers[1].f + 0.05))
		and stale.ppa == nil and stale.money == 1e9)
	check("angezeigter Preis passt: unterschrieben", (K.signPpa(stale, 1, NOW, offers[1].f)) and stale.ppa ~= nil)
	check("zu wenig Geld", select(2, K.signPpa(park(1, 0), 1, NOW)) == "Not enough money.")
	-- Festpreis statt Tagespreis
	local plain = park(1, 0)
	plain.ppa = { kind = "dc", f = 0.9, untilAt = NOW + 600 }
	check("mit Vertrag zählt der Festpreis", near(K.tick(plain, K.newRuntime(), env(12, 1.5), 1), 6 * 0.9))
	check("vor Ablauf läuft er weiter", K.ppaEnd(plain, NOW + 599) == nil and plain.ppa ~= nil)
	check("nach Ablauf endet er", K.ppaEnd(plain, NOW + 600) == "Data center" and plain.ppa == nil)
end

-- Repowering setzt die Ausbauten zurück, Versicherung und Vertrag bleiben
do
	local d = park(5, 0)
	d.earned = 1e8
	for _, x in C.EXTRAS do
		d[x.kind] = 1
	end
	d.soc, d.insOn = 15, true
	d.ppa = { kind = "rail", f = 1, untilAt = NOW + 100 }
	check("Repowering ok", (L.repower(d)))
	local zero = true
	for _, x in C.EXTRAS do
		zero = zero and d[x.kind] == 0
	end
	check("alle Ausbauten auf 0, Batterie leer", zero and d.soc == 0)
	check("Versicherung und Vertrag bleiben", d.insOn and d.ppa ~= nil)
end

-- Schema v6
do
	check("Schema Version 6", S.VERSION >= 6)
	local old = S.sanitize({ version = 5, money = 5, prestige = 2 })
	check("v5-Stand: Standardwerte für M6", old.lep == 0 and old.bat == 0 and old.soc == 0 and not old.insOn
		and old.ppa == nil and old.prestige == 2)
	local s = S.sanitize({
		lep = 9, heli = 0.5, tune = 3, bat = -2, soc = 0 / 0, insOn = "yes",
		ppa = { kind = "rail", f = 9, untilAt = 123 },
		turbines = { { cond = 50, down = false, ins = true }, { cond = 0, down = true, ins = true } },
	})
	check("sanitize: Stufen geklemmt, Kommastufe → 0", s.lep == 3 and s.heli == 0 and s.tune == 3 and s.bat == 0)
	check("sanitize: soc endlich, insOn nur true", s.soc == 0 and s.insOn == false)
	check("sanitize: Vertragspreis auf den Rahmen geklemmt", s.ppa ~= nil and s.ppa.f == 1.02 and s.ppa.untilAt == 123)
	check("sanitize: unbekannter Vertrag verworfen", S.sanitize({ ppa = { kind = "casino", f = 1, untilAt = 1 } }).ppa == nil)
	check("sanitize: ins nur bei ausgefallenen", s.turbines[1].ins == nil and s.turbines[2].ins == true)
end

-- Bauleiter rechnet mit Wake-Steering, Werkstatt mit Versicherungspreis
do
	local d = park(2, 1e6)
	d.insOn = true
	d.mgr.repair = 1
	d.turbines[1].cond = 0
	K.tick(d, K.newRuntime(), env(0), 0)
	local m = d.money
	local cost = math.ceil(E.maintCost(0, true, T.maintMw(d, d.gen)) * C.INS_PAY)
	local rt = K.newRuntime()
	M.run(d, rt, { wind = 10, price = 1, storm = false, calm = false, stormSoon = false })
	check("Werkstattleiter zahlt den versicherten Preis", rt.jobs[1] ~= nil and near(d.money, m - cost))
	check("typische Einnahmen unverändert durch Ausbauten", G.typicalEps(S.default()) > 0)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
