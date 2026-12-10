--!strict
-- Remotes: zentrale Registry aller Netzwerk-Kanäle (Muster Conveyor Crew, nur RemoteEvents).
-- Der Server erzeugt die Instanzen (Remotes.init() einmal beim Start), der Client wartet darauf.
-- Neue Remotes werden NUR hier eingetragen. Zustand (Geld, Wind, Turbinen) läuft über Attribute.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"
local CLIENT_WAIT_TIMEOUT = 30

-- C2S = Client an Server, S2C = Server an Client.
local NAMES = {
	"Notify", -- S2C: (text, kind) kurzer Hinweis
	"BuyTurbines", -- C2S: (count) 1 oder 10
	"Repair", -- C2S: () nächste Reparatur; Server wählt die Turbine
	"BuyUpgrade", -- C2S: (kind) "rotor" | "gen" | "tower" | "cable" | Art aus WindConfig.EXTRAS (M6) | "spec" (M7)
	"BuyShip", -- C2S: () ein weiteres Wartungsschiff
	"ToggleContract", -- C2S: () Wartungsvertrag kaufen, danach an/pausieren
	"ClaimQuest", -- C2S: (index) erledigte Tagesaufgabe 1..QUEST_COUNT abholen
	"ToggleManager", -- C2S: (kind) "build" | "repair": einstellen, danach an/pausieren
	"ToggleSaving", -- C2S: () Sparmodus an (Ziel = aktueller Kontostand) / aus
	"StartResearch", -- C2S: (id) Forschung aus WindConfig.RESEARCH starten (ein Laborplatz)
	"BuyPerk", -- C2S: (id) nächste Stufe eines Perks aus WindConfig.PERKS mit Know-how kaufen
	"Repower", -- C2S: (land) Repowering (Prestige); land = true: nächster Standort aus der Land-Reihe (M7). Client bestätigt per zweitem Tippen
	"ToggleAutopilot", -- C2S: () Autopilot an/aus (braucht Perk auto)
	"ToggleInsurance", -- C2S: () Versicherung an/aus (M6)
	"SignPpa", -- C2S: (index, f) Stromliefervertrag 1..#PPA_KINDS aus dem aktuellen Angebot zum angezeigten Preis f abschließen (M6)
	"Travel", -- C2S: (siteId) zu einem freigeschalteten Standort wechseln (M7): Teleport oder, ohne Place, im selben Server
	"SellH2", -- C2S: () Wasserstoff aus dem Lager verkaufen (M7)
	"SetSkin", -- C2S: (id) Lackierung aus WindConfig.SKINS wählen (M8, nur freigeschaltete)
	"OpenDoor", -- C2S: () nächstes Adventstürchen öffnen (M8)
	"ArcadeStart", -- C2S: () Runde „Gull Glide“ am Automaten beginnen (M11; Server merkt sich die Startzeit)
	"ArcadeEnd", -- C2S: (score) Runde beenden; Server deckelt die Punkte auf die Spielzeit (M11)
	"Visit", -- C2S: (target) 0 = eigener Plot, −1 = AFK-Lounge, sonst UserId eines Spielers mit Plot (M12)
	"Like", -- C2S: (userId) Park eines anderen Spielers liken, nur in seiner Nähe, 1× je UTC-Tag (M12)
	"SpawnCar", -- C2S: (stand) Mietauto am Stand 1..#PlotLayout.carStands() holen, nur in der Nähe (M13)
	"RedeemCode", -- C2S: (code) Promo-Code aus Server/Services/Codes einlösen, Text ≤ 32 Zeichen (M15)
	"Spin", -- C2S: () Glücksrad drehen, nur gratis Drehs (M18); Ergebnis als Spieler-Attribut SpinResult
}

local Remotes = {}

local folder: Folder? = nil

function Remotes.init()
	assert(RunService:IsServer(), "Remotes.init darf nur auf dem Server laufen")
	if folder then
		return
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = FOLDER_NAME
	for _, name in NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = newFolder
	end
	newFolder.Parent = ReplicatedStorage
	folder = newFolder
end

function Remotes.event(name: string): RemoteEvent
	assert(table.find(NAMES, name), "Unbekanntes Remote: " .. name)
	if not folder then
		assert(not RunService:IsServer(), "Remotes.init() wurde noch nicht aufgerufen")
		local found = ReplicatedStorage:WaitForChild(FOLDER_NAME, CLIENT_WAIT_TIMEOUT)
		assert(found and found:IsA("Folder"), "Remotes-Ordner nicht gefunden")
		folder = found
	end
	local remote = (folder :: Folder):WaitForChild(name, CLIENT_WAIT_TIMEOUT)
	assert(remote and remote:IsA("RemoteEvent"), "Remote fehlt: " .. name)
	return remote
end

return Remotes
