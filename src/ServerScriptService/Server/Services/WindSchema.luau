--!strict
-- WindSchema: Format des Spielstands (ein DataStore-Key je Spieler), reine Logik, offline getestet.
-- * default(): Stand eines neuen Spielers (1 Turbine wie im Original).
-- * sanitize(raw): macht aus gespeicherten oder kaputten Daten einen gültigen Stand. Unbekanntes wird verworfen.
-- * isNewerVersion / canTakeLock: für DataService (Muster Conveyor Crew), Session-Lock auch für spätere Welten.
-- * forSave(data, repairing): Kopie zum Speichern; bezahlte, laufende Reparaturen gelten als erledigt.
-- Alte Web-Spielstände werden nicht importiert.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Codes = require(script.Parent.Codes)

export type Turbine = { cond: number, down: boolean, ins: boolean?, mut: string? } -- ins: Ausfall war versichert (M6); mut: Mutation (M16)

export type Lock = { jobId: string, time: number }

-- Tagesaufgabe: Fortschritt = Zähler jetzt − base (Original Z. 1632)
export type Quest = { kind: string, base: number, need: number, reward: number, claimed: boolean }

export type Stats = { repairs: number, gulls: number, storms: number, quests: number, built: number } -- built: M7

-- Laufende Forschung: fertig ab Unix-Zeit untilAt (os.time), läuft also auch offline weiter
export type ResearchJob = { id: string, untilAt: number }

-- Laufender Stromliefervertrag (M6): Festpreis-Faktor f bis Unix-Zeit untilAt
export type Ppa = { kind: string, f: number, untilAt: number }

export type Data = {
	version: number,
	money: number,
	earned: number,
	turbines: { Turbine },
	rotor: number,
	gen: number,
	tower: number,
	cable: number, -- Netzanschluss-Stufe (Einspeisegrenze CABLE_MW)
	lastSeen: number, -- Unix-Zeit (os.time) der Server-Uhr; kann in der Zukunft liegen: Offline-Zeit als max(0, now − lastSeen)
	tutorial: number, -- erledigte Schritte 0..TUTORIAL_STEPS
	ships: number, -- Wartungsschiffe 1..MAX_SHIPS
	contract: boolean, -- Wartungsvertrag gekauft
	contractOn: boolean, -- … und nicht pausiert
	daily: { day: number, streak: number }, -- UTC-Tag des letzten Tagesbonus, Serie
	quests: { day: number, list: { Quest } }, -- UTC-Tag der Vergabe
	stats: Stats,
	ach: { [string]: boolean }, -- freigeschaltete Erfolge (nur bekannte IDs)
	mgr: { build: number, repair: number }, -- 0 nicht eingestellt, 1 an, 2 pausiert
	saving: { on: boolean, target: number }, -- Sparmodus: Manager geben nur money − target aus
	avgEps: number, -- gleitender Durchschnitt der Einnahmen je s (Grundlage des Offline-Ertrags)
	research: { done: { [string]: boolean }, cur: ResearchJob? }, -- bleibt beim Repowering
	prestige: number, -- Repowering-Punkte (je +10 % Einnahmen)
	kh: number, -- Know-how für die Konzernzentrale
	perk: { [string]: number }, -- Perk-Stufen (nur bekannte IDs)
	autoOn: boolean, -- Autopilot eingeschaltet (wirkt nur mit Perk auto)
	-- M6: Ausbaustufen (WindConfig.EXTRAS), Batterie-Ladestand, Versicherung, Liefervertrag
	lep: number,
	kolk: number,
	cms: number,
	port: number,
	heli: number,
	wake: number,
	lidar: number,
	soft: number,
	tune: number,
	pv: number,
	bat: number,
	soc: number, -- MWh in der Batterie
	insOn: boolean,
	insWait: number, -- Sekunden bis der Schutz greift (INS_WAIT_S nach dem Einschalten)
	ppa: Ppa?,
	-- M7: Standorte. Die Park-Felder (WindConfig.PARK_FIELDS) oben gehören zum Standort `site`; die Parks der anderen
	-- freigeschalteten Standorte liegen in `parks` (gleiche Felder). Elektrolyseur/Pacht sind EXTRAS (ely, area).
	ely: number,
	area: number,
	spec: number, -- Spezialisierung des aktuellen Standorts gekauft (0/1)
	site: string,
	sites: { [string]: boolean }, -- freigeschaltet (Heimat immer)
	parks: { [string]: { [string]: any } },
	h2: number, -- kg Wasserstoff im Lager (für alle Parks)
	-- M8: Lackierung (Wahl bleibt, auch wenn sie gerade nicht freigeschaltet ist), Adventskalender, Gesamterlös
	skin: string,
	advent: { y: number, n: number }, -- Jahr und geöffnete Türchen (der Reihe nach)
	lifetime: number, -- earned aller abgeschlossenen Durchgänge (Rangliste)
	-- M12: Likes für den eigenen Park (Summe) und heute vergebene Likes (UTC-Tag, UserIds)
	likes: number,
	liked: { d: number, ids: { number } },
	codes: { [string]: boolean }, -- M15: eingelöste Promo-Codes (nur bekannte)
	dex: { [string]: boolean }, -- M16: entdeckte Mutationen (Index, bleibt beim Repowering)
	spin: { day: number, extra: number, acc: number }, -- M18: Glücksrad: UTC-Tag des Gratis-Drehs, Extra-Drehs, Spielzeit-Sammler
	lock: Lock?,
}

local WindSchema = {}

WindSchema.VERSION = 12 -- 12: spin (M18); 11: turbine.mut, dex (M16); 10: codes (M15);2: ships, contract, contractOn (M2); 3: daily, quests, stats, ach (M3); 4: mgr, saving, avgEps (M4); 5: research, prestige, kh, perk, autoOn (M5); 6: Ausbauten, soc, insOn, ppa, turbine.ins (M6); 7: insWait, ely, area, spec, site, sites, parks, h2 (M7); 8: skin, advent, lifetime (M8); 9: likes, liked (M12)
-- Gültige IDs; die Regeln dazu stehen in GoalsLogic (prüft dort, dass beide Listen passen)
WindSchema.QUEST_KINDS = { "build", "earn", "maint", "gull" }
WindSchema.ACH_IDS = { "t10", "full", "e6", "e8", "gull", "week", "storm", "fleet", "max", "quest", "advent", "cardio", "dex" }
WindSchema.LOCK_TIMEOUT = 150 -- Sekunden ohne Autosave, nach denen ein fremder Lock als verwaist gilt
local MAX_MONEY = 1e15
local MAX_TIME = 2 ^ 40
local MAX_DAY = 1e7 -- UTC-Tage seit 1970
local MAX_COUNT = 1e9

local function numOr(value: any, min: number, max: number, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return math.clamp(value, min, max) + 0 -- + 0 macht aus −0 eine 0
end

-- Ganzzahl geklemmt; Kommazahlen sind kaputt und werden verworfen.
local function intOr(value: any, max: number): number
	local n = numOr(value, 0, max, 0)
	return if n == math.floor(n) then n else 0
end

local function newTurbine(): Turbine
	return { cond = 100, down = false }
end

function WindSchema.default(): Data
	return {
		version = WindSchema.VERSION,
		money = WindConfig.START_MONEY,
		earned = 0,
		turbines = { newTurbine() },
		rotor = 0,
		gen = 0,
		tower = 0,
		cable = 0,
		lastSeen = 0,
		tutorial = 0,
		ships = 1,
		contract = false,
		contractOn = false,
		daily = { day = 0, streak = 0 },
		quests = { day = 0, list = {} },
		stats = { repairs = 0, gulls = 0, storms = 0, quests = 0, built = 0 },
		ach = {},
		mgr = { build = 0, repair = 0 },
		saving = { on = false, target = 0 },
		avgEps = 0,
		research = { done = {}, cur = nil },
		prestige = 0,
		kh = 0,
		perk = {},
		autoOn = false,
		lep = 0,
		kolk = 0,
		cms = 0,
		port = 0,
		heli = 0,
		wake = 0,
		lidar = 0,
		soft = 0,
		tune = 0,
		pv = 0,
		bat = 0,
		soc = 0,
		insOn = false,
		insWait = 0,
		ppa = nil,
		ely = 0,
		area = 0,
		spec = 0,
		site = WindConfig.HOME_SITE,
		sites = { [WindConfig.HOME_SITE] = true },
		parks = {},
		h2 = 0,
		skin = "classic",
		advent = { y = 0, n = 0 },
		lifetime = 0,
		likes = 0,
		liked = { d = 0, ids = {} },
		codes = {},
		dex = {},
		spin = { day = 0, extra = 0, acc = 0 },
		lock = nil,
	}
end

local MUT_IDS: { [string]: boolean } = {}
for _, m in WindConfig.MUTATIONS do
	MUT_IDS[m.id] = true
end

local SITE_IDS: { [string]: boolean } = {}
for _, s in WindConfig.SITES do
	SITE_IDS[s.id] = true
end

-- M7: nur die Park-Felder eines (bereits bereinigten) Stands, als abgelegter Park
function WindSchema.parkOf(data: Data): { [string]: any }
	local park = {}
	for _, key in WindConfig.PARK_FIELDS do
		park[key] = (data :: any)[key]
	end
	return park
end

-- Ältere Versionen werden hier schrittweise angehoben (if raw.version == 1 then ... end).
local function migrate(raw: { [string]: any }): { [string]: any }
	-- v7: Bau-Aufgabe zählt stats.built statt der Turbinenzahl; alte Startwerte passen nicht mehr
	if (tonumber(raw.version) or 0) < 7 and type(raw.quests) == "table" and type(raw.quests.list) == "table" then
		for _, q in raw.quests.list do
			if type(q) == "table" and q.kind == "build" then
				q.base = 0
			end
		end
	end
	return raw
end

function WindSchema.sanitize(raw: any): Data
	local data = WindSchema.default()
	if type(raw) ~= "table" then
		return data
	end
	local source = migrate(raw)
	data.money = numOr(source.money, 0, MAX_MONEY, data.money)
	data.earned = numOr(source.earned, 0, MAX_MONEY, 0)
	data.rotor = intOr(source.rotor, #WindConfig.ROTOR_COST)
	data.gen = intOr(source.gen, #WindConfig.GEN_COST)
	data.tower = intOr(source.tower, #WindConfig.TOWER_COST)
	data.cable = intOr(source.cable, #WindConfig.CABLE_COST)
	data.lastSeen = intOr(source.lastSeen, MAX_TIME)
	data.tutorial = intOr(source.tutorial, WindConfig.TUTORIAL_STEPS)
	data.ships = math.max(1, intOr(source.ships, WindConfig.MAX_SHIPS))
	data.contract = source.contract == true
	data.contractOn = data.contract and source.contractOn == true
	local daily = if type(source.daily) == "table" then source.daily else {}
	data.daily = { day = intOr(daily.day, MAX_DAY), streak = intOr(daily.streak, MAX_COUNT) }
	local quests = if type(source.quests) == "table" then source.quests else {}
	data.quests.day = intOr(quests.day, MAX_DAY)
	if type(quests.list) == "table" then
		for _, q in ipairs(quests.list) do
			if #data.quests.list >= WindConfig.QUEST_COUNT then
				break
			end
			if type(q) == "table" and table.find(WindSchema.QUEST_KINDS, q.kind) then
				table.insert(data.quests.list, {
					kind = q.kind,
					base = numOr(q.base, -MAX_MONEY, MAX_MONEY, 0), -- nach Repowering negativ (Fortschritt bleibt)
					need = math.max(1, intOr(q.need, MAX_MONEY)),
					reward = numOr(q.reward, 0, MAX_MONEY, 0),
					claimed = q.claimed == true,
				})
			end
		end
	end
	local stats = if type(source.stats) == "table" then source.stats else {}
	for key in data.stats do
		data.stats[key] = intOr(stats[key], MAX_COUNT)
	end
	if type(source.ach) == "table" then
		for _, id in WindSchema.ACH_IDS do
			if source.ach[id] == true then
				data.ach[id] = true
			end
		end
	end
	local mgr = if type(source.mgr) == "table" then source.mgr else {}
	for key in data.mgr do
		data.mgr[key] = intOr(mgr[key], 2)
	end
	local saving = if type(source.saving) == "table" then source.saving else {}
	data.saving = { on = saving.on == true, target = numOr(saving.target, 0, WindConfig.SAVING_MAX, 0) }
	data.avgEps = numOr(source.avgEps, 0, MAX_MONEY, 0)
	local research = if type(source.research) == "table" then source.research else {}
	local done = if type(research.done) == "table" then research.done else {}
	for _, r in WindConfig.RESEARCH do
		if done[r.id] == true then
			data.research.done[r.id] = true
		end
	end
	local cur = research.cur
	if type(cur) == "table" and type(cur.id) == "string" and not data.research.done[cur.id] then
		for _, r in WindConfig.RESEARCH do
			if r.id == cur.id then
				data.research.cur = { id = r.id, untilAt = intOr(cur.untilAt, MAX_TIME) }
			end
		end
	end
	data.prestige = intOr(source.prestige, WindConfig.MAX_PRESTIGE)
	data.kh = intOr(source.kh, MAX_COUNT)
	local perk = if type(source.perk) == "table" then source.perk else {}
	for _, p in WindConfig.PERKS do
		local lvl = intOr(perk[p.id], #p.cost)
		if lvl > 0 then
			data.perk[p.id] = lvl
		end
	end
	data.autoOn = source.autoOn == true
	local levels = data :: any -- Felder je Ausbau-Art (WindConfig.EXTRAS), alle Ganzzahlen bis zur Höchststufe
	for _, x in WindConfig.EXTRAS do
		levels[x.kind] = intOr(source[x.kind], #x.cost)
	end
	data.soc = numOr(source.soc, 0, 1e6, 0) -- der Takt klemmt auf die aktuelle Kapazität
	data.insOn = source.insOn == true
	-- fehlt der Wert in einem alten Stand mit Schutz an, beginnt die Wartezeit neu
	data.insWait = if data.insOn then numOr(source.insWait, 0, WindConfig.INS_WAIT_S, WindConfig.INS_WAIT_S) else 0
	local ppa = source.ppa
	if type(ppa) == "table" then
		for _, k in WindConfig.PPA_KINDS do
			if k.id == ppa.kind then
				data.ppa = { kind = k.id, f = numOr(ppa.f, k.lo, k.hi, k.lo), untilAt = intOr(ppa.untilAt, MAX_TIME) }
			end
		end
	end
	data.spec = intOr(source.spec, 1)
	data.h2 = numOr(source.h2, 0, WindConfig.MAX_H2, 0)
	for _, skin in WindConfig.SKINS do
		if skin.id == source.skin then
			data.skin = skin.id
		end
	end
	local advent = if type(source.advent) == "table" then source.advent else {}
	data.advent = { y = intOr(advent.y, 9999), n = intOr(advent.n, 24) }
	data.lifetime = numOr(source.lifetime, 0, MAX_MONEY, 0)
	data.likes = intOr(source.likes, 1e9)
	local liked = if type(source.liked) == "table" then source.liked else {}
	data.liked = { d = intOr(liked.d, 1e7), ids = {} }
	if type(liked.ids) == "table" then
		for _, id in liked.ids do
			if #data.liked.ids < WindConfig.LIKES_PER_DAY and intOr(id, 1e15) > 0 then
				table.insert(data.liked.ids, id)
			end
		end
	end
	local spin = if type(source.spin) == "table" then source.spin else {}
	data.spin = { day = intOr(spin.day, MAX_DAY), extra = intOr(spin.extra, WindConfig.SPIN_MAX),
		acc = numOr(spin.acc, 0, WindConfig.SPIN_EVERY_S, 0) }
	if type(source.dex) == "table" then
		for id in MUT_IDS do
			if source.dex[id] == true then
				data.dex[id] = true
			end
		end
	end
	if type(source.codes) == "table" then
		for code in Codes do
			if source.codes[code] == true then
				data.codes[code] = true
			end
		end
	end
	if type(source.sites) == "table" then
		for id in SITE_IDS do
			if source.sites[id] == true then
				data.sites[id] = true
			end
		end
	end
	data.site = if type(source.site) == "string" and data.sites[source.site] then source.site else WindConfig.HOME_SITE
	if type(source.parks) == "table" then
		for id in data.sites do
			local blob = source.parks[id]
			if id ~= data.site and type(blob) == "table" then
				local clean = table.clone(blob)
				clean.parks, clean.sites, clean.site = nil, nil, nil -- keine Verschachtelung
				data.parks[id] = WindSchema.parkOf(WindSchema.sanitize(clean))
			end
		end
	end
	if type(source.turbines) == "table" then
		local list: { Turbine } = {}
		for _, t in ipairs(source.turbines) do
			if #list >= WindConfig.MAX_TURBINES then
				break
			end
			if type(t) == "table" then
				local down = t.down == true
				table.insert(list, { cond = numOr(t.cond, 0, 100, 100), down = down, ins = if down and t.ins == true then true else nil,
					mut = if type(t.mut) == "string" and MUT_IDS[t.mut] then t.mut else nil })
			end
		end
		if #list > 0 then
			data.turbines = list
		end
	end
	local lock = source.lock
	if type(lock) == "table" and type(lock.jobId) == "string" and intOr(lock.time, MAX_TIME) == lock.time then
		data.lock = { jobId = lock.jobId, time = lock.time }
	end
	return data
end

-- Stand von einer neueren Spielversion? Dann weder laden noch überschreiben, sonst löscht
-- ein beim Veröffentlichen noch laufender alter Server die neuen Felder.
function WindSchema.isNewerVersion(raw: any): boolean
	return type(raw) == "table" and type(raw.version) == "number" and raw.version > WindSchema.VERSION
end

-- Darf dieser Server (jobId) den Spielstand übernehmen?
-- Ja, wenn kein Lock existiert, er uns gehört oder er länger als LOCK_TIMEOUT nicht erneuert wurde.
function WindSchema.canTakeLock(lock: any, jobId: string, now: number): boolean
	if type(lock) ~= "table" or type(lock.jobId) ~= "string" or type(lock.time) ~= "number" then
		return true
	end
	if lock.jobId == jobId then
		return true
	end
	return now - lock.time > WindSchema.LOCK_TIMEOUT
end

-- Kopie zum Speichern. repairing[i] = true: Reparatur von Turbine i ist bezahlt und läuft noch;
-- sie wird als erledigt gespeichert, damit niemand nach einem Rejoin doppelt zahlt. Das Original ändert sich nicht.
function WindSchema.forSave(data: Data, repairing: { [number]: boolean }): Data
	local copy = table.clone(data)
	copy.turbines = {}
	for i, t in data.turbines do
		local saved: Turbine = if repairing[i] then newTurbine() else table.clone(t)
		saved.mut = t.mut -- Mutation bleibt auch bei laufender Reparatur
		copy.turbines[i] = saved
	end
	return copy
end

return WindSchema
