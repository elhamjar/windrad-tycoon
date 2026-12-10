--!strict
-- MutationLogic (M16): Mutationen je Turbine und Wind Rush. Reine Logik ohne Instanzen, offline getestet.
-- * Golden: Chance je neu gebauter Turbine (egal ob Spieler, Bauleiter oder Autopilot gekauft hat).
-- * Charged (Sturm), Aurora (Nacht), Frosty (Dezember), Rainbow (Wind Rush): je Quelle höchstens eine Mutation je Takt,
--   Chance ≈ laufende Turbinen × rate × dt, Ziel ist eine zufällige laufende Turbine.
-- * Eine höhere Mutation ersetzt eine niedrigere, nie umgekehrt. Jede Mutation landet im Index (data.dex).
-- Den Ertragsfaktor rechnet TurbineEconomy.mutFactor (wirkt in ParkLogic.tick).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local TurbineEconomy = require(Shared.TurbineEconomy)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data

export type Hit = { index: number, id: string }
export type Env = { storm: boolean, hour: number?, rush: boolean, month: number? } -- month: UTC-Monat (Frosty)

local MutationLogic = {}

local BY_ID: { [string]: WindConfig.Mutation } = {}
for _, m in WindConfig.MUTATIONS do
	BY_ID[m.id] = m
end

function MutationLogic.get(id: string?): WindConfig.Mutation?
	return if id then BY_ID[id] else nil
end

function MutationLogic.isNight(hour: number?): boolean
	if hour == nil then
		return false
	end
	return hour >= WindConfig.MUT_NIGHT_FROM or hour < WindConfig.MUT_NIGHT_TO
end

-- Wind Rush nach der Unix-Zeit: (läuft gerade, Sekunden bis Ende bzw. bis zum Start)
function MutationLogic.rush(now: number): (boolean, number)
	local phase = now % WindConfig.RUSH_EVERY
	if phase < WindConfig.RUSH_S then
		return true, WindConfig.RUSH_S - phase
	end
	return false, WindConfig.RUSH_EVERY - phase
end

-- Freunde-Bonus und Rush als ein Faktor für ParkLogic.Env.boost
function MutationLogic.boost(friends: number, rush: boolean): number
	local f = math.clamp(math.floor(friends), 0, WindConfig.FRIEND_MAX)
	return (1 + WindConfig.FRIEND_BOOST * f) * (if rush then WindConfig.RUSH_MUL else 1)
end

-- Setzt die Mutation, wenn sie höher ist als die vorhandene. Liefert true bei Änderung.
function MutationLogic.apply(data: Data, index: number, id: string): boolean
	local t = data.turbines[index]
	if not t or not BY_ID[id] or TurbineEconomy.mutMul(id) <= TurbineEconomy.mutMul(t.mut) then
		return false
	end
	t.mut = id
	data.dex[id] = true
	return true
end

-- Ein Takt. seen = Turbinenzahl beim letzten Takt (−1: erster Takt, bestehende Turbinen würfeln nicht).
-- busy[i] = Turbine i ist in Reparatur. Liefert neue Mutationen und die neue Turbinenzahl.
function MutationLogic.step(data: Data, seen: number, env: Env, dt: number, rng: Random,
	busy: { [number]: boolean }): ({ Hit }, number)
	local hits: { Hit } = {}
	local n = #data.turbines
	if seen >= 0 and n > seen then
		local golden = BY_ID.golden
		for i = seen + 1, n do
			if golden and rng:NextNumber() < golden.rate and MutationLogic.apply(data, i, "golden") then
				table.insert(hits, { index = i, id = "golden" })
			end
		end
	end
	local working: { number } = {}
	for i, t in data.turbines do
		if not t.down and not busy[i] then
			table.insert(working, i)
		end
	end
	if #working > 0 then
		local night = MutationLogic.isNight(env.hour)
		for _, m in WindConfig.MUTATIONS do
			local active = (m.source == "storm" and env.storm) or (m.source == "night" and night)
				or (m.source == "rush" and env.rush) or (m.source == "snow" and env.month == WindConfig.SNOW_MONTH)
			if active and rng:NextNumber() < #working * m.rate * dt then
				local i = working[math.clamp(math.floor(rng:NextNumber() * #working) + 1, 1, #working)]
				if MutationLogic.apply(data, i, m.id) then
					table.insert(hits, { index = i, id = m.id })
				end
			end
		end
	end
	return hits, n
end

-- Anzahl je Mutation im aktuellen Park (für HUD und Index)
function MutationLogic.counts(data: Data): { [string]: number }
	local out: { [string]: number } = {}
	for _, t in data.turbines do
		if t.mut then
			out[t.mut] = (out[t.mut] or 0) + 1
		end
	end
	return out
end

return MutationLogic
