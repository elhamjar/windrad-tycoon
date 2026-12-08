--!strict
-- TechLogic: Forschung (ein Laborplatz), Konzernzentrale (Perks mit Know-how), Repowering und Autopilot
-- (Original Z. 1356–1366, 1514–1535, 546, 2400–2422). Reine Logik ohne Instanzen, offline getestet.
-- Zeit = os.time (Unix-Sekunden, Server): Forschung läuft auch offline weiter und wird beim Laden fertig.
-- Kapital wird nie negativ; Repowering löscht nichts, was Geld wert wäre, außer dem Park selbst.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Tech = require(Shared.Tech)
local GoalsLogic = require(script.Parent.GoalsLogic)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data

local TechLogic = {}

function TechLogic.available(data: Data, id: string): boolean
	local r = Tech.RESEARCH[id]
	return r ~= nil and not Tech.has(data, id) and (r.req == nil or Tech.has(data, r.req :: string))
end

function TechLogic.startResearch(data: Data, id: string, now: number): (boolean, string)
	local r = Tech.RESEARCH[id]
	if r == nil then
		return false, "Unknown research."
	elseif Tech.has(data, id) then
		return false, "Already researched."
	elseif not TechLogic.available(data, id) then
		return false, ("Needs %s first."):format(Tech.RESEARCH[r.req :: string].name)
	elseif data.research.cur then
		return false, "The lab is busy."
	elseif data.money < r.cost then
		return false, "Not enough money."
	end
	data.money -= r.cost
	data.research.cur = { id = id, untilAt = now + Tech.researchSeconds(data, id) }
	return true, ""
end

-- Laufende Forschung abschließen, wenn fällig. Liefert den Namen für die Meldung oder nil.
function TechLogic.finishResearch(data: Data, now: number): string?
	local cur = data.research.cur
	if cur == nil or now < cur.untilAt then
		return nil
	end
	data.research.cur = nil
	data.research.done[cur.id] = true
	return Tech.RESEARCH[cur.id].name
end

function TechLogic.perkCost(data: Data, id: string): number?
	local p = Tech.PERKS[id]
	return p and p.cost[Tech.perk(data, id) + 1]
end

function TechLogic.buyPerk(data: Data, id: string): (boolean, string)
	local p = Tech.PERKS[id]
	if p == nil then
		return false, "Unknown perk."
	end
	local cost = TechLogic.perkCost(data, id)
	if cost == nil then
		return false, "Already at max level."
	elseif p.req and Tech.perk(data, p.req :: string) == 0 then
		return false, ("Needs %s first."):format(Tech.PERKS[p.req :: string].name)
	elseif data.kh < cost then
		return false, "Not enough know-how."
	end
	data.kh -= cost
	data.perk[id] = Tech.perk(data, id) + 1
	return true, ""
end

-- M7: nächster freizuschaltender Standort der Reihe (See/Land); ist sie voll, der anderen; nil = alle frei.
function TechLogic.nextSite(data: Data, land: boolean): string?
	local best: WindConfig.Site? = nil
	for pass = 1, 2 do
		local wantLand = if pass == 1 then land else not land
		for _, s in WindConfig.SITES do
			if s.land == wantLand and not data.sites[s.id] and (best == nil or s.unlock < best.unlock) then
				best = s
			end
		end
		if best then
			return best.id
		end
	end
	return nil
end

-- M7: Reihe für den Autopiloten: der günstigere nächste Standort (Freischaltpreis des Originals)
function TechLogic.autoLine(data: Data): boolean
	-- nextSite fällt auf die andere Reihe zurück; entscheidend ist, ob der günstigere Kandidat an Land liegt
	local sea, land = TechLogic.nextSite(data, false), TechLogic.nextSite(data, true)
	local pick = if sea and land then (if Tech.SITES[land].unlock < Tech.SITES[sea].unlock then land else sea) else sea or land
	return pick ~= nil and Tech.SITES[pick].land
end

-- Repowering: neuer Durchgang mit START_CAP-Geld und frischem Park. Bleibt: Erfolge, Forschung (auch die laufende),
-- Perks, Know-how, Prestige, Tagesserie, Aufgaben samt Fortschritt, Zähler, Tutorial, Autopilot-Schalter.
-- Manager bleiben nur mit Perk akad. M7: Parks an allen Standorten neu (Freischaltungen bleiben, man bleibt am
-- aktuellen Standort), Wasserstoff weg; schaltet den nächsten Standort der Reihe `land` frei.
-- Liefert (ok, Meldung, neue Punkte, freigeschalteter Standort oder nil).
function TechLogic.repower(data: Data, land: boolean?): (boolean, string, number, string?)
	local gain = Tech.prestigeGain(data.earned)
	if gain <= 0 then
		return false, ("Repowering needs %d cr earned this run."):format(WindConfig.PRESTIGE_MIN), 0, nil
	end
	local unlocked = TechLogic.nextSite(data, land == true)
	GoalsLogic.keepProgress(data, function()
		local fresh = WindSchema.default()
		data.prestige = math.min(data.prestige + gain, WindConfig.MAX_PRESTIGE)
		data.kh += gain
		data.money = WindConfig.START_CAP[Tech.perk(data, "cap") + 1]
		data.lifetime = math.min(data.lifetime + data.earned, 1e15) -- M8: Rangliste
		data.earned = 0
		data.avgEps = 0
		data.turbines = fresh.turbines
		for _ = 1, Tech.PERKS.start.value * Tech.perk(data, "start") do
			table.insert(data.turbines, { cond = 100, down = false })
		end
		data.rotor, data.gen, data.tower = 0, 0, 0
		for _, x in WindConfig.EXTRAS do -- M6: alle weiteren Ausbauten; Versicherungsschalter und Liefervertrag bleiben
			(data :: any)[x.kind] = 0
		end
		data.soc = 0
		data.cable = math.min(Tech.PERKS.netz.value * Tech.perk(data, "netz"), #WindConfig.CABLE_COST)
		data.ships = fresh.ships
		data.contract, data.contractOn = false, false
		data.saving = fresh.saving
		if Tech.perk(data, "akad") == 0 then
			data.mgr = fresh.mgr
		end
		data.spec, data.h2, data.parks = 0, 0, {}
		if unlocked then
			data.sites[unlocked] = true
		end
	end)
	return true, "", gain, unlocked
end

-- Autopilot fällig? (autoDue, Z. 546): an, Perk auto, und mindestens max(3, ⌈50 % der Punkte⌉) neue Punkte.
function TechLogic.autoNeed(data: Data): number
	return math.max(WindConfig.AUTO_MIN_GAIN, math.ceil(data.prestige * WindConfig.AUTO_RATIO))
end

function TechLogic.autoDue(data: Data): boolean
	return data.autoOn and Tech.perk(data, "auto") > 0 and Tech.prestigeGain(data.earned) >= TechLogic.autoNeed(data)
end

function TechLogic.toggleAutopilot(data: Data): (boolean, string)
	if Tech.perk(data, "auto") == 0 then
		return false, "Needs the Autopilot perk."
	end
	data.autoOn = not data.autoOn
	return true, ""
end

-- Für das HUD (Player-Attribut „Tech“ als JSON).
function TechLogic.view(data: Data, now: number): { [string]: any }
	local done = {}
	for _, r in WindConfig.RESEARCH do
		if data.research.done[r.id] then
			table.insert(done, r.id)
		end
	end
	local perks = {}
	for _, p in WindConfig.PERKS do
		local lvl = Tech.perk(data, p.id)
		if lvl > 0 then
			table.insert(perks, { id = p.id, lvl = lvl })
		end
	end
	local cur = data.research.cur
	return {
		done = done,
		cur = if cur then cur.id else "",
		left = if cur then math.max(0, cur.untilAt - now) else 0,
		total = if cur then Tech.researchSeconds(data, cur.id) else 0,
		perks = perks,
	}
end

return TechLogic
