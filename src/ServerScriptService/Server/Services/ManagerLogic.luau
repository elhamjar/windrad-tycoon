--!strict
-- ManagerLogic: Bauleiter und Werkstattleiter (Original runManagers/buildCandidates/repairMoment,
-- Z. 1673–1716, 1767–1817), auf den Heimatpark reduziert. Reine Logik, offline getestet; ParkService ruft
-- run() mit MGR_HZ auf. Beide halten den Sparmodus ein (spendable); nötige Reparaturen (defekt oder unter
-- MGR_NEEDED) laufen auch im Sparmodus, solange das Geld reicht. Kapital wird nie negativ.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PowerCurve = require(Shared.PowerCurve)
local TurbineEconomy = require(Shared.TurbineEconomy)
local Tech = require(Shared.Tech)
local GoalsLogic = require(script.Parent.GoalsLogic)
local ParkLogic = require(script.Parent.ParkLogic)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data

-- Lage für die Werkstatt: Wind am Park, Strompreis-Faktor, Ereignisse (nur wenn sie den Park treffen).
export type Ctx = {
	wind: number,
	price: number,
	storm: boolean,
	calm: boolean,
	stormSoon: boolean, -- Sturm in weniger als MGR_SOON_S vorhergesagt
}

export type Candidate = { name: string, cost: number, gain: number, buy: () -> () }

local ManagerLogic = {}

-- Kaufoptionen des Bauleiters mit grob geschätztem Mehrertrag je s (Auslastung TYPICAL_LOAD).
function ManagerLogic.candidates(data: Data): { Candidate }
	local out: { Candidate } = {}
	local n = #data.turbines
	local mw = Tech.mw(data, data.gen) * Tech.outMul(data) -- tatsächliche Leistung je Turbine (LiDAR, Feintuning)
	local v = WindConfig.TYPICAL_LOAD * WindConfig.EUR_PER_MWS * GoalsLogic.bonus(data)
	local cap = Tech.gridMw(data, data.cable)
	local e = n * mw * v
	local room = Tech.maxTurbines(data)
	local function level(name: string, kind: TurbineEconomy.UpgradeKind, gain: number)
		local cost = ParkLogic.upgradePrice(data, kind) -- Standort-Baukosten, nicht angebotene Ausbauten = nil
		if cost and gain > 0 then
			table.insert(out, { name = name, cost = cost, gain = gain, buy = function()
				(data :: any)[kind] += 1
			end })
		end
	end
	-- Netz bremst (fast) oder die nächste Turbine passt nicht mehr: der ganze Park hängt daran, Turbinen erst danach
	-- (ohne die zweite Bedingung stünde der Bauleiter bei z. B. 6 × 30 MW an 200 MW für immer still)
	if n * mw > cap * 0.9 or (n < room and (n + 1) * mw > cap) then
		level("Grid connection", "cable", e)
	end
	if n < room and (n + 1) * mw <= cap then
		table.insert(out, { name = "Turbine", cost = TurbineEconomy.turbineCost(n, Tech.costGrowth(data), Tech.costMul(data)), gain = mw * v * (1 - PowerCurve.wakeLoss(n + 1, data.wake)),
			buy = function()
				table.insert(data.turbines, { cond = 100, down = false })
				data.stats.built += 1
			end })
	elseif n >= room and room < WindConfig.MAX_TURBINES then
		level("Land lease", "area", mw * v) -- an Land: Fläche voll, mehr Pacht macht die nächste Turbine möglich
	end
	local shipCost = ParkLogic.shipPrice(data)
	if shipCost and n / data.ships > WindConfig.MGR_SHIP_LOAD then
		table.insert(out, { name = "Maintenance ship", cost = shipCost, gain = e * 0.03, buy = function()
			data.ships += 1
		end })
	end
	local nextGen = WindConfig.GEN_MW[data.gen + 2]
	if nextGen then
		level("Generators", "gen", e * (nextGen / WindConfig.GEN_MW[data.gen + 1] - 1))
	end
	level("Rotors", "rotor", e * 0.08)
	level("Towers", "tower", e * 0.06)
	return out
end

-- Bester Nutzen je Geld; nil, wenn es nichts gibt.
function ManagerLogic.bestBuild(data: Data): Candidate?
	local best: Candidate? = nil
	for _, c in ManagerLogic.candidates(data) do
		if best == nil or c.gain / c.cost > best.gain / best.cost then
			best = c
		end
	end
	return best
end

-- Guter Zeitpunkt für Wartung? Grund, "broken" (nur Nötiges) oder nil (gar nicht: Schiffe kämen nicht raus).
-- Mit Hubschrauber (M6) wird auch im Sturm gearbeitet, dann nur Nötiges. (M7: an Land gibt es keinen Hubschrauber)
function ManagerLogic.repairMoment(ctx: Ctx, heli: boolean?): string?
	if (ctx.storm or ctx.stormSoon) and not heli then
		return nil
	elseif ctx.storm then
		return "broken"
	elseif ctx.calm or ctx.wind < WindConfig.CUT_IN then
		return "calm"
	elseif ctx.price < WindConfig.MGR_CHEAP_PRICE then
		return "cheap power"
	end
	return "broken"
end

-- Ein Manager-Schritt. Liefert eine kurze Meldung für das HUD (letzte Aktion) oder nil.
-- Der Bauleiter spart, wenn das Geld nicht für 2 × Preis reicht (goal = worauf, für das HUD).
function ManagerLogic.run(data: Data, rt: ParkLogic.Runtime, ctx: Ctx): (string?, string?)
	local log: string? = nil
	local goal: string? = nil
	local reserve = 0

	if data.mgr.build == 1 then
		local c = ManagerLogic.bestBuild(data)
		if c then
			if ParkLogic.spendable(data) >= c.cost * WindConfig.MGR_RESERVE then
				data.money -= c.cost
				c.buy()
				log = ("Site manager bought: %s (%d cr)"):format(c.name, c.cost)
			else
				reserve = c.cost * WindConfig.MGR_RESERVE
				goal = ("%s (%d cr)"):format(c.name, c.cost)
			end
		end
	end

	if data.mgr.repair == 1 then
		local why = ManagerLogic.repairMoment(ctx, data.heli > 0)
		if why then
			local mw = Tech.maintMw(data, data.gen) -- Preisgrundlage inkl. Rabatte
			local queued = 0
			for _, job in rt.jobs do
				if not job.active then
					queued += 1
				end
			end
			-- defekte zuerst, dann schlechtester Zustand
			local order: { number } = {}
			for i in data.turbines do
				table.insert(order, i)
			end
			table.sort(order, function(a, b)
				local ta, tb = data.turbines[a], data.turbines[b]
				if ta.down ~= tb.down then
					return ta.down
				end
				if ta.cond ~= tb.cond then
					return ta.cond < tb.cond
				end
				return a < b
			end)
			for _, i in order do
				if queued >= data.ships then
					break -- nicht mehr vorbestellen, als Schiffe frei werden
				end
				local t = data.turbines[i]
				local needed = t.down or t.cond < WindConfig.MGR_NEEDED
				if not rt.jobs[i] and (needed or (t.cond < WindConfig.MGR_OPTIONAL and why ~= "broken")) then
					local cost = ParkLogic.jobPrice(t, mw)
					local affordable = if needed then data.money >= cost else ParkLogic.spendable(data) - reserve >= cost
					if affordable then
						ParkLogic.queueJob(data, rt, i, cost)
						queued += 1
						log = ("Workshop manager: turbine #%d %s (%s)"):format(i, if t.down then "repaired" else "serviced",
							if t.down then "broken" elseif t.cond < WindConfig.MGR_NEEDED then "badly worn" else why)
					elseif needed then
						break -- Geld fehlt: nicht an günstigeren vorbei bestellen
					end
				end
			end
		end
	end
	return log, goal
end

return ManagerLogic
