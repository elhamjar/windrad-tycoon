--!strict
-- TurbineEconomy: Preise, Wartung, Verschleiß, Ertrag des Heimatparks. Reine Logik
-- (Original Z. 1004, 1170, 1174, 1190, 1283–1294, 1300–1316, 1483, 1491).
-- Ohne Standort-, Forschungs- und Perk-Faktoren (alle 1 im Heimatpark von M1), Preis = Normalpreis.

local WindConfig = require(script.Parent.Config.WindConfig)
local PowerCurve = require(script.Parent.PowerCurve)

local TurbineEconomy = {}

export type UpgradeKind = "rotor" | "gen" | "tower" | "cable"
-- Eine Turbine in Reparatur übergibt der Aufrufer als down = true.
type Turbine = { cond: number, down: boolean }

local UPGRADE_COSTS: { [string]: { number } } = {
	rotor = WindConfig.ROTOR_COST,
	gen = WindConfig.GEN_COST,
	tower = WindConfig.TOWER_COST,
	cable = WindConfig.CABLE_COST,
}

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

-- Ertrag des Parks je s: Σ mw·pf·(1 − Parkeffekt)·Wirkungsgrad, gedeckelt auf den Netzanschluss.
function TurbineEconomy.parkIncome(turbines: { Turbine }, mw: number, pf: number, gridMw: number): number
	local wake = 1 - PowerCurve.wakeLoss(#turbines)
	local prod = 0
	for _, t in turbines do
		prod += mw * pf * wake * PowerCurve.efficiency(t.cond, t.down)
	end
	return math.min(prod, gridMw) * WindConfig.EUR_PER_MWS
end

return TurbineEconomy
