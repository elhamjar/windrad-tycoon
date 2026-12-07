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
}

-- Umgebung eines Takts. storm/rng nur für Parks, die Ereignisse schon treffen.
export type Env = {
	wind: number,
	price: number, -- Strompreis-Faktor (dayPrice)
	storm: boolean,
	rng: Random?,
}

local ParkLogic = {}

function ParkLogic.newRuntime(): Runtime
	return { jobs = {}, inStorm = false, stormBroke = false }
end

local function advanceTutorial(data: Data, step: number)
	if data.tutorial == step then
		data.tutorial = step + 1
	end
end

-- Wie viele Turbinen ein Kauf von `count` bringt (×10 kauft nur, was noch Platz hat) und was er kostet.
function ParkLogic.buyQuote(data: Data, count: number): (number, number)
	local n = math.min(count, WindConfig.MAX_TURBINES - #data.turbines)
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
			local key = if t.down then TurbineEconomy.maintCost(t.cond, true, mw) - 1e18 else t.cond
			if key < bestKey then
				best, bestKey = i, key
			end
		end
	end
	if best == nil then
		return nil, 0
	end
	local t = data.turbines[best]
	local cost = TurbineEconomy.maintCost(t.cond, t.down, mw)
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

function ParkLogic.upgrade(data: Data, kind: TurbineEconomy.UpgradeKind): (boolean, string)
	local cost = TurbineEconomy.upgradeCost(kind, data[kind])
	if cost == nil then
		return false, "Already at max level."
	elseif data.money < cost then
		return false, "Not enough money."
	end
	data.money -= cost
	data[kind] += 1
	advanceTutorial(data, 2)
	return true, ""
end

function ParkLogic.buyShip(data: Data): (boolean, string)
	local cost = TurbineEconomy.shipCost(data.ships)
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
	local gain = math.floor(data.avgEps * secs * WindConfig.OFFLINE_RATE)
	data.money += gain
	data.earned += gain
	return gain, secs
end

-- Für WindSchema.forSave: alle bezahlten Aufträge (wartend oder in Arbeit).
function ParkLogic.repairing(rt: Runtime): { [number]: boolean }
	local set = {}
	for i in rt.jobs do
		set[i] = true
	end
	return set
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
	if not t.down and not (job and job.active) and rng:NextNumber() < 1.2 - t.cond / 100 then
		t.down = true
		return i
	end
	return nil
end

-- Ein Takt: liefert den Ertrag je Sekunde (für das HUD) und die im Sturm ausgefallenen Turbinen.
function ParkLogic.tick(data: Data, rt: Runtime, env: Env, dt: number): (number, { number })
	local mw = Tech.mw(data, data.gen)
	local maintMw = Tech.maintMw(data, data.gen)

	-- Vertrag stellt Aufträge ein (mit Aufpreis, nur wenn das Geld reicht), dann bekommen wartende Aufträge Schiffe
	if data.contract and data.contractOn then
		for i, t in data.turbines do
			if not rt.jobs[i] and (t.down or t.cond < WindConfig.CONTRACT_AT) then
				local price = math.ceil(TurbineEconomy.maintCost(t.cond, t.down, maintMw) * WindConfig.CONTRACT_FEE)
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

	local pf = PowerCurve.turbinePf(env.wind, data.rotor, data.tower, Tech.cutOut(data))
	local view = table.clone(data.turbines)
	for i, job in rt.jobs do
		if job.active then
			view[i] = { cond = 0, down = true } -- in Arbeit: steht
		end
	end
	local perSecond = TurbineEconomy.parkIncome(view, mw, pf, Tech.gridMw(data, data.cable)) * env.price
		* GoalsLogic.bonus(data)
	data.money += perSecond * dt
	data.earned += perSecond * dt

	local broken: { number } = {}
	local rng = env.rng
	local storm = env.storm and rng ~= nil
	for i, t in data.turbines do
		local job = rt.jobs[i]
		if not t.down and not (job and job.active) then
			t.cond = TurbineEconomy.wear(t.cond, pf, dt)
			if storm then
				t.cond = math.max(0, t.cond - dt * WindConfig.STORM_WEAR)
				if (rng :: Random):NextNumber() < dt * WindConfig.STORM_BREAK * (1.1 - t.cond / 100) then
					t.down = true
					table.insert(broken, i)
				end
			end
			if t.cond <= 0 and not t.down then
				t.down = true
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

	-- Schiffe arbeiten (im Sturm nicht: ohne Hubschrauber bleiben sie im Hafen)
	if not env.storm then
		for i, job in rt.jobs do
			if job.active then
				job.left -= dt
				if job.left <= 0 then
					local t = data.turbines[i]
					if t then
						t.cond, t.down = 100, false
						data.stats.repairs += 1
					end
					rt.jobs[i] = nil
				end
			end
		end
	end
	return perSecond, broken
end

return ParkLogic
