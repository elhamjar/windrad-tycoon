# Windrad-Tycoon

Roblox-Port des Browser-Spiels „Windpark Tycoon“: Windparks bauen, Turbinen warten, Technik aufrüsten.

## Stand: M0

Nur reine Logik, noch nichts in der Spielwelt:

- `src/ReplicatedStorage/Shared/Config/WindConfig.luau`: Balancing-Werte aus dem Web-Original
- `src/ReplicatedStorage/Shared/PowerCurve.luau`: Leistungskurve, Nabenwind, Parkeffekt, Wirkungsgrad
- `src/ReplicatedStorage/Shared/TurbineEconomy.luau`: Turbinenpreise, Wartung, Notreparatur, Verschleiß, Reparaturdauer, Upgrades, Ertrag mit Netzgrenze
- `src/ReplicatedStorage/Shared/WindModel.luau`: gemeinsamer Wind je Server (ohne Ereignisse)
- `src/ServerScriptService/Server/Services/WindSchema.luau`: Spielstand mit `default`, `sanitize`, Versions- und Lock-Prüfung

Nächster Schritt: M1 (Plots, Turbinen kaufen, Ertrag, Reparatur, Upgrades, HUD, Speichern).

## Testen

```bash
LUAU="$USERPROFILE/.tools/luau.exe" bash tests/run_tests.sh   # muss ALL PASS ausgeben
```

Weitere Prüfungen (Kompilieren, Typprüfung): siehe `CLAUDE.md`.
