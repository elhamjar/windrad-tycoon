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

return WindConfig
