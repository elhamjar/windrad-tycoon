-- M18-Logiktests: Glücksrad (Gratis-Dreh je UTC-Tag, Extra-Drehs aus Spielzeit mit Deckel, Gewinne, Ersatz bei
-- voll mutiertem Park, Chancen = 100 %), Schema v12.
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
__mods.EventClock = __loaders.EventClock()
__mods.MutationLogic = __loaders.MutationLogic()
__mods.WheelLogic = __loaders.WheelLogic()
local S = __mods.WindSchema
local W = __mods.WheelLogic

local DAY = 86400
local T0 = 20000 * DAY + 3600

-- Zufall, der einen bestimmten Slot trifft (erste Zahl wählt den Slot, weitere die Turbine)
local function pick(slot)
	local total, before = 0, 0
	for i, s in C.WHEEL do
		if i < slot then
			before += s.weight
		end
		total += s.weight
	end
	local first = true
	return { NextNumber = function()
		if first then
			first = false
			return (before + 0.5) / total
		end
		return 0
	end }
end

local function slotOf(kind, mut)
	for i, s in C.WHEEL do
		if s.kind == kind and (mut == nil or s.mut == mut) then
			return i
		end
	end
	return 0
end

do -- Gratis-Dreh je Tag
	local d = S.default()
	check("neu: 1 Dreh bereit", W.ready(d, T0) == 1)
	local ok = W.spin(d, T0, pick(1))
	check("Gratis-Dreh klappt", ok and W.ready(d, T0) == 0)
	local ok2, _, msg = W.spin(d, T0 + 60, pick(1))
	check("zweiter Dreh am selben Tag abgelehnt", not ok2 and #msg > 0)
	check("nächster UTC-Tag: wieder 1", W.ready(d, T0 + DAY) == 1)
end

do -- Extra-Drehs aus Spielzeit
	local d = S.default()
	d.spin.day = T0 // DAY
	W.tick(d, C.SPIN_EVERY_S - 1)
	check("knapp davor: 0", W.ready(d, T0) == 0 and W.nextIn(d) == 1)
	W.tick(d, 1)
	check("nach SPIN_EVERY_S: 1 Extra", W.ready(d, T0) == 1)
	for _ = 1, 10 do
		W.tick(d, C.SPIN_EVERY_S)
	end
	check("Deckel SPIN_MAX", d.spin.extra == C.SPIN_MAX and W.nextIn(d) == 0)
	check("Extra wird verbraucht", W.spin(d, T0, pick(1)) and d.spin.extra == C.SPIN_MAX - 1)
end

do -- Gewinne
	local d = S.default()
	local before = d.money
	local ok, slot = W.spin(d, T0, pick(slotOf("cash")))
	check("Cash: Geld steigt um mindestens min", ok and d.money - before >= C.WHEEL[slot].min)
	local k = S.default()
	local kh = k.kh
	W.spin(k, T0, pick(slotOf("kh")))
	check("Know-how +1", k.kh == kh + 1)
	local m = S.default()
	local ok3, _, _, target = W.spin(m, T0, pick(slotOf("mut", "rainbow")))
	check("Rainbow-Mutation auf Turbine 1", ok3 and target == 1 and m.turbines[1].mut == "rainbow" and m.dex.rainbow)
	local full = S.default()
	full.turbines[1].mut = "rainbow"
	local money = full.money
	local ok4, _, _, t4 = W.spin(full, T0, pick(slotOf("mut", "golden")))
	check("voll mutiert: Geld statt Mutation", ok4 and t4 == nil and full.money > money and full.turbines[1].mut == "rainbow")
end

do -- Chancen
	local sum = 0
	for _, p in W.odds() do
		sum += p
	end
	check("Chancen ergeben 100 %", math.abs(sum - 100) < 1e-9)
	check("Rainbow selten (< 2 %)", W.odds()[slotOf("mut", "rainbow")] < 2)
end

do -- Schema
	check("Schema Version 12", S.VERSION >= 12)
	local s = S.sanitize({ spin = { day = 5, extra = 99, acc = -3 } })
	check("sanitize: extra gedeckelt, acc ≥ 0", s.spin.day == 5 and s.spin.extra == C.SPIN_MAX and s.spin.acc == 0)
	check("sanitize: fehlend → Standard", S.sanitize({}).spin.extra == 0)
	local k = S.sanitize({ spin = { extra = 1.5 } })
	check("sanitize: Kommazahl verworfen", k.spin.extra == 0)
end

print(fails == 0 and "ALL PASS" or ("FAILURES: " .. fails))
if fails > 0 then
	error("tests failed")
end
