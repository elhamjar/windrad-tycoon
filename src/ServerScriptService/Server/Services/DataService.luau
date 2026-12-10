--!strict
-- DataService: Speichern und Laden (Muster Conveyor Crew). Ein Key pro Spieler ("p_<UserId>"),
-- Schreiben nur über UpdateAsync, Session-Lock (JobId + Zeit), Retry mit Backoff.
--
-- Ablauf:
--   * Beitritt: Laden im Hintergrund. Andere Services holen den Stand mit waitForData() (yieldet)
--     und arbeiten direkt auf dieser Tabelle. Vor dem Schreiben bereiten Collectors eine Kopie auf
--     (z. B. WindSchema.forSave für laufende Reparaturen).
--   * Fremder, frischer Lock: bis zu MAX_ATTEMPTS mit Backoff warten. Danach – oder bei DataStore-Ausfall,
--     in Studio ohne API-Zugriff, in einem unveröffentlichten Place – GASTMODUS: Spiel läuft mit
--     Startwerten weiter, es wird NICHTS geschrieben, der Spieler sieht einen Hinweis.
--   * Autosave alle AUTOSAVE_INTERVAL s, beim Verlassen und in BindToClose (Lock wird freigegeben).
--   * Verlassen: erst den Stand einsammeln (synchron), dann onLeaving-Callbacks aufrufen.
--     Services räumen deshalb NICHT selbst in PlayerRemoving auf.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local WindSchema = require(script.Parent.WindSchema)

-- Studio schreibt in einen eigenen Store: Tests dort können keinen Live-Spielstand zurücksetzen (Audit 2026-12-11)
local STORE_NAME = if RunService:IsStudio() then "WindPark_studio_v1" else "WindPark_v1"
local AUTOSAVE_INTERVAL = 60 -- erneuert auch den Lock (LOCK_TIMEOUT = 150)
local MAX_ATTEMPTS = 5
local LOAD_TIMEOUT = 20 -- Sekunden; danach Gastmodus, damit niemand ewig auf „Loading“ wartet

type Data = WindSchema.Data

type Profile = {
	data: Data,
	guest: boolean,
	loaded: boolean,
	ready: BindableEvent, -- feuert einmal, wenn geladen (oder der Spieler gegangen) ist
	released: boolean?, -- BindToClose hat schon mit Lock-Freigabe gespeichert: nichts mehr schreiben
}

type Collector = (player: Player, data: Data) -> ()
type LeavingCallback = (player: Player) -> ()

local DataService = {}

local jobId = if game.JobId ~= "" then game.JobId else "studio-" .. HttpService:GenerateGUID(false)
local profiles: { [Player]: Profile } = {}
local collectors: { Collector } = {}
local leavingCallbacks: { LeavingCallback } = {}
local savingUsers: { [number]: number } = {} -- UserId -> laufende Speichervorgänge
-- UserId -> Generation des neuesten Speichervorgangs; ältere Vorgänge schreiben dann nicht mehr.
local saveGen: { [number]: number } = {}
local closing = false
local store: DataStore? = nil
local storeChecked = false

local function getStore(): DataStore?
	if storeChecked then
		return store
	end
	storeChecked = true
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[Data] DataStore nicht verfügbar:", result)
	end
	return store
end

local function notify(player: Player, text: string, kind: string)
	if player.Parent then
		Remotes.event("Notify"):FireClient(player, text, kind)
	end
end

local function finishLoading(player: Player, profile: Profile)
	if profile.loaded then
		return
	end
	profile.loaded = true
	player:SetAttribute("DataLoaded", true)
	player:SetAttribute("GuestMode", profile.guest)
	profile.ready:Fire()
end

local ensureProfile: (player: Player) -> ()

-- Liefert den geladenen Stand (yieldet bis dahin). nil, wenn der Spieler gegangen ist.
function DataService.waitForData(player: Player): Data?
	if not profiles[player] and player.Parent then
		ensureProfile(player)
	end
	local profile = profiles[player]
	if not profile then
		return nil
	end
	if not profile.loaded then
		profile.ready.Event:Wait()
	end
	if profiles[player] ~= profile then
		return nil
	end
	return profile.data
end

function DataService.registerCollector(collector: Collector)
	table.insert(collectors, collector)
end

function DataService.onLeaving(callback: LeavingCallback)
	table.insert(leavingCallbacks, callback)
end

-- Kopie zum Speichern (synchron, ohne yield). profile.data bleibt die Live-Tabelle der Services.
local function collect(player: Player, profile: Profile): Data
	local data = table.clone(profile.data)
	data.lock = nil
	for _, collector in collectors do
		local ok, err = pcall(function()
			collector(player, data)
		end)
		if not ok then
			warn("[Data] Collector-Fehler:", err)
		end
	end
	return data
end

local write: (player: Player, data: Data, release: boolean) -> boolean

local function load(player: Player, profile: Profile)
	local userId = player.UserId
	-- Gleicher Server, schneller Wiederbeitritt: erst den laufenden Speichervorgang abwarten
	local waited = 0
	while (savingUsers[userId] or 0) > 0 and waited < 15 do
		waited += task.wait(0.25)
	end

	local dataStore = if game.PlaceId ~= 0 then getStore() else nil
	if not dataStore then
		warn("[Data] Kein DataStore (Place nicht veröffentlicht?) – Gastmodus für", player.Name)
		profile.guest = true
		finishLoading(player, profile)
		notify(player, "Saving is off in this session (no DataStore access).", "error")
		return
	end

	-- Spielstand noch auf einem anderen Server gesperrt (Absturz, langsamer Teleport): Gastmodus würde den
	-- Fortschritt dieser Sitzung verwerfen, also lieber mit Hinweis zum Wiederbeitritt trennen.
	local lockSeen = false
	local function kickLocked(): boolean
		if lockSeen and player.Parent and not profile.loaded then
			warn(("[Data] Spielstand von %d bleibt gesperrt – Spieler getrennt"):format(userId))
			player:Kick("Your save is still open on another server. Please rejoin in 2-3 minutes.")
			return true
		end
		return false
	end

	task.delay(LOAD_TIMEOUT, function()
		if profiles[player] == profile and not profile.loaded and not kickLocked() then
			warn(("[Data] Laden für %s dauert zu lange – Gastmodus"):format(player.Name))
			profile.guest = true
			finishLoading(player, profile)
			notify(player, "Loading your save took too long. You're playing as a guest – progress won't be saved.", "error")
		end
	end)

	for attempt = 1, MAX_ATTEMPTS do
		if not player.Parent or profile.loaded then
			return
		end
		local lockedOut = false
		local tooNew = false
		local loaded: Data? = nil
		local ok, err = pcall(function()
			dataStore:UpdateAsync("p_" .. userId, function(old: any)
				local now = os.time()
				-- In Studio gibt es keinen zweiten Server; ein Lock stammt dort von einer abgebrochenen Session.
				if type(old) == "table" and not RunService:IsStudio() and not WindSchema.canTakeLock(old.lock, jobId, now) then
					lockedOut = true
					return nil
				end
				if WindSchema.isNewerVersion(old) then
					tooNew = true
					return nil
				end
				local data = WindSchema.sanitize(old)
				data.lock = { jobId = jobId, time = now }
				loaded = data
				return data
			end)
		end)
		if ok and loaded then
			if profiles[player] ~= profile or profile.loaded or closing then
				-- Während des Ladens gegangen, schon Gast (Zeitsperre) oder Server fährt herunter
				-- (BindToClose hat dieses Profil übersprungen): Lock sofort wieder freigeben
				profile.released = closing or profile.released
				task.spawn(write, player, loaded, true)
				return
			end
			profile.data = loaded
			print(("[Data] Spielstand von %s geladen (%d Turbinen)"):format(player.Name, #loaded.turbines))
			finishLoading(player, profile)
			return
		end
		if ok and tooNew then
			warn(("[Data] Spielstand von %d stammt von einer neueren Spielversion – Gastmodus"):format(userId))
			break
		end
		if not ok then
			warn(("[Data] Laden fehlgeschlagen (Versuch %d): %s"):format(attempt, tostring(err)))
			if RunService:IsStudio() then
				break -- Studio ohne API-Zugriff: nicht 30 s warten
			end
		elseif lockedOut then
			lockSeen = true
			warn(("[Data] Spielstand von %d ist noch auf einem anderen Server aktiv (Versuch %d)"):format(userId, attempt))
		end
		task.wait(2 ^ attempt)
	end

	if profile.loaded or kickLocked() then
		return
	end
	profile.guest = true
	finishLoading(player, profile)
	if RunService:IsStudio() then
		notify(player, "Saving is off in Studio. Publish + enable API access to test saving.", "error")
	else
		notify(player, "We couldn't load your save. You're playing as a guest – progress won't be saved.", "error")
	end
end

-- Schreibt einen Stand. release = Lock freigeben (Verlassen, Server-Ende).
function write(player: Player, data: Data, release: boolean): boolean
	local dataStore = getStore()
	if not dataStore then
		return false
	end
	local userId = player.UserId
	savingUsers[userId] = (savingUsers[userId] or 0) + 1
	local gen = (saveGen[userId] or 0) + 1
	saveGen[userId] = gen
	local function stale(): boolean
		return saveGen[userId] ~= gen or (not release and profiles[player] == nil)
	end
	local success = false
	for attempt = 1, MAX_ATTEMPTS do
		if stale() then
			break
		end
		local stolen, skipped = false, false
		local ok, err = pcall(function()
			dataStore:UpdateAsync("p_" .. userId, function(old: any)
				if stale() then
					skipped = true
					return nil
				end
				local now = os.time()
				if type(old) == "table" and type(old.lock) == "table" and old.lock.jobId ~= jobId
					and not WindSchema.canTakeLock(old.lock, jobId, now) then
					stolen = true
					return nil -- ein anderer Server besitzt den Stand: nichts überschreiben
				end
				data.lock = if release then nil else { jobId = jobId, time = now }
				return data
			end)
		end)
		if ok then
			success = not stolen and not skipped
			if stolen then
				warn(("[Data] Speichern von %d übersprungen: fremder Lock"):format(userId))
			end
			break
		end
		warn(("[Data] Speichern fehlgeschlagen (Versuch %d): %s"):format(attempt, tostring(err)))
		if attempt < MAX_ATTEMPTS then
			task.wait(if closing then 1 else 2 ^ attempt)
		end
	end
	savingUsers[userId] -= 1
	if savingUsers[userId] <= 0 then
		savingUsers[userId] = nil
		saveGen[userId] = nil
	end
	return success
end

function DataService.save(player: Player, release: boolean): boolean
	local profile = profiles[player]
	if not profile or not profile.loaded or profile.guest or profile.released then
		return false
	end
	return write(player, collect(player, profile), release)
end

local function onPlayerAdded(player: Player)
	if profiles[player] or not player.Parent then
		return
	end
	local profile: Profile = {
		data = WindSchema.default(),
		guest = false,
		loaded = false,
		ready = Instance.new("BindableEvent"),
	}
	profiles[player] = profile
	task.spawn(load, player, profile)
end
ensureProfile = onPlayerAdded

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if profile and profile.loaded and not profile.guest and not profile.released then
		task.spawn(write, player, collect(player, profile), true)
	end
	for _, callback in leavingCallbacks do
		local ok, err = pcall(function()
			callback(player)
		end)
		if not ok then
			warn("[Data] onLeaving-Fehler:", err)
		end
	end
	profiles[player] = nil
	if profile then
		if not profile.loaded then
			profile.loaded = true
			profile.ready:Fire()
		end
		task.delay(1, function()
			profile.ready:Destroy()
		end)
	end
end

function DataService.init()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player in profiles do
				task.spawn(DataService.save, player, false)
			end
		end
	end)

	game:BindToClose(function()
		closing = true
		local pending = 0
		for _, player in Players:GetPlayers() do
			local profile = profiles[player]
			if profile and profile.loaded and not profile.guest and not profile.released then
				profile.released = true
				pending += 1
				task.spawn(function()
					write(player, collect(player, profile), true)
					pending -= 1
				end)
			end
		end
		local started = os.clock()
		while (pending > 0 or next(savingUsers) ~= nil) and os.clock() - started < 25 do
			task.wait(0.2)
		end
	end)
end

return DataService
