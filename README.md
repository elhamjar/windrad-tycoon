# Windrad-Tycoon

Roblox-Port des Browser-Spiels „Windpark Tycoon“: Windparks bauen, Turbinen warten, Technik aufrüsten.

## Stand: M1 – spielbarer Heimatpark

- 8 Plots an einer Küste; Plot beim Beitritt, Freigabe beim Verlassen, Besitzername über dem Pad
- Turbinen kaufen ×1/×10 im festen Raster (bis 48), Rotor dreht nur lokal, Statuslicht (grün/gelb/rot/blau)
- Gemeinsamer Wind je Server, Ertrag mit Parkeffekt und 30-MW-Netzgrenze, Verschleiß, Ausfall bei 0 %
- Reparatur mit einem Team (eine zur Zeit), Notreparatur, Upgrades Rotor/Generator/Turm/Netz (Grid)
- HUD mit Kaufleiste und 3-Schritte-Hinweis; Speichern mit Session-Lock und Gastmodus

Module: reine Logik in `Shared/` (`PowerCurve`, `TurbineEconomy`, `WindModel`, `PlotLayout`) und
`Server/Services/` (`WindSchema`, `ParkLogic`); Dienste `DataService`, `PlotService`, `ParkService`,
`WeatherService`, `WorldBuilder`, `TurbineBuilder`; Client `HudController`, `RotorController`.

## Testen

```bash
LUAU="$USERPROFILE/.tools/luau.exe" bash tests/run_tests.sh   # muss ALL PASS ausgeben
```

Weitere Prüfungen (Kompilieren, Typprüfung, Build): siehe `CLAUDE.md`.

## Studio-Testschritte M1

1. Place öffnen (gebaute `.rbxl` oder `rojo serve`), Max Players = 8, **F5**.
2. Spawn auf dem eigenen Pad, Schild „<Name>'s Wind Park“, 1 Turbine im Meer, Hinweis „1/3“ oben.
3. Wind im HUD ändert sich langsam; Rotor dreht schneller bei mehr Wind, steht unter 3 und ab 25 m/s.
4. **Buy** (400): 2. Turbine erscheint im Raster, Hinweis „2/3“. **Buy x10** kauft bis zu 10, bei vollem Park nur den Rest.
5. Verschleiß: Statuslicht wird bei < 40 % gelb, bei 0 % rot, Rotor steht. **Repair** zeigt Preis, dann „Repairing Ns“, Licht blau, danach grün.
6. Notreparatur: alle Turbinen kaputt, Geld zu knapp → Repair kostet höchstens das vorhandene Geld (Kapital nie < 0).
7. **Upgrades**: Rotor/Generator/Turm/Grid kaufen; Einnahmen/s steigen, bei Höchststufe „MAX“. Ab ~11 Turbinen zeigt das HUD „Grid limit“, bis Grid aufgerüstet ist.
8. Test → Clients and Servers → 2 Spieler: beide sehen denselben Wind, jeder hat eigenes Geld und eigenen Plot.
9. Speichern (nur veröffentlichter Place mit API-Zugriff, sonst Hinweis „Saving is off“ = Gastmodus):
   Geld/Turbinen ändern, Spiel beenden, erneut starten → Stand ist da; laufende Reparatur ist erledigt.
10. Gerätesimulator (Handy quer und hochkant): Kaufleiste als 2×2 rechts über dem Sprungknopf, Daumenstick links frei, Knöpfe ≥ 56 px; im Gastmodus steht dauerhaft „Not saving (guest mode)“.
