-- M8-Logiktests: Adventskalender (UTC-Datum, nachholen, Türchen 24, Erfolg), Lackierungen (Freischaltung, Pass,
-- Rückfall auf Classic), Rangliste (lifetime über Repowering), Schema v8.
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
__mods.ManagerLogic = __loaders.ManagerLogic()
__mods.TechLogic = __loaders.TechLogic()
local S = __mods.WindSchema
local G = __mods.GoalsLogic
local L = __mods.TechLogic

local DEC1 = 1796083200 -- 2026-12-01 00:00 UTC
local DAY = 86400

do -- Datum
	local d, y = G.adventDay(DEC1)
	check("1. Dezember 2026", d == 1 and y == 2026)
	check("Nov 30 23:59: kein Advent", (G.adventDay(DEC1 - 1)) == 0)
	check("8. Dezember", (G.adventDay(DEC1 + 7 * DAY + 3600)) == 8)
	check("25.–31. Dezember: Tag bleibt 24", (G.adventDay(DEC1 + 30 * DAY)) == 24)
	check("Januar: kein Advent", (G.adventDay(DEC1 + 31 * DAY)) == 0)
end

do -- Türchen öffnen, nachholen, kein Vorgriff
	local d = S.default()
	local now = DEC1 + 7 * DAY -- 8. Dezember
	check("8 Türchen bereit", G.doorsReady(d, now) == 8)
	local money = d.money
	local ok, _, door, gift = G.openDoor(d, now)
	check("erstes Türchen: Geschenk mindestens ADVENT_MIN", ok and door == 1 and gift >= C.ADVENT_MIN and d.money == money + gift)
	for _ = 2, 8 do
		G.openDoor(d, now)
	end
	check("acht offen, keins mehr bereit", d.advent.n == 8 and G.doorsReady(d, now) == 0)
	local ok2, msg = G.openDoor(d, now)
	check("neuntes Türchen erst morgen", not ok2 and msg ~= "" and d.advent.n == 8)
	local ok3 = G.openDoor(d, DEC1 - DAY)
	check("im November geschlossen", not ok3)
end

do -- M15 Promo-Codes
	local d = S.default()
	local m0 = d.money
	local ok, _, reward = G.redeemCode(d, "  breeze ")
	check("Code: Groß/klein und Leerzeichen egal, Mindestbetrag", ok and reward == C.CODE_MIN and d.money == m0 + reward)
	local again = G.redeemCode(d, "BREEZE")
	check("Code: nur einmal", not again and d.money == m0 + reward)
	check("Code: unbekannt", not (G.redeemCode(d, "NOPE")))
	check("Code: übersteht sanitize, unbekannte fliegen raus",
		S.sanitize({ codes = { BREEZE = true, FAKE = true } }).codes.BREEZE == true
			and S.sanitize({ codes = { FAKE = true } }).codes.FAKE == nil)
end

do -- geheimer Erfolg Car-dio
	local d = S.default()
	G.checkAch(d)
	check("Car-dio nicht über checkAch", not d.ach.cardio)
	check("Car-dio: erstes Freischalten liefert Namen", G.unlockSecret(d, "cardio") == "Car-dio" and d.ach.cardio == true)
	check("Car-dio: zweites Mal nil", G.unlockSecret(d, "cardio") == nil)
	check("Car-dio übersteht sanitize", S.sanitize(d).ach.cardio == true)
end

do -- Türchen 24 und Erfolg
	local d = S.default()
	local now = DEC1 + 25 * DAY -- 26. Dezember, alles nachholbar
	local kh = d.kh
	for _ = 1, 11 do
		G.openDoor(d, now)
	end
	check("11 Türchen: noch kein Erfolg", #G.checkAch(d) == 0 or not d.ach.advent)
	G.openDoor(d, now)
	G.checkAch(d)
	check("12 Türchen: Erfolg advent", d.ach.advent == true)
	for _ = 13, 23 do
		G.openDoor(d, now)
	end
	local _, _, door, gift = G.openDoor(d, now) -- typicalEps hängt nicht vom Geldstand ab
	check("Türchen 24: ×5 und Know-how", door == 24 and gift == math.round(math.max(C.ADVENT_MIN, G.typicalEps(d) * C.ADVENT_S)) * C.ADVENT_LAST_MUL and d.kh == kh + C.ADVENT_LAST_KH)
	check("danach nichts mehr", not (G.openDoor(d, now)) and G.doorsReady(d, now) == 0)
	-- nächstes Jahr: neu
	local nextYear = DEC1 + 365 * DAY
	check("nächstes Jahr: 1 bereit, Zähler neu", G.doorsReady(d, nextYear) == 1 and (G.openDoor(d, nextYear)) and d.advent.n == 1)
	check("Erfolg bleibt", d.ach.advent == true)
end

do -- Lackierungen
	local d = S.default()
	local byId = {}
	for _, s in C.SKINS do
		byId[s.id] = s
	end
	check("Classic und Red tips frei", G.skinOk(d, byId.classic, false) and G.skinOk(d, byId.tips, false))
	check("Gold erst nach Repowering", not G.skinOk(d, byId.gold, false))
	d.prestige = 1
	check("Gold mit Prestige", G.skinOk(d, byId.gold, false))
	check("Night shift braucht Erfolg full", not G.skinOk(d, byId.dark, false))
	d.ach.full = true
	check("Night shift mit Erfolg", G.skinOk(d, byId.dark, false))
	check("Pass-ID 0: Pass-Lackierungen gesperrt, auch mit Pass", C.SKIN_PASS_ID ~= 0 or not G.skinOk(d, byId.ocean, true))
	d.skin = "ocean"
	check("gewählt, aber gesperrt → Classic", G.skinOf(d, false).id == "classic")
	d.skin = "gold"
	check("gewählt und frei → Gold", G.skinOf(d, false).id == "gold")
	local s = S.sanitize({ skin = "rainbow" })
	check("sanitize: unbekannte Lackierung → classic", s.skin == "classic")
	check("sanitize: bekannte bleibt", S.sanitize({ skin = "neon" }).skin == "neon")
	for _, skin in C.SKINS do
		local okNeed = skin.need == "" or skin.need == "prestige" or skin.need == "pass"
			or (string.sub(skin.need, 1, 4) == "ach:" and table.find(S.ACH_IDS, string.sub(skin.need, 5)) ~= nil)
		check("Bedingung bekannt: " .. skin.id, okNeed)
	end
end

do -- Rangliste: lifetime über Repowering
	local d = S.default()
	d.earned = 2e7
	check("worth = earned", G.worth(d) == 2e7)
	local ok = L.repower(d, false)
	check("nach Repowering bleibt der Wert", ok and d.earned == 0 and d.lifetime == 2e7 and G.worth(d) == 2e7)
	d.earned = 5
	check("und wächst weiter", G.worth(d) == 2e7 + 5)
end

do -- Schema
	check("Schema Version 8", S.VERSION >= 8)
	local s = S.sanitize({ advent = { y = 2026, n = 99 }, lifetime = -5 })
	check("sanitize: Advent geklemmt, lifetime nicht negativ", s.advent.y == 2026 and s.advent.n == 24 and s.lifetime == 0)
	local s2 = S.sanitize({ advent = { y = 2026, n = 7 }, lifetime = 1e9 })
	check("sanitize: gültige Werte bleiben", s2.advent.n == 7 and s2.lifetime == 1e9)
	check("Erfolg advent wird gespeichert", S.sanitize({ ach = { advent = true } }).ach.advent == true)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
