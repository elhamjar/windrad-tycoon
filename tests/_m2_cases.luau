-- M2-Logiktests: Tagespreis, Ereignisplan mit Vorhersage, Schiffe/Warteschlange, Sturm, Defekt, Wartungsvertrag, Schema v2.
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
-- Zufall mit fester Folge (für gezielte Fälle)
local function seq(values)
	local i = 0
	return {
		NextNumber = function(_self)
			i += 1
			return values[(i - 1) % #values + 1]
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
local E = __mods.TurbineEconomy
local S = __mods.WindSchema
local W = __loaders.WindModel()
__mods.GoalsLogic = __loaders.GoalsLogic()
local K = __loaders.ParkLogic()
local function env(wind, storm, rng, price)
	return { wind = wind, price = price or 1, storm = storm or false, rng = rng }
end

-- Tagespreis und Uhr (Selbsttest des Originals Z. 1124)
check("dayPrice(18) = 1,55", near(W.dayPrice(18), 1.55))
check("dayPrice(2,5) = 0,5", near(W.dayPrice(2.5), 0.5))
check("dayPrice(23,5) interpoliert zu 0 Uhr", near(W.dayPrice(23.5), 0.65))
check("dayPrice(24) = dayPrice(0)", near(W.dayPrice(24), 0.6))
do
	local sum = 0
	for h = 0, 23 do
		sum += W.dayPrice(h)
	end
	check("Tagesmittel 0,95", near(sum / 24, 0.95))
end
check("hourAt: 25 s = 1 Stunde", near(W.hourAt(25), 1) and near(W.hourAt(600), 0) and near(W.hourAt(612.5), 0.5))
check("Takt: Preis-Faktor wirkt auf den Ertrag", K.tick(S.default(), K.newRuntime(), env(12, false, nil, 1.5), 1) == 9)

-- pickKind und Ereignisplan
do
	local counts = { defect = 0, storm = 0, calm = 0, none = 0 }
	local rng = newRng(3)
	for _ = 1, 14000 do
		local k = W.pickKind(rng)
		counts[k] += 1
	end
	check(("pickKind Sturmanteil ~21 %% (%d)"):format(counts.storm), counts.storm > 2700 and counts.storm < 3300)
	check("pickKind kennt nur die vier Arten", counts.defect + counts.storm + counts.calm + counts.none == 14000)
	check("pickKind Grenzen", W.pickKind(seq({ 0 })) == "defect" and W.pickKind(seq({ 0.9999 })) == "none")

	local st = W.new(seq({ 0.35 })) -- 0,35·1,4 = 0,49 → storm
	check("Erstes Ereignis nach EVENT_FIRST_S, im Voraus gewählt", st.untilEvent == C.EVENT_FIRST_S and st.nextKind == "storm")
	local f0 = W.forecast(st)
	check("Keine Vorhersage 120 s vorher", f0 == nil)
	st.untilEvent = 60
	local f1, fin = W.forecast(st)
	check("Vorhersage Sturm 60 s vorher", f1 == "storm" and fin == 60)
	local fired = W.stepEvents(st, 61, seq({ 0.5 }))
	check("Sturm startet: Dauer und Wind im Bereich", fired == "storm" and st.event == "storm"
		and st.eventLeft >= 40 and st.eventLeft <= 70 and st.eventTarget >= 24 and st.eventTarget <= 30)
	check("Nächstes Ereignis 60–180 s später", st.untilEvent >= 60 and st.untilEvent <= 180)
	check("Während eines Ereignisses keine Vorhersage", W.forecast(st) == nil)
	local rng = newRng(9)
	for _ = 1, 40 do
		W.step(st, 0.25, rng)
		W.stepEvents(st, 0.25, rng)
	end
	check(("Ereigniswind steigt Richtung Sturm (%.1f)"):format(st.live), st.live > st.wind + 3)
	st.eventLeft = 0.1
	st.untilEvent = 999
	W.stepEvents(st, 0.25, rng)
	check("Sturm endet", st.event == nil)
	for _ = 1, 400 do
		W.step(st, 0.25, rng)
		W.stepEvents(st, 0.25, rng)
	end
	check("Danach folgt der Wind wieder dem Grundwind", st.live == st.wind)

	-- Defekt startet kein Dauerereignis, zweites Dauerereignis während eines laufenden wird verworfen
	local d2 = W.new(seq({ 0 }))
	d2.untilEvent = 0
	check("Defekt wird gemeldet, ohne Dauer", W.stepEvents(d2, 0.25, seq({ 0.5 })) == "defect" and d2.event == nil)
	d2.event, d2.eventLeft, d2.nextKind, d2.untilEvent = "calm", 30, "storm", 0
	check("Kein Sturm während Flaute", W.stepEvents(d2, 0.25, seq({ 0.5 })) == nil and d2.event == "calm")

	-- Langlauf: alles bleibt endlich und im Bereich
	local long = W.new(newRng(5))
	local r5 = newRng(6)
	local ok, events = true, 0
	for _ = 1, 40000 do
		W.step(long, 0.25, r5)
		if W.stepEvents(long, 0.25, r5) then
			events += 1
		end
		ok = ok and long.live >= 0 and long.live <= 30 and long.live == long.live
	end
	check(("Langlauf 10000 s: Wind im Bereich, %d Ereignisse"):format(events), ok and events > 40 and events < 120)
end

-- Schiffe
do
	local d = S.default()
	d.money = 15000
	check("Schiff 2 kostet 15000", E.shipCost(1) == 15000 and K.buyShip(d) and d.ships == 2 and d.money == 0)
	check("Schiff 3 kostet 33000", E.shipCost(2) == 33000)
	check("Schiff ohne Geld abgelehnt", not K.buyShip(d) and d.ships == 2)
	d.money, d.ships = 1e9, C.MAX_SHIPS
	check("Höchstens MAX_SHIPS", E.shipCost(C.MAX_SHIPS) == nil and not K.buyShip(d) and d.ships == C.MAX_SHIPS)
end

-- Warteschlange: zwei Schiffe arbeiten parallel, das dritte wartet
do
	local d = S.default()
	d.ships, d.money = 2, 1e6
	d.turbines = { { cond = 50, down = false }, { cond = 60, down = false }, { cond = 70, down = false } }
	local rt = K.newRuntime()
	check("Drei Aufträge eingestellt", K.repair(d, rt) and K.repair(d, rt) and K.repair(d, rt))
	check("Kein vierter Auftrag ohne Bedarf", not K.repair(d, rt))
	K.tick(d, rt, env(0), 0.25)
	local active, queued = K.jobSummary(rt)
	check("2 Schiffe im Einsatz, 1 wartet", active == 2 and queued == 1 and not rt.jobs[3].active)
	K.tick(d, rt, env(0), E.repairTime(50, false))
	check("Nach Fertigstellung übernimmt ein Schiff den wartenden Auftrag", rt.jobs[1] == nil and rt.jobs[2] == nil
		and rt.jobs[3] ~= nil and d.turbines[1].cond == 100)
	K.tick(d, rt, env(0), 0.25)
	check("… und arbeitet daran", rt.jobs[3].active)
	-- Wartende Turbine produziert weiter, nur die in Arbeit steht
	local p = S.default()
	p.turbines = { { cond = 100, down = false }, { cond = 100, down = false } }
	local prt = K.newRuntime()
	prt.jobs[2] = { left = 50, active = false }
	p.ships = 0 -- kein Schiff frei: Auftrag bleibt in der Schlange
	check("Wartender Auftrag: Turbine läuft weiter", K.tick(p, prt, env(12), 1) == 12)
end

-- Sturm: Schiffe im Hafen, mehr Verschleiß, Ausfallrisiko
do
	local d = S.default()
	local rt = K.newRuntime()
	rt.jobs[1] = { left = 10, active = true }
	d.turbines[1].cond = 50
	K.tick(d, rt, env(27, true, seq({ 0.99 })), 5)
	check("Sturm: Schiff arbeitet nicht", rt.jobs[1].left == 10)
	K.tick(d, rt, env(10, false), 10)
	check("Nach dem Sturm geht es weiter", rt.jobs[1] == nil and d.turbines[1].cond == 100)

	local s = S.default()
	local srt = K.newRuntime()
	local _, broken = K.tick(s, srt, env(27, true, seq({ 0.99 })), 1)
	check("Sturm: Verschleiß 0,15 %/s auch ohne Leistung", near(s.turbines[1].cond, 100 - C.STORM_WEAR) and #broken == 0)
	local _, broken2 = K.tick(s, srt, env(27, true, seq({ 0 })), 1)
	check("Sturm: Ausfall bei Pech", #broken2 == 1 and broken2[1] == 1 and s.turbines[1].down)
	local q = S.default()
	K.tick(q, K.newRuntime(), env(27, false, seq({ 0 })), 1)
	check("Ohne Sturm kein Sturmschaden", not q.turbines[1].down and q.turbines[1].cond == 100)
end

-- Zufalls-Defekt
do
	local d = S.default()
	d.turbines = { { cond = 100, down = false }, { cond = 10, down = false } }
	local rt = K.newRuntime()
	check("Defekt trifft Turbine 2 (Chance 1,1)", K.defect(d, rt, seq({ 0.6, 0.99 })) == 2 and d.turbines[2].down)
	check("Neue Turbine: Chance 0,2", K.defect(d, rt, seq({ 0.1, 0.5 })) == nil and not d.turbines[1].down)
	check("Neue Turbine: Pech", K.defect(d, rt, seq({ 0.1, 0.1 })) == 1)
	local e = S.default()
	local ert = K.newRuntime()
	ert.jobs[1] = { left = 5, active = true }
	check("In Arbeit: kein Defekt", K.defect(e, ert, seq({ 0, 0 })) == nil and not e.turbines[1].down)
end

-- Wartungsvertrag
do
	local d = S.default()
	d.money = 4999
	check("Vertrag ohne Geld abgelehnt", not K.toggleContract(d) and not d.contract)
	d.money = 5000
	check("Vertrag kostet 5000, ist an", K.toggleContract(d) and d.contract and d.contractOn and d.money == 0)
	check("Zweiter Klick pausiert, kostet nichts", K.toggleContract(d) and not d.contractOn and d.money == 0)
	K.toggleContract(d)
	d.money = 1e6
	d.turbines = { { cond = 39, down = false }, { cond = 41, down = false }, { cond = 80, down = true } }
	local rt = K.newRuntime()
	K.tick(d, rt, env(0), 0.25)
	local fee1 = math.ceil(E.maintCost(39, false, 3) * C.CONTRACT_FEE)
	local fee3 = math.ceil(E.maintCost(80, true, 3) * C.CONTRACT_FEE)
	check("Vertrag bestellt unter 40 % und bei Defekt, +25 %", rt.jobs[1] ~= nil and rt.jobs[2] == nil and rt.jobs[3] ~= nil
		and d.money == 1e6 - fee1 - fee3)
	local m = S.default()
	m.contract, m.contractOn, m.money = true, true, 10
	m.turbines[1] = { cond = 0, down = true }
	local mrt = K.newRuntime()
	K.tick(m, mrt, env(0), 0.25)
	check("Vertrag bestellt nicht ohne Geld (Kapital nie negativ)", mrt.jobs[1] == nil and m.money == 10)
	local p = S.default()
	p.contract, p.contractOn, p.money = true, false, 1e6
	p.turbines[1] = { cond = 0, down = true }
	local prt = K.newRuntime()
	K.tick(p, prt, env(0), 0.25)
	check("Pausierter Vertrag bestellt nichts", prt.jobs[1] == nil)
end

-- Schema v2
do
	check("Schema Version ≥ 2", S.VERSION >= 2)
	local d = S.default()
	check("Standard: 1 Schiff, kein Vertrag", d.ships == 1 and d.contract == false and d.contractOn == false)
	local v1 = S.sanitize({ version = 1, money = 100, turbines = { { cond = 50, down = false } } })
	check("v1-Stand bekommt Standardwerte", v1.ships == 1 and not v1.contract and v1.money == 100)
	local bad = S.sanitize({ ships = 99, contract = "yes", contractOn = true })
	check("sanitize: Schiffe geklemmt, Vertrag nur als bool", bad.ships == C.MAX_SHIPS and not bad.contract and not bad.contractOn)
	check("sanitize: 0 oder 2,5 Schiffe -> 1", S.sanitize({ ships = 0 }).ships == 1 and S.sanitize({ ships = 2.5 }).ships == 1)
	local ok = S.sanitize({ ships = 3, contract = true, contractOn = false })
	check("sanitize: gültige Werte bleiben", ok.ships == 3 and ok.contract and not ok.contractOn)
	check("Neuere Version wird nicht geladen", S.isNewerVersion({ version = S.VERSION + 1 }))
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
