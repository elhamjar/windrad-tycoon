--!strict
-- ParkLogic: Spielregeln des Heimatparks auf dem Spielstand (WindSchema.Data). Reine Logik ohne Instanzen,
-- offline getestet. ParkService ruft sie nach Rate-Limit und Typprüfung auf.
-- * Kauf ×1/×10 bis MAX_TURBINES, Upgrades Rotor/Generator/Turm
-- * Reparatur: ein Team, eine Reparatur zur Zeit; Notreparatur, wenn nichts mehr läuft
-- * tick: Ertrag (Parkeffekt, Netzgrenze), Verschleiß, Ausfall bei 0 %, Reparaturfortschritt
-- * Erste-Minute-Führung: kaufen → reparieren → aufrüsten (data.tutorial 0..3)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local PowerCurve = require(Shared.PowerCurve)
local TurbineEconomy = require(Shared.TurbineEconomy)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data

export type Runtime = {
	repairIndex: number?, -- Turbine, an der das Team gerade arbeitet (bezahlt)
	repairLeft: number, -- Restsekunden
}

local ParkLogic = {}

function ParkLogic.newRuntime(): Runtime
	return { repairIndex = nil, repairLeft = 0 }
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
	return n, TurbineEconomy.costForCount(#data.turbines, n)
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

-- Nächste Reparatur: zuerst die günstigste ausgefallene Turbine, sonst die mit dem schlechtesten Zustand.
-- Reicht das Geld nicht und läuft nichts mehr, greift die Notreparatur. nil = nichts zu tun oder Team belegt.
function ParkLogic.repairQuote(data: Data, rt: Runtime): (number?, number)
	if rt.repairIndex then
		return nil, 0
	end
	local mw = TurbineEconomy.ratedMw(data.gen)
	local best, bestKey = nil, math.huge
	for i, t in data.turbines do
		if t.down or t.cond < 100 then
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
		local index, price = TurbineEconomy.emergencyRepair(data.turbines, mw, data.money, false)
		if index then
			return index, price
		end
	end
	return best, cost
end

function ParkLogic.repair(data: Data, rt: Runtime): (boolean, string)
	if rt.repairIndex then
		return false, "The repair crew is busy."
	end
	local index, price = ParkLogic.repairQuote(data, rt)
	if index == nil then
		return false, "Nothing to repair."
	elseif data.money < price then
		return false, "Not enough money."
	end
	local t = data.turbines[index]
	data.money -= price
	rt.repairIndex = index
	rt.repairLeft = TurbineEconomy.repairTime(t.cond, t.down)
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

-- Für WindSchema.forSave: bezahlte, laufende Reparaturen.
function ParkLogic.repairing(rt: Runtime): { [number]: boolean }
	return if rt.repairIndex then { [rt.repairIndex] = true } else {}
end

-- Ein Takt: liefert den Ertrag je Sekunde (für das HUD).
function ParkLogic.tick(data: Data, rt: Runtime, wind: number, dt: number): number
	local pf = PowerCurve.turbinePf(wind, data.rotor, data.tower)
	local view = table.clone(data.turbines)
	if rt.repairIndex then
		view[rt.repairIndex] = { cond = 0, down = true } -- in Reparatur: steht
	end
	local perSecond = TurbineEconomy.parkIncome(view, TurbineEconomy.ratedMw(data.gen), pf, TurbineEconomy.gridMw(data.cable))
	data.money += perSecond * dt
	data.earned += perSecond * dt

	for i, t in data.turbines do
		if not t.down and i ~= rt.repairIndex then
			t.cond = TurbineEconomy.wear(t.cond, pf, dt)
			if t.cond <= 0 then
				t.down = true
			end
		end
	end

	if rt.repairIndex then
		rt.repairLeft -= dt
		if rt.repairLeft <= 0 then
			local t = data.turbines[rt.repairIndex]
			if t then
				t.cond, t.down = 100, false
			end
			rt.repairIndex, rt.repairLeft = nil, 0
		end
	end
	return perSecond
end

return ParkLogic
