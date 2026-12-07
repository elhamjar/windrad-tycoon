--!strict
-- WindSchema: Format des Spielstands (ein DataStore-Key je Spieler), reine Logik, offline getestet.
-- * default(): Stand eines neuen Spielers (1 Turbine wie im Original).
-- * sanitize(raw): macht aus gespeicherten oder kaputten Daten einen gültigen Stand. Unbekanntes wird verworfen.
-- * isNewerVersion / canTakeLock: für DataService (Muster Conveyor Crew), Session-Lock auch für spätere Welten.
-- * forSave(data, repairing): Kopie zum Speichern; bezahlte, laufende Reparaturen gelten als erledigt.
-- Alte Web-Spielstände werden nicht importiert.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)

export type Turbine = { cond: number, down: boolean }

export type Lock = { jobId: string, time: number }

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
	lock: Lock?,
}

local WindSchema = {}

WindSchema.VERSION = 2 -- 2: ships, contract, contractOn (M2); v1-Stände bekommen die Standardwerte
WindSchema.LOCK_TIMEOUT = 300 -- Sekunden ohne Autosave, nach denen ein fremder Lock als verwaist gilt
local MAX_MONEY = 1e15
local MAX_TIME = 2 ^ 40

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
		lock = nil,
	}
end

-- Ältere Versionen werden hier schrittweise angehoben (if raw.version == 1 then ... end).
local function migrate(raw: { [string]: any }): { [string]: any }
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
	if type(source.turbines) == "table" then
		local list: { Turbine } = {}
		for _, t in ipairs(source.turbines) do
			if #list >= WindConfig.MAX_TURBINES then
				break
			end
			if type(t) == "table" then
				table.insert(list, { cond = numOr(t.cond, 0, 100, 100), down = t.down == true })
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
		copy.turbines[i] = if repairing[i] then newTurbine() else table.clone(t)
	end
	return copy
end

return WindSchema
