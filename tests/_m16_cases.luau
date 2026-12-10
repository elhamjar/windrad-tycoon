-- M16-Logiktests: Mutationen (Faktor, Rangfolge, Quellen, Golden beim Bau, Index), Wind Rush (Uhr), Freunde-Bonus,
-- Schema v11 (mut, dex, Reparatur behält Mutation), Erfolg „Mutation hunter“.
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
__mods.EventClock = __loaders.EventClock()
__mods.MutationLogic = __loaders.MutationLogic()
local E = __mods.TurbineEconomy
local S = __mods.WindSchema
local G = __mods.GoalsLogic
local P = __mods.ParkLogic
local M = __mods.MutationLogic

local function park(n)
	local d = S.default()
	d.turbines = {}
	for _ = 1, n do
		table.insert(d.turbines, { cond = 100, down = false })
	end
	return d
end

do -- Faktor
	check("ohne Mutation Faktor 1", E.mutFactor({ { cond = 100, down = false } }) == 1)
	check("leerer Park Faktor 1", E.mutFactor({}) == 1)
	local f = E.mutFactor({ { cond = 100, down = false, mut = "rainbow" }, { cond = 100, down = false } })
	check("Rainbow + normal = (8+1)/2", math.abs(f - 4.5) < 1e-9)
	check("defekte Turbine zählt nicht", E.mutFactor({ { cond = 0, down = true, mut = "rainbow" }, { cond = 100, down = false } }) == 1)
	check("unbekannte Mutation = 1", E.mutMul("quatsch") == 1)
end

do -- Rangfolge
	local d = park(2)
	check("apply golden", M.apply(d, 1, "golden") and d.turbines[1].mut == "golden" and d.dex.golden == true)
	check("höhere ersetzt", M.apply(d, 1, "rainbow") and d.turbines[1].mut == "rainbow")
	check("niedrigere ersetzt nicht", not M.apply(d, 1, "charged") and d.turbines[1].mut == "rainbow")
	check("unbekannte ID abgelehnt", not M.apply(d, 2, "x") and d.turbines[2].mut == nil)
	check("Index außerhalb abgelehnt", not M.apply(d, 9, "golden"))
end

do -- Golden beim Bau: erster Takt würfelt nicht, neue Turbinen schon
	local always = { NextNumber = function() return 0 end }
	local d = park(5)
	local hits, seen = M.step(d, -1, { storm = false, hour = 12, rush = false }, 0.25, always, {})
	check("erster Takt: keine Golden für Bestand", #hits == 0 and seen == 5)
	table.insert(d.turbines, { cond = 100, down = false })
	table.insert(d.turbines, { cond = 100, down = false })
	hits, seen = M.step(d, seen, { storm = false, hour = 12, rush = false }, 0.25, always, {})
	check("zwei neue Turbinen werden golden", #hits == 2 and d.turbines[6].mut == "golden" and d.turbines[7].mut == "golden" and seen == 7)
	local never = { NextNumber = function() return 0.999 end }
	table.insert(d.turbines, { cond = 100, down = false })
	hits = M.step(d, 7, { storm = false, hour = 12, rush = false }, 0.25, never, {})
	check("Pech: keine Golden", #hits == 0 and d.turbines[8].mut == nil)
end

do -- Quellen
	local always = { NextNumber = function() return 0 end }
	local d = park(3)
	local hits = M.step(d, 3, { storm = false, hour = 12, rush = false }, 1, always, {})
	check("Tag ohne Sturm/Rush: nichts", #hits == 0)
	hits = M.step(d, 3, { storm = true, hour = 12, rush = false }, 1, always, {})
	check("Sturm: Charged", #hits == 1 and hits[1].id == "charged")
	local n = park(3)
	hits = M.step(n, 3, { storm = false, hour = 23, rush = false }, 1, always, {})
	check("Nacht: Aurora", #hits == 1 and hits[1].id == "aurora")
	local r = park(3)
	hits = M.step(r, 3, { storm = false, hour = 12, rush = true }, 1, always, {})
	check("Rush: Rainbow", #hits == 1 and hits[1].id == "rainbow")
	local b = park(1)
	hits = M.step(b, 1, { storm = true, hour = 23, rush = true }, 1, always, { [1] = true })
	check("Turbine in Reparatur mutiert nicht", #hits == 0)
	local dn = park(1)
	dn.turbines[1].down = true
	hits = M.step(dn, 1, { storm = true, hour = 23, rush = true }, 1, always, {})
	check("defekte Turbine mutiert nicht", #hits == 0)
	check("Nacht 21–5", M.isNight(21) and M.isNight(4.9) and not M.isNight(5) and not M.isNight(12) and not M.isNight(nil))
end

do -- Häufigkeit (statistisch, deterministischer Zufall): 48 Turbinen, 60 s Sturm bei 4 Hz → im Mittel ~1 Charged
	local rng = newRng(12345)
	local total = 0
	for _ = 1, 50 do
		local d = park(48)
		for _ = 1, 240 do
			M.step(d, 48, { storm = true, hour = 12, rush = false }, 0.25, rng, {})
		end
		total += (M.counts(d).charged or 0)
	end
	local mean = total / 50
	check(("Sturm 60 s: ~1 Charged (%.2f)"):format(mean), mean > 0.5 and mean < 1.6)
end

do -- Wind Rush
	local on, left = M.rush(C.RUSH_EVERY * 100 + 10)
	check("Rush läuft am Anfang des Fensters", on and left == C.RUSH_S - 10)
	local on2, untilStart = M.rush(C.RUSH_EVERY * 100 + C.RUSH_S + 5)
	check("danach Countdown bis zum nächsten", not on2 and untilStart == C.RUSH_EVERY - C.RUSH_S - 5)
	check("Boost ohne alles = 1", M.boost(0, false) == 1)
	check("Boost Rush = 2", M.boost(0, true) == C.RUSH_MUL)
	check("Freunde gedeckelt", math.abs(M.boost(10, false) - (1 + C.FRIEND_BOOST * C.FRIEND_MAX)) < 1e-9)
	check("Boost negativ/NaN-sicher", M.boost(-3, false) == 1)
end

do -- tick nutzt Faktor und Boost
	local function income(mut, boost)
		local d = park(1)
		d.turbines[1].mut = mut
		local rt = P.newRuntime()
		local eps = P.tick(d, rt, { wind = 12, price = 1, storm = false, boost = boost }, 1)
		return eps
	end
	local base = income(nil, nil)
	check("Ertrag > 0", base > 0)
	check("Golden verdoppelt", math.abs(income("golden", nil) / base - 2) < 1e-6)
	check("Boost 2 verdoppelt", math.abs(income(nil, 2) / base - 2) < 1e-6)
end

do -- Schema
	check("Schema Version 11", S.VERSION >= 11)
	local s = S.sanitize({ turbines = { { cond = 50, down = false, mut = "rainbow" }, { cond = 50, down = false, mut = "hack" } },
		dex = { golden = true, hack = true } })
	check("sanitize: bekannte Mutation bleibt", s.turbines[1].mut == "rainbow")
	check("sanitize: unbekannte fällt weg", s.turbines[2].mut == nil)
	check("sanitize: Index nur bekannte", s.dex.golden == true and s.dex.hack == nil)
	local d = park(2)
	d.turbines[1].mut = "aurora"
	local saved = S.forSave(d, { [1] = true })
	check("forSave: Reparatur behält Mutation", saved.turbines[1].mut == "aurora" and saved.turbines[1].cond == 100)
	check("forSave: Original unverändert", d.turbines[1].mut == "aurora")
end

do -- Erfolg
	local d = park(1)
	for _, m in C.MUTATIONS do
		d.dex[m.id] = true
	end
	local got = G.checkAch(d)
	local found = false
	for _, name in got do
		if name == "Mutation hunter" then
			found = true
		end
	end
	check("Erfolg Mutation hunter bei vollem Index", found and d.ach.dex == true)
	-- M19: saisonale Frosty zählt nicht für den Erfolg
	local d2 = park(1)
	for _, m in C.MUTATIONS do
		if not m.seasonal then
			d2.dex[m.id] = true
		end
	end
	G.checkAch(d2)
	check("M19: Mutation hunter ohne Frosty", d2.ach.dex == true and d2.dex.frosty == nil)
end

do -- M19: Index-Belohnung und Frosty
	local d = park(1)
	local base = G.bonus(d)
	d.dex.golden, d.dex.charged = true, true
	check("M19: dexCount 2", G.dexCount(d) == 2)
	check("M19: Bonus +10 % bei 2 Einträgen", math.abs(G.bonus(d) / base - (1 + 2 * C.DEX_BONUS)) < 1e-9)
	d.dex.hack = true
	check("M19: unbekannte IDs zählen nicht", G.dexCount(d) == 2)
	-- Frosty nur im Schneemonat; rng liefert immer 0 = Treffer, sobald die Quelle aktiv ist
	local always = { NextNumber = function(_self, a, b) return a or 0 end } :: any
	local p = park(3)
	local hits = M.step(p, 3, { storm = false, hour = 12, rush = false, month = 6 }, 1, always, {})
	check("M19: kein Frosty im Juni", #hits == 0)
	local hits2 = M.step(p, 3, { storm = false, hour = 12, rush = false, month = C.SNOW_MONTH }, 1, always, {})
	local frosty = false
	for _, h in hits2 do
		frosty = frosty or h.id == "frosty"
	end
	check("M19: Frosty im Dezember", frosty)
	check("M19: Frosty (×5) wird von Rainbow ersetzt", M.apply(p, hits2[1].index, "rainbow"))
	check("M19: Frosty schlägt Aurora", (function()
		local q = park(1)
		q.turbines[1].mut = "aurora"
		return M.apply(q, 1, "frosty") and q.turbines[1].mut == "frosty"
	end)())
end

do -- M20: Mega Storm (Samstag 18:00 UTC); 2024-01-06 war ein Samstag, 00:00 UTC = 1704499200
	local EC = __mods.EventClock
	local start = 1704499200 + 18 * 3600
	local on, left = EC.mega(start)
	check("M20: Mega startet Sa 18:00", on and left == C.MEGA_S)
	on, left = EC.mega(start + C.MEGA_S - 1)
	check("M20: letzte Sekunde läuft", on and left == 1)
	on, left = EC.mega(start + C.MEGA_S)
	check("M20: danach eine Woche Pause", not on and left == 7 * 86400 - C.MEGA_S)
	on, left = EC.mega(start - 10)
	check("M20: 10 s vorher Countdown", not on and left == 10)
	on, left = EC.mega(1704499200 + 86400 + 3600) -- Sonntag 01:00
	check("M20: Sonntag zählt zum nächsten Samstag", not on and left == start + 7 * 86400 - (1704499200 + 86400 + 3600))
	check("M20: Faktoren", EC.mul(false, false) == 1 and EC.mul(true, false) == C.RUSH_MUL and EC.mul(true, true) == C.MEGA_MUL)
	check("M20: boost mit Mega", M.boost(0, false, true) == C.MEGA_MUL and M.boost(0, true) == C.RUSH_MUL)
	check("M20: rush unverändert", M.rush(0) == true and select(2, M.rush(C.RUSH_S)) == C.RUSH_EVERY - C.RUSH_S)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
