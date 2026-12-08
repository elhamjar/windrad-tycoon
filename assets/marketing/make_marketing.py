# Roblox-Bilder fuer Windrad-Tycoon aus dem Blender-Modell (assets/blender/windrad_turbine.blend):
#   5 Icons (512x512) und 3 Thumbnails/Header (1920x1080), EEVEE.
#   blender --background ../blender/windrad_turbine.blend --python make_marketing.py
# Titel steht in TITLE. Ausgabe neben diesem Skript.
import math
import os

import bpy
from mathutils import Vector

TITLE = "WIND PARK\nTYCOON"
TAGLINE = "Build. Repair. Power the coast."
OUT = os.path.dirname(os.path.abspath(__file__))
scene = bpy.context.scene
scene.render.use_stamp_filename = False  # sonst steht der lokale Pfad (Benutzername) im PNG-Text
scene.render.use_stamp_note = False

# ---------- Grundlagen ----------
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        scene.render.engine = eng
        break
    except TypeError:
        pass
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
try:
    scene.eevee.taa_render_samples = 32
except AttributeError:
    pass


def mat(name, color, rough=0.5, metal=0.0, emit=None, strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m


WHITE = mat("White", (0.85, 0.87, 0.88), 0.35)
RED = mat("Red", (0.7, 0.05, 0.04), 0.4)
BEACON = mat("Beacon", (1, 0.05, 0.02), 0.3, emit=(1, 0.05, 0.02), strength=10)
ORANGE = mat("Hull", (0.9, 0.32, 0.05), 0.4)
GOLD = mat("Gold", (1.0, 0.7, 0.12), 0.3, 0.6, emit=(1.0, 0.55, 0.05), strength=0.4)
SEA = mat("Sea", (0.01, 0.09, 0.16), 0.22)
GRASS = mat("Grass", (0.18, 0.36, 0.12), 0.9)
SAND = mat("Sand", (0.75, 0.66, 0.45), 0.9)
CONCRETE = mat("Concrete", (0.6, 0.6, 0.6), 0.8)
TEXT = mat("Text", (0, 0, 0), 1.0, emit=(1.0, 0.72, 0.06), strength=1.0)  # flach: gleiche Farbe bei jedem Licht
OUTLINE = mat("Outline", (0, 0, 0), 1.0, emit=(0.03, 0.06, 0.16), strength=1.0)
BOLT = mat("Bolt", (0.8, 0.9, 1), 0.2, emit=(0.7, 0.85, 1), strength=80)
WINDOW = mat("Window", (1, 0.8, 0.45), 0.4, emit=(1, 0.75, 0.4), strength=8)

# Windrad aus dem Modell als Sammlung, danach als Instanzen platziert
base = bpy.data.collections.new("TurbineSrc")
for name in ("Body", "Hub", "Blades"):
    ob = bpy.data.objects[name]
    for c in ob.users_collection:
        c.objects.unlink(ob)
    base.objects.link(ob)
    ob.data.materials.clear()
    ob.data.materials.append(WHITE)
hub_loc = bpy.data.objects["Hub"].location.copy()
# rote Blattspitzen-Markierung wie an echten Anlagen: kleiner Ring an jeder Spitze waere aufwendig, daher rote Nabe
bpy.data.objects["Hub"].data.materials[0] = RED
beacon_mesh = bpy.data.meshes.new("BeaconMesh")
import bmesh  # noqa: E402

bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.9)
bm.to_mesh(beacon_mesh)
bm.free()
beacon = bpy.data.objects.new("Beacon", beacon_mesh)
beacon.data.materials.append(BEACON)
beacon.location = hub_loc + Vector((0, 3.0, 1.5))
base.objects.link(beacon)
monopile = bpy.data.meshes.new("Pile")
bm = bmesh.new()
bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=2.8, radius2=2.8, depth=8)
bm.to_mesh(monopile)
bm.free()
pile = bpy.data.objects.new("Pile", monopile)
pile.location = (0, 0, -2)
pile.data.materials.append(mat("Yellow", (0.95, 0.72, 0.1), 0.5))
base.objects.link(pile)
base.hide_render = False
bpy.context.scene.collection.children.link(base)
base_layer = bpy.context.view_layer.layer_collection.children["TurbineSrc"]
base_layer.exclude = True  # nur ueber Instanzen sichtbar

groups = {}


def group(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    groups[name] = c
    return c


def turbine(coll, x, y, rot=0.0, scale=1.0, spin=0.0):
    inst = bpy.data.objects.new("T", None)
    inst.instance_type = "COLLECTION"
    inst.instance_collection = base
    inst.location = (x, y, 0)
    inst.rotation_euler = (0, 0, rot)
    inst.scale = (scale, scale, scale)
    coll.objects.link(inst)
    return inst


def box(coll, name, loc, size, material):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.object
    ob.name = name
    ob.scale = size
    for c in ob.users_collection:
        c.objects.unlink(ob)
    coll.objects.link(ob)
    ob.data.materials.append(material)
    return ob


def ship(coll, x, y, rot):
    box(coll, "Hull", (x, y, 0.4), (3.2, 9, 1.4), ORANGE).rotation_euler = (0, 0, rot)
    box(coll, "Cabin", (x + 1.6 * math.sin(rot), y - 1.6 * math.cos(rot), 1.8), (2.4, 2.8, 2), WHITE).rotation_euler = (0, 0, rot)


# ---------- Meer, Kueste ----------
common = group("Common")
bpy.ops.mesh.primitive_plane_add(size=2, location=(0, 0, 0))
sea = bpy.context.object
for c in sea.users_collection:
    c.objects.unlink(sea)
common.objects.link(sea)
sea.data.materials.append(SEA)
ocean = sea.modifiers.new("Ocean", "OCEAN")
ocean.geometry_mode = "GENERATE"
ocean.spatial_size = 120
ocean.resolution = 10
ocean.repeat_x = ocean.repeat_y = 12
ocean.wave_scale = 0.6
ocean.wind_velocity = 12
sea.location = (-720, -720, 0)

coast = group("Coast")  # Kuestenstreifen fuer die Header (Land bei -Y hinter der Kamera links)
box(coast, "Land", (-260, -40, 0.5), (200, 600, 2), GRASS)
box(coast, "Beach", (-155, -40, 0.3), (14, 600, 1.4), SAND)
box(coast, "Quay", (-146, -40, 0.8), (5, 600, 2.2), CONCRETE)
for k in range(5):
    h = box(coast, "House", (-190 - k * 14, -60 + k * 22, 4), (9, 10, 7), mat(f"Wall{k}", [(0.9, 0.85, 0.75), (0.75, 0.85, 0.9), (0.9, 0.78, 0.72)][k % 3], 0.8))
    roof = box(coast, "Roof", (-190 - k * 14, -60 + k * 22, 8.5), (10, 11, 2), RED)
    roof.rotation_euler = (0, math.radians(0), 0)
    box(coast, "Window", (-185.4 - k * 14, -60 + k * 22, 4), (0.2, 2, 1.6), WINDOW)

# ---------- Welt und Licht ----------
world = bpy.data.worlds.new("Sky")
scene.world = world
world.use_nodes = True
wn = world.node_tree.nodes
wl = world.node_tree.links
bg = wn["Background"]
tex = wn.new("ShaderNodeTexCoord")
sep = wn.new("ShaderNodeSeparateXYZ")
ramp = wn.new("ShaderNodeValToRGB")
wl.new(tex.outputs["Generated"], sep.inputs[0])
wl.new(sep.outputs["Z"], ramp.inputs["Fac"])
wl.new(ramp.outputs["Color"], bg.inputs["Color"])

sun_data = bpy.data.lights.new("Sun", "SUN")
sun = bpy.data.objects.new("Sun", sun_data)
scene.collection.objects.link(sun)


def sky(bottom, top, strength=1.0):
    ramp.color_ramp.elements[0].position = 0.5
    ramp.color_ramp.elements[0].color = (*bottom, 1)
    ramp.color_ramp.elements[1].position = 0.62
    ramp.color_ramp.elements[1].color = (*top, 1)
    bg.inputs["Strength"].default_value = strength


def light(elev, azim, energy, color=(1, 1, 1)):
    sun.rotation_euler = (math.radians(90 - elev), 0, math.radians(azim))
    sun_data.energy = energy
    sun_data.color = color
    sun_data.angle = math.radians(2)


# ---------- Kamera und Titel ----------
cam_data = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def aim(loc, target, lens):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = lens


texts = group("Text")


def make_text(body, width_frac, y_frac, dist=10.0):
    """Text vor der Kamera: width_frac = Anteil der Bildbreite, y_frac = Hoehe (-0.5 unten .. 0.5 oben)."""
    for ob in list(texts.objects):
        bpy.data.objects.remove(ob)
    aspect = scene.render.resolution_x / scene.render.resolution_y
    view_w = dist * 36 / cam_data.lens if aspect >= 1 else dist * 36 / cam_data.lens * aspect
    view_h = view_w / aspect
    # Kontur: 12 versetzte dunkle Kopien hinter dem Text (Bevel/Offset erzeugt an Impact-Ecken Spitzen)
    ring = [(math.cos(a * math.pi / 6), math.sin(a * math.pi / 6)) for a in range(12)]
    made = []
    for material, d, z in [(OUTLINE, d, -0.05) for d in ring] + [(TEXT, (0, 0), 0.0)]:
        cu = bpy.data.curves.new("Title", "FONT")
        cu.body = body
        cu.align_x = "CENTER"
        cu.align_y = "CENTER"
        cu.extrude = 0.02
        cu.space_line = 0.85
        try:
            cu.font = bpy.data.fonts.load(r"C:\Windows\Fonts\impact.ttf", check_existing=True)
        except Exception:
            pass
        ob = bpy.data.objects.new("Title", cu)
        ob.visible_shadow = False
        ob.data.materials.append(material)
        texts.objects.link(ob)
        ob.parent = cam
        made.append((ob, d, z))
    bpy.context.view_layer.update()
    w = made[-1][0].dimensions.x or 1
    s = view_w * width_frac / w
    for ob, d, z in made:
        ob.scale = (s, s, s)
        ob.location = (d[0] * 0.06 * s, view_h * y_frac + d[1] * 0.06 * s, -dist + z)


def clear_text():
    for ob in list(texts.objects):
        bpy.data.objects.remove(ob)


# ---------- Motive ----------
shots = []


def shot(fn):
    shots.append(fn)
    return fn


def only(*names):
    for n, c in groups.items():
        c.hide_render = n not in names and n not in ("Common", "Text")


def size(w, h):
    scene.render.resolution_x, scene.render.resolution_y = w, h


def render(name, w, h):
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)


hero = group("Hero")
turbine(hero, 0, 0)
for x, y in ((40, 70), (-45, 95), (85, 150), (-90, 180), (10, 210)):
    turbine(hero, x, y)
row = group("Row")
for i in range(8):
    turbine(row, i * 30 - 90, 40 + i * 26)
park = group("Park")
for r in range(4):
    for c in range(5):
        turbine(park, -60 + c * 30, 30 + r * 32)
ship(park, -95, 18, math.radians(20))
ship(park, -20, 62, math.radians(-30))
storm = group("Storm")
turbine(storm, 0, 0)
turbine(storm, 45, 70)
bolt_mesh = bpy.data.meshes.new("Bolt")
pts = [(0, 0, 95), (-6, 0, 75), (2, 0, 70), (-8, 0, 45), (0, 0, 42), (-10, 0, 12)]
bm = bmesh.new()
prev = None
for p in pts:
    a = bm.verts.new((p[0] - 0.6, p[1], p[2]))
    b = bm.verts.new((p[0] + 0.6, p[1], p[2]))
    if prev:
        bm.faces.new((prev[0], prev[1], b, a))
    prev = (a, b)
bm.to_mesh(bolt_mesh)
bm.free()
bolt = bpy.data.objects.new("Bolt", bolt_mesh)
bolt.location = (-30, 55, 0)
bolt.rotation_euler = (0, 0, math.radians(-30))
bolt.data.materials.append(BOLT)
storm.objects.link(bolt)
money = group("Money")
turbine(money, 0, 0)
for k in range(9):
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=2.2, depth=0.5, location=(-14 + (k % 3) * 0.2, -30, 0.6 + k * 0.55))
    coin = bpy.context.object
    for c in coin.users_collection:
        c.objects.unlink(coin)
    money.objects.link(coin)
    coin.data.materials.append(GOLD)
for k, (x, z, rx) in enumerate(((7, 12, 50), (-4, 20, 30), (10, 28, 70), (-12, 30, 20))):
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=2.2, depth=0.5, location=(x - 4, -24, z * 0.7))
    coin = bpy.context.object
    coin.rotation_euler = (math.radians(rx), math.radians(20 * k), 0)
    for c in coin.users_collection:
        c.objects.unlink(coin)
    money.objects.link(coin)
    coin.data.materials.append(GOLD)
coast_g = groups["Coast"]

DAY_BOTTOM, DAY_TOP = (0.62, 0.8, 0.97), (0.08, 0.3, 0.78)


@shot
def icon_day():
    only("Hero")
    sky(DAY_BOTTOM, DAY_TOP, 1.0)
    light(40, -30, 4.5)
    ocean.wave_scale = 0.6
    aim((-14, -40, 4), (3, 0, 28), 30)
    size(512, 512)
    make_text(TITLE, 0.7, -0.27)
    render("icon_1_day", 512, 512)


@shot
def icon_sunset():
    only("Row")
    sky((1.0, 0.45, 0.15), (0.25, 0.12, 0.35), 1.2)
    light(6, 160, 3.0, (1.0, 0.55, 0.3))
    aim((-70, -30, 6), (10, 110, 26), 26)
    size(512, 512)
    make_text(TITLE, 0.7, 0.25)
    render("icon_2_sunset", 512, 512)


@shot
def icon_night():
    only("Row")
    sky((0.02, 0.03, 0.08), (0.005, 0.01, 0.03), 0.6)
    light(25, -60, 0.9, (0.6, 0.7, 1.0))
    aim((-70, -30, 6), (10, 110, 26), 26)
    size(512, 512)
    make_text(TITLE, 0.7, 0.25)
    render("icon_3_night", 512, 512)


@shot
def icon_storm():
    only("Storm")
    sky((0.22, 0.25, 0.3), (0.06, 0.07, 0.1), 0.8)
    light(30, -20, 1.2, (0.8, 0.85, 1.0))
    ocean.wave_scale = 2.4
    aim((-24, -48, 6), (6, 10, 30), 24)
    size(512, 512)
    make_text(TITLE, 0.7, -0.27)
    render("icon_4_storm", 512, 512)
    ocean.wave_scale = 0.6


@shot
def icon_money():
    only("Money")
    sky(DAY_BOTTOM, DAY_TOP, 1.0)
    light(45, -40, 4.5)
    aim((-30, -74, 12), (0, 0, 22), 26)
    size(512, 512)
    make_text(TITLE, 0.7, 0.27)
    render("icon_5_money", 512, 512)


@shot
def header_day():
    only("Park", "Coast")
    sky(DAY_BOTTOM, DAY_TOP, 1.0)
    light(35, -50, 4.5)
    aim((-175, -20, 22), (0, 100, 24), 30)
    size(1920, 1080)
    make_text(TITLE.replace("\n", " "), 0.6, 0.33)
    render("header_1_day", 1920, 1080)


@shot
def header_sunset():
    only("Row", "Coast")
    sky((1.0, 0.45, 0.15), (0.25, 0.12, 0.35), 1.2)
    light(6, 160, 3.0, (1.0, 0.55, 0.3))
    aim((-140, -40, 10), (20, 120, 24), 24)
    size(1920, 1080)
    make_text(TITLE.replace("\n", " "), 0.6, 0.33)
    render("header_2_sunset", 1920, 1080)


@shot
def header_night():
    only("Park", "Coast")
    sky((0.02, 0.03, 0.08), (0.005, 0.01, 0.03), 0.6)
    light(25, -60, 0.9, (0.6, 0.7, 1.0))
    aim((-175, -20, 22), (0, 100, 24), 30)
    size(1920, 1080)
    make_text(TAGLINE, 0.55, -0.4)
    render("header_3_night", 1920, 1080)


import sys  # noqa: E402

wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for fn in shots:
    if not wanted or fn.__name__ in wanted:
        fn()
