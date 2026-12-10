--!strict
-- GoalsLogic: Tagesaufgaben, Tagesbonus, Erfolge und Goldmöwen-Belohnung (Original Z. 446–454, 1418–1458,
-- 1616, 1628–1660). Reine Logik ohne Instanzen, offline getestet. Zeit kommt immer vom Server (os.time, UTC).
-- * daily(data, now, rng): neuer UTC-Tag → neue Aufgaben; Tagesbonus genau einmal je Tag (Serie bis 7)
-- * claimQuest(data, i): erledigte Aufgabe genau einmal abholen
-- * checkAch(data): neu erreichte Erfolge (je +ACH_BONUS Einnahmen, bonus())
-- Belohnungen zählen nicht zu data.earned (das ist nur Stromerlös, Grundlage der „earn“-Aufgabe).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Codes = require(script.Parent.Codes)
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

-- M19: entdeckte Mutationen im Index (nur gültige IDs aus der Config)
function GoalsLogic.dexCount(data: Data): number
	local n = 0
	for _, m in WindConfig.MUTATIONS do
		if data.dex[m.id] then
			n += 1
		end
	end
	return n
end

-- Einnahmen-Faktor (Original bonus()): Erfolge × Prestige, Perks eff/grow, Forschung pitch/trade (Tech.incomeMul).
function GoalsLogic.bonus(data: Data): number
	return (1 + WindConfig.ACH_BONUS * GoalsLogic.achCount(data)) * Tech.incomeMul(data)
		* (1 + WindConfig.DEX_BONUS * GoalsLogic.dexCount(data)) -- M19: Index-Belohnung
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
	{ id = "advent", name = "Advent fan", test = function(d) return d.advent.n >= WindConfig.ADVENT_ACH end }, -- M8
	-- Geheim: nur über unlockSecret (mit dem Auto aufs Laufband in der AFK-Lounge)
	{ id = "cardio", name = "Car-dio", test = function(_d) return false end },
	-- M16: alle Mutationen einmal entdeckt (Index voll); saisonale zählen nicht (sonst nur im Dezember erreichbar)
	{ id = "dex", name = "Mutation hunter", test = function(d)
		for _, m in WindConfig.MUTATIONS do
			if not m.seasonal and not d.dex[m.id] then
				return false
			end
		end
		return true
	end },
}

-- M15: Promo-Code einlösen (Großschreibung egal, Leerzeichen am Rand egal). Liefert (ok, Meldung, Betrag).
function GoalsLogic.redeemCode(data: Data, raw: string): (boolean, string, number)
	local code = string.upper((string.gsub(raw, "^%s*(.-)%s*$", "%1")))
	local seconds = Codes[code]
	if not seconds then
		return false, "Unknown code.", 0
	end
	if data.codes[code] then
		return false, "You already used this code.", 0
	end
	local reward = math.round(math.max(WindConfig.CODE_MIN, GoalsLogic.typicalEps(data) * seconds))
	data.codes[code] = true
	data.money += reward
	return true, ("Code %s redeemed: +%d cr!"):format(code, reward), reward
end

-- Geheimen Erfolg freischalten; liefert den Namen, wenn er neu ist.
function GoalsLogic.unlockSecret(data: Data, id: string): string?
	for _, rule in ACH do
		if rule.id == id and not data.ach[id] then
			data.ach[id] = true
			return rule.name
		end
	end
	return nil
end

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

-- Spielzeit-Geschenk Stufe tier (ab 1): (fällig nach Minuten, Betrag). Nach der letzten Stufe wiederholt sie sich.
function GoalsLogic.playtimeTier(data: Data, tier: number): (number, number)
	local list = WindConfig.PLAYTIME
	local row = list[math.min(tier, #list)]
	local minutes = if tier <= #list then row[1] else row[1] + (tier - #list) * WindConfig.PLAYTIME_REPEAT_MIN
	return minutes, math.round(math.max(row[3], GoalsLogic.typicalEps(data) * row[2]))
end

-- Zahlt die fällige Stufe aus (höchstens eine je Aufruf). Liefert (Betrag oder nil, nächste Stufe).
function GoalsLogic.playtime(data: Data, elapsed: number, tier: number): (number?, number)
	local minutes, reward = GoalsLogic.playtimeTier(data, tier)
	if elapsed < minutes * 60 then
		return nil, tier
	end
	data.money += reward
	return reward, tier + 1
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

-- M11: AFK-Lounge. Bonus für `seconds` Sekunden in der Lounge; schreibt gut und liefert den Betrag.
function GoalsLogic.afkReward(data: Data, seconds: number): number
	local reward = math.round(math.max(WindConfig.AFK_MIN_EPS, GoalsLogic.typicalEps(data) * WindConfig.AFK_RATE) * seconds)
	data.money += reward
	return reward
end

-- M11: Arcade. Punkte werden auf die Spielzeit gedeckelt (der Client kann sie nicht beweisen).
-- Liefert (Lohn, anerkannte Punkte); schreibt den Lohn gut.
function GoalsLogic.arcadeReward(data: Data, score: number, elapsed: number): (number, number)
	local cap = math.min(WindConfig.ARCADE_MAX_SCORE, math.floor(math.max(0, elapsed) / WindConfig.ARCADE_GAP_S))
	local points = math.clamp(math.floor(score), 0, cap)
	local reward = math.round(math.max(WindConfig.ARCADE_MIN_POINT, GoalsLogic.typicalEps(data) * WindConfig.ARCADE_POINT_S) * points)
	data.money += reward
	return reward, points
end

-- M8: Adventskalender. Tag im Dezember nach UTC (1..24, sonst 0) und Jahr.
function GoalsLogic.adventDay(now: number): (number, number)
	local t = os.date("!*t", now) :: any
	return if t.month == 12 then math.min(t.day, 24) else 0, t.year
end

-- Nächstes Türchen öffnen (der Reihe nach, verpasste zuerst). Liefert (ok, Meldung, Türchen, Geschenk).
-- Geschenk nur in money (wie Tagesbonus), Türchen 24 ×ADVENT_LAST_MUL und +ADVENT_LAST_KH Know-how.
function GoalsLogic.openDoor(data: Data, now: number): (boolean, string, number, number)
	local day, year = GoalsLogic.adventDay(now)
	if day == 0 then
		return false, "The advent calendar opens on December 1.", 0, 0
	end
	if data.advent.y ~= year then
		data.advent = { y = year, n = 0 }
	end
	if data.advent.n >= day then
		return false, "Come back tomorrow for the next door.", 0, 0
	end
	data.advent.n += 1
	local door = data.advent.n
	local gift = math.round(math.max(WindConfig.ADVENT_MIN, GoalsLogic.typicalEps(data) * WindConfig.ADVENT_S)
		* (if door == 24 then WindConfig.ADVENT_LAST_MUL else 1))
	data.money += gift
	if door == 24 then
		data.kh += WindConfig.ADVENT_LAST_KH
	end
	return true, "", door, gift
end

-- Türchen, die jetzt geöffnet werden können (HUD); 0 außerhalb des Dezembers.
function GoalsLogic.doorsReady(data: Data, now: number): number
	local day, year = GoalsLogic.adventDay(now)
	return if day == 0 then 0 elseif data.advent.y ~= year then day else math.max(0, day - data.advent.n)
end

-- M8: Lackierung freigeschaltet? hasPass: Gamepass SKIN_PASS_ID gehört dem Spieler (zählt nur bei ID ≠ 0).
function GoalsLogic.skinOk(data: Data, skin: WindConfig.Skin, hasPass: boolean): boolean
	local need = skin.need
	if need == "" then
		return true
	elseif need == "prestige" then
		return data.prestige >= 1
	elseif need == "pass" then
		return hasPass and WindConfig.SKIN_PASS_ID ~= 0
	end
	return data.ach[string.sub(need, 5)] == true -- "ach:<id>"
end

-- Gewählte Lackierung oder Classic, wenn sie (gerade) nicht freigeschaltet ist; die Wahl selbst bleibt gespeichert.
function GoalsLogic.skinOf(data: Data, hasPass: boolean): WindConfig.Skin
	for _, skin in WindConfig.SKINS do
		if skin.id == data.skin and GoalsLogic.skinOk(data, skin, hasPass) then
			return skin
		end
	end
	return WindConfig.SKINS[1]
end

-- M8: Wert für die Rangliste: gesamter Stromerlös über alle Durchgänge
function GoalsLogic.worth(data: Data): number
	return math.floor(data.lifetime + data.earned)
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

-- M12: Like für einen fremden Park. liker/target = Spielstände, targetId = UserId des Besitzers, now = os.time().
-- Liefert den Lohn des Besitzers (schon gutgeschrieben) oder nil mit Grund.
function GoalsLogic.like(liker: Data, target: Data, likerId: number, targetId: number, now: number): (number?, string?)
	if likerId == targetId then
		return nil, "own"
	end
	local day = GoalsLogic.dayOf(now)
	if liker.liked.d ~= day then
		liker.liked = { d = day, ids = {} }
	end
	if table.find(liker.liked.ids, targetId) then
		return nil, "done"
	end
	if #liker.liked.ids >= WindConfig.LIKES_PER_DAY then
		return nil, "limit"
	end
	table.insert(liker.liked.ids, targetId)
	target.likes += 1
	local reward = math.round(math.max(WindConfig.LIKE_MIN, GoalsLogic.typicalEps(target) * WindConfig.LIKE_REWARD_S))
	target.money += reward
	return reward, nil
end

-- M12: Server-Ziel einer Runde aus den typischen Einnahmen aller Spieler bei Rundenbeginn.
function GoalsLogic.serverGoalTarget(sumEps: number): number
	return math.max(WindConfig.GOAL_MIN, math.round(sumEps * WindConfig.GOAL_ROUND_S * WindConfig.GOAL_SHARE))
end

function GoalsLogic.serverGoalReward(data: Data): number
	local reward = math.round(math.max(WindConfig.GOAL_REWARD_MIN, GoalsLogic.typicalEps(data) * WindConfig.GOAL_REWARD_S))
	data.money += reward
	return reward
end

return GoalsLogic
