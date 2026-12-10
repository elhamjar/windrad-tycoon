-- M5-Logiktests: Forschung (ein Platz, Echtzeit), Konzern-Perks, Repowering (Prestige), Autopilot, Schema v5.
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
__mods.GoalsLogic = __loaders.GoalsLogic()
__mods.ParkLogic = __loaders.ParkLogic()
__mods.ManagerLogic = __loaders.ManagerLogic()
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

-- Wirkung von Forschung und Perks
do
	local d = S.default()
	check("ohne Technik: Normalwerte", T.mw(d, 0) == 3 and T.maintMw(d, 0) == 3 and T.gridMw(d, 0) == 30
		and T.cutOut(d) == 25 and T.costMul(d) == 1 and T.costGrowth(d) == 1.2 and T.incomeMul(d) == 1 and T.timeMul(d) == 1)
	for _, id in { "super", "recycle", "grid", "storm", "serial", "pitch", "trade", "drones" } do
		d.research.done[id] = true
	end
	d.perk = { svc = 1, modul = 2, eff = 1, grow = 2 }
	d.prestige = 3
	check("super ×1,15 MW", near(T.mw(d, 0), 3.45))
	check("Wartung: recycle 0,8 × svc 0,85", near(T.maintMw(d, 0), 3.45 * 0.8 * 0.85))
	check("grid ×1,25, storm 28 m/s, drones 0,75", near(T.gridMw(d, 0), 37.5) and T.cutOut(d) == 28 and T.timeMul(d) == 0.75)
	check("modul 2: Wachstum 1,16; serial 0,85", near(T.costGrowth(d), 1.16) and T.costMul(d) == 0.85)
	check("Einnahmen: 1,3 × 1,05 × 1,06 × 1,05 × 1,08", near(T.incomeMul(d), 1.3 * 1.05 * 1.06 * 1.05 * 1.08))
	local _, cost = K.buyQuote(d, 10)
	check("Kaufpreis mit modul und serial", cost == E.costForCount(1, 10, 1.16, 0.85) and cost < E.costForCount(1, 10))
	check("Manager-Kandidat nutzt denselben Preis", (function()
		for _, c in M.candidates(d) do
			if c.name == "Turbine" then
				return c.cost == E.turbineCost(1, 1.16, 0.85)
			end
		end
		return false
	end)())
	check("Prestige-Punkte: 4e6 → 2, darunter 0, 1e8 → 10",
		T.prestigeGain(4e6) == 2 and T.prestigeGain(3.99e6) == 0 and T.prestigeGain(1e8) == 10)
end

-- Wirkung im Takt
do
	local plain, tech = park(4, 0), park(4, 0)
	tech.research.done.storm = true
	local i0 = K.tick(plain, K.newRuntime(), { wind = 25.5, price = 1, storm = false }, 0.25)
	local i1 = K.tick(tech, K.newRuntime(), { wind = 25.5, price = 1, storm = false }, 0.25)
	check("storm: über 25 m/s läuft die Turbine noch", i0 == 0 and i1 > 0)
	local a, b = park(4, 0), park(4, 0)
	b.research.done.pitch = true
	local ia = K.tick(a, K.newRuntime(), { wind = 10, price = 1, storm = false }, 0.25)
	local ib = K.tick(b, K.newRuntime(), { wind = 10, price = 1, storm = false }, 0.25)
	check("pitch: Ertrag ×1,05", near(ib, ia * 1.05) and ia > 0)
	local r = park(1, 1e6)
	r.research.done.drones = true
	r.turbines[1].cond = 50
	local rt = K.newRuntime()
	K.repair(r, rt)
	check("drones: Reparatur 25 % kürzer", near(rt.jobs[1].left, E.repairTime(50, false) * 0.75))
	local c = park(1, 1e6)
	c.research.done.recycle = true
	c.turbines[1].cond = 50
	local _, price = K.repairQuote(c, K.newRuntime())
	check("recycle: Reparatur 20 % billiger", price == E.maintCost(50, false, 3 * 0.8))
end

-- Forschung
do
	local d = S.default()
	d.money = 1e6
	check("unbekannte Forschung", not (L.startResearch(d, "hack", NOW)))
	local ok, msg = L.startResearch(d, "super", NOW)
	check("Voraussetzung fehlt", not ok and msg == "Needs AI pitch control first.")
	d.money = 79999
	check("zu wenig Geld", not (L.startResearch(d, "pitch", NOW)) and d.money == 79999)
	d.money = 1e6
	check("Start zieht Geld ab, Dauer 5 min", (L.startResearch(d, "pitch", NOW)) and d.money == 1e6 - 80000
		and d.research.cur.id == "pitch" and d.research.cur.untilAt == NOW + 300)
	local ok2, msg2 = L.startResearch(d, "drones", NOW)
	check("ein Laborplatz", not ok2 and msg2 == "The lab is busy." and d.money == 1e6 - 80000)
	check("vor Ablauf nicht fertig", L.finishResearch(d, NOW + 299) == nil and not T.has(d, "pitch"))
	check("nach Ablauf fertig (auch offline)", L.finishResearch(d, NOW + 3600) == "AI pitch control" and T.has(d, "pitch")
		and d.research.cur == nil)
	check("jetzt verfügbar: super", L.available(d, "super") and not L.available(d, "pitch"))
	check("schon erforscht", not (L.startResearch(d, "pitch", NOW)))
	d.perk.lab = 2
	L.startResearch(d, "drones", NOW)
	check("Perk lab 2: Dauer halbiert", d.research.cur.untilAt == NOW + 60)
	local v = L.view(d, NOW + 20)
	check("HUD-Ansicht", v.cur == "drones" and v.left == 40 and v.total == 60 and v.done[1] == "pitch" and v.perks[1].id == "lab")
end

-- Konzernzentrale
do
	local d = S.default()
	check("Perk ohne Know-how", not (L.buyPerk(d, "cap")))
	d.kh = 30
	check("unbekannter Perk", not (L.buyPerk(d, "away")))
	local ok, msg = L.buyPerk(d, "auto")
	check("auto braucht akad", not ok and msg == "Needs Manager academy first.")
	check("cap Stufe 1 kostet 2", (L.buyPerk(d, "cap")) and d.kh == 28 and d.perk.cap == 1)
	L.buyPerk(d, "cap")
	L.buyPerk(d, "cap")
	local okMax, msgMax = L.buyPerk(d, "cap")
	check("cap Höchststufe 3", d.perk.cap == 3 and d.kh == 30 - 2 - 6 - 15 and not okMax and msgMax == "Already at max level.")
	check("grow: 300 Stufen, Preis round(10·1,35^i)", L.perkCost(d, "grow") == 10 and #C.PERKS[11].cost == 300
		and C.PERKS[11].cost[300] == math.round(10 * 1.35 ^ 299))

	local t = S.default()
	t.perk.treue = 1
	check("treue: Tagesbonus ×3", G.daily(t, 20000 * 86400, newRng(1)) == 3 * C.DAILY_MIN)
	local g = S.default()
	g.perk.gull = 1
	check("gull: Möwe ×3", G.catchGull(g) == 3 * C.GULL_MIN)
end

-- Repowering
do
	local d = park(20, 5e6)
	d.earned = 3.9e6
	local no, msg = L.repower(d)
	check("unter PRESTIGE_MIN (4 Mio.) kein Repowering", not no and msg:find("Repowering needs") ~= nil and #d.turbines == 20)
	d.earned = 4e7 -- √40 → 6 Punkte
	d.gen, d.rotor, d.tower, d.cable, d.ships = 3, 2, 1, 2, 3
	d.contract, d.contractOn = true, true
	d.mgr = { build = 1, repair = 2 }
	d.saving = { on = true, target = 1e6 }
	d.avgEps = 500
	d.research.done.pitch = true
	d.research.cur = { id = "drones", untilAt = NOW + 50 }
	d.ach.t10 = true
	d.daily = { day = 20000, streak = 4 }
	d.quests = { day = 20000, list = { { kind = "build", base = 18, need = 3, reward = 9, claimed = false } } }
	d.stats.built = 20 -- M7: Bau-Aufgabe zählt stats.built
	local ok, _, gain = L.repower(d)
	check("Repowering: +6 Punkte und Know-how", ok and gain == 6 and d.prestige == 6 and d.kh == 6)
	check("Park, Geld, Ausbau zurück", d.money == 500 and d.earned == 0 and #d.turbines == 1 and d.gen == 0 and d.rotor == 0
		and d.tower == 0 and d.cable == 0 and d.ships == 1 and not d.contract and d.avgEps == 0)
	check("Manager und Sparmodus zurück (ohne akad)", d.mgr.build == 0 and d.mgr.repair == 0 and not d.saving.on)
	check("bleibt: Forschung samt laufender, Erfolge, Serie", T.has(d, "pitch") and d.research.cur.id == "drones"
		and d.ach.t10 and d.daily.streak == 4)
	check("Aufgaben-Fortschritt bleibt (2/3)", G.progress(d, d.quests.list[1]) == 2 and d.quests.list[1].base == 18)
	check("negative Basis übersteht sanitize", S.sanitize({ version = S.VERSION, quests = { day = 1,
		list = { { kind = "build", base = -1, need = 3, reward = 1, claimed = false } } } }).quests.list[1].base == -1)
	check("Einnahmen +60 %", near(G.bonus(d), 1.02 * 1.6 * 1.05))
	check("sofort nochmal: nichts", not (L.repower(d)) and d.prestige == 6)

	local p = park(30, 0)
	p.earned = 1e7
	p.perk = { cap = 2, start = 2, netz = 1, akad = 1 }
	p.mgr = { build = 1, repair = 1 }
	L.repower(p)
	check("Perks: Startkapital 100k, 1 + 6 Turbinen, Netz Stufe 1, Manager bleiben", p.money == 1e5 and #p.turbines == 7
		and p.cable == 1 and p.mgr.build == 1 and p.mgr.repair == 1)
end

-- Autopilot
do
	local d = S.default()
	check("Autopilot ohne Perk", not (L.toggleAutopilot(d)) and not d.autoOn)
	d.perk.akad, d.perk.auto = 1, 1
	check("Autopilot an", (L.toggleAutopilot(d)) and d.autoOn)
	d.prestige = 10 -- braucht max(3, 5) = 5 neue Punkte
	d.earned = 16e6 -- 4
	check("4 von 5 Punkten: nicht fällig", L.autoNeed(d) == 5 and not L.autoDue(d))
	d.earned = 25e6 -- 5
	check("5 Punkte: fällig", L.autoDue(d))
	d.autoOn = false
	check("ausgeschaltet: nie fällig", not L.autoDue(d))
	local fresh = S.default()
	fresh.perk.auto, fresh.autoOn, fresh.earned = 1, true, 8e6
	check("2 Punkte (8 Mio.) nie fällig (mindestens 3 Punkte)", not L.autoDue(fresh))
end

-- Schema v5
do
	check("Schema Version ≥ 5", S.VERSION >= 5)
	local old = S.sanitize({ version = 4, money = 77, mgr = { build = 1, repair = 0 } })
	check("v4-Stand: Standardwerte für M5", old.money == 77 and old.mgr.build == 1 and old.prestige == 0 and old.kh == 0
		and next(old.perk) == nil and next(old.research.done) == nil and old.research.cur == nil and not old.autoOn)
	local s = S.sanitize({
		research = { done = { pitch = true, hack = true, grid = "yes" }, cur = { id = "pitch", untilAt = NOW } },
		prestige = 2.5,
		kh = -4,
		perk = { cap = 9, away = 2, eff = 1.5, grow = 300 },
		autoOn = 1,
	})
	check("sanitize: nur bekannte, erforschte Technik", s.research.done.pitch and s.research.done.hack == nil
		and s.research.done.grid == nil)
	check("sanitize: laufende Forschung, die schon fertig ist, verworfen", s.research.cur == nil)
	check("sanitize: Prestige/Know-how ganzzahlig ≥ 0", s.prestige == 0 and s.kh == 0 and s.autoOn == false)
	check("sanitize: Perk-Stufen geklemmt, unbekannte und Kommazahlen weg", s.perk.cap == 3 and s.perk.away == nil
		and s.perk.eff == nil and s.perk.grow == 300)
	local c = S.sanitize({ research = { cur = { id = "storm", untilAt = NOW } } })
	check("sanitize: gültige laufende Forschung bleibt", c.research.cur ~= nil and c.research.cur.id == "storm"
		and c.research.cur.untilAt == NOW)
	check("sanitize: unbekannte laufende Forschung weg", S.sanitize({ research = { cur = { id = "x", untilAt = 1 } } }).research.cur == nil)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
