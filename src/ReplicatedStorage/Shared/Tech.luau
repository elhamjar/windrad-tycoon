--!strict
-- Tech: Wirkung von Forschung, Konzern-Perks und Prestige auf den Heimatpark (Original Z. 543–545, 1165–1190).
-- Reine Logik ohne Instanzen; arbeitet auf jedem Stand mit research/perk/prestige (WindSchema.Data).

local WindConfig = require(script.Parent.Config.WindConfig)
local TurbineEconomy = require(script.Parent.TurbineEconomy)

export type Owner = {
	research: { done: { [string]: boolean }, cur: any }, -- cur: WindSchema.ResearchJob? (Shared kennt WindSchema nicht)
	perk: { [string]: number },
	prestige: number,
	-- M6: Ausbaustufen (WindConfig.EXTRAS)
	lep: number,
	kolk: number,
	cms: number,
	port: number,
	lidar: number,
	soft: number,
	tune: number,
	bat: number,
	-- M7: Standort des aktuellen Parks, dessen Spezialisierung und Pachtstufe, abgelegte Parks (für cux-Spezialisierung)
	site: string?,
	spec: number?,
	area: number?,
	parks: { [string]: any }?,
}

local EXTRA: { [string]: number } = {}
for _, x in WindConfig.EXTRAS do
	EXTRA[x.kind] = x.value
end

local SITES: { [string]: WindConfig.Site } = {}
for _, s in WindConfig.SITES do
	SITES[s.id] = s
end

local Tech = {}

Tech.SITES = SITES

-- M7: Standort (unbekannt oder fehlend: Heimat)
function Tech.site(d: Owner): WindConfig.Site
	return SITES[d.site or ""] or SITES[WindConfig.HOME_SITE]
end

-- M7: Wert der Spezialisierung des aktuellen Parks für `key`, sonst `none`
local function spec(d: Owner, key: string, none: number): number
	if (d.spec or 0) <= 0 then
		return none
	end
	return Tech.site(d).spec[key] or none
end
Tech.spec = spec

-- M7: Cuxhaven-Spezialisierung wirkt in allen Parks (auch wenn der cux-Park gerade abgelegt ist)
local function cuxSpec(d: Owner): boolean
	if d.site == "cux" or d.site == nil then
		return (d.spec or 0) > 0
	end
	local cux = d.parks and d.parks.cux
	return type(cux) == "table" and (tonumber(cux.spec) or 0) > 0
end

-- M7: Baukostenfaktor des Standorts (Turbinen, Schiffe, Ausbauten je Park)
function Tech.buildMul(d: Owner): number
	return Tech.site(d).build
end

-- M7: Turbinen im aktuellen Park höchstens (an Land: Pachtfläche)
function Tech.maxTurbines(d: Owner): number
	if not Tech.site(d).land then
		return WindConfig.MAX_TURBINES
	end
	local area = WindConfig.AREA_MAX
	return math.min(WindConfig.MAX_TURBINES, area[math.clamp(math.floor(d.area or 0), 0, #area - 1) + 1])
end

-- M7: Strompreis-Faktor des Standorts (inkl. Spezialisierung); hour für Kastilien (Solar-Hybrid tagsüber)
function Tech.priceMul(d: Owner, hour: number?): number
	local mul = Tech.site(d).price * spec(d, "price", 1)
	local day = spec(d, "dayPrice", 1)
	if day ~= 1 and hour and hour >= WindConfig.SPEC_HOURS[1] and hour < WindConfig.SPEC_HOURS[2] then
		mul *= day
	end
	return mul
end

-- M7: Anlaufwind und Verschiebung des Nennwinds (Schwachwind-Rotoren)
function Tech.cutIn(d: Owner): number
	return spec(d, "cutIn", WindConfig.CUT_IN)
end

function Tech.ratedShift(d: Owner): number
	return spec(d, "rated", 0)
end

-- M7: Sturm-Verschleiß und Sturm-Ausfallrisiko (Spezialisierungen)
function Tech.stormWearMul(d: Owner): number
	return spec(d, "stormWear", 1)
end

function Tech.stormBreakMul(d: Owner): number
	return spec(d, "stormBreak", 1)
end

-- M7: Anteil abgeregelten Stroms, der bezahlt wird (Pumpspeicher)
function Tech.curtailPay(d: Owner): number
	return spec(d, "curtail", 0)
end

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

-- MW je Turbine (super; an Land kleiner, mit crane weniger klein)
function Tech.mw(d: Owner, gen: number): number
	local land = if Tech.site(d).land then res(d, "crane", WindConfig.LAND_MW) else 1
	return TurbineEconomy.ratedMw(gen) * res(d, "super", 1) * land
end

-- Grundlage der Wartungspreise: MW × Rabatte (recycle, Perk svc) × Standort; an TurbineEconomy.maintCost übergeben
function Tech.maintMw(d: Owner, gen: number): number
	return Tech.mw(d, gen) * res(d, "recycle", 1) * math.max(0, 1 - PERKS.svc.value * Tech.perk(d, "svc"))
		* Tech.site(d).maint * spec(d, "maint", 1)
end

-- Faktor auf die Reparaturdauer (drones, Wartungshafen, √Standort-Wartung, Basis Cuxhaven)
function Tech.timeMul(d: Owner): number
	return res(d, "drones", 1) * math.max(0, 1 - EXTRA.port * d.port) * math.sqrt(Tech.site(d).maint)
		* (if cuxSpec(d) then SITES.cux.spec.time or 1 else 1)
end

-- M6: Wirkung je Stufe einer Ausbau-Art (WindConfig.EXTRAS)
function Tech.extra(kind: string): number
	return EXTRA[kind]
end

-- M6: Faktor auf den Verschleiß (Erosionsschutz, Kolkschutz), auch im Sturm
function Tech.wearMul(d: Owner): number
	return math.max(0, 1 - EXTRA.lep * d.lep) * math.max(0, 1 - EXTRA.kolk * d.kolk) * Tech.site(d).wear * spec(d, "wear", 1)
end

-- M6: Faktor auf die Chance technischer Defekte (Zustandsüberwachung)
function Tech.faultMul(d: Owner): number
	return math.max(0, 1 - EXTRA.cms * d.cms)
end

-- M6: Faktor auf die Erzeugung der Turbinen (LiDAR, Feintuning); M7: Spezialisierung, an Land nachts gedrosselt
function Tech.outMul(d: Owner, hour: number?): number
	local night = hour and Tech.site(d).land and (hour >= WindConfig.NIGHT_FROM or hour < WindConfig.NIGHT_TO)
	return (1 + EXTRA.lidar * d.lidar) * (1 + EXTRA.tune * d.tune) * spec(d, "out", 1)
		* (if night then WindConfig.NIGHT_MUL else 1)
end

-- M6: Faktor auf den Stromerlös (Handelssoftware); M7: × Strompreis des Standorts
function Tech.saleMul(d: Owner, hour: number?): number
	return (1 + EXTRA.soft * d.soft) * Tech.priceMul(d, hour)
end

-- M6: Batterie-Kapazität in MWh (Forschung storage)
function Tech.batteryMwh(d: Owner): number
	return TurbineEconomy.batteryMwh(d.bat) * res(d, "storage", 1)
end

function Tech.gridMw(d: Owner, cable: number): number
	return TurbineEconomy.gridMw(cable) * res(d, "grid", 1) * spec(d, "grid", 1)
end

function Tech.cutOut(d: Owner): number
	return math.max(res(d, "storm", WindConfig.CUT_OUT), spec(d, "cutOut", 0))
end

-- M7: Wasserstoff je MWh (Forschung h2)
function Tech.h2PerMwh(d: Owner): number
	return WindConfig.H2_PER_MWH * res(d, "h2", 1)
end

-- Turbinenpreise: Wachstum (Perk modul) und Rabatt (serial)
function Tech.costGrowth(d: Owner): number
	return WindConfig.COST_GROWTH - PERKS.modul.value * Tech.perk(d, "modul")
end

function Tech.costMul(d: Owner): number
	return res(d, "serial", 1) * Tech.buildMul(d) * spec(d, "turbine", 1)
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
