# Roblox-Bilder

Gerendert aus dem Blender-Windrad (`assets/blender/windrad_turbine.blend`) mit `make_marketing.py` (EEVEE, Blender 5.x):

```
blender --background ../blender/windrad_turbine.blend --python make_marketing.py
blender --background ../blender/windrad_turbine.blend --python make_marketing.py -- icon_day header_day
```

| Datei | Größe | Verwendung auf Roblox |
| --- | --- | --- |
| `icon_1_day.png` … `icon_5_money.png` | 512 × 512 | Spiel-Icon (Creator Dashboard → Places → Icon); Roblox schneidet die Ecken rund |
| `header_1_day.png`, `header_2_sunset.png`, `header_3_night.png` | 1920 × 1080 | Thumbnails (16:9), erstes Bild = Titelbild der Spielseite |

Spielname im Bild: `TITLE` im Skript (Platzhalter „WIND PARK TYCOON“), Slogan: `TAGLINE`. Schrift: Impact aus Windows, sonst Blender-Standardschrift.
