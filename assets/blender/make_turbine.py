# Erzeugt das Windrad-Modell fuer Windrad-Tycoon (Blender 5.x, im Hintergrund lauffaehig):
#   blender --background --factory-startup --python make_turbine.py
# Ergebnis neben diesem Skript: windrad_turbine.blend und windrad_turbine.fbx mit drei Meshes
#   Body   : Turm (konisch) + Gondel, Ursprung am Fusspunkt (ueber dem Fundament)
#   Hub    : Spinner, Ursprung in der Rotormitte
#   Blades : drei verwundene, spitz zulaufende Blaetter, Ursprung in der Rotormitte
# Blender: Z oben, -Y zeigt zum Meer (Rotor vorne). Masse in Metern = Studs im Spiel (TurbineBuilder setzt die Groessen).
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

OUT = os.path.dirname(os.path.abspath(__file__))
TOWER_H = 34.0  # Fusspunkt (y = 3 im Spiel) bis Turmspitze (y = 37)
HUB_Z = 35.5    # Rotormitte ueber dem Fusspunkt (HUB_Y - 3)
HUB_FWD = 3.6   # Rotormitte vor der Turmachse
BLADE_LEN = 10.5
SEGMENTS = 24


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def new_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    return obj


def loft(bm, rings, cap_start=True, cap_end=True):
    """Ringe (Listen gleich vieler Punkte) zu einer geschlossenen Roehre verbinden."""
    verts = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for a, b in zip(verts, verts[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    if cap_start:
        bm.faces.new(list(reversed(verts[0])))
    if cap_end:
        bm.faces.new(verts[-1])


def circle(radius, z, center=(0.0, 0.0), n=SEGMENTS):
    return [Vector((center[0] + radius * math.cos(2 * math.pi * i / n), center[1] + radius * math.sin(2 * math.pi * i / n), z))
            for i in range(n)]


def build_body():
    bm = bmesh.new()
    # Turm: unten 1.25, oben 0.8 Radius, leicht konkav (Stahlrohrturm)
    rings = []
    for k in range(7):
        t = k / 6
        r = 1.25 - 0.45 * t ** 0.8
        rings.append(circle(r, TOWER_H * t))
    loft(bm, rings)
    # Gondel: abgerundeter Quader entlang Y, sitzt auf der Turmspitze, Nase Richtung -Y (Rotor)
    gondel = bmesh.ops.create_cube(bm, size=1.0)
    gv = gondel["verts"]
    bmesh.ops.scale(bm, vec=Vector((2.4, 6.6, 2.5)), verts=gv)
    bmesh.ops.translate(bm, vec=Vector((0.0, -0.9, HUB_Z)), verts=gv)
    edges = list({e for v in gv for e in v.link_edges})
    bmesh.ops.bevel(bm, geom=edges, offset=0.5, segments=3, profile=0.5, affect="EDGES", clamp_overlap=True)
    return new_object("Body", bm)


def build_hub():
    bm = bmesh.new()
    # Spinner: Profil um die Y-Achse gedreht (Rotorachse), Nase bei -Y
    profile = [(0.0, -2.6), (0.55, -2.35), (1.0, -1.8), (1.25, -1.0), (1.32, -0.2), (1.3, 0.4)]
    rings = []
    for radius, y in profile[1:]:
        rings.append([Vector((radius * math.cos(2 * math.pi * i / SEGMENTS), y, radius * math.sin(2 * math.pi * i / SEGMENTS)))
                      for i in range(SEGMENTS)])
    loft(bm, rings, cap_start=False)
    tip = bm.verts.new(Vector((0.0, profile[0][1], 0.0)))
    first = [v for v in bm.verts if abs(v.co.y - profile[1][1]) < 1e-4]
    first.sort(key=lambda v: math.atan2(v.co.z, v.co.x))
    for i in range(len(first)):
        bm.faces.new((tip, first[(i + 1) % len(first)], first[i]))
    return new_object("Hub", bm)


def airfoil(chord, thickness, n=10):
    """Duennes, symmetrisches Profil in der X/Y-Ebene (Sehne entlang X, Dicke entlang Y)."""
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        x = 0.5 * chord * math.cos(a)
        # vorne runder, hinten spitz
        y = 0.5 * thickness * math.sin(a) * (0.6 + 0.4 * (1 - (x / chord + 0.5)))
        pts.append((x - 0.15 * chord, y))
    return pts


def build_blades():
    bm = bmesh.new()
    sections = 12
    for b in range(3):
        rings = []
        for k in range(sections + 1):
            t = k / sections
            r = 0.9 + BLADE_LEN * t  # Abstand von der Rotormitte
            # Sehne: Wurzel 0.9, breiteste Stelle 1.7 bei 20 %, dann gerade bis 0.35 an der Spitze
            chord = 0.9 + 0.8 * t / 0.2 if t < 0.2 else 1.7 - 1.35 * (t - 0.2) / 0.8
            thick = max(0.07, 0.42 * (1 - t) ** 1.5)
            twist = math.radians(18 * (1 - t))
            rot = Matrix.Rotation(twist, 3, "Z")
            ring = []
            for x, y in airfoil(chord, thick):
                p = rot @ Vector((x, y, 0.0))
                # Blatt laeuft entlang +Z (radial); Sehne in X, Dicke entlang Y (Rotorachse)
                ring.append(Vector((p.x, p.y - 0.3, r)))
            rings.append(ring)
        start = len(bm.verts)
        loft(bm, rings)
        bm.verts.ensure_lookup_table()
        blade_verts = bm.verts[start:]
        bmesh.ops.rotate(bm, verts=blade_verts, cent=Vector((0, 0, 0)), matrix=Matrix.Rotation(2 * math.pi * b / 3, 3, "Y"))
    return new_object("Blades", bm)


def main():
    reset()
    body = build_body()
    hub = build_hub()
    blades = build_blades()
    for obj in (hub, blades):
        obj.location = Vector((0.0, -HUB_FWD, HUB_Z))
    for obj in (body, hub, blades):
        mod = obj.modifiers.new("WeightedNormals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "windrad_turbine.blend"))
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, "windrad_turbine.fbx"),
        use_selection=False,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
    )
    # Die FBX speichert den Pfad der .blend (mit Benutzername): durch den Dateinamen ersetzen, gleiche Länge
    fbx = os.path.join(OUT, "windrad_turbine.fbx")
    data = open(fbx, "rb").read()
    src = bpy.data.filepath.encode()
    if src:
        data = data.replace(src, os.path.basename(bpy.data.filepath).encode().ljust(len(src)))
        open(fbx, "wb").write(data)
    for obj in (body, hub, blades):
        print("MESH", obj.name, "tris", sum(len(p.vertices) - 2 for p in obj.data.polygons), "dims", tuple(round(d, 2) for d in obj.dimensions))


main()
