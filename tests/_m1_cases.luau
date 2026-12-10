-- M1-Logiktests: Aufstellraster, Kauf, Reparatur, Upgrades, Takt, Erste-Minute-Führung.
local fails = 0
local function check(name, cond)
	if cond then
		print("PASS", name)
	else
		fails += 1
		print("FAIL", name)
	end
end
local function near(a, b)
	return math.abs(a - b) < 1e-9
end

__mods.WindConfig = __loaders.WindConfig()
__mods.Codes = if __loaders.Codes then __loaders.Codes() else nil
Shared.Config = { WindConfig = __mods.WindConfig }
local C = __mods.WindConfig
__mods.PowerCurve = __loaders.PowerCurve()
__mods.TurbineEconomy = __loaders.TurbineEconomy()
__mods.Tech = __loaders.Tech()
__mods.WindSchema = __loaders.WindSchema()
local P = __mods.PowerCurve
local E = __mods.TurbineEconomy
local S = __mods.WindSchema
local L = __loaders.PlotLayout()
__mods.GoalsLogic = __loaders.GoalsLogic()
local K = __loaders.ParkLogic()
local function env(wind)
	return { wind = wind, price = 1, storm = false }
end

-- PlotLayout
do
	check("Raster deckt MAX_TURBINES ab", C.GRID_COLS * C.GRID_ROWS == C.MAX_TURBINES)
	local seen, distinct, inside, offshore = {}, true, true, true
	for k = 1, C.MAX_TURBINES do
		local x, z = L.slot(k)
		local key = x .. "," .. z
		distinct = distinct and not seen[key]
		seen[key] = true
		inside = inside and math.abs(x) + C.GRID_SPACING_X / 2 <= C.PLOT_PITCH / 2
		offshore = offshore and z > 0
	end
	check("Raster: alle Plätze verschieden", distinct)
	check("Raster: Rotoren bleiben im eigenen Plot", inside)
	check("Raster: alle Turbinen im Meer", offshore)
	local x1, z1 = L.slot(1)
	local x9, z9 = L.slot(C.GRID_COLS + 1)
	check("Raster: Reihe 2 liegt hinter Reihe 1", x9 == x1 and z9 == z1 + C.GRID_SPACING_Z)
	check("Plots symmetrisch um x = 0", near(L.plotX(1), -L.plotX(C.PLOT_COUNT)) and L.plotX(2) - L.plotX(1) == C.PLOT_PITCH)
end

-- PowerCurve.turbinePf
check("turbinePf Grundstufe = powerFactor", near(P.turbinePf(10, 0, 0), P.powerFactor(10)))
check("turbinePf Rotor 2 (Nennwind 10) bei 10 m/s = 1", P.turbinePf(10, 2, 0) == 1)
check("turbinePf Turm 1 = powerFactor(10,4)", near(P.turbinePf(10, 0, 1), P.powerFactor(10.4)))
check("turbinePf Rotor geklemmt", P.turbinePf(10, 99, 0) == 1)

-- Kauf
do
	local d = S.default()
	check("buyQuote ×1 bei 1 Turbine = 400", select(2, K.buyQuote(d, 1)) == 400)
	local ok = K.buy(d, 1)
	check("Kauf ×1: 500 − 400 = 100, 2 Turbinen", ok and d.money == 100 and #d.turbines == 2)
	check("Kauf schaltet Hinweis 1 weiter", d.tutorial == 1)
	local ok2, msg = K.buy(d, 1)
	check("Kauf ohne Geld abgelehnt", not ok2 and msg == "Not enough money." and d.money == 100 and #d.turbines == 2)
	d.money = 1e9
	check("Kauf ×10", K.buy(d, 10) and #d.turbines == 12 and d.money == 1e9 - E.costForCount(2, 10))
	for _ = 1, 3 do
		K.buy(d, 10)
	end
	check("×10 kurz vor Obergrenze kauft nur den Rest", #d.turbines == 42 and select(1, K.buyQuote(d, 10)) == 6)
	K.buy(d, 10)
	local okFull, msgFull = K.buy(d, 1)
	check("Obergrenze MAX_TURBINES", #d.turbines == C.MAX_TURBINES and not okFull and msgFull == "Your park is full.")
end

-- Reparatur
do
	local d = S.default()
	local rt = K.newRuntime()
	check("Nichts zu reparieren", not K.repair(d, rt) and next(rt.jobs) == nil)
	d.turbines = { { cond = 80, down = false }, { cond = 50, down = false }, { cond = 90, down = true }, { cond = 10, down = true } }
	d.money = 10000
	local index, price = K.repairQuote(d, rt)
	check("Reparatur: günstigste ausgefallene zuerst", index == 3 and price == E.maintCost(90, true, 3))
	check("Reparatur startet und kostet", K.repair(d, rt) and rt.jobs[3] ~= nil and d.money == 10000 - price
		and near(rt.jobs[3].left, E.repairTime(90, true)))
	local queued = K.repair(d, rt)
	check("Zweiter Auftrag wartet in der Schlange (1 Schiff)", queued and rt.jobs[4] ~= nil and d.money == 10000 - price - E.maintCost(10, true, 3))
	check("forSave-Liste kennt alle bezahlten Aufträge", K.repairing(rt)[3] == true and K.repairing(rt)[4] == true)
	local money = d.money
	K.tick(d, rt, env(0), rt.jobs[3].left + 0.01)
	check("Reparatur fertig: 100 %, läuft wieder", d.turbines[3].cond == 100 and not d.turbines[3].down and rt.jobs[3] == nil)
	check("Schiff war belegt: Auftrag 4 wartet noch", rt.jobs[4] ~= nil and not rt.jobs[4].active and d.turbines[4].down)
	check("Windstille: kein Ertrag", d.money == money)
	check("Reparatur schaltet Hinweis 2 nur nach Hinweis 1", d.tutorial == 0)

	rt = K.newRuntime()
	d.turbines = { { cond = 80, down = false }, { cond = 50, down = false } }
	check("Ohne Ausfall: schlechtester Zustand zuerst", (K.repairQuote(d, rt)) == 2)

	-- Notreparatur: alles steht, kaum Geld
	d.turbines = { { cond = 0, down = true }, { cond = 40, down = true } }
	d.money = 100
	local i2, p2 = K.repairQuote(d, rt)
	check("Notreparatur: Preis = vorhandenes Geld", i2 == 2 and p2 == 100)
	check("Notreparatur läuft, Kapital 0, nie negativ", K.repair(d, rt) and d.money == 0)
	-- Eine Turbine läuft noch: keine Notreparatur
	rt = K.newRuntime()
	d.turbines = { { cond = 0, down = true }, { cond = 40, down = false } }
	d.money = 10
	check("Mit laufender Turbine keine Notreparatur", not K.repair(d, rt) and d.money == 10)
end

-- Upgrades
do
	local d = S.default()
	d.money = 1500
	check("Upgrade Rotor 1500", K.upgrade(d, "rotor") and d.rotor == 1 and d.money == 0)
	check("Upgrade ohne Geld abgelehnt", not K.upgrade(d, "gen") and d.gen == 0)
	d.money = 1e12
	d.tower = #C.TOWER_COST
	local ok, msg = K.upgrade(d, "tower")
	check("Höchststufe abgelehnt", not ok and msg == "Already at max level." and d.tower == #C.TOWER_COST)
	d.tutorial = 2
	K.upgrade(d, "gen")
	check("Upgrade schließt die Führung ab", d.tutorial == C.TUTORIAL_STEPS and d.gen == 1)
end

-- Takt: Ertrag, Verschleiß, Ausfall
do
	local d = S.default()
	local rt = K.newRuntime()
	local perSecond = K.tick(d, rt, env(12), 1)
	check("Takt: 1 Turbine 3 MW Volllast = 6/s", perSecond == 6 and d.money == 506 and d.earned == 6)
	check("Takt: Verschleiß 0,04 %/s", near(d.turbines[1].cond, 99.96))
	d.turbines[1].cond = 0.02
	K.tick(d, rt, env(12), 1)
	check("Takt: Ausfall bei 0 %", d.turbines[1].cond == 0 and d.turbines[1].down)
	local m = d.money
	check("Takt: ausgefallen = kein Ertrag", K.tick(d, rt, env(12), 1) == 0 and d.money == m)
	-- In Reparatur: kein Ertrag, kein Verschleiß
	d.turbines = { { cond = 50, down = false } }
	rt.jobs[1] = { left = 100, active = true }
	check("Takt: Turbine in Reparatur steht", K.tick(d, rt, env(12), 1) == 0 and d.turbines[1].cond == 50)
	-- Netzgrenze und Kabel-Upgrade
	local function fullPark(cable)
		local p = S.default()
		for _ = 2, C.MAX_TURBINES do
			table.insert(p.turbines, { cond = 100, down = false })
		end
		p.cable = cable
		return p
	end
	check("Takt: 48 Turbinen bei Volllast gedeckelt auf 30 MW", K.tick(fullPark(0), K.newRuntime(), env(12), 1) == 60)
	check("Takt: Kabel 1 hebt die Grenze auf 80 MW", K.tick(fullPark(1), K.newRuntime(), env(12), 1) == 160)
	check("Takt: Kabel 2 (200 MW) begrenzt nicht mehr: 48·3·0,84·2", near(K.tick(fullPark(2), K.newRuntime(), env(12), 1), 48 * 3 * 0.84 * 2))
	local grid = S.default()
	grid.money = 8000
	check("Upgrade Kabel 8000", K.upgrade(grid, "cable") and grid.cable == 1 and grid.money == 0)
	check("Takt: Sturm über Cut-out = 0", K.tick(S.default(), K.newRuntime(), env(26), 1) == 0)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
