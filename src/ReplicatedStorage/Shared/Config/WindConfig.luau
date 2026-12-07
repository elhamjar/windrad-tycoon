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
