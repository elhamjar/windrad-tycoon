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
WindConfig.ACH_BONUS = 0.02 -- +2 % Einnahmen je Erfolg
WindConfig.GULL_FIRST_S = 90 -- erste Goldmöwe nach dem Laden
WindConfig.GULL_MIN_S = 120 -- danach alle 2–5 min
WindConfig.GULL_MAX_S = 300
WindConfig.GULL_SHOW_S = 12 -- so lange sichtbar
WindConfig.GULL_MIN = 500 -- Fang: max(GULL_MIN, typisch · GULL_S)
WindConfig.GULL_S = 60
WindConfig.GULL_REACH = 20 -- studs, ProximityPrompt-Reichweite (Server prüft mit Toleranz)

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
WindConfig.PLOT_COUNT = 8 -- = Max Players
WindConfig.PLOT_PITCH = 230 -- Abstand der Plots entlang der Küste (studs)
WindConfig.GRID_COLS = 8 -- Turbinen je Reihe; GRID_COLS · GRID_ROWS = MAX_TURBINES
WindConfig.GRID_ROWS = 6
WindConfig.GRID_SPACING_X = 26 -- quer zur Windrichtung (Rotordurchmesser ≈ 23)
WindConfig.GRID_SPACING_Z = 24 -- in Windrichtung
WindConfig.GRID_FIRST_ROW = 24 -- Abstand der ersten Reihe von der Küstenlinie

-- M1: Darstellung der Rotoren (nur Client)
WindConfig.ROTOR_SPIN_MAX = 2.5 -- rad/s bei powerFactor 1
WindConfig.ROTOR_VIEW_OWN = 400 -- studs: eigene Rotoren drehen bis zu dieser Entfernung
WindConfig.ROTOR_VIEW_OTHER = 180 -- studs: fremde Plots nur in der Nähe
WindConfig.ROTOR_MAX_SPINNING = 64 -- höchstens so viele Rotoren je Frame

-- M5: Forschung (RESEARCH, Original Z. 424–436), ein Laborplatz, Dauer in Minuten Echtzeit (läuft offline weiter).
-- Nur, was im Heimatpark wirkt: ohne crane (Onshore), storage (Batterie), h2 und Megaprojekte.
-- Port: serial braucht recycle statt crane. value = Faktor bzw. Cut-out in m/s. Texte erscheinen im Spiel.
export type Research = { id: string, name: string, desc: string, cost: number, min: number, value: number, req: string? }
WindConfig.RESEARCH = {
	{ id = "drones", name = "Inspection drones", desc = "Maintenance 25 % faster", cost = 15000, min = 2, value = 0.75 },
	{ id = "recycle", name = "Recyclable rotor blades", desc = "Maintenance 20 % cheaper", cost = 40000, min = 4, value = 0.8 },
	{ id = "pitch", name = "AI pitch control", desc = "+5 % output", cost = 80000, min = 5, value = 1.05 },
	{ id = "storage", name = "Grid-scale storage", desc = "Battery capacity +50 %", cost = 200000, min = 8, value = 1.5 }, -- M6
	{ id = "grid", name = "HVDC technology", desc = "Grid connection +25 % capacity", cost = 500000, min = 10, value = 1.25 },
	{ id = "storm", name = "Storm control", desc = "Turbines only shut down at 28 instead of 25 m/s", cost = 800000, min = 12, value = 28 },
	{ id = "super", name = "Superconducting generators", desc = "+15 % output per turbine", cost = 2e6, min = 15, value = 1.15, req = "pitch" },
	{ id = "serial", name = "Series production", desc = "All turbines 15 % cheaper", cost = 5e6, min = 20, value = 0.85, req = "recycle" },
	{ id = "trade", name = "AI power trading", desc = "+8 % power revenue", cost = 1e7, min = 25, value = 1.08, req = "super" },
} :: { Research }

-- M5: Repowering (Prestige, Z. 898, 1007, 1514–1519)
WindConfig.PRESTIGE_MIN = 1e7 -- earned in diesem Durchgang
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
	{ id = "auto", name = "Autopilot", desc = "Repowers automatically once a run yields at least 50 % more points (min. 3), can be switched off", cost = { 12 }, value = 1, req = "akad" },
	{ id = "cap", name = "Starting capital", desc = "Restart with 10,000 / 100,000 / 1M cr", cost = { 2, 6, 15 }, value = 1 },
	{ id = "lab", name = "Research network", desc = "Research 25 % faster per level", cost = { 4, 10 }, value = 0.25 },
	{ id = "modul", name = "Modular construction", desc = "Each further turbine costs only 18 % / 16 % more instead of 20 %", cost = { 8, 20 }, value = 0.02 },
	{ id = "eff", name = "Operational excellence", desc = "+5 % income per level, forever", cost = { 5, 12, 25 }, value = 0.05 },
	{ id = "svc", name = "Maintenance know-how", desc = "Maintenance and repairs 15 % cheaper per level", cost = { 3, 8 }, value = 0.15 },
	{ id = "start", name = "Head start", desc = "After repowering, 3 / 6 turbines are already standing", cost = { 3, 8 }, value = 3 },
	{ id = "netz", name = "Grid priority", desc = "After repowering, the grid connection starts at level 1 / 2", cost = { 5, 12 }, value = 1 },
	{ id = "treue", name = "Loyalty bonus", desc = "The daily bonus is three times as large", cost = { 2 }, value = 3 },
	{ id = "grow", name = "Corporate growth", desc = "Endless: +3 % income per level", cost = GROW_COST, value = 0.03 },
	{ id = "gull", name = "Gull food", desc = "Golden gulls appear twice as often and bring three times as much", cost = { 3 }, value = 3 },
} :: { Perk }
WindConfig.START_CAP = { 500, 1e4, 1e5, 1e6 } -- Startgeld nach Repowering je Stufe von cap (0..3)
WindConfig.AUTO_MIN_GAIN = 3 -- Autopilot: mindestens so viele neue Punkte …
WindConfig.AUTO_RATIO = 0.5 -- … und mindestens 50 % der vorhandenen

-- M6: weitere Ausbauten (Original Z. 411–422, 540, 874, 1166–1170, 1296–1320). Kauf wie Rotor/Generator über
-- BuyUpgrade; Stufe = Feld gleichen Namens im Spielstand. value = Wirkung je Stufe. desc steht im HUD unter dem Namen (kurz halten).
-- Weggelassen (Systeme fehlen): Vogelradar, Blitzschutz, Sägezahn, Blattheizung, Besucherzentrum, Muschelzucht, Wellenkraft.
export type Extra = { kind: string, name: string, desc: string, cost: { number }, value: number }
local TUNE_COST = table.create(20, 0)
for i = 1, 20 do
	TUNE_COST[i] = 1e6 * 3 ^ (i - 1) -- 1e6·3^Stufe, im Original endlos; 20 Stufen reichen bis über MAX_MONEY
end
WindConfig.PV_MW = { 0, 5, 15, 40, 100, 250 } -- Solarfeld-Stufe 0..5 -> MW bei voller Sonne
WindConfig.BAT_MWH = { 0, 20, 60, 150, 400, 1000 } -- Batterie-Stufe 0..5 -> Kapazität
WindConfig.EXTRAS = {
	{ kind = "lep", name = "Erosion protection", desc = "−20 % blade wear per level", cost = { 10000, 50000, 200000 }, value = 0.2 },
	{ kind = "kolk", name = "Scour protection", desc = "−15 % wear per level", cost = { 20000, 80000, 300000 }, value = 0.15 },
	{ kind = "cms", name = "Condition monitoring", desc = "−25 % faults per level", cost = { 8000, 40000, 150000 }, value = 0.25 },
	{ kind = "port", name = "Maintenance port", desc = "repairs 15 % faster per level", cost = { 15000, 60000, 200000 }, value = 0.15 },
	{ kind = "heli", name = "Helicopter", desc = "ships work in storms (half speed)", cost = { 80000 }, value = 0.5 },
	{ kind = "wake", name = "Wake steering", desc = "−20 % wake loss per level", cost = { 20000, 60000, 180000, 500000, 1.5e6 }, value = 0.2 },
	{ kind = "lidar", name = "LiDAR", desc = "+3 % output, forecast 180 s", cost = { 35000 }, value = 0.03 },
	{ kind = "soft", name = "Trading software", desc = "+4 % revenue, smarter battery", cost = { 15000, 70000, 250000 }, value = 0.04 },
	{ kind = "tune", name = "Fine tuning", desc = "+5 % output per level", cost = TUNE_COST, value = 0.05 },
	{ kind = "pv", name = "Solar field", desc = "solar power by day", cost = { 8000, 25000, 75000, 220000, 650000 }, value = 0 },
	{ kind = "bat", name = "Battery", desc = "stores cheap power, sells it dear", cost = { 6000, 20000, 60000, 180000, 500000 }, value = 0 },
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

-- M6: Stromlieferverträge (PPA, Z. 549–554): 3 Angebote je 10-min-Fenster, für alle Spieler gleich. Port: Preise
-- im Mittel ≤ 0,95 (= Tagesmittel) und Abschlussgebühr, damit kein Vertrag immer gewinnt (Analyse 2.5).
export type PpaKind = { id: string, name: string, days: number, lo: number, hi: number }
WindConfig.PPA_KINDS = {
	{ id = "dc", name = "Data centre", days = 1, lo = 0.85, hi = 1.0 },
	{ id = "alu", name = "Aluminium smelter", days = 3, lo = 0.8, hi = 0.95 },
	{ id = "rail", name = "Railway", days = 0.5, lo = 0.88, hi = 1.02 },
} :: { PpaKind }
WindConfig.PPA_WINDOW_S = 600
WindConfig.PPA_FEE = 0.05 -- Gebühr = 5 % des typischen Erlöses über die Laufzeit
WindConfig.PPA_FEE_MIN = 1000

return WindConfig
