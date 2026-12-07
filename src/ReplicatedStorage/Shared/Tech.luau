--!strict
-- Tech: Wirkung von Forschung, Konzern-Perks und Prestige auf den Heimatpark (Original Z. 543–545, 1165–1190).
-- Reine Logik ohne Instanzen; arbeitet auf jedem Stand mit research/perk/prestige (WindSchema.Data).

local WindConfig = require(script.Parent.Config.WindConfig)
local TurbineEconomy = require(script.Parent.TurbineEconomy)

export type Owner = {
	research: { done: { [string]: boolean }, cur: any }, -- cur: WindSchema.ResearchJob? (Shared kennt WindSchema nicht)
	perk: { [string]: number },
	prestige: number,
}

local Tech = {}

local RESEARCH: { [string]: WindConfig.Research } = {}
for _, r in WindConfig.RESEARCH do
	RESEARCH[r.id] = r
end
local PERKS: { [string]: WindConfig.Perk } = {}
for _, p in WindConfig.PERKS do
	PERKS[p.id] = p
end
Tech.RESEARCH = RESEARCH
Tech.PERKS = PERKS

function Tech.has(d: Owner, id: string): boolean
	return d.research.done[id] == true
end

function Tech.perk(d: Owner, id: string): number
	return d.perk[id] or 0
end

-- Faktor einer erforschten Technik, sonst `none`
local function res(d: Owner, id: string, none: number): number
	return if Tech.has(d, id) then RESEARCH[id].value else none
end

-- MW je Turbine (super)
function Tech.mw(d: Owner, gen: number): number
	return TurbineEconomy.ratedMw(gen) * res(d, "super", 1)
end

-- Grundlage der Wartungspreise: MW × Rabatte (recycle, Perk svc); an TurbineEconomy.maintCost übergeben
function Tech.maintMw(d: Owner, gen: number): number
	return Tech.mw(d, gen) * res(d, "recycle", 1) * math.max(0, 1 - PERKS.svc.value * Tech.perk(d, "svc"))
end

-- Faktor auf die Reparaturdauer (drones)
function Tech.timeMul(d: Owner): number
	return res(d, "drones", 1)
end

function Tech.gridMw(d: Owner, cable: number): number
	return TurbineEconomy.gridMw(cable) * res(d, "grid", 1)
end

function Tech.cutOut(d: Owner): number
	return res(d, "storm", WindConfig.CUT_OUT)
end

-- Turbinenpreise: Wachstum (Perk modul) und Rabatt (serial)
function Tech.costGrowth(d: Owner): number
	return WindConfig.COST_GROWTH - PERKS.modul.value * Tech.perk(d, "modul")
end

function Tech.costMul(d: Owner): number
	return res(d, "serial", 1)
end

-- Einnahmen-Faktor ohne Erfolge: Prestige, Perks eff/grow, Forschung pitch/trade
function Tech.incomeMul(d: Owner): number
	return (1 + WindConfig.PRESTIGE_BONUS * d.prestige)
		* (1 + PERKS.eff.value * Tech.perk(d, "eff"))
		* (1 + PERKS.grow.value * Tech.perk(d, "grow"))
		* res(d, "pitch", 1)
		* res(d, "trade", 1)
end

-- Forschungsdauer in s (Perk lab)
function Tech.researchSeconds(d: Owner, id: string): number
	return math.ceil(RESEARCH[id].min * 60 * math.max(0, 1 - PERKS.lab.value * Tech.perk(d, "lab")))
end

-- Prestige-Punkte für `earned` in diesem Durchgang (0 unter PRESTIGE_MIN)
function Tech.prestigeGain(earned: number): number
	if earned < WindConfig.PRESTIGE_MIN then
		return 0
	end
	return math.floor(math.sqrt(earned / 1e6))
end

return Tech
