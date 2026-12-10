--!strict
-- WindConfig: alle Balancing-Werte des Heimatparks. Quelle: Web-Original „Windpark Tycoon“
-- (Artifact, Spielstand v29); Zeilenangaben „Z.“ beziehen sich auf die Analyse-Notiz.

local WindConfig = {}

-- Leistungskurve (Z. 404, 407)
WindConfig.CUT_IN = 3 -- m/s
WindConfig.CUT_OUT = 25 -- m/s, ab hier Abschaltung
WindConfig.ROTOR_RATED = { 12, 11, 10, 9.5, 9, 8.5, 8, 7.5 } -- Rotor-Stufe 0..7 -> Volllast ab (m/s)
WindConfig.ROTOR_COST = { 1500, 6000, 20000, 60000, 180000, 2e6, 1.2e7 } -- Preis der nächsten Stufe

-- Generator (Z. 405–406)
WindConfig.GEN_MW = { 3, 5, 8, 10, 12, 15, 18, 22, 26, 30 } -- Stufe 0..9 -> MW je Turbine
WindConfig.GEN_COST = { 2500, 9000, 30000, 90000, 250000, 1.5e6, 6e6, 3e7, 1.5e8 }

-- Turm (Z. 892, 1179–1180): +4 % Wind auf Nabenhöhe je Stufe
WindConfig.TOWER_COST = { 3000, 12000, 40000, 120000, 400000 }
WindConfig.TOWER_WIND_PER_LVL = 0.04

-- Wirtschaft (Z. 401–403)
WindConfig.BASE_COST = 400
WindConfig.COST_GROWTH = 1.2
WindConfig.START_MONEY = 500
WindConfig.EUR_PER_MWS = 2 -- Spielgeld je MW und Sekunde bei Normalpreis

-- Verschleiß und Wartung (Z. 889–890, 1003–1004, 1170)
WindConfig.WEAR = 0.04 -- Zustandsverlust in %/s bei Volllast (× powerFactor)
WindConfig.EFF_BASE = 0.6 -- Wirkungsgrad bei Zustand 0 (bei 100: 1,0)
WindConfig.MAINT_PER_PCT = 3 -- Geld je %-Punkt und MW
WindConfig.REPAIR_PCT = 50 -- Defekt kostet 50 %-Punkte extra
WindConfig.REPAIR_BASE_S = 6 -- Reparaturdauer: Sockel
WindConfig.REPAIR_S_PER_PCT = 0.12 -- je fehlendem %-Punkt
WindConfig.REPAIR_DOWN_S = 15 -- Aufschlag bei Defekt

-- Parkeffekt (Z. 1009, ohne Wake-Steering): min(0,25; max(0, n − 8)·0,004)
WindConfig.WAKE_FREE = 8
WindConfig.WAKE_PER_TURBINE = 0.004
WindConfig.WAKE_MAX = 0.25

-- Netzanschluss/Kabel (Z. 409–410): Stufe 0..7 -> Einspeisegrenze des Parks; Kosten × Baukostenfaktor Cuxhaven (build = 1)
WindConfig.CABLE_MW = { 30, 80, 200, 500, 1200, 3000, 6000, 12000 }
WindConfig.CABLE_COST = { 8000, 30000, 100000, 350000, 1200000, 5e6, 2.5e7 }

-- Plot
WindConfig.MAX_TURBINES = 48 -- Vorschlag (Notiz: 40–60), in Studio messen
WindConfig.TUTORIAL_STEPS = 3 -- Erste-Minute-Führung (Review), nicht das 12-Schritte-Tutorial

-- Wind-Drift (Z. 1247, ohne Ereignisse und Jahreszeiten); Heimat = Cuxhaven (wind 10)
WindConfig.HOME_WIND = 10 -- mittlerer Wind (m/s), auch Startwind
WindConfig.TARGET_SPREAD = 8 -- Ziel = max(0, HOME_WIND − 8 + (rnd+rnd)·8)
WindConfig.TARGET_MIN_S = 20 -- neues Ziel alle 20–60 s
WindConfig.TARGET_MAX_S = 60
WindConfig.APPROACH = 0.15 -- Annäherung je s
WindConfig.GUST = 1.2 -- Böen: (rnd − 0,5)·√dt·1,2
WindConfig.WIND_MAX = 30

-- M2: Tageszeit und Strompreis (Z. 401, 903, 1006): 1 Spielstunde = 25 s, ein Tag = 10 min; nur HUD-Uhr, kein Licht
WindConfig.HOUR_S = 25
WindConfig.PRICE_CURVE = { 0.6, 0.55, 0.5, 0.5, 0.55, 0.7, 0.95, 1.2, 1.25, 1.1, 1, 0.9, 0.8, 0.8, 0.85, 0.95, 1.15, 1.4,
	1.55, 1.5, 1.3, 1.1, 0.9, 0.7 } -- Faktor je Stunde 0..23, linear interpoliert

-- M2: Schiffe/Teams und Wartungsvertrag (Z. 887, 890, 1496); Kosten × Baukostenfaktor Cuxhaven (1)
WindConfig.SHIP_BASE = 15000
WindConfig.SHIP_GROWTH = 2.2
WindConfig.MAX_SHIPS = 5
WindConfig.CONTRACT_COST = 5000
WindConfig.CONTRACT_AT = 40 -- bestellt automatisch unter diesem Zustand (%) und bei Defekt
WindConfig.CONTRACT_FEE = 1.25 -- Aufpreis auf die Wartungskosten

-- M2: Ereignisse (Z. 888, 904–905, 1206–1229, 2304). Nur Sturm, Flaute, Defekt; „none“ steht für die
-- Ereignisse des Originals, die erst später kommen (hält die Sturmhäufigkeit wie im Original bei ~21 %).
WindConfig.EVENT_FIRST_S = 120 -- erstes Ereignis nach Serverstart
WindConfig.EVENT_MIN_S = 60
WindConfig.EVENT_MAX_S = 180
WindConfig.FORECAST_S = 90 -- Vorhersage so lange vorher sichtbar
WindConfig.EVENT_WEIGHTS = { defect = 0.4, storm = 0.3, calm = 0.3, none = 0.4 }
WindConfig.EVENT_DUR = { storm = { 40, 70 }, calm = { 45, 90 } } -- s
WindConfig.EVENT_WIND = { storm = { 24, 30 }, calm = { 0, 2.5 } } -- m/s
WindConfig.STORM_WEAR = 0.15 -- zusätzlicher Verschleiß in %/s im Sturm
WindConfig.STORM_BREAK = 0.003 -- Ausfallrisiko je s im Sturm × (1,1 − Zustand/100)
-- Statt calmStart (keine Störungen bis zum 2. Standort): Ereignisse treffen einen Park erst ab so vielen Turbinen
WindConfig.EVENTS_MIN_TURBINES = 12

-- M3: Ziele (Original Z. 446–454, 1418–1456, 1628–1670). „Typische Einnahmen“ je s =
-- Nennleistung · EUR_PER_MWS · TYPICAL_LOAD · Erfolgsbonus; Belohnungen sind Vielfache davon.
WindConfig.TYPICAL_LOAD = 0.35
WindConfig.QUEST_COUNT = 3 -- Tagesaufgaben je UTC-Tag
WindConfig.QUEST_MIN = 2000 -- Belohnung je Aufgabe: max(QUEST_MIN, typisch · QUEST_S)
WindConfig.QUEST_S = 180
WindConfig.DAILY_MIN = 1000 -- Tagesbonus: max(DAILY_MIN, typisch · DAILY_S) · min(Serie, DAILY_MAX_STREAK)
WindConfig.DAILY_S = 120
WindConfig.DAILY_MAX_STREAK = 7
-- Spielzeit-Geschenke je Sitzung (Neustart bei jedem Beitritt): { Minuten, typische Einnahmen in s, Mindestbetrag }.
-- Nach der letzten Stufe alle PLAYTIME_REPEAT_MIN Minuten noch einmal die letzte Belohnung.
WindConfig.PLAYTIME = {
	{ 5, 60, 500 },
	{ 10, 120, 1000 },
	{ 20, 240, 2500 },
	{ 30, 360, 4000 },
	{ 45, 540, 6000 },
	{ 60, 720, 10000 },
}
WindConfig.PLAYTIME_REPEAT_MIN = 30
WindConfig.ACH_BONUS = 0.02 -- +2 % Einnahmen je Erfolg
WindConfig.GULL_FIRST_S = 90 -- erste Goldmöwe nach dem Laden
WindConfig.GULL_MIN_S = 120 -- danach alle 2–5 min
WindConfig.GULL_MAX_S = 300
WindConfig.GULL_SHOW_S = 12 -- so lange sichtbar
WindConfig.GULL_MIN = 500 -- Fang: max(GULL_MIN, typisch · GULL_S)
WindConfig.GULL_S = 60
WindConfig.GULL_REACH = 20 -- studs, ProximityPrompt-Reichweite (Server prüft mit Toleranz)

-- M11: AFK-Lounge neben dem Spawn: wer drinsteht, bekommt alle AFK_PAY_S einen Bonus zusätzlich zum Park-Ertrag.
-- Bonus je s = max(AFK_MIN_EPS, typisch · AFK_RATE). Angebrochene Intervalle beim Verlassen verfallen.
WindConfig.AFK_RATE = 0.25
WindConfig.AFK_MIN_EPS = 2
WindConfig.AFK_PAY_S = 30
-- M15: Promo-Codes (Großschreibung egal): Code → Sekunden typischer Einnahmen, mindestens CODE_MIN. Je Spieler einmal.
WindConfig.CODE_MIN = 2500
-- M15: Klänge (Creator Store, frei). Musik von APM (lizenziert für Roblox).
WindConfig.SOUNDS = {
	-- fröhlich, Küste: Sail Boat, Happy Daze (APM), Sunny Afternoon Ukulele & Whistle (DistroKid)
	music = { "rbxassetid://1840007459", "rbxassetid://1839993539", "rbxassetid://73306410221084" },
	click = "rbxassetid://15051647685",
	buy = "rbxassetid://135483737426662",
	success = "rbxassetid://99465753537158",
}
WindConfig.TREADMILL_SPEED = 10 -- studs/s, Band läuft nach hinten (+Z), der Client läuft gleich schnell dagegen
-- M11: Arcade „Gull Glide“ (Client-Minispiel). Server deckelt die Punkte auf die gespielte Zeit:
-- höchstens floor(Spielzeit / ARCADE_GAP_S) und ARCADE_MAX_SCORE. Lohn je Punkt = max(ARCADE_MIN_POINT, typisch · ARCADE_POINT_S).
WindConfig.ARCADE_GAP_S = 1.4 -- Client braucht ~1.6 s je Hindernis; etwas Toleranz für Latenz
WindConfig.ARCADE_MAX_SCORE = 50
WindConfig.ARCADE_ROUNDS_PER_HOUR = 12 -- Audit: begrenzt Bot-Runden (Start/Ende ohne Spielen); echte Spieler merken es kaum
WindConfig.ARCADE_MIN_POINT = 10
WindConfig.ARCADE_POINT_S = 1 -- perfektes Spiel ≈ 0.7 × Park-Ertrag: Bonus, kein Ersatz fürs Bauen
WindConfig.ARCADE_REACH = 16 -- studs: Start nur am Automaten

-- M12: Social. Like = 1 je Spieler und Park und UTC-Tag; der Besitzer bekommt LIKE_REWARD_S typische Einnahmen.
WindConfig.LIKES_PER_DAY = 20
WindConfig.LIKE_REWARD_S = 30
WindConfig.LIKE_MIN = 100
WindConfig.LIKE_MIN_ACCOUNT_DAYS = 3 -- Audit: frische Zweitkonten können nicht für Belohnungen liken
-- Server-Ziel: alle zusammen verdienen in GOAL_ROUND_S so viel wie GOAL_SHARE der typischen Einnahmen aller,
-- dann bekommt jeder GOAL_REWARD_S eigene typische Einnahmen. Je Runde einmal.
WindConfig.GOAL_ROUND_S = 1200
WindConfig.GOAL_SHARE = 0.5
WindConfig.GOAL_MIN = 5000
WindConfig.GOAL_REWARD_S = 120
WindConfig.GOAL_REWARD_MIN = 500

-- M13: Mietautos (kostenlos, nur Fortbewegung). Tempo in studs/s, Raten in studs/s², Lenkung in rad/s.
WindConfig.CAR_MAX_SPEED = 70
WindConfig.CAR_REVERSE_SHARE = 0.35 -- Rückwärts höchstens dieser Anteil von CAR_MAX_SPEED
WindConfig.CAR_ACCEL = 28
WindConfig.CAR_BRAKE = 70
WindConfig.CAR_COAST = 18 -- Ausrollen ohne Gas
WindConfig.CAR_TURN = 1.7
WindConfig.CAR_TURN_FULL_AT = 18 -- ab diesem Tempo volle Lenkung (im Stand keine)
WindConfig.CAR_IDLE_S = 120 -- leeres Auto verschwindet danach
WindConfig.CAR_STAND_REACH = 24 -- studs: Auto nur am Stand holen
WindConfig.CAR_SPAWN_COOLDOWN_S = 3

-- M4: Manager (Original Z. 823–835, 1673–1716, 1767–1817). Zustand 0 = nicht eingestellt, 1 = an, 2 = pausiert.
WindConfig.MGR_COST = { build = 50000, repair = 60000 } -- Bauleiter, Werkstattleiter
WindConfig.MGR_HZ = 1 -- Manager entscheiden einmal je s (nicht in jedem Takt)
WindConfig.MGR_RESERVE = 2 -- Bauleiter kauft nur, wenn Ausgebbares ≥ 2 × Preis (50 % Reserve)
WindConfig.MGR_SHIP_LOAD = 12 -- Bauleiter kauft ein Schiff ab mehr als 12 Turbinen je Schiff
WindConfig.MGR_SOON_S = 90 -- Werkstatt stellt nichts ein, wenn ein Sturm in weniger als 90 s kommt
WindConfig.MGR_CHEAP_PRICE = 0.8 -- „billiger Strom“: Wartung auch unter 75 % Zustand
WindConfig.MGR_NEEDED = 50 -- unter diesem Zustand (oder defekt) ist Wartung nötig, auch im Sparmodus
WindConfig.MGR_OPTIONAL = 75 -- bei gutem Zeitpunkt Wartung schon unter diesem Zustand
WindConfig.SAVING_MAX = 1e15

-- M4: Offline-Ertrag als Formel (Entscheidung 5): gemessener Durchschnitt × min(Abwesenheit, 8 h) × 50 %
WindConfig.OFFLINE_MAX_S = 8 * 3600
WindConfig.OFFLINE_RATE = 0.5
WindConfig.OFFLINE_MIN_S = 60 -- kürzere Abwesenheit zählt nicht
WindConfig.AVG_TAU_S = 600 -- gleitender Durchschnitt der Einnahmen (Zeitkonstante, ein Spieltag)

-- M1: Server-Takt und Welt (keine Balancing-Werte des Originals)
WindConfig.TICK_HZ = 4 -- Ertrag, Verschleiß, Reparatur, Wind
WindConfig.TICK_WARN_MS = 25 -- M9: live warnen, wenn ein Servertakt (alle Parks) länger dauert
WindConfig.PLOT_COUNT = 8 -- = Max Players
WindConfig.PLOT_PITCH = 230 -- Abstand der Plots entlang der Küste (studs)
WindConfig.GRID_COLS = 8 -- Turbinen je Reihe; GRID_COLS · GRID_ROWS = MAX_TURBINES
WindConfig.GRID_ROWS = 6
WindConfig.GRID_SPACING_X = 26 -- quer zur Windrichtung (Rotordurchmesser ≈ 23)
WindConfig.GRID_SPACING_Z = 24 -- in Windrichtung
WindConfig.GRID_FIRST_ROW = 24 -- Abstand der ersten Reihe von der Küstenlinie

-- M1: Darstellung der Rotoren (nur Client)
WindConfig.ROTOR_SPIN_MAX = 2.5 -- rad/s ab Nennwind (darunter proportional zum Nabenwind, PowerCurve.spinFactor)
WindConfig.ROTOR_INERTIA_S = 1.6 -- Zeitkonstante beim Hoch- und Auslaufen des Rotors
WindConfig.RENDER_CAP = 32 -- Turbinen je Park als Modell in der Welt; alle weiteren nur in der Park-Übersicht (HUD)
WindConfig.ROTOR_VIEW_OWN = 400 -- studs: eigene Rotoren drehen bis zu dieser Entfernung
WindConfig.ROTOR_VIEW_OTHER = 180 -- studs: fremde Plots nur in der Nähe
WindConfig.ROTOR_MAX_SPINNING = 64 -- höchstens so viele Rotoren je Frame

-- M5: Forschung (RESEARCH, Original Z. 424–436), ein Laborplatz, Dauer in Minuten Echtzeit (läuft offline weiter).
-- Nur, was im Heimatpark wirkt: ohne crane (Onshore), storage (Batterie), h2 und Megaprojekte.
-- Port: serial braucht recycle statt crane. value = Faktor bzw. Cut-out in m/s. Texte erscheinen im Spiel.
export type Research = { id: string, name: string, desc: string, cost: number, min: number, value: number, req: string? }
WindConfig.RESEARCH = {
	{ id = "drones", name = "Inspection drones", desc = "Maintenance 25% faster", cost = 15000, min = 2, value = 0.75 },
	{ id = "recycle", name = "Recyclable rotor blades", desc = "Maintenance 20% cheaper", cost = 40000, min = 4, value = 0.8 },
	{ id = "pitch", name = "AI pitch control", desc = "+5% output", cost = 80000, min = 5, value = 1.05 },
	{ id = "crane", name = "Heavy-lift cranes", desc = "Onshore turbines 75% instead of 60% of the size", cost = 120000, min = 6, value = 0.75 }, -- M7
	{ id = "storage", name = "Grid-scale storage", desc = "Battery capacity +50%", cost = 200000, min = 8, value = 1.5 }, -- M6
	{ id = "h2", name = "PEM electrolysis", desc = "+25% hydrogen per MWh", cost = 300000, min = 8, value = 1.25 }, -- M7
	{ id = "grid", name = "HVDC technology", desc = "Grid connection +25% capacity", cost = 500000, min = 10, value = 1.25 },
	{ id = "storm", name = "Storm control", desc = "Turbines only shut down at 28 instead of 25 m/s", cost = 800000, min = 12, value = 28 },
	{ id = "super", name = "Superconducting generators", desc = "+15% output per turbine", cost = 2e6, min = 15, value = 1.15, req = "pitch" },
	{ id = "serial", name = "Series production", desc = "All turbines 15% cheaper", cost = 5e6, min = 20, value = 0.85, req = "recycle" },
	{ id = "trade", name = "AI power trading", desc = "+8% power revenue", cost = 1e7, min = 25, value = 1.08, req = "super" },
} :: { Research }

-- M5: Repowering (Prestige, Z. 898, 1007, 1514–1519)
WindConfig.PRESTIGE_MIN = 4e6 -- earned in diesem Durchgang
WindConfig.PRESTIGE_BONUS = 0.1 -- +10 % Einnahmen je Punkt; je Punkt auch +1 Know-how
WindConfig.MAX_PRESTIGE = 1e6

-- M5: Konzernzentrale (PERKS, Z. 521–545), Kosten in Know-how je Stufe. value = Wirkung je Stufe.
-- Weggelassen: away (Entscheidung 5: Offline höchstens 8 h), boerse, vip, fabl (Systeme fehlen).
export type Perk = { id: string, name: string, desc: string, cost: { number }, value: number, req: string? }
local GROW_COST = table.create(300, 0)
for i = 1, 300 do
	GROW_COST[i] = math.round(10 * 1.35 ^ (i - 1))
end
WindConfig.PERKS = {
	{ id = "akad", name = "Manager academy", desc = "Managers stay hired when repowering", cost = { 5 }, value = 1 },
	{ id = "auto", name = "Autopilot", desc = "Repowers automatically once a run yields at least 50% more points (min. 3), can be switched off", cost = { 12 }, value = 1, req = "akad" },
	{ id = "cap", name = "Starting capital", desc = "Restart with 10,000 / 100,000 / 1M cr", cost = { 2, 6, 15 }, value = 1 },
	{ id = "lab", name = "Research network", desc = "Research 25% faster per level", cost = { 4, 10 }, value = 0.25 },
	{ id = "modul", name = "Modular construction", desc = "Each further turbine costs only 18% / 16% more instead of 20%", cost = { 8, 20 }, value = 0.02 },
	{ id = "eff", name = "Operational excellence", desc = "+5% income per level, forever", cost = { 5, 12, 25 }, value = 0.05 },
	{ id = "svc", name = "Maintenance know-how", desc = "Maintenance and repairs 15% cheaper per level", cost = { 3, 8 }, value = 0.15 },
	{ id = "start", name = "Head start", desc = "After repowering, 3 / 6 turbines are already standing", cost = { 3, 8 }, value = 3 },
	{ id = "netz", name = "Grid priority", desc = "After repowering, the grid connection starts at level 1 / 2", cost = { 5, 12 }, value = 1 },
	{ id = "treue", name = "Loyalty bonus", desc = "The daily bonus is three times as large", cost = { 2 }, value = 3 },
	{ id = "grow", name = "Corporate growth", desc = "Endless: +3% income per level", cost = GROW_COST, value = 0.03 },
	{ id = "gull", name = "Gull food", desc = "Golden gulls appear twice as often and bring three times as much", cost = { 3 }, value = 3 },
} :: { Perk }
WindConfig.START_CAP = { 500, 1e4, 1e5, 1e6 } -- Startgeld nach Repowering je Stufe von cap (0..3)
WindConfig.AUTO_MIN_GAIN = 3 -- Autopilot: mindestens so viele neue Punkte …
WindConfig.AUTO_RATIO = 0.5 -- … und mindestens 50 % der vorhandenen

-- M6: weitere Ausbauten (Original Z. 411–422, 540, 874, 1166–1170, 1296–1320). Kauf wie Rotor/Generator über
-- BuyUpgrade; Stufe = Feld gleichen Namens im Spielstand. value = Wirkung je Stufe. desc steht im HUD unter dem Namen (kurz halten).
-- Weggelassen (Systeme fehlen): Vogelradar, Blitzschutz, Sägezahn, Blattheizung, Besucherzentrum, Muschelzucht, Wellenkraft.
export type Extra = { kind: string, name: string, desc: string, cost: { number }, value: number }
local TUNE_COST = table.create(19, 0)
for i = 1, 19 do -- Stufe 20 (1.2e15) läge über MAX_MONEY 1e15
	TUNE_COST[i] = 1e6 * 3 ^ (i - 1) -- 1e6·3^Stufe, im Original endlos; 20 Stufen reichen bis über MAX_MONEY
end
WindConfig.PV_MW = { 0, 5, 15, 40, 100, 250 } -- Solarfeld-Stufe 0..5 -> MW bei voller Sonne
WindConfig.BAT_MWH = { 0, 20, 60, 150, 400, 1000 } -- Batterie-Stufe 0..5 -> Kapazität
WindConfig.EXTRAS = {
	{ kind = "lep", name = "Erosion protection", desc = "−20% blade wear per level", cost = { 10000, 50000, 200000 }, value = 0.2 },
	{ kind = "kolk", name = "Scour protection", desc = "−15% wear per level", cost = { 20000, 80000, 300000 }, value = 0.15 },
	{ kind = "cms", name = "Condition monitoring", desc = "−25% faults per level", cost = { 8000, 40000, 150000 }, value = 0.25 },
	{ kind = "port", name = "Maintenance port", desc = "repairs 15% faster per level", cost = { 15000, 60000, 200000 }, value = 0.15 },
	{ kind = "heli", name = "Helicopter", desc = "ships work in storms (half speed)", cost = { 80000 }, value = 0.5 },
	{ kind = "wake", name = "Wake steering", desc = "−20% wake loss per level", cost = { 20000, 60000, 180000, 500000, 1.5e6 }, value = 0.2 },
	{ kind = "lidar", name = "LiDAR", desc = "+3% output, forecast 180 s", cost = { 35000 }, value = 0.03 },
	{ kind = "soft", name = "Trading software", desc = "+4% revenue, smarter battery", cost = { 15000, 70000, 250000 }, value = 0.04 },
	{ kind = "tune", name = "Fine tuning", desc = "+5% output per level", cost = TUNE_COST, value = 0.05 },
	{ kind = "pv", name = "Solar field", desc = "solar power by day", cost = { 8000, 25000, 75000, 220000, 650000 }, value = 0 },
	{ kind = "bat", name = "Battery", desc = "stores cheap power, sells it dear", cost = { 6000, 20000, 60000, 180000, 500000 }, value = 0 },
	-- M7 (Z. 872, 1193): Elektrolyseur und Pachtfläche (nur an Land)
	{ kind = "ely", name = "Electrolyzer", desc = "turns power into hydrogen", cost = { 10000, 35000, 1e5, 3e5, 9e5 }, value = 0 },
	{ kind = "area", name = "Land lease", desc = "room for more turbines", cost = { 6000, 25000, 1e5, 4e5, 1.5e6 }, value = 0 },
} :: { Extra }
WindConfig.LIDAR_FORECAST_S = 180
WindConfig.SUN_STORM = 0.3 -- Solar im Sturm (Original: Sturm/Gewitter)
WindConfig.BAT_HOURS = 4 -- volle Ladung/Entladung in 4 Spielstunden
WindConfig.BAT_EFF = 0.9 -- Wirkungsgrad beim Laden
WindConfig.BAT_LOW = 0.8 -- laden unter diesem Preis-Faktor (+ BAT_SOFT je Stufe Handelssoftware)
WindConfig.BAT_HIGH = 1.2 -- entladen über diesem Preis-Faktor (− BAT_SOFT je Stufe)
WindConfig.BAT_SOFT = 0.05

-- M6: Versicherung (Z. 896, 1182, 1340), ohne Minus: reicht das Geld nicht für die Prämie, endet der Schutz.
WindConfig.INS_RATE = 0.03 -- Prämie je s = Nennleistung (MW) · EUR_PER_MWS · INS_RATE
WindConfig.INS_PAY = 0.25 -- versicherte Ausfälle kosten nur noch 25 % der Reparatur
WindConfig.INS_WAIT_S = 60 -- Wartezeit nach dem Einschalten (Prämie läuft schon), gegen An/Aus kurz vor dem Sturm

-- M6: Stromlieferverträge (PPA, Z. 549–554): 3 Angebote je 10-min-Fenster, für alle Spieler gleich. Port: Preise
-- im Mittel ≤ 0,95 (= Tagesmittel) und Abschlussgebühr, damit kein Vertrag immer gewinnt (Analyse 2.5).
export type PpaKind = { id: string, name: string, days: number, lo: number, hi: number }
WindConfig.PPA_KINDS = {
	{ id = "dc", name = "Data center", days = 1, lo = 0.85, hi = 1.0 },
	{ id = "alu", name = "Aluminum smelter", days = 3, lo = 0.8, hi = 0.95 },
	{ id = "rail", name = "Railway", days = 0.5, lo = 0.88, hi = 1.02 },
} :: { PpaKind }
WindConfig.PPA_WINDOW_S = 600
WindConfig.PPA_FEE = 0.05 -- Gebühr = 5 % des typischen Erlöses über die Laufzeit
WindConfig.PPA_FEE_MIN = 1000

-- M7: Standorte (SITES, Original Z. 934–996). Jeder Standort ist eine eigene Welt (Entscheidung 1), freigeschaltet durch
-- Repowering in der gewählten Reihe (See/Land). wind = mittlerer Wind; storm/calm = Häufigkeit; wear/maint/price/build =
-- Faktoren (1 = Cuxhaven). unlock = Freischaltpreis des Originals, hier nur Reihenfolge und Wahl des Autopiloten.
-- placeId: Place im selben Universum (0 = noch nicht veröffentlicht → Wechsel im selben Server).
-- spec: Spezialisierung (einmal kaufen, wirkt nur in diesem Park; cux wirkt überall). Schlüssel siehe Tech.
export type Spec = { name: string, desc: string, cost: number, [string]: number? }
export type Site = {
	id: string, name: string, region: string, land: boolean, unlock: number, placeId: number,
	wind: number, storm: number, calm: number, wear: number, maint: number, price: number, build: number,
	areaMul: number?, spec: Spec,
}
WindConfig.SITES = {
	{ id = "cux", name = "Cuxhaven", region = "North Sea, Germany", land = false, unlock = 0, placeId = 0,
		wind = 10, storm = 1, calm = 1, wear = 1, maint = 1, price = 1, build = 1,
		spec = { name = "Offshore base Cuxhaven", desc = "Maintenance 25% faster in all farms", cost = 30000, time = 0.75 } },
	{ id = "capecod", name = "Cape Cod", region = "Atlantic, USA", land = false, unlock = 25000, placeId = 0,
		wind = 10.5, storm = 1.4, calm = 0.8, wear = 1.1, maint = 1.2, price = 1.3, build = 1.2,
		spec = { name = "Nor'easter reinforcement", desc = "Half storm wear in this farm", cost = 60000, stormWear = 0.5 } },
	{ id = "westkap", name = "Western Cape", region = "South Atlantic, South Africa", land = false, unlock = 40000, placeId = 0,
		wind = 11, storm = 1, calm = 0.6, wear = 1, maint = 0.8, price = 0.8, build = 0.9,
		spec = { name = "Salt protection coating", desc = "30% less wear in this farm", cost = 50000, wear = 0.7 } },
	{ id = "gujarat", name = "Gulf of Khambhat", region = "Arabian Sea, India", land = false, unlock = 60000, placeId = 0,
		wind = 8.5, storm = 0.6, calm = 1.8, wear = 0.9, maint = 0.6, price = 0.9, build = 0.7,
		spec = { name = "Low-wind rotors", desc = "Starts at 2 m/s, full power 1 m/s earlier", cost = 70000, cutIn = 2, rated = -1 } },
	{ id = "taiwan", name = "Taiwan Strait", region = "Pacific, Taiwan", land = false, unlock = 120000, placeId = 0,
		wind = 12, storm = 2.2, calm = 0.7, wear = 1.3, maint = 1.1, price = 1.4, build = 1.3,
		spec = { name = "Typhoon class", desc = "Runs in storms up to 30 m/s, 80% less storm damage", cost = 200000, cutOut = 30.01, stormBreak = 0.2 } },
	{ id = "patag", name = "Patagonia", region = "South Atlantic, Argentina", land = false, unlock = 250000, placeId = 0,
		wind = 13.5, storm = 1.5, calm = 0.3, wear = 1.4, maint = 1.8, price = 0.75, build = 1.1,
		spec = { name = "Remote monitoring", desc = "40% cheaper maintenance in this farm", cost = 300000, maint = 0.6 } },
	{ id = "bass", name = "Bass Strait", region = "Tasman Sea, Australia", land = false, unlock = 500000, placeId = 0,
		wind = 11.5, storm = 0.8, calm = 0.5, wear = 0.9, maint = 1, price = 1.2, build = 1.2,
		spec = { name = "Grid interconnection", desc = "Grid connection +50% in this farm", cost = 400000, grid = 1.5 } },
	{ id = "norw", name = "Utsira Nord", region = "North Sea, Norway", land = false, unlock = 1000000, placeId = 0,
		wind = 12.5, storm = 1.3, calm = 0.5, wear = 1.1, maint = 1.3, price = 1.1, build = 1.5,
		spec = { name = "Pumped-storage partnership", desc = "Curtailed power is paid at 50%", cost = 800000, curtail = 0.5 } },
	{ id = "dogger", name = "Dogger Bank", region = "North Sea, United Kingdom", land = false, unlock = 4000000, placeId = 0,
		wind = 11, storm = 1.2, calm = 0.6, wear = 1, maint = 0.9, price = 1.15, build = 0.8,
		spec = { name = "Shallow-water foundations", desc = "Turbines 25% cheaper in this farm", cost = 5000000, turbine = 0.75 } },
	{ id = "hokk", name = "Hokkaido", region = "Sea of Japan, Japan", land = false, unlock = 12000000, placeId = 0,
		wind = 12.5, storm = 1.6, calm = 0.5, wear = 1.2, maint = 1.2, price = 1.5, build = 1.4,
		spec = { name = "Grid link to Honshu", desc = "+25% power price in this farm", cost = 15000000, price = 1.25 } },
	{ id = "kast", name = "Castile", region = "Onshore · plateau, Spain", land = true, unlock = 8000, placeId = 0,
		wind = 7.5, storm = 0.6, calm = 1.3, wear = 0.8, maint = 0.5, price = 0.9, build = 0.45,
		spec = { name = "Hybrid farm with solar", desc = "+15% revenue from 9 am to 5 pm", cost = 20000, dayPrice = 1.15 } },
	{ id = "texas", name = "Texas Panhandle", region = "Onshore · Great Plains, USA", land = true, unlock = 30000, placeId = 0,
		wind = 8.5, storm = 1.3, calm = 0.8, wear = 1, maint = 0.6, price = 0.7, build = 0.4, areaMul = 0.5,
		spec = { name = "Grid expansion", desc = "Grid connection twice as large in this farm", cost = 60000, grid = 2 } },
	{ id = "tarfaya", name = "Tarfaya", region = "Onshore · Atlantic coast, Morocco", land = true, unlock = 90000, placeId = 0,
		wind = 9.5, storm = 0.5, calm = 0.4, wear = 1.3, maint = 0.7, price = 0.85, build = 0.5,
		spec = { name = "Sand protection film", desc = "40% less wear in this farm", cost = 120000, wear = 0.6 } },
	{ id = "gansu", name = "Gansu", region = "Onshore · Gobi Desert, China", land = true, unlock = 200000, placeId = 0,
		wind = 9, storm = 1, calm = 0.7, wear = 1.1, maint = 0.7, price = 0.6, build = 0.35,
		spec = { name = "Ultra-high-voltage line", desc = "+40% power price in this farm", cost = 250000, price = 1.4 } },
	{ id = "rgn", name = "Rio Grande do Norte", region = "Onshore · trade-wind coast, Brazil", land = true, unlock = 2500000, placeId = 0,
		wind = 10, storm = 0.3, calm = 0.25, wear = 1, maint = 0.6, price = 0.8, build = 0.45,
		spec = { name = "Trade-wind fine-tuning", desc = "+20% output in this farm", cost = 3000000, out = 1.2 } },
} :: { Site }
WindConfig.HOME_SITE = "cux"
-- Felder, die je Standort gespeichert werden (Park); alles andere gilt für die ganze Firma
WindConfig.PARK_FIELDS = { "turbines", "cable", "ships", "kolk", "port", "heli", "pv", "bat", "soc", "ely", "area", "spec", "avgEps" }
WindConfig.SEA_ONLY = { kolk = true, heli = true } -- Kolkschutz, Hubschrauber (Original: an Land Zufahrtsstraßen statt Kolkschutz)
WindConfig.LAND_ONLY = { area = true }
WindConfig.AWAY_RATE = 0.5 -- Parks an anderen Standorten bringen ihren Durchschnitt × 50 % (wie Offline)
-- Onshore (Z. 419–423): kleinere Turbinen, nachts gedrosselt, Fläche begrenzt
WindConfig.LAND_MW = 0.6 -- mit Forschung crane deren Wert
WindConfig.NIGHT_FROM, WindConfig.NIGHT_TO, WindConfig.NIGHT_MUL = 22, 6, 0.7 -- Schallschutz 22–6 Uhr
WindConfig.AREA_MAX = { 10, 25, 50, 100, 200, 500 } -- Turbinen je Pachtstufe (höchstens MAX_TURBINES)
WindConfig.SPEC_HOURS = { 9, 17 } -- Kastilien: Solar-Hybrid wirkt zwischen diesen Stunden
-- Wasserstoff (Z. 247–248, 1342): Elektrolyseur-MW je Stufe, kg je MWh, Preis je kg als Zufallsweg je Server
WindConfig.ELY_MW = { 0, 10, 30, 80, 200, 500 }
WindConfig.H2_PER_MWH = 20
WindConfig.H2_PRICE = { lo = 1.2, mid = 2.5, hi = 4, pull = 0.01, step = 0.08 } -- cr/kg; Rückzug zur Mitte und Schritt je √s
WindConfig.MAX_H2 = 1e12

-- M8: Lackierungen (Original SKINS, Z. 804). Nur Optik. need: "" frei, "ach:<id>" Erfolg, "prestige" ab 1 Punkt,
-- "pass" Gamepass SKIN_PASS_ID (0 = kein Pass angelegt, Pass-Lackierungen ausgeblendet). Farben: Turm/Gondel, Blätter, Fundament.
export type Skin = { id: string, name: string, need: string, how: string, body: Color3, blade: Color3, base: Color3, shine: number? }
WindConfig.SKINS = {
	{ id = "classic", name = "Classic", need = "", how = "", body = Color3.fromRGB(235, 238, 240), blade = Color3.fromRGB(235, 238, 240), base = Color3.fromRGB(230, 190, 40) },
	{ id = "tips", name = "Red tips", need = "", how = "", body = Color3.fromRGB(235, 238, 240), blade = Color3.fromRGB(210, 50, 45), base = Color3.fromRGB(230, 190, 40) },
	{ id = "dark", name = "Night shift", need = "ach:full", how = "achievement Full park", body = Color3.fromRGB(45, 48, 55), blade = Color3.fromRGB(70, 74, 82), base = Color3.fromRGB(30, 30, 34) },
	{ id = "gold", name = "Gold", need = "prestige", how = "repower once", body = Color3.fromRGB(215, 175, 60), blade = Color3.fromRGB(240, 205, 90), base = Color3.fromRGB(150, 115, 30), shine = 0.25 },
	{ id = "xmas", name = "Christmas", need = "ach:advent", how = "open 12 advent doors", body = Color3.fromRGB(200, 40, 45), blade = Color3.fromRGB(245, 245, 245), base = Color3.fromRGB(30, 120, 60) },
	{ id = "ocean", name = "Ocean", need = "pass", how = "Paint Shop pass", body = Color3.fromRGB(40, 110, 170), blade = Color3.fromRGB(150, 210, 235), base = Color3.fromRGB(20, 60, 100) },
	{ id = "sunset", name = "Sunset", need = "pass", how = "Paint Shop pass", body = Color3.fromRGB(240, 140, 60), blade = Color3.fromRGB(250, 200, 110), base = Color3.fromRGB(150, 60, 80) },
	{ id = "forest", name = "Forest", need = "pass", how = "Paint Shop pass", body = Color3.fromRGB(70, 120, 70), blade = Color3.fromRGB(190, 220, 170), base = Color3.fromRGB(90, 70, 50) },
	{ id = "neon", name = "Neon", need = "pass", how = "Paint Shop pass", body = Color3.fromRGB(25, 25, 35), blade = Color3.fromRGB(60, 255, 200), base = Color3.fromRGB(180, 60, 255) },
} :: { Skin }
WindConfig.SKIN_PASS_ID = 0 -- Gamepass „Paint Shop“; 0 = noch nicht angelegt (Joel legt ihn im Creator Dashboard an)
-- M8: Adventskalender (Z. 556–563): 1.–24. Dezember nach UTC, verpasste Türchen nachholbar
WindConfig.ADVENT_MIN, WindConfig.ADVENT_S = 1000, 300 -- Geschenk max(ADVENT_MIN, typisch · ADVENT_S)
WindConfig.ADVENT_LAST_MUL, WindConfig.ADVENT_LAST_KH = 5, 3 -- Türchen 24: ×5 und +3 Know-how
WindConfig.ADVENT_ACH = 12 -- ab so vielen Türchen im selben Jahr: Erfolg advent (Lackierung Christmas)
-- M8: globale Rangliste (OrderedDataStore): Firmenwert = lifetime + earned, alle LB_REFRESH_S Sekunden
WindConfig.LB_STORE = "LifetimeEarned_v1"
WindConfig.LB_REFRESH_S = 120
WindConfig.LB_SIZE = 10

-- M16: Mutationen je Turbine (Trend-Mechanik wie Grow a Garden): eine Turbine trägt höchstens eine, eine höhere ersetzt
-- eine niedrigere. mul wirkt auf den Ertrag (Mittel über laufende Turbinen, nach der Netzgrenze). Kein bezahlter Zufall.
-- rate: Chance je laufender Turbine und Sekunde, solange die Quelle aktiv ist; build: Chance je neu gebauter Turbine.
export type Mutation = { id: string, name: string, mul: number, color: Color3, source: string, how: string, rate: number, seasonal: boolean? }
WindConfig.MUTATIONS = {
	{ id = "golden", name = "Golden", mul = 2, color = Color3.fromRGB(255, 200, 40), source = "build", how = "3% chance on every new turbine", rate = 0.03 },
	{ id = "charged", name = "Charged", mul = 3, color = Color3.fromRGB(70, 200, 255), source = "storm", how = "lightning during storms", rate = 1 / 3000 },
	{ id = "aurora", name = "Aurora", mul = 4, color = Color3.fromRGB(120, 255, 170), source = "night", how = "rare at night (9 pm – 5 am)", rate = 1 / 60000 },
	-- saisonal: nur im Dezember (SNOW_MONTH), zählt nicht für den Erfolg „Mutation hunter“
	{ id = "frosty", name = "Frosty", mul = 5, color = Color3.fromRGB(170, 230, 255), source = "snow", how = "December: snowfall frosts turbines", rate = 1 / 400000, seasonal = true },
	{ id = "rainbow", name = "Rainbow", mul = 8, color = Color3.fromRGB(255, 90, 220), source = "rush", how = "very rare during a Wind Rush", rate = 1 / 80000 },
} :: { Mutation }
WindConfig.MUT_NIGHT_FROM, WindConfig.MUT_NIGHT_TO = 21, 5
WindConfig.MUT_ANNOUNCE = { rainbow = true, aurora = true, frosty = true } -- an alle Spieler im Server melden
WindConfig.DEX_BONUS = 0.05 -- Index-Belohnung: +5 % Ertrag für immer je entdeckter Mutation

-- M16: Wind Rush, ein weltweites Ereignis zur festen Uhrzeit (os.time, für alle Server gleich): alle RUSH_EVERY s für RUSH_S s
-- doppelter Ertrag und Rainbow-Chance. Der Client rechnet den Countdown aus derselben Uhr.
WindConfig.RUSH_EVERY = 1200
WindConfig.RUSH_S = 150
WindConfig.RUSH_MUL = 2
-- M20: Mega Storm, wöchentlich zur festen Zeit (os.date wday: 1 = Sonntag, 7 = Samstag), ×MEGA_MUL für MEGA_S s
WindConfig.MEGA_WDAY, WindConfig.MEGA_HOUR, WindConfig.MEGA_S, WindConfig.MEGA_MUL = 7, 18, 600, 3
-- M16: Freunde im Server: je Freund +FRIEND_BOOST Ertrag, höchstens FRIEND_MAX Freunde
WindConfig.FRIEND_BOOST = 0.1
WindConfig.FRIEND_MAX = 3
WindConfig.SNOW_MONTH = 12 -- M17: Schneefall (nur Optik) in diesem Monat (UTC)

-- M18: Glücksrad, nur gratis (kein bezahlter Zufall): 1 Dreh je UTC-Tag plus 1 je SPIN_EVERY_S Spielzeit (höchstens SPIN_MAX
-- gespeichert). Felder: kind cash (secs = typischer Ertrag × secs, mindestens min), mut (Mutation auf eine Turbine ohne höhere),
-- kh (Know-how). weight = relative Chance; Prozente stehen im Rad (Transparenz wie bei Roblox für Zufall verlangt).
export type WheelSlot = { kind: string, label: string, weight: number, secs: number?, min: number?, mut: string?, kh: number?, color: Color3 }
WindConfig.WHEEL = {
	{ kind = "cash", label = "Small cash", weight = 30, secs = 120, min = 800, color = Color3.fromRGB(64, 206, 76) },
	{ kind = "mut", label = "Golden", weight = 14, mut = "golden", color = Color3.fromRGB(255, 200, 40) },
	{ kind = "cash", label = "Big cash", weight = 18, secs = 360, min = 2000, color = Color3.fromRGB(40, 170, 90) },
	{ kind = "kh", label = "+1 know-how", weight = 8, kh = 1, color = Color3.fromRGB(150, 110, 255) },
	{ kind = "mut", label = "Charged", weight = 8, mut = "charged", color = Color3.fromRGB(70, 200, 255) },
	{ kind = "cash", label = "Huge cash", weight = 12, secs = 1200, min = 5000, color = Color3.fromRGB(255, 150, 28) },
	{ kind = "mut", label = "Aurora", weight = 3, mut = "aurora", color = Color3.fromRGB(120, 255, 170) },
	{ kind = "mut", label = "RAINBOW", weight = 1, mut = "rainbow", color = Color3.fromRGB(255, 90, 220) },
} :: { WheelSlot }
WindConfig.SPIN_EVERY_S = 1200
WindConfig.SPIN_MAX = 3

return WindConfig
