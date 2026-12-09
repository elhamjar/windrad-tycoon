--!strict
-- ParkLogic: Spielregeln des Heimatparks auf dem Spielstand (WindSchema.Data). Reine Logik ohne Instanzen,
-- offline getestet. ParkService ruft sie nach Rate-Limit und Typprüfung auf.
-- * Kauf ×1/×10 bis MAX_TURBINES, Upgrades Rotor/Generator/Turm/Netz, Schiffe, Wartungsvertrag
-- * Wartung (Original Z. 1255–1289): Aufträge werden beim Einstellen bezahlt und warten in der Schlange,
--   bis ein Schiff frei ist; im Sturm bleiben die Schiffe im Hafen. Notreparatur, wenn nichts mehr läuft.
-- * tick: Vertrag bestellt, Schiffe arbeiten, Ertrag (Parkeffekt, Netzgrenze, Tagespreis), Verschleiß
--   (im Sturm mehr und mit Ausfallrisiko), Ausfall bei 0 %
-- * defect: Zufalls-Defekt (Ereignis), abgenutzte Turbinen trifft es öfter
-- * Erste-Minute-Führung: kaufen → reparieren → aufrüsten (data.tutorial 0..3)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PowerCurve = require(Shared.PowerCurve)
local TurbineEconomy = require(Shared.TurbineEconomy)
local Tech = require(Shared.Tech)
local GoalsLogic = require(script.Parent.GoalsLogic)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data

export type Job = {
	left: number, -- Restsekunden Arbeit
	active: boolean, -- ein Schiff arbeitet daran
}

export type Runtime = {
	jobs: { [number]: Job }, -- Turbinen-Index -> bezahlter Auftrag
	inStorm: boolean, -- laufender Sturm trifft den Park (für Erfolg „Sturmfest“)
	stormBroke: boolean, -- … und hat eine Turbine ausfallen lassen
	gridFull: boolean, -- im letzten Takt mehr erzeugt, als das Netz aufnimmt (HUD „Grid limit“)
}

-- Umgebung eines Takts. storm/rng nur für Parks, die Ereignisse schon treffen.
export type Env = {
	wind: number,
	price: number, -- Strompreis-Faktor (dayPrice)
	storm: boolean,
	rng: Random?,
	hour: number?, -- Spielstunde 0..24 für das Solarfeld (fehlt: keine Sonne)
	h2Price: number?, -- M7: cr je kg (fehlt: Mittelwert)
	boost: number?, -- M16: Wind Rush × Freunde-Bonus (fehlt: 1)
}

type Turbine = WindSchema.Turbine

-- Preis eines Auftrags: versicherte Ausfälle kosten nur INS_PAY (jobCost, Z. 1182).
local function jobPrice(t: Turbine, maintMw: number): number
	local cost = TurbineEconomy.maintCost(t.cond, t.down, maintMw)
	return if t.down and t.ins then math.ceil(cost * WindConfig.INS_PAY) else cost
end

-- Turbine fällt aus; mit aktiver Versicherung (Wartezeit vorbei) ist der Schaden gedeckt.
local function breakDown(data: Data, t: Turbine)
	t.down = true
	t.ins = if data.insOn and data.insWait <= 0 then true else nil
end

local ParkLogic = {}

ParkLogic.jobPrice = jobPrice -- auch für den Werkstattleiter

function ParkLogic.newRuntime(): Runtime
	return { jobs = {}, inStorm = false, stormBroke = false, gridFull = false }
end

local function advanceTutorial(data: Data, step: number)
	if data.tutorial == step then
		data.tutorial = step + 1
	end
end

-- Wie viele Turbinen ein Kauf von `count` bringt (×10 kauft nur, was noch Platz hat) und was er kostet.
function ParkLogic.buyQuote(data: Data, count: number): (number, number)
	local n = math.min(count, Tech.maxTurbines(data) - #data.turbines)
	if n <= 0 then
		return 0, 0
	end
	return n, TurbineEconomy.costForCount(#data.turbines, n, Tech.costGrowth(data), Tech.costMul(data))
end

function ParkLogic.buy(data: Data, count: number): (boolean, string)
	local n, cost = ParkLogic.buyQuote(data, count)
	if n == 0 then
		return false, "Your park is full."
	elseif data.money < cost then
		return false, "Not enough money."
	end
	data.money -= cost
	for _ = 1, n do
		table.insert(data.turbines, { cond = 100, down = false })
	end
	data.stats.built += n
	advanceTutorial(data, 0)
	return true, ""
end

-- Nächster Auftrag: zuerst die günstigste ausgefallene Turbine ohne Auftrag, sonst die mit dem schlechtesten Zustand.
-- Reicht das Geld nicht und läuft nichts mehr (kein Auftrag offen), greift die Notreparatur.
-- nil = nichts zu tun.
function ParkLogic.repairQuote(data: Data, rt: Runtime): (number?, number)
	local mw = Tech.maintMw(data, data.gen) -- Preisgrundlage inkl. Rabatte
	local best, bestKey = nil, math.huge
	for i, t in data.turbines do
		if not rt.jobs[i] and (t.down or t.cond < 100) then
			-- ausgefallene vor verschlissenen; darin der günstigste bzw. schlechteste Zustand
			local key = if t.down then jobPrice(t, mw) - 1e18 else t.cond
			if key < bestKey then
				best, bestKey = i, key
			end
		end
	end
	if best == nil then
		return nil, 0
	end
	local t = data.turbines[best]
	local cost = jobPrice(t, mw)
	if data.money < cost then
		local index, price = TurbineEconomy.emergencyRepair(data.turbines, mw, data.money, next(rt.jobs) ~= nil)
		if index then
			return index, price
		end
	end
	return best, cost
end

local function queueJob(data: Data, rt: Runtime, index: number, price: number)
	local t = data.turbines[index]
	data.money -= price
	rt.jobs[index] = { left = TurbineEconomy.repairTime(t.cond, t.down) * Tech.timeMul(data), active = false }
end
ParkLogic.queueJob = queueJob -- für den Werkstattleiter (ManagerLogic); Geld prüft der Aufrufer

function ParkLogic.repair(data: Data, rt: Runtime): (boolean, string)
	local index, price = ParkLogic.repairQuote(data, rt)
	if index == nil then
		return false, "Nothing to repair."
	elseif data.money < price then
		return false, "Not enough money."
	end
	queueJob(data, rt, index, price)
	advanceTutorial(data, 1)
	return true, ""
end

local PARK_KIND: { [string]: boolean } = {}
for _, key in WindConfig.PARK_FIELDS do
	PARK_KIND[key] = true
end

-- M7: an diesem Standort kaufbar? (Hubschrauber/Kolkschutz nur auf See, Pacht nur an Land)
function ParkLogic.offered(data: Data, kind: string): boolean
	local land = Tech.site(data).land
	return not (land and WindConfig.SEA_ONLY[kind]) and not (not land and WindConfig.LAND_ONLY[kind])
end

-- Preis der nächsten Stufe am aktuellen Standort; nil = nicht kaufbar (Höchststufe oder nicht angeboten).
-- kind "spec": Spezialisierung des Standorts (eine Stufe). Ausbauten je Park × Baukosten des Standorts (Pacht × areaMul).
function ParkLogic.upgradePrice(data: Data, kind: string): number?
	if kind == "spec" then
		return if data.spec == 0 then Tech.site(data).spec.cost else nil
	elseif not TurbineEconomy.isUpgradeKind(kind) or not ParkLogic.offered(data, kind) then
		return nil
	end
	local cost = TurbineEconomy.upgradeCost(kind :: TurbineEconomy.UpgradeKind, (data :: any)[kind])
	if cost and PARK_KIND[kind] then
		cost = math.round(cost * Tech.buildMul(data) * (if kind == "area" then Tech.site(data).areaMul or 1 else 1))
	end
	return cost
end

function ParkLogic.upgrade(data: Data, kind: string): (boolean, string)
	if kind ~= "spec" and TurbineEconomy.isUpgradeKind(kind) and not ParkLogic.offered(data, kind) then
		return false, "Not available at this site."
	end
	local cost = ParkLogic.upgradePrice(data, kind)
	if cost == nil then
		return false, "Already at max level."
	elseif data.money < cost then
		return false, "Not enough money."
	end
	data.money -= cost;
	(data :: any)[kind] += 1
	advanceTutorial(data, 2)
	return true, ""
end

-- M7: Schiffe (an Land Servicewagen) × Baukosten des Standorts
function ParkLogic.shipPrice(data: Data): number?
	local cost = TurbineEconomy.shipCost(data.ships)
	return cost and math.round(cost * Tech.buildMul(data))
end

function ParkLogic.buyShip(data: Data): (boolean, string)
	local cost = ParkLogic.shipPrice(data)
	if cost == nil then
		return false, "You already have the maximum number of ships."
	elseif data.money < cost then
		return false, "Not enough money."
	end
	data.money -= cost
	data.ships += 1
	return true, ""
end

-- Erster Aufruf kauft den Vertrag, danach an/pausiert (Z. 1825–1826).
function ParkLogic.toggleContract(data: Data): (boolean, string)
	if data.contract then
		data.contractOn = not data.contractOn
		return true, ""
	elseif data.money < WindConfig.CONTRACT_COST then
		return false, "Not enough money."
	end
	data.money -= WindConfig.CONTRACT_COST
	data.contract, data.contractOn = true, true
	return true, ""
end

-- M6: Versicherung an/aus (kein Kaufpreis, nur laufende Prämie). Einschalten startet die Wartezeit neu.
function ParkLogic.toggleInsurance(data: Data): (boolean, string)
	data.insOn = not data.insOn
	data.insWait = if data.insOn then WindConfig.INS_WAIT_S else 0
	return true, ""
end

-- Prämie je s: Nennleistung · EUR_PER_MWS · INS_RATE (Z. 1340).
function ParkLogic.insPremium(data: Data): number
	return #data.turbines * Tech.mw(data, data.gen) * WindConfig.EUR_PER_MWS * WindConfig.INS_RATE
end

-- M6: Stromlieferverträge. Angebote je PPA_WINDOW_S-Fenster aus der Server-Uhr, für alle Spieler gleich.
export type PpaOffer = { kind: string, name: string, f: number, secs: number }

-- Fester Pseudozufall 0..1 aus Fenster und Platz (reine Funktion, keine Roblox-Typen)
local function hash01(window: number, slot: number): number
	local x = math.sin(window * 12.9898 + slot * 78.233) * 43758.5453
	return x - math.floor(x)
end

function ParkLogic.ppaOffers(now: number): { PpaOffer }
	local window = now // WindConfig.PPA_WINDOW_S
	local out: { PpaOffer } = {}
	for i, k in WindConfig.PPA_KINDS do
		local f = math.round((k.lo + (k.hi - k.lo) * hash01(window, i)) * 100) / 100
		table.insert(out, { kind = k.id, name = k.name, f = f, secs = k.days * 24 * WindConfig.HOUR_S })
	end
	return out
end

-- Abschlussgebühr: PPA_FEE des typischen Erlöses über die Laufzeit, mindestens PPA_FEE_MIN.
function ParkLogic.ppaFee(data: Data, offer: PpaOffer): number
	return math.max(WindConfig.PPA_FEE_MIN, math.round(GoalsLogic.typicalEps(data) * offer.secs * offer.f * WindConfig.PPA_FEE))
end

-- seenF: Preis, den der Client angezeigt hat; wechselt das Angebot gerade (neues Fenster), wird nichts unterschrieben.
function ParkLogic.signPpa(data: Data, index: number, now: number, seenF: number?): (boolean, string)
	local offer = ParkLogic.ppaOffers(now)[index]
	if offer == nil then
		return false, "Unknown offer."
	elseif seenF ~= nil and math.abs(seenF - offer.f) > 0.005 then -- Toleranz: f läuft als JSON-Zahl zum Client
		return false, "The offers have just changed. Please check again."
	elseif data.ppa and now < data.ppa.untilAt then
		return false, "You already have a power contract."
	end
	local fee = ParkLogic.ppaFee(data, offer)
	if data.money < fee then
		return false, "Not enough money."
	end
	data.money -= fee
	data.ppa = { kind = offer.kind, f = offer.f, untilAt = now + offer.secs }
	return true, ""
end

-- Abgelaufenen Vertrag beenden; liefert den Namen für die Meldung oder nil.
function ParkLogic.ppaEnd(data: Data, now: number): string?
	local ppa = data.ppa
	if ppa == nil or now < ppa.untilAt then
		return nil
	end
	data.ppa = nil
	for _, k in WindConfig.PPA_KINDS do
		if k.id == ppa.kind then
			return k.name
		end
	end
	return "Power contract"
end

-- Manager einstellen (kostet MGR_COST), danach an/pausiert (Original Z. 1856).
function ParkLogic.toggleManager(data: Data, kind: "build" | "repair"): (boolean, string)
	if data.mgr[kind] ~= 0 then
		data.mgr[kind] = if data.mgr[kind] == 1 then 2 else 1
		return true, ""
	end
	local cost = WindConfig.MGR_COST[kind]
	if data.money < cost then
		return false, "Not enough money."
	end
	data.money -= cost
	data.mgr[kind] = 1
	return true, ""
end

-- Sparmodus an: Ziel = jetziger Kontostand (Manager rühren ihn nicht an); aus: Ziel verfällt.
-- shortcut: kein frei eingebbares Ziel wie im Original, bei Bedarf Remote mit Zahl ergänzen.
function ParkLogic.toggleSaving(data: Data): (boolean, string)
	if data.saving.on then
		data.saving = { on = false, target = 0 }
	else
		data.saving = { on = true, target = math.clamp(math.floor(data.money), 0, WindConfig.SAVING_MAX) }
	end
	return true, ""
end

-- Was Manager ausgeben dürfen (spendable, Original Z. 1673).
function ParkLogic.spendable(data: Data): number
	return data.money - (if data.saving.on then data.saving.target else 0)
end

-- Gleitender Durchschnitt der Einnahmen (für den Offline-Ertrag), in jedem Takt.
function ParkLogic.trackAverage(data: Data, perSecond: number, dt: number)
	data.avgEps += (perSecond - data.avgEps) * math.min(1, dt / WindConfig.AVG_TAU_S)
end

-- Offline-Ertrag beim Laden (Entscheidung 5): avgEps × min(Abwesenheit, OFFLINE_MAX_S) × OFFLINE_RATE.
-- Ohne Verschleiß, Ereignisse und Manager. Setzt lastSeen auf jetzt, damit ein zweites Laden nichts mehr gibt.
-- Liefert (Gutschrift, angerechnete Sekunden); (0, 0) bei neuem Spielstand oder kurzer Abwesenheit.
function ParkLogic.offline(data: Data, now: number): (number, number)
	local last = data.lastSeen
	data.lastSeen = math.max(last, now)
	local away = now - last
	if last <= 0 or away < WindConfig.OFFLINE_MIN_S then
		return 0, 0
	end
	local secs = math.min(away, WindConfig.OFFLINE_MAX_S)
	local gain = math.floor((data.avgEps + ParkLogic.awaySum(data)) * secs * WindConfig.OFFLINE_RATE)
	data.money += gain
	data.earned += gain
	return gain, secs
end

-- M7: Summe der Durchschnittseinnahmen der Parks an anderen Standorten (je s, ohne Abschlag)
function ParkLogic.awaySum(data: Data): number
	local sum = 0
	for _, park in data.parks do
		sum += park.avgEps or 0
	end
	return sum
end

-- M7: Parks an anderen Standorten laufen mit ihrem Durchschnitt × AWAY_RATE weiter (ohne Verschleiß und Ereignisse).
-- Liefert den Ertrag je s.
function ParkLogic.awayTick(data: Data, dt: number): number
	local eps = ParkLogic.awaySum(data) * WindConfig.AWAY_RATE
	data.money += eps * dt
	data.earned += eps * dt
	return eps
end

-- M7: Wasserstoff verkaufen (alles, zum aktuellen Preis × Einnahmen-Faktor).
function ParkLogic.sellH2(data: Data, price: number): (boolean, string, number)
	local kg = math.floor(data.h2)
	if kg <= 0 then
		return false, "No hydrogen in storage.", 0
	end
	local gain = math.floor(kg * price * GoalsLogic.bonus(data))
	data.h2 -= kg
	data.money += gain
	data.earned += gain
	return true, "", gain
end

-- Für WindSchema.forSave: alle bezahlten Aufträge (wartend oder in Arbeit).
function ParkLogic.repairing(rt: Runtime): { [number]: boolean }
	local set = {}
	for i in rt.jobs do
		set[i] = true
	end
	return set
end

-- Park-Übersicht (HUD): ein Zeichen je Turbine. r = in Reparatur, q = wartet auf ein Schiff, d = defekt,
-- w = verschlissen (< 40 %), o = in Ordnung. Ein String statt JSON: klein genug für 500 Turbinen.
function ParkLogic.statusCodes(data: Data, rt: Runtime): string
	local codes = table.create(#data.turbines)
	for i, t in data.turbines do
		local job = rt.jobs[i]
		codes[i] = if job and job.active then "r" elseif job then "q" elseif t.down then "d" elseif t.cond < 40 then "w" else "o"
	end
	return table.concat(codes)
end

-- Für das HUD: Schiffe im Einsatz, wartende Aufträge, Restzeit des nächsten fertigen Auftrags.
function ParkLogic.jobSummary(rt: Runtime): (number, number, number)
	local active, queued, soonest = 0, 0, math.huge
	for _, job in rt.jobs do
		if job.active then
			active += 1
			soonest = math.min(soonest, job.left)
		else
			queued += 1
		end
	end
	return active, queued, if soonest == math.huge then 0 else soonest
end

-- Zufalls-Defekt: eine zufällige Turbine fällt mit Wahrscheinlichkeit 1,2 − Zustand/100 aus.
-- Turbinen, an denen gerade gearbeitet wird, sind sicher. Liefert den Index oder nil.
function ParkLogic.defect(data: Data, rt: Runtime, rng: Random): number?
	local n = #data.turbines
	if n == 0 then
		return nil
	end
	local i = math.clamp(math.floor(rng:NextNumber() * n) + 1, 1, n)
	local t = data.turbines[i]
	local job = rt.jobs[i]
	if not t.down and not (job and job.active) and rng:NextNumber() < (1.2 - t.cond / 100) * Tech.faultMul(data) then
		breakDown(data, t)
		return i
	end
	return nil
end

-- Ein Takt: liefert den Ertrag je Sekunde (für das HUD), die im Sturm ausgefallenen Turbinen und ob die
-- Versicherung mangels Geld geendet hat.
function ParkLogic.tick(data: Data, rt: Runtime, env: Env, dt: number): (number, { number }, boolean)
	local mw = Tech.mw(data, data.gen)
	local maintMw = Tech.maintMw(data, data.gen)

	-- Versicherungsprämie zuerst; reicht das Geld nicht, endet der Schutz (Kapital nie < 0)
	local lapsed = false
	if data.insOn then
		local premium = ParkLogic.insPremium(data) * dt
		if data.money >= premium then
			data.money -= premium
			data.insWait = math.max(0, data.insWait - dt)
		else
			data.insOn, data.insWait, lapsed = false, 0, true
		end
	end

	-- Vertrag stellt Aufträge ein (mit Aufpreis, nur wenn das Geld reicht), dann bekommen wartende Aufträge Schiffe
	if data.contract and data.contractOn then
		for i, t in data.turbines do
			if not rt.jobs[i] and (t.down or t.cond < WindConfig.CONTRACT_AT) then
				local price = math.ceil(jobPrice(t, maintMw) * WindConfig.CONTRACT_FEE)
				if data.money >= price then
					queueJob(data, rt, i, price)
				end
			end
		end
	end
	local busy = 0
	for _, job in rt.jobs do
		if job.active then
			busy += 1
		end
	end
	for i = 1, #data.turbines do -- nach Index, damit die Reihenfolge fest ist
		local job = rt.jobs[i]
		if busy >= data.ships then
			break
		end
		if job and not job.active then
			job.active = true
			busy += 1
		end
	end

	local pf = PowerCurve.turbinePf(env.wind, data.rotor, data.tower, Tech.cutOut(data), Tech.cutIn(data), Tech.ratedShift(data))
	local view = table.clone(data.turbines)
	for i, job in rt.jobs do
		if job.active then
			view[i] = { cond = 0, down = true } -- in Arbeit: steht
		end
	end
	-- Erzeugung (Turbinen + Solar) → H₂/Batterie/Netz; mit Liefervertrag Festpreis statt Tagespreis
	local prod = TurbineEconomy.parkMw(view, mw, pf, data.wake) * Tech.outMul(data, env.hour)
		+ TurbineEconomy.solarMw(data.pv, env.hour or 0, env.storm)
	local ppa = data.ppa
	local sellPrice = if ppa then ppa.f else env.price
	local cap = Tech.gridMw(data, data.cable)
	rt.gridFull = prod > cap
	local saleMul = Tech.saleMul(data, env.hour)
	local h2PerMwh = Tech.h2PerMwh(data)
	-- H₂ zuerst, wenn eine MWh als Wasserstoff mehr bringt als im Netz (Bonus wirkt auf beides)
	local h2First = h2PerMwh * (env.h2Price or WindConfig.H2_PRICE.mid)
		> WindConfig.EUR_PER_MWS * WindConfig.HOUR_S * sellPrice * saleMul
	local export, soc, toH2, curtailed = TurbineEconomy.flow(prod, cap, sellPrice, ppa ~= nil, data.soc,
		Tech.batteryMwh(data), data.soft, dt, TurbineEconomy.elyMw(data.ely), h2First)
	data.soc = soc
	data.h2 = math.min(WindConfig.MAX_H2, data.h2 + toH2 * dt / WindConfig.HOUR_S * h2PerMwh)
	local paid = export + curtailed * Tech.curtailPay(data) -- Pumpspeicher bezahlt Abgeregeltes anteilig
	local perSecond = paid * WindConfig.EUR_PER_MWS * sellPrice * saleMul * GoalsLogic.bonus(data)
		* TurbineEconomy.mutFactor(view) * (env.boost or 1)
	data.money += perSecond * dt
	data.earned += perSecond * dt

	local broken: { number } = {}
	local rng = env.rng
	local storm = env.storm and rng ~= nil
	local wearMul = Tech.wearMul(data)
	local stormWear = WindConfig.STORM_WEAR * wearMul * Tech.stormWearMul(data)
	local stormBreak = WindConfig.STORM_BREAK * Tech.stormBreakMul(data)
	for i, t in data.turbines do
		local job = rt.jobs[i]
		if not t.down and not (job and job.active) then
			t.cond = TurbineEconomy.wear(t.cond, pf * wearMul, dt)
			if storm then
				t.cond = math.max(0, t.cond - dt * stormWear)
				if (rng :: Random):NextNumber() < dt * stormBreak * (1.1 - t.cond / 100) then
					breakDown(data, t)
					table.insert(broken, i)
				end
			end
			if t.cond <= 0 and not t.down then
				breakDown(data, t)
				rt.stormBroke = rt.stormBroke or storm
			end
		end
	end

	-- Sturm ohne Ausfall überstanden (stats.storms, Original Z. 1428)
	if storm then
		rt.inStorm = true
		rt.stormBroke = rt.stormBroke or #broken > 0
	elseif rt.inStorm then
		if not rt.stormBroke then
			data.stats.storms += 1
		end
		rt.inStorm, rt.stormBroke = false, false
	end

	-- Schiffe arbeiten (im Sturm nur mit Hubschrauber, dann mit halbem Tempo)
	local speed = if not env.storm then 1 elseif data.heli > 0 then Tech.extra("heli") else 0
	if speed > 0 then
		for i, job in rt.jobs do
			if job.active then
				job.left -= dt * speed
				if job.left <= 0 then
					local t = data.turbines[i]
					if t then
						t.cond, t.down, t.ins = 100, false, nil
						data.stats.repairs += 1
					end
					rt.jobs[i] = nil
				end
			end
		end
	end
	return perSecond, broken, lapsed
end

-- M7: Standort wechseln (Entscheidung 1). Nicht, solange Aufträge laufen oder warten (sonst wären bezahlte Reparaturen
-- durch Hin- und Herreisen sofort fertig). Der aktuelle Park wird abgelegt, der Park am Ziel geholt oder neu angelegt
-- (eine Turbine, Netz nach Perk netz). Prüft Freischaltung; der Aufrufer baut danach Laufzeit und Modelle neu.
function ParkLogic.canLeave(data: Data, rt: Runtime, siteId: string): (boolean, string)
	if Tech.SITES[siteId] == nil then
		return false, "Unknown site."
	elseif not data.sites[siteId] then
		return false, "This site is not unlocked yet."
	elseif data.site == siteId then
		return false, "You are already here."
	elseif next(rt.jobs) ~= nil then
		return false, "Your crews are still working. Travel when the repairs are done."
	end
	return true, ""
end

function ParkLogic.enterSite(data: Data, rt: Runtime, siteId: string): (boolean, string)
	local ok, message = ParkLogic.canLeave(data, rt, siteId)
	if not ok then
		return false, message
	end
	data.parks[data.site] = WindSchema.parkOf(data)
	local park = data.parks[siteId] or WindSchema.parkOf(ParkLogic.freshPark(data))
	data.parks[siteId] = nil
	for _, key in WindConfig.PARK_FIELDS do
		(data :: any)[key] = park[key]
	end
	data.site = siteId
	return true, ""
end

-- M7: neuer Park (eine Turbine; Netzanschluss nach Perk netz, Pacht 0)
function ParkLogic.freshPark(data: Data): Data
	local fresh = WindSchema.default()
	fresh.cable = math.min(Tech.PERKS.netz.value * Tech.perk(data, "netz"), #WindConfig.CABLE_COST)
	return fresh
end

-- Schiffe stehen im Sturm still (ohne Hubschrauber)?
function ParkLogic.shipsHeld(data: Data, storm: boolean): boolean
	return storm and data.heli == 0
end

return ParkLogic
