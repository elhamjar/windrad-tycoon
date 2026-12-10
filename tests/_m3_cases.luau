-- M3-Logiktests: Tagesbonus (UTC, Serie), Tagesaufgaben, Erfolge, Goldmöwe, Sturmfest, Schema v3.
-- Abnahme M3: doppelt abholen unmöglich (Bonus, Aufgabe, Möwe-Gutschrift liegt bei GullService/Existenzprüfung).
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
local S = __mods.WindSchema
local G = __mods.GoalsLogic
local K = __loaders.ParkLogic()
local DAY = 86400
local T0 = 20000 * DAY + 3600 -- beliebiger UTC-Tag, 01:00

-- Spielzeit-Geschenke
do
	local d = S.default()
	local P = C.PLAYTIME
	check("Geschenk: vorher nichts", G.playtime(d, P[1][1] * 60 - 1, 1) == nil and d.money == C.START_MONEY)
	local r, nxt = G.playtime(d, P[1][1] * 60, 1)
	check("Geschenk Stufe 1: Mindestbetrag, nächste Stufe 2", r == P[1][3] and nxt == 2 and d.money == C.START_MONEY + P[1][3])
	local r2, n2 = G.playtime(d, 10 * 3600, 2)
	check("Geschenk: nur eine Stufe je Aufruf", r2 == P[2][3] and n2 == 3)
	local mLast = G.playtimeTier(d, #P)
	check("Geschenk nach letzter Stufe wiederholt", G.playtimeTier(d, #P + 2) == mLast + 2 * C.PLAYTIME_REPEAT_MIN)
	local rich = S.default()
	for _ = 1, 40 do
		table.insert(rich.turbines, rich.turbines[1] or { cond = 100, broken = false })
	end
	local _, big = G.playtimeTier(rich, 1)
	check("Geschenk wächst mit dem Park", big >= P[1][3] and big == math.round(math.max(P[1][3], G.typicalEps(rich) * P[1][2])))
end

-- Tagesbonus
do
	local d = S.default()
	local gift = G.daily(d, T0, newRng(1))
	check("Bonus am ersten Tag: Mindestbetrag × 1", gift == C.DAILY_MIN and d.money == C.START_MONEY + C.DAILY_MIN)
	check("Serie startet bei 1", d.daily.streak == 1 and d.daily.day == 20000)
	check("Bonus am selben Tag nicht doppelt", G.daily(d, T0 + 3600 * 20, newRng(1)) == nil and d.money == C.START_MONEY + C.DAILY_MIN)
	check("nächster Tag: Serie 2, doppelter Bonus", G.daily(d, T0 + DAY, newRng(1)) == 2 * C.DAILY_MIN and d.daily.streak == 2)
	check("Tag ausgelassen: Serie zurück auf 1", G.daily(d, T0 + 3 * DAY, newRng(1)) == C.DAILY_MIN and d.daily.streak == 1)
	d.daily.streak = 9
	G.daily(d, T0 + 4 * DAY, newRng(1))
	check("Bonus gedeckelt bei 7 Serientagen", d.daily.streak == 10)
	local before = d.money
	local e = S.default()
	e.daily = { day = 20000, streak = 9 }
	check("Serie > 7 zahlt nur ×7", G.daily(e, T0 + DAY, newRng(1)) == 7 * C.DAILY_MIN)
	d.daily.day = 30000 -- Uhrsprung: gespeicherter Tag in der Zukunft
	check("Zukunftstag gibt keinen Bonus", G.daily(d, T0 + 5 * DAY, newRng(1)) == nil and d.money == before)
end

-- Tagesaufgaben
do
	local d = S.default()
	G.daily(d, T0, newRng(2))
	check("3 Aufgaben vergeben", #d.quests.list == 3 and d.quests.day == 20000)
	local kinds = {}
	for _, q in d.quests.list do
		check("Aufgabe hat gültige Art: " .. q.kind, table.find(S.QUEST_KINDS, q.kind) ~= nil and not kinds[q.kind])
		kinds[q.kind] = true
		check("Belohnung ≥ Mindestbetrag", q.reward >= C.QUEST_MIN)
	end
	local list = d.quests.list
	G.daily(d, T0 + 600, newRng(3))
	check("gleicher Tag: Aufgaben bleiben", d.quests.list == list)
	G.daily(d, T0 + DAY, newRng(3))
	check("neuer Tag: neue Aufgaben", d.quests.list ~= list and d.quests.day == 20001)

	-- gezielte Aufgabe: Möwe fangen
	d.quests.list = { { kind = "gull", base = d.stats.gulls, need = 1, reward = 2000, claimed = false } }
	local ok, msg = G.claimQuest(d, 1)
	check("unerledigt: nicht abholbar", not ok and msg == "Not done yet.")
	local money = d.money
	G.catchGull(d)
	check("Möwe: Mindestbelohnung und Zähler", d.money == money + C.GULL_MIN and d.stats.gulls == 1)
	money = d.money
	local ok1, _, r1 = G.claimQuest(d, 1)
	local ok2, msg2 = G.claimQuest(d, 1)
	check("erledigt: einmal abholbar", ok1 and r1 == 2000 and d.money == money + 2000 and d.stats.quests == 1)
	check("zweites Abholen unmöglich", not ok2 and msg2 == "Already collected." and d.money == money + 2000)
	check("ungültiger Index", not (G.claimQuest(d, 2)) and not (G.claimQuest(d, 0)))

	-- Bauen: voller Plot bekommt keine Bau-Aufgabe
	local full = S.default()
	for _ = 2, C.MAX_TURBINES do
		table.insert(full.turbines, { cond = 100, down = false })
	end
	for seed = 1, 20 do
		for _, q in G.makeQuests(full, newRng(seed)) do
			if q.kind == "build" then
				check("voller Plot: keine Bau-Aufgabe", false)
			end
		end
	end
	check("voller Plot: trotzdem 3 Aufgaben", #G.makeQuests(full, newRng(5)) == 3)

	-- Fortschritt Bauen und Wartung über echte Logik
	local b = S.default()
	b.money = 1e9
	b.quests.list = {
		{ kind = "build", base = 0, need = 3, reward = 1, claimed = false }, -- M7: zählt stats.built
		{ kind = "maint", base = 0, need = 1, reward = 1, claimed = false },
	}
	K.buy(b, 1)
	check("Bau-Fortschritt 1/3", G.progress(b, b.quests.list[1]) == 1)
	K.buy(b, 10)
	check("Bau-Fortschritt gedeckelt bei need", G.progress(b, b.quests.list[1]) == 3)
	b.turbines[1].cond = 50
	local rt = K.newRuntime()
	K.repair(b, rt)
	for _ = 1, 200 do
		K.tick(b, rt, { wind = 10, price = 1, storm = false }, 0.25)
	end
	check("Wartung zählt stats.repairs", b.stats.repairs == 1 and G.progress(b, b.quests.list[2]) == 1)
end

-- Erfolge und Einnahmenbonus
do
	local d = S.default()
	check("ohne Erfolge Bonus 1", G.bonus(d) == 1 and #G.checkAch(d) == 0)
	for _ = 2, 10 do
		table.insert(d.turbines, { cond = 100, down = false })
	end
	d.ships = 3
	local names = G.checkAch(d)
	check("zwei Erfolge frei (t10, fleet)", #names == 2 and d.ach.t10 and d.ach.fleet)
	check("nicht doppelt freigeschaltet", #G.checkAch(d) == 0 and G.achCount(d) == 2)
	check("Bonus +4 %", math.abs(G.bonus(d) - 1.04) < 1e-12)
	local plain = S.default()
	plain.turbines = {}
	for i, t in d.turbines do
		plain.turbines[i] = table.clone(t) -- eigene Tabellen, sonst verschleißt der erste Takt beide
	end
	local rt1, rt2 = K.newRuntime(), K.newRuntime()
	local i1 = K.tick(plain, rt1, { wind = 10, price = 1, storm = false }, 0.25)
	local i2 = K.tick(d, rt2, { wind = 10, price = 1, storm = false }, 0.25)
	check("Ertrag mit Erfolgsbonus ×1,04", math.abs(i2 - i1 * 1.04) < 1e-9 and i1 > 0)
	check("typicalEps = n · MW · 2 · 0,35 · Bonus", math.abs(G.typicalEps(plain) - 10 * 3 * 2 * 0.35) < 1e-9)
end

-- Sturmfest: Sturm ohne Ausfall zählt, mit Ausfall nicht
do
	local d = S.default()
	local rt = K.newRuntime()
	local calm = { NextNumber = function() return 0.99 end }
	for _ = 1, 8 do
		K.tick(d, rt, { wind = 26, price = 1, storm = true, rng = calm }, 0.25)
	end
	K.tick(d, rt, { wind = 10, price = 1, storm = false }, 0.25)
	check("Sturm überstanden: storms = 1", d.stats.storms == 1 and not rt.inStorm)
	local bad = { NextNumber = function() return 0 end }
	K.tick(d, rt, { wind = 26, price = 1, storm = true, rng = bad }, 0.25)
	K.tick(d, rt, { wind = 10, price = 1, storm = false }, 0.25)
	check("Sturm mit Ausfall zählt nicht", d.stats.storms == 1 and d.turbines[1].down)
end

-- Schema v3
do
	check("Schema Version ≥ 3", S.VERSION >= 3)
	local v2 = S.sanitize({ version = 2, money = 100, ships = 2 })
	check("v2-Stand: Standardwerte für M3", v2.ships == 2 and v2.daily.day == 0 and #v2.quests.list == 0
		and v2.stats.gulls == 0 and next(v2.ach) == nil)
	local raw = {
		daily = { day = 20000.5, streak = -3 },
		quests = { day = 20000, list = {
			{ kind = "build", base = 2, need = 3, reward = 9000, claimed = true },
			{ kind = "hack", base = 0, need = 1, reward = 1e20 },
			{ kind = "gull", base = 0 / 0, need = 0, reward = math.huge },
			{ kind = "earn", base = 0, need = 5000, reward = 2000 },
			{ kind = "maint", base = 0, need = 5, reward = 2000 },
		} },
		stats = { repairs = 4, gulls = 1.5, storms = -1, quests = 2 },
		ach = { t10 = true, cheat = true, e6 = "yes" },
	}
	local s = S.sanitize(raw)
	check("sanitize: Kommatag und negative Serie → 0", s.daily.day == 0 and s.daily.streak == 0)
	check("sanitize: unbekannte Aufgabe verworfen, höchstens 3", #s.quests.list == 3 and s.quests.list[2].kind == "gull")
	check("sanitize: kaputte Zahlen geklemmt", s.quests.list[2].base == 0 and s.quests.list[2].need == 1
		and s.quests.list[2].reward == 0)
	check("sanitize: claimed bleibt", s.quests.list[1].claimed and not s.quests.list[3].claimed)
	check("sanitize: Zähler ganzzahlig, nicht negativ", s.stats.repairs == 4 and s.stats.gulls == 0 and s.stats.storms == 0)
	check("sanitize: nur bekannte Erfolge mit true", s.ach.t10 and s.ach.cheat == nil and s.ach.e6 == nil)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
