# Roblox-Bilder

Tycoon-Promobilder ohne Text: Diorama-Insel mit Windrädern, Häusern und Straße, jubelnder Bauarbeiter, Goldmünzen und Geldstapel.
Gerendert mit `make_promo.py` (Blender 5.x, Cycles) aus dem Windrad-Modell `assets/blender/windrad_turbine.blend`:

```
blender --background ../blender/windrad_turbine.blend --python make_promo.py
blender --background ../blender/windrad_turbine.blend --python make_promo.py -- icon_hero header_day
```

Schnelle Probe: `PROMO_SAMPLES=16 PROMO_PCT=50` davor setzen.

| Datei | Größe | Verwendung auf Roblox |
| --- | --- | --- |
| `promo_icon_1_hero.png` … `promo_icon_5_storm.png` | 512 × 512 | Spiel-Icon (Creator Dashboard → Places → Icon); Roblox schneidet die Ecken rund |
| `promo_header_1_day.png`, `promo_header_2_sunset.png`, `promo_header_3_night.png` | 1920 × 1080 | Thumbnails (16:9), erstes Bild = Titelbild der Spielseite |
