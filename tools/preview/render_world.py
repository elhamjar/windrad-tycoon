# Rendert die Welt-Vorschau aus parts.txt (erzeugt von preview.sh) mit Blender/EEVEE.
#   blender --background --factory-startup --python render_world.py -- parts.txt out_dir [view ...]
# Roblox (x, y oben, z) -> Blender (x, -z, y). Alle Teile einer Art landen in einem Mesh mit Farb-Attribut.
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
PARTS, OUT = args[0], args[1]
VIEWS = args[2:]
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.use_stamp_filename = False  # sonst steht der lokale Pfad (Benutzername) im PNG-Text
scene.render.use_stamp_note = False
scene.render.engine = "BLENDER_EEVEE"
scene.view_settings.view_transform = "Standard"
try:
    scene.eevee.taa_render_samples = 24
except AttributeError:
    pass


def to_b(x, y, z):
    return Vector((x, -z, y))


meshes = {k: bmesh.new() for k in ("opaque", "neon", "glass", "water")}
colors = {k: meshes[k].loops.layers.color.new("Col") for k in meshes}


def add_poly(kind, verts, faces, color):
    bm = meshes[kind]
    vs = [bm.verts.new(v) for v in verts]
    layer = colors[kind]
    for f in faces:
        try:
            face = bm.faces.new([vs[i] for i in f])
        except ValueError:
            continue
        for loop in face.loops:
            loop[layer] = (*color, 1.0)


def box_local(sx, sy, sz):
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    v = [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz), (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)]
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (0, 4, 7, 3)]
    return v, f


def wedge_local(sx, sy, sz):
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    v = [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz), (-hx, hy, hz), (hx, hy, hz)]
    f = [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)]
    return v, f


def cyl_local(sx, sy, sz, n=14):
    r = min(sy, sz) / 2
    hx = sx / 2
    v, f = [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        v.append((-hx, r * math.cos(a), r * math.sin(a)))
        v.append((hx, r * math.cos(a), r * math.sin(a)))
    for i in range(n):
        j = (i + 1) % n
        f.append((2 * i, 2 * j, 2 * j + 1, 2 * i + 1))
    f.append(tuple(2 * i for i in range(n))[::-1])
    f.append(tuple(2 * i + 1 for i in range(n)))
    return v, f


def sphere_local(rx, ry, rz, u=12, w=8):
    v, f = [], []
    for j in range(w + 1):
        t = math.pi * j / w
        for i in range(u):
            a = 2 * math.pi * i / u
            v.append((rx * math.sin(t) * math.cos(a), ry * math.cos(t), rz * math.sin(t) * math.sin(a)))
    for j in range(w):
        for i in range(u):
            k = (i + 1) % u
            f.append((j * u + i, j * u + k, (j + 1) * u + k, (j + 1) * u + i))
    return v, f


def place(local, pos, R):
    out = []
    for (x, y, z) in local:
        wx = pos[0] + R[0] * x + R[1] * y + R[2] * z
        wy = pos[1] + R[3] * x + R[4] * y + R[5] * z
        wz = pos[2] + R[6] * x + R[7] * y + R[8] * z
        out.append(to_b(wx, wy, wz))
    return out


TERRAIN = {"Water": (0.07, 0.3, 0.42), "Sand": (0.78, 0.7, 0.5), "Grass": (0.33, 0.5, 0.25)}
count = 0
with open(PARTS, encoding="utf-8") as fh:
    for line in fh:
        p = line.strip().split("|")
        if len(p) < 9:
            continue
        cls, shape, mesh = p[0], p[1], p[2]
        pos = [float(a) for a in p[3].split(",")]
        size = [float(a) for a in p[4].split(",")]
        R = [float(a) for a in p[5].split(",")]
        col = tuple(float(a) for a in p[6].split(","))
        mat, tr = p[7], float(p[8])
        if cls == "Terrain":
            if mat == "Water":
                top = pos[1] + size[1] / 2
                v, f = [(-size[0] / 2, 0, -size[2] / 2), (size[0] / 2, 0, -size[2] / 2), (size[0] / 2, 0, size[2] / 2), (-size[0] / 2, 0, size[2] / 2)], [(0, 3, 2, 1)]
                add_poly("water", place(v, (pos[0], top, pos[2]), R), f, TERRAIN["Water"])
            elif shape == "ball":
                add_poly("opaque", place(sphere_local(size[0] / 2, size[1] / 2, size[2] / 2, 20, 12)[0], pos, R),
                         sphere_local(size[0] / 2, size[1] / 2, size[2] / 2, 20, 12)[1], TERRAIN.get(mat, (0.4, 0.4, 0.4)))
            else:
                v, f = box_local(*size)
                add_poly("opaque", place(v, pos, R), f, TERRAIN.get(mat, (0.4, 0.4, 0.4)))
            continue
        if cls == "WedgePart":
            v, f = wedge_local(*size)
        elif mesh == "Sphere":
            v, f = sphere_local(size[0] / 2, size[1] / 2, size[2] / 2)
        elif shape == "Cylinder":
            v, f = cyl_local(*size)
        elif shape == "Ball":
            r = min(size) / 2
            v, f = sphere_local(r, r, r)
        else:
            v, f = box_local(*size)
        kind = "neon" if mat == "Neon" else ("glass" if tr > 0.05 or mat == "Glass" else "opaque")
        add_poly(kind, place(v, pos, R), f, col)
        count += 1
print("PARTS", count)


def material(name, emit=0.0, alpha=1.0, rough=0.6):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "Col"
    nt.links.new(attr.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    if emit:
        nt.links.new(attr.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = emit
    if alpha < 1:
        b.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = "BLENDED"
        except AttributeError:
            pass
    return m


mats = {"opaque": material("Opaque"), "neon": material("Neon", emit=3.0), "glass": material("Glass", alpha=0.45, rough=0.1),
        "water": material("Water", rough=0.15)}
for kind, bm in meshes.items():
    me = bpy.data.meshes.new(kind)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(kind, me)
    ob.data.materials.append(mats[kind])
    scene.collection.objects.link(ob)

world = bpy.data.worlds.new("Sky")
scene.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
tex, sep, ramp = wn.new("ShaderNodeTexCoord"), wn.new("ShaderNodeSeparateXYZ"), wn.new("ShaderNodeValToRGB")
wl.new(tex.outputs["Generated"], sep.inputs[0])
wl.new(sep.outputs["Z"], ramp.inputs["Fac"])
wl.new(ramp.outputs["Color"], wn["Background"].inputs["Color"])
ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.5, (0.72, 0.82, 0.92, 1)
ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.65, (0.3, 0.52, 0.85, 1)
sun_data = bpy.data.lights.new("Sun", "SUN")
sun_data.energy, sun_data.angle = 3.5, math.radians(3)
sun = bpy.data.objects.new("Sun", sun_data)
sun.rotation_euler = (math.radians(45), math.radians(10), math.radians(-35))
scene.collection.objects.link(sun)

cam_data = bpy.data.cameras.new("Cam")
cam_data.clip_end = 6000
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

# Ansichten in Roblox-Koordinaten: (Kamera, Ziel, Brennweite, Breite, Höhe)
ALL = {
    "overview": ((0, 520, 260), (0, 0, -170), 30, 1600, 900),
    "town": ((150, 70, 10), (0, 10, -220), 26, 1600, 900),
    "square": ((60, 26, -110), (0, 6, -180), 24, 1600, 900),
    "street": ((40, 6, -112), (40, 8, -330), 24, 1600, 900),
    "houses": ((100, 14, -100), (140, 6, -150), 24, 1600, 900),
    "stand": ((-20, 14, -70), (6, 2, -96), 24, 1600, 900),
    "plot": ((240, 60, 40), (115, 8, -40), 28, 1600, 900),
    "top": ((0, 900, -200.1), (0, 0, -200), 30, 1600, 900),
}
for name in VIEWS or ["overview", "town", "square", "plot"]:
    c, t, lens, w, h = ALL[name]
    cam.location = to_b(*c)
    cam.rotation_euler = (to_b(*t) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = lens
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)
