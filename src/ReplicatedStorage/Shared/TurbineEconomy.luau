--!strict
-- TurbineEconomy: Preise, Wartung, Verschleiß, Ertrag des Heimatparks. Reine Logik
-- (Original Z. 1004, 1170, 1174, 1190, 1283–1294, 1300–1316, 1483, 1491).
-- Ohne Standort-, Forschungs- und Perk-Faktoren (alle 1 im Heimatpark von M1), Preis = Normalpreis.

local WindConfig = require(script.Parent.Config.WindConfig)
local PowerCurve = require(script.Parent.PowerCurve)

local TurbineEconomy = {}

export type UpgradeKind = "rotor" | "gen" | "tower" | "cable"
	| "lep" | "kolk" | "cms" | "port" | "heli" | "wake" | "lidar" | "soft" | "tune" | "pv" | "bat" -- M6: WindConfig.EXTRAS
	| "ely" | "area" -- M7
-- Eine Turbine in Reparatur übergibt der Aufrufer als down = true.
type Turbine = { cond: number, down: boolean, ins: boolean?, mut: string? }

local UPGRADE_COSTS: { [string]: { number } } = {
	rotor = WindConfig.ROTOR_COST,
	gen = WindConfig.GEN_COST,
	tower = WindConfig.TOWER_COST,
	cable = WindConfig.CABLE_COST,
}
for _, x in WindConfig.EXTRAS do
	UPGRADE_COSTS[x.kind] = x.cost
end

-- Typprüfung für das Remote BuyUpgrade (und die Liste im Schema).
function TurbineEconomy.isUpgradeKind(kind: unknown): boolean
	return type(kind) == "string" and UPGRADE_COSTS[kind] ~= nil
end

-- Höchststufe einer Ausbau-Art (Anzahl Preise).
function TurbineEconomy.maxLevel(kind: UpgradeKind): number
	return #UPGRADE_COSTS[kind]
end

-- Einspeisegrenze in MW je Kabelstufe; Stufe wird geklemmt.
function TurbineEconomy.gridMw(cableLvl: number): number
	return WindConfig.CABLE_MW[math.clamp(math.floor(cableLvl), 0, #WindConfig.CABLE_MW - 1) + 1]
end

-- Preis der nächsten Turbine, wenn der Park schon `owned` Turbinen hat (wie turbineCost im Original:
-- ein neuer Park startet mit 1 Turbine, die zweite kostet also turbineCost(1) = 400).
-- growth/mul: Perk modul und Forschung serial (Tech.costGrowth/costMul), sonst Normalpreis.
function TurbineEconomy.turbineCost(owned: number, growth: number?, mul: number?): number
	return math.round(WindConfig.BASE_COST * (growth or WindConfig.COST_GROWTH) ^ (owned - 1) * (mul or 1))
end

-- Summe für k weitere Turbinen (Kauf ×1/×10, costN im Original).
function TurbineEconomy.costForCount(have: number, k: number, growth: number?, mul: number?): number
	local total = 0
	for i = 0, k - 1 do
		total += TurbineEconomy.turbineCost(have + i, growth, mul)
	end
	return total
end

function TurbineEconomy.maintCost(cond: number, down: boolean, mw: number): number
	local pct = 100 - cond + (if down then WindConfig.REPAIR_PCT else 0)
	return math.ceil(pct * WindConfig.MAINT_PER_PCT * mw)
end

-- Notreparatur statt Kredit (Kapital nie < 0; im Original darf sie ins Minus, Z. 1174):
-- Läuft keine Turbine und keine Reparatur, kostet die Reparatur der günstigsten Turbine höchstens das
-- vorhandene Geld. Rückgabe: Index und Preis, oder nil, wenn kein Notfall vorliegt.
function TurbineEconomy.emergencyRepair(turbines: { Turbine }, mw: number, money: number, repairing: boolean): (number?, number)
	if repairing then
		return nil, 0
	end
	local best, bestCost = nil, math.huge
	for i, t in turbines do
		if not t.down then
			return nil, 0
		end
		local cost = TurbineEconomy.maintCost(t.cond, true, mw)
		if cost < bestCost then
			best, bestCost = i, cost
		end
	end
	if best == nil then
		return nil, 0
	end
	return best, math.min(bestCost, math.max(0, money))
end

-- Reparaturdauer in s, ein Team, ohne Standort-/Hafen-Faktoren (jobTime im Original).
function TurbineEconomy.repairTime(cond: number, down: boolean): number
	return WindConfig.REPAIR_BASE_S + (100 - cond) * WindConfig.REPAIR_S_PER_PCT
		+ (if down then WindConfig.REPAIR_DOWN_S else 0)
end

-- Zustand nach dt Sekunden Betrieb (0,04 %/s bei Volllast). Bei 0 fällt die Turbine aus (Aufrufer setzt down).
function TurbineEconomy.wear(cond: number, pf: number, dt: number): number
	return math.max(0, cond - dt * WindConfig.WEAR * pf)
end

-- Preis des nächsten Schiffs bei `ships` vorhandenen; nil = Maximum (shipCost, Z. 1495).
function TurbineEconomy.shipCost(ships: number): number?
	if ships >= WindConfig.MAX_SHIPS then
		return nil
	end
	return math.round(WindConfig.SHIP_BASE * WindConfig.SHIP_GROWTH ^ (ships - 1))
end

-- Preis der nächsten Stufe; nil = keine Stufe kaufbar (Höchststufe oder ungültige Stufe).
function TurbineEconomy.upgradeCost(kind: UpgradeKind, lvl: number): number?
	return UPGRADE_COSTS[kind][lvl + 1]
end

-- MW je Turbine; Stufe wird auf den gültigen Bereich geklemmt.
function TurbineEconomy.ratedMw(genLvl: number): number
	return WindConfig.GEN_MW[math.clamp(math.floor(genLvl), 0, #WindConfig.GEN_MW - 1) + 1]
end

-- Erzeugung des Parks in MW (ungedeckelt): Σ mw·pf·(1 − Parkeffekt)·Wirkungsgrad; steerLvl = Wake-Steering.
function TurbineEconomy.parkMw(turbines: { Turbine }, mw: number, pf: number, steerLvl: number?): number
	local wake = 1 - PowerCurve.wakeLoss(#turbines, steerLvl)
	local prod = 0
	for _, t in turbines do
		prod += mw * pf * wake * PowerCurve.efficiency(t.cond, t.down)
	end
	return prod
end

-- M16: Faktor einer Mutation (keine oder unbekannte: 1).
local MUT_MUL: { [string]: number } = {}
for _, m in WindConfig.MUTATIONS do
	MUT_MUL[m.id] = m.mul
end
function TurbineEconomy.mutMul(id: string?): number
	return if id then MUT_MUL[id] or 1 else 1
end

-- M16: Ertragsfaktor aus Mutationen = Mittel der Faktoren aller laufenden Turbinen (keine läuft: 1).
-- Wirkt nach der Netzgrenze (wie ein höherer Wert des Stroms), damit eine Mutation immer spürbar ist.
function TurbineEconomy.mutFactor(turbines: { Turbine }): number
	local sum, n = 0, 0
	for _, t in turbines do
		if not t.down then
			sum += TurbineEconomy.mutMul(t.mut)
			n += 1
		end
	end
	return if n > 0 then sum / n else 1
end

-- Ertrag des Parks je s ohne Batterie und Solar, gedeckelt auf den Netzanschluss.
function TurbineEconomy.parkIncome(turbines: { Turbine }, mw: number, pf: number, gridMw: number): number
	return math.min(TurbineEconomy.parkMw(turbines, mw, pf), gridMw) * WindConfig.EUR_PER_MWS
end

-- Solarfeld: MW zur Spielstunde h (Stufe geklemmt).
function TurbineEconomy.solarMw(pvLvl: number, h: number, storm: boolean): number
	return WindConfig.PV_MW[math.clamp(math.floor(pvLvl), 0, #WindConfig.PV_MW - 1) + 1] * PowerCurve.sun(h, storm)
end

-- Batterie-Kapazität in MWh (Stufe geklemmt), ohne Forschung.
function TurbineEconomy.batteryMwh(batLvl: number): number
	return WindConfig.BAT_MWH[math.clamp(math.floor(batLvl), 0, #WindConfig.BAT_MWH - 1) + 1]
end

-- Elektrolyseur: MW je Stufe (Stufe geklemmt).
function TurbineEconomy.elyMw(elyLvl: number): number
	return WindConfig.ELY_MW[math.clamp(math.floor(elyLvl), 0, #WindConfig.ELY_MW - 1) + 1]
end

-- Energiefluss eines Takts (Z. 1296–1320): H₂ zuerst, wenn er mehr bringt (h2First); Laden bei billigem Preis,
-- Netz bis zur Grenze, Überschuss in die Batterie, dann in den Elektrolyseur, Rest abgeregelt; Entladen bei teurem
-- Preis in die freie Netzkapazität.
-- fixed = Festpreis (Liefervertrag): kein Handel nach Preis, nur Überschuss speichern und bei freiem Netz verkaufen
-- (vermeidet den Nebenbug des Originals, Analyse 2.5c). MW, MWh; 1 MW über eine Spielstunde = 1 MWh.
-- Liefert (eingespeiste MW, neuer Ladestand, MW in den Elektrolyseur, abgeregelte MW).
function TurbineEconomy.flow(prod: number, cap: number, price: number, fixed: boolean, soc: number, batMax: number,
	softLvl: number, dt: number, elyMw: number?, h2First: boolean?): (number, number, number, number)
	soc = math.clamp(soc, 0, math.max(0, batMax))
	local ely = math.max(0, elyMw or 0)
	local toH2 = if h2First then math.min(prod, ely) else 0
	local rest = prod - toH2
	if dt <= 0 or batMax <= 0 then
		local export = math.min(rest, cap)
		local more = math.min(rest - export, ely - toH2)
		return export, soc, toH2 + more, rest - export - more
	end
	local h = dt / WindConfig.HOUR_S
	local rate = batMax / WindConfig.BAT_HOURS -- MW
	local room = (batMax - soc) / (h * WindConfig.BAT_EFF) -- MW, die die Batterie in diesem Takt noch aufnimmt
	local charge = 0
	if not fixed and price < WindConfig.BAT_LOW + WindConfig.BAT_SOFT * softLvl then
		charge = math.min(rest, rate, room)
	end
	local export = math.min(rest - charge, cap)
	charge += math.max(0, math.min(rest - charge - export, rate - charge, room - charge))
	soc += charge * h * WindConfig.BAT_EFF
	local more = math.max(0, math.min(rest - charge - export, ely - toH2))
	local curtailed = math.max(0, rest - charge - export - more)
	if fixed or price > WindConfig.BAT_HIGH - WindConfig.BAT_SOFT * softLvl then
		local out = math.max(0, math.min(rate, soc / h, cap - export))
		export += out
		soc -= out * h
	end
	return export, math.clamp(soc, 0, batMax), toH2 + more, curtailed
end

return TurbineEconomy
