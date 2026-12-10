-- M0-Logiktests. Referenzwerte aus den JS-Formeln des Web-Originals nachgerechnet
-- (Selbsttests dort ab Z. 1120).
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
local P = __mods.PowerCurve
local E = __loaders.TurbineEconomy()
local W = __loaders.WindModel()
local S = __loaders.WindSchema()

-- PowerCurve
check("powerFactor 2.9 -> 0", P.powerFactor(2.9) == 0)
check("powerFactor 3 (Cut-in) -> 0", P.powerFactor(3) == 0)
check("powerFactor 7.5 = (7.5³−27)/(12³−27)", near(P.powerFactor(7.5), 394.875 / 1701))
check("powerFactor 12 -> 1", P.powerFactor(12) == 1)
check("powerFactor 24.9 -> 1", P.powerFactor(24.9) == 1)
check("powerFactor 25 (Cut-out) -> 0", P.powerFactor(25) == 0)
check("powerFactor 26 -> 0", P.powerFactor(26) == 0)
check("powerFactor steigt mit v", P.powerFactor(7) > 0.1 and P.powerFactor(7) < P.powerFactor(9))
check("powerFactor kleiner Nennwind hilft", P.powerFactor(9, 10) > P.powerFactor(9))
check("powerFactor eigene Grenzen", P.powerFactor(27, 12, 3, 30.01) == 1)
check("hubWind ohne Turm", P.hubWind(10, 0) == 10)
check("hubWind Turm 5 = ×1,2", near(P.hubWind(10, 5), 12))
check("hubWind Turm schaltet früher ab", P.powerFactor(P.hubWind(22, 5)) == 0 and P.powerFactor(22) == 1)
check("efficiency neu = 1", P.efficiency(100, false) == 1)
check("efficiency 0 % = 0,6", near(P.efficiency(0, false), 0.6))
check("efficiency 50 % = 0,8", near(P.efficiency(50, false), 0.8))
check("efficiency defekt = 0", P.efficiency(50, true) == 0)
-- Selbsttest Original Z. 1126
check("wakeLoss(8) = 0", P.wakeLoss(8) == 0)
check("wakeLoss(58) = 0,2", near(P.wakeLoss(58), 0.2))
check("wakeLoss(500) = 0,25", P.wakeLoss(500) == 0.25)
check("wakeLoss(48) = 0,16", near(P.wakeLoss(48), 0.16))

-- TurbineEconomy
check("turbineCost(1) = 400", E.turbineCost(1) == 400)
check("turbineCost(2) = 480", E.turbineCost(2) == 480)
check("turbineCost(5) = 829", E.turbineCost(5) == 829)
check("costForCount(1, 1) = 400", E.costForCount(1, 1) == 400)
check("costForCount(1, 10) = 10382", E.costForCount(1, 10) == 10382)
check("costForCount(3, 2) = 576 + 691", E.costForCount(3, 2) == 1267)
check("maintCost(100, ok, 3) = 0", E.maintCost(100, false, 3) == 0)
check("maintCost(90, defekt, 3) = 540", E.maintCost(90, true, 3) == 540)
check("maintCost rundet auf", E.maintCost(99.9, false, 3) == 1)
check("repairTime neu = 6 s", near(E.repairTime(100, false), 6))
check("repairTime 90 % defekt = 22,2 s", near(E.repairTime(90, true), 22.2))
check("upgradeCost rotor 0 = 1500", E.upgradeCost("rotor", 0) == 1500)
check("upgradeCost rotor max = nil", E.upgradeCost("rotor", 7) == nil)
check("upgradeCost gen 8 = 1,5e8", E.upgradeCost("gen", 8) == 1.5e8)
check("upgradeCost gen max = nil", E.upgradeCost("gen", 9) == nil)
check("upgradeCost tower 4 = 400000", E.upgradeCost("tower", 4) == 400000)
check("upgradeCost tower max = nil", E.upgradeCost("tower", 5) == nil)
check("upgradeCost cable 0 = 8000, 6 = 2,5e7, max = nil", E.upgradeCost("cable", 0) == 8000
	and E.upgradeCost("cable", 6) == 2.5e7 and E.upgradeCost("cable", 7) == nil)
check("gridMw Stufen 0 = 30, 1 = 80, 7 = 12000", E.gridMw(0) == 30 and E.gridMw(1) == 80 and E.gridMw(7) == 12000)
check("gridMw geklemmt", E.gridMw(-1) == 30 and E.gridMw(99) == 12000)
check("Kabelstufen passen zu den Kosten", #C.CABLE_MW == #C.CABLE_COST + 1)
check("Stufenzahlen passen zu den Tabellen", #C.ROTOR_RATED == #C.ROTOR_COST + 1 and #C.GEN_MW == #C.GEN_COST + 1)
check("upgradeCost Kommastufe = nil", E.upgradeCost("rotor", 1.5) == nil)
check("upgradeCost negative Stufe = nil", E.upgradeCost("gen", -1) == nil)
check("ratedMw 0 = 3, 9 = 30", E.ratedMw(0) == 3 and E.ratedMw(9) == 30)
check("ratedMw geklemmt", E.ratedMw(10) == 30 and E.ratedMw(-1) == 3 and E.ratedMw(1.5) == 5)

-- Verschleiß
check("wear Volllast 10 s = 99,6", near(E.wear(100, 1, 10), 99.6))
check("wear halbe Last 10 s = 99,8", near(E.wear(100, 0.5, 10), 99.8))
check("wear ohne Wind = keiner", E.wear(70, 0, 100) == 70)
check("wear nie < 0", E.wear(0.01, 1, 10) == 0)

-- Ertrag des Parks (Wake + Netzgrenze 30 MW)
local function fleet(n, cond, down)
	local list = {}
	for i = 1, n do
		list[i] = { cond = cond, down = down }
	end
	return list
end
check("parkIncome 1 Turbine 3 MW voll = 6/s", E.parkIncome(fleet(1, 100, false), 3, 1, 30) == 6)
check("parkIncome defekt = 0", E.parkIncome(fleet(3, 100, true), 3, 1, 30) == 0)
check("parkIncome 10 × 3 MW halbe Last mit Wake = 29,76/s", near(E.parkIncome(fleet(10, 100, false), 3, 0.5, 30), 29.76))
check("parkIncome 48 × 3 MW gedeckelt auf 30 MW = 60/s", E.parkIncome(fleet(48, 100, false), 3, 1, 30) == 60)
-- Ende zu Ende: 10 m/s, Turm 1, Zustand 50 %, 3 MW
local pf = P.powerFactor(P.hubWind(10, 1))
check("Kette Wind -> Ertrag = 4,8·(10,4³−27)/1701", near(E.parkIncome(fleet(1, 50, false), E.ratedMw(0), pf, 30), 4.8 * 1097.864 / 1701))

-- Notreparatur (Kapital nie < 0)
do
	local all = { { cond = 0, down = true }, { cond = 60, down = true } }
	local i, price = E.emergencyRepair(all, 3, 200, false)
	check("Notreparatur: günstigste Turbine, Preis = Geld", i == 2 and price == 200)
	i, price = E.emergencyRepair(all, 3, 5000, false)
	check("Notreparatur: genug Geld = voller Preis", i == 2 and price == E.maintCost(60, true, 3))
	i, price = E.emergencyRepair(all, 3, 0, false)
	check("Notreparatur: ohne Geld kostenlos", i == 2 and price == 0)
	check("keine Notreparatur, wenn eine läuft", E.emergencyRepair({ { cond = 0, down = true }, { cond = 10, down = false } }, 3, 0, false) == nil)
	check("keine Notreparatur während Reparatur", E.emergencyRepair(all, 3, 0, true) == nil)
end

-- WindModel
do
	local state = W.new(newRng(1))
	local rng = newRng(42)
	local inRange = true
	local lo, hi = math.huge, -math.huge
	for _ = 1, 20000 do
		W.step(state, 0.5, rng)
		inRange = inRange and state.wind >= 0 and state.wind <= 30 and state.wind == state.wind
		lo, hi = math.min(lo, state.wind), math.max(hi, state.wind)
	end
	check(("WindModel bleibt in 0..30 (%.1f..%.1f)"):format(lo, hi), inRange)
	check("WindModel bewegt sich", hi - lo > 5)
	-- Großer Zeitschritt (z. B. Server-Hänger) darf nicht explodieren
	local big = W.new(newRng(2))
	for _ = 1, 50 do
		W.step(big, 120, rng)
	end
	check("WindModel großer dt bleibt in 0..30", big.wind >= 0 and big.wind <= 30)

	local ra, rb = newRng(7), newRng(7)
	local a, b = W.new(ra), W.new(rb)
	local same = true
	for _ = 1, 1000 do
		W.step(a, 0.2, ra)
		W.step(b, 0.2, rb)
		same = same and a.wind == b.wind and a.target == b.target
	end
	check("WindModel gleicher Seed = gleicher Verlauf", same)
	local rc = newRng(8)
	local c = W.new(rc)
	for _ = 1, 1000 do
		W.step(c, 0.2, rc)
	end
	check("WindModel anderer Seed = anderer Verlauf", c.wind ~= a.wind)
end

-- WindSchema
do
	local d = S.default()
	check("default: Version, Startgeld, 1 Turbine", d.version == S.VERSION and d.money == 500 and #d.turbines == 1)
	check("sanitize(nil) = default", S.sanitize(nil).money == 500 and #S.sanitize(nil).turbines == 1)
	check("sanitize(Zahl) = default", S.sanitize(5).money == 500)

	local bad = S.sanitize({
		money = 0 / 0,
		earned = math.huge,
		rotor = -3,
		gen = 99,
		tower = 2.7,
		lastSeen = -1,
		tutorial = "x",
		turbines = { { cond = 0 / 0, down = "ja" }, "kaputt", { cond = -5, down = true }, { cond = 1e9 } },
	})
	check("sanitize: NaN-Geld -> Startgeld", bad.money == 500)
	check("sanitize: ∞ earned -> 0", bad.earned == 0)
	check("sanitize: Stufen geklemmt, Kommastufe verworfen", bad.rotor == 0 and bad.gen == #C.GEN_COST and bad.tower == 0)
	check("sanitize: lastSeen/tutorial", bad.lastSeen == 0 and bad.tutorial == 0)
	check("sanitize: falsche Turbinen verworfen", #bad.turbines == 3)
	check("sanitize: cond NaN -> 100, down nur bei true", bad.turbines[1].cond == 100 and bad.turbines[1].down == false)
	check("sanitize: cond -5 -> 0, 1e9 -> 100", bad.turbines[2].cond == 0 and bad.turbines[2].down and bad.turbines[3].cond == 100)

	check("sanitize: Kapital nie < 0", S.sanitize({ money = -1000 }).money == 0)
	check("sanitize: -∞ Geld -> Startgeld", S.sanitize({ money = -math.huge }).money == 500)
	check("sanitize: Geld gedeckelt", S.sanitize({ money = 1e300 }).money == 1e15)
	check("sanitize: Geld als String -> Startgeld", S.sanitize({ money = "999999" }).money == 500)
	check("sanitize: Kommazahl-Geld bleibt", S.sanitize({ money = 12.5 }).money == 12.5)

	local many = {}
	for i = 1, 500 do
		many[i] = { cond = 50, down = false }
	end
	check("sanitize: Turbinen ≤ MAX_TURBINES", #S.sanitize({ turbines = many }).turbines == C.MAX_TURBINES)
	check("sanitize: leere Turbinenliste -> 1 neue", #S.sanitize({ turbines = {} }).turbines == 1)
	check("sanitize: Turbinen kein Array -> 1 neue", #S.sanitize({ turbines = 7 }).turbines == 1)
	local good = S.sanitize({ money = 1234, earned = 99, rotor = 3, gen = 2, tower = 1, lastSeen = 1700000000, tutorial = 2,
		turbines = { { cond = 77.5, down = false } }, foo = "weg" })
	check("sanitize: gültiger Stand bleibt erhalten", good.money == 1234 and good.earned == 99 and good.rotor == 3
		and good.gen == 2 and good.tower == 1 and good.lastSeen == 1700000000 and good.tutorial == 2
		and good.turbines[1].cond == 77.5 and (good :: any).foo == nil)
	check("sanitize: −0 Geld -> +0", 1 / S.sanitize({ money = -0 }).money == math.huge)
	check("sanitize: cable default 0, gültig bleibt, zu hoch geklemmt, Komma verworfen", S.default().cable == 0
		and S.sanitize({ cable = 3 }).cable == 3 and S.sanitize({ cable = 99 }).cable == #C.CABLE_COST
		and S.sanitize({ cable = 1.5 }).cable == 0 and S.sanitize({ cable = "2" }).cable == 0)

	-- Version und Session-Lock (DataService-Muster)
	local future = { version = 99, money = 1e9 }
	check("isNewerVersion(99) = true: nicht laden, nicht überschreiben", S.isNewerVersion(future))
	check("isNewerVersion: aktueller/alter Stand = false", not S.isNewerVersion(S.default()) and not S.isNewerVersion({ version = 0 })
		and not S.isNewerVersion(nil) and not S.isNewerVersion({ version = "99" }))
	check("isNewerVersion verändert den Stand nicht", future.version == 99 and future.money == 1e9)
	local locked = S.sanitize({ lock = { jobId = "a", time = 1000 } })
	check("sanitize: gültiger Lock bleibt", locked.lock ~= nil and locked.lock.jobId == "a" and locked.lock.time == 1000)
	check("sanitize: kaputter Lock verworfen", S.sanitize({ lock = { jobId = 5, time = 1 } }).lock == nil
		and S.sanitize({ lock = { jobId = "a", time = 0 / 0 } }).lock == nil and S.sanitize({ lock = { jobId = "a", time = -5 } }).lock == nil)
	check("canTakeLock: kein Lock", S.canTakeLock(nil, "b", 1000))
	check("canTakeLock: eigener Lock", S.canTakeLock({ jobId = "b", time = 1000 }, "b", 1001))
	check("canTakeLock: fremder frischer Lock = nein", not S.canTakeLock({ jobId = "a", time = 1000 }, "b", 1000 + S.LOCK_TIMEOUT))
	check("canTakeLock: fremder verwaister Lock = ja", S.canTakeLock({ jobId = "a", time = 1000 }, "b", 1001 + S.LOCK_TIMEOUT))

	-- Laufende, bezahlte Reparatur wird als erledigt gespeichert
	local live = S.sanitize({ turbines = { { cond = 40, down = false }, { cond = 0, down = true } } })
	local saved = S.forSave(live, { [2] = true })
	check("forSave: Reparatur erledigt gespeichert", saved.turbines[2].cond == 100 and saved.turbines[2].down == false)
	check("forSave: übrige Turbinen unverändert", saved.turbines[1].cond == 40 and saved.money == live.money)
	check("forSave: Live-Stand unverändert", live.turbines[2].cond == 0 and live.turbines[2].down and live.turbines ~= saved.turbines
		and live.turbines[1] ~= saved.turbines[1])
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
