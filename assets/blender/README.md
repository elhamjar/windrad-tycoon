# Windrad-Modell (Blender)

`make_turbine.py` erzeugt das Windrad prozedural: `windrad_turbine.blend` und `windrad_turbine.fbx` mit drei Meshes.

| Mesh | Inhalt | Ursprung (Pivot) |
|---|---|---|
| Body | konischer Turm und Gondel | Fußpunkt des Turms |
| Hub | Spinner | Rotormitte |
| Blades | drei verwundene Blätter | Rotormitte |

Zusammen ~1.500 Dreiecke. Neu erzeugen und Vorschau rendern:

```
blender --background --factory-startup --python make_turbine.py
blender --background windrad_turbine.blend --python render_preview.py
```

## Ins Spiel bringen

1. Studio: Datei → Import 3D → `windrad_turbine.fbx`. Im Importer „Use scene origin as pivot“ (o. ä.) aktivieren, damit die Pivots oben gelten.
2. Das importierte Model in `TurbineMeshes` umbenennen; darin müssen die MeshParts `Body`, `Hub`, `Blades` heißen.
3. Rechtsklick → Save to File → `src/ReplicatedStorage/Assets/TurbineMeshes.rbxm`. Rojo synct es; das Mesh selbst ist beim Import als Asset hochgeladen worden.
4. F5: `TurbineBuilder` nimmt die Meshes automatisch (ohne Datei baut es wie bisher aus Parts).
5. Zeigt der Rotor zum Land statt zum Meer, in `TurbineBuilder.luau` `MESH_YAW` von 180 auf 0 setzen.
