--!strict
-- GoalsLogic: Tagesaufgaben, Tagesbonus, Erfolge und Goldmöwen-Belohnung (Original Z. 446–454, 1418–1458,
-- 1616, 1628–1660). Reine Logik ohne Instanzen, offline getestet. Zeit kommt immer vom Server (os.time, UTC).
-- * daily(data, now, rng): neuer UTC-Tag → neue Aufgaben; Tagesbonus genau einmal je Tag (Serie bis 7)
-- * claimQuest(data, i): erledigte Aufgabe genau einmal abholen
-- * checkAch(data): neu erreichte Erfolge (je +ACH_BONUS Einnahmen, bonus())
-- Belohnungen zählen nicht zu data.earned (das ist nur Stromerlös, Grundlage der „earn“-Aufgabe).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Tech = require(Shared.Tech)
local WindSchema = require(script.Parent.WindSchema)

type Data = WindSchema.Data
type Quest = WindSchema.Quest

local GoalsLogic = {}

local DAY_S = 86400

function GoalsLogic.achCount(data: Data): number
	local n = 0
	for _ in data.ach do
		n += 1
	end
	return n
end

-- Einnahmen-Faktor (Original bonus()): Erfolge × Prestige, Perks eff/grow, Forschung pitch/trade (Tech.incomeMul).
function GoalsLogic.bonus(data: Data): number
	return (1 + WindConfig.ACH_BONUS * GoalsLogic.achCount(data)) * Tech.incomeMul(data)
end

-- Typische Einnahmen je s (typicalEps): Nennleistung bei TYPICAL_LOAD, ohne Tagespreis und Wetter.
function GoalsLogic.typicalEps(data: Data): number
	return #data.turbines * Tech.mw(data, data.gen) * WindConfig.EUR_PER_MWS * WindConfig.TYPICAL_LOAD
		* GoalsLogic.bonus(data)
end

function GoalsLogic.dayOf(now: number): number
	return math.floor(now / DAY_S)
end

type QuestRule = {
	get: (Data) -> number,
	need: (Data) -> number,
	ok: ((Data, number) -> boolean)?,
}

local QUESTS: { [string]: QuestRule } = {
	build = {
		get = function(d) -- M7: Zähler statt Turbinenzahl, sonst zählte ein Standortwechsel als Bauen
			return d.stats.built
		end,
		need = function(d)
			return math.max(3, math.round(#d.turbines * 0.15))
		end,
		-- Port: der Plot ist gedeckelt, die Aufgabe muss noch Platz haben
		ok = function(d, need)
			return #d.turbines + need <= Tech.maxTurbines(d)
		end,
	},
	earn = {
		get = function(d)
			return d.earned
		end,
		need = function(d)
			return math.max(5000, math.round(GoalsLogic.typicalEps(d) * 600))
		end,
	},
	maint = {
		get = function(d)
			return d.stats.repairs
		end,
		need = function()
			return 5
		end,
	},
	gull = {
		get = function(d)
			return d.stats.gulls
		end,
		need = function()
			return 1
		end,
	},
}

type AchRule = { id: string, name: string, test: (Data) -> boolean }

-- Teilmenge der 37 Erfolge des Originals, die es im Port schon gibt; t50/t150 → „full“ (Plot-Deckel).
local ACH: { AchRule } = {
	{ id = "t10", name = "Small wind farm", test = function(d) return #d.turbines >= 10 end },
	{ id = "full", name = "Full park", test = function(d) return #d.turbines >= WindConfig.MAX_TURBINES end },
	{ id = "e6", name = "First million", test = function(d) return d.earned >= 1e6 end },
	{ id = "e8", name = "Wind baron", test = function(d) return d.earned >= 1e8 end },
	{ id = "gull", name = "Gull catcher", test = function(d) return d.stats.gulls >= 5 end },
	{ id = "week", name = "Loyal soul", test = function(d) return d.daily.streak >= 7 end },
	{ id = "storm", name = "Stormproof", test = function(d) return d.stats.storms >= 1 end },
	{ id = "fleet", name = "Shipping company", test = function(d) return d.ships >= 3 end },
	{
		id = "max",
		name = "Cutting-edge tech",
		test = function(d)
			return d.rotor == #WindConfig.ROTOR_COST and d.gen == #WindConfig.GEN_COST
		end,
	},
	{ id = "quest", name = "Hard-working", test = function(d) return d.stats.quests >= 10 end },
}

GoalsLogic.ACH_TOTAL = #ACH

-- IDs in WindSchema und Regeln hier müssen zusammenpassen (sonst verwirft sanitize gespeicherte Erfolge).
for i, rule in ACH do
	assert(WindSchema.ACH_IDS[i] == rule.id, "ACH_IDS passt nicht zu GoalsLogic: " .. rule.id)
end
for _, kind in WindSchema.QUEST_KINDS do
	assert(QUESTS[kind], "Aufgabe ohne Regel: " .. kind)
end

function GoalsLogic.progress(data: Data, q: Quest): number
	return math.clamp(QUESTS[q.kind].get(data) - q.base, 0, q.need)
end

-- Führt reset() aus und hält dabei den Fortschritt der Tagesaufgaben (Repowering, Original Z. 1516/1521).
function GoalsLogic.keepProgress(data: Data, reset: () -> ())
	local prog = {}
	for i, q in data.quests.list do
		prog[i] = GoalsLogic.progress(data, q)
	end
	reset()
	for i, q in data.quests.list do
		q.base = QUESTS[q.kind].get(data) - prog[i]
	end
end

-- Drei zufällige Aufgaben (Original makeQuests). Reihenfolge der Arten fest, dann mit rng gemischt.
function GoalsLogic.makeQuests(data: Data, rng: Random): { Quest }
	local kinds: { string } = {}
	for _, kind in WindSchema.QUEST_KINDS do
		local rule = QUESTS[kind]
		if rule.ok == nil or (rule.ok :: (Data, number) -> boolean)(data, rule.need(data)) then
			table.insert(kinds, kind)
		end
	end
	for i = #kinds, 2, -1 do
		local j = math.clamp(math.floor(rng:NextNumber() * i) + 1, 1, i)
		kinds[i], kinds[j] = kinds[j], kinds[i]
	end
	local reward = math.round(math.max(WindConfig.QUEST_MIN, GoalsLogic.typicalEps(data) * WindConfig.QUEST_S))
	local list: { Quest } = {}
	for i = 1, math.min(WindConfig.QUEST_COUNT, #kinds) do
		local rule = QUESTS[kinds[i]]
		table.insert(list, { kind = kinds[i], base = rule.get(data), need = rule.need(data), reward = reward, claimed = false })
	end
	return list
end

-- Beim Laden und in jedem Takt: neuer UTC-Tag → neue Aufgaben, Tagesbonus. Liefert den Bonus oder nil.
-- Ein gespeicherter Tag in der Zukunft (Uhrsprung) gibt keinen zweiten Bonus.
function GoalsLogic.daily(data: Data, now: number, rng: Random): number?
	local day = GoalsLogic.dayOf(now)
	if data.quests.day ~= day then
		data.quests = { day = day, list = GoalsLogic.makeQuests(data, rng) }
	end
	if data.daily.day >= day then
		return nil
	end
	data.daily.streak = if data.daily.day == day - 1 then data.daily.streak + 1 else 1
	data.daily.day = day
	local gift = math.round(math.max(WindConfig.DAILY_MIN, GoalsLogic.typicalEps(data) * WindConfig.DAILY_S)
		* math.min(data.daily.streak, WindConfig.DAILY_MAX_STREAK)
		* (if Tech.perk(data, "treue") > 0 then Tech.PERKS.treue.value else 1))
	data.money += gift
	return gift
end

-- Liefert (ok, Meldung, Belohnung). Abgeholt wird nur einmal: claimed wird vor der Gutschrift gesetzt.
function GoalsLogic.claimQuest(data: Data, index: number): (boolean, string, number)
	local q = data.quests.list[index]
	if q == nil then
		return false, "No such task.", 0
	elseif q.claimed then
		return false, "Already collected.", 0
	elseif GoalsLogic.progress(data, q) < q.need then
		return false, "Not done yet.", 0
	end
	q.claimed = true
	data.money += q.reward
	data.stats.quests += 1
	return true, "", q.reward
end

-- Neu erreichte Erfolge (Namen für die Meldung); schaltet sie frei.
function GoalsLogic.checkAch(data: Data): { string }
	local unlocked: { string } = {}
	for _, rule in ACH do
		if not data.ach[rule.id] and rule.test(data) then
			data.ach[rule.id] = true
			table.insert(unlocked, rule.name)
		end
	end
	return unlocked
end

-- Goldmöwe gefangen (Original Z. 1616). Ob sie existiert und nah genug ist, prüft der Aufrufer vorher.
function GoalsLogic.catchGull(data: Data): number
	local reward = math.round(math.max(WindConfig.GULL_MIN, GoalsLogic.typicalEps(data) * WindConfig.GULL_S)
		* (if Tech.perk(data, "gull") > 0 then Tech.PERKS.gull.value else 1))
	data.money += reward
	data.stats.gulls += 1
	return reward
end

-- Für das HUD (Player-Attribut „Quests“ als JSON).
function GoalsLogic.questView(data: Data): { { [string]: any } }
	local view = {}
	for _, q in data.quests.list do
		table.insert(view, {
			kind = q.kind,
			prog = GoalsLogic.progress(data, q),
			need = q.need,
			reward = q.reward,
			claimed = q.claimed,
		})
	end
	return view
end

return GoalsLogic
