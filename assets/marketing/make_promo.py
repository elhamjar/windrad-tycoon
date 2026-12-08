# Tycoon-Promobilder ohne Text fuer Roblox (Icons 512x512, Thumbnails 1920x1080): knallige Diorama-Insel mit
# Windraedern, Haeusern und Strasse, jubelnder Bauarbeiter-Charakter, Goldmuenzen und Geldstapel. Cycles.
#   blender --background ../blender/windrad_turbine.blend --python make_promo.py [-- shot ...]
# Ausgabe: promo_*.png neben diesem Skript.
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

OUT = os.path.dirname(os.path.abspath(__file__))
scene = bpy.context.scene
scene.render.use_stamp_filename = False  # sonst steht der lokale Pfad im PNG-Text
scene.render.use_stamp_note = False
scene.render.engine = "CYCLES"
scene.cycles.samples = int(os.environ.get("PROMO_SAMPLES", "96"))
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "Standard"  # knallige Farben wie typische Tycoon-Thumbnails
scene.view_settings.look = "None"
scene.render.film_transparent = False
rng = random.Random(7)


def mat(name, color, rough=0.45, metal=0.0, emit=None, strength=0.0, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if coat:
        b.inputs["Coat Weight"].default_value = coat
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m


def srgb(r, g, b):
    f = lambda c: (c / 255) ** 2.2  # noqa: E731
    return (f(r), f(g), f(b))


WHITE = mat("White", srgb(245, 247, 250), 0.25, coat=0.5)
RED = mat("Red", srgb(230, 50, 40), 0.3, coat=0.5)
GOLD = mat("Gold", srgb(255, 180, 20), 0.22, 0.7, emit=srgb(255, 150, 10), strength=0.6)
CASH = mat("Cash", srgb(70, 190, 90), 0.5)
BAND = mat("Band", srgb(250, 250, 240), 0.5)
GRASS = mat("Grass", srgb(70, 190, 50), 0.7)
DIRT = mat("Dirt", srgb(150, 96, 56), 0.9)
DIRT2 = mat("Dirt2", srgb(120, 76, 46), 0.9)
SAND = mat("Sand", srgb(246, 222, 160), 0.8)
ROAD = mat("Road", srgb(60, 64, 72), 0.7)
LINE = mat("Line", srgb(255, 255, 255), 0.6)
WATER = mat("Water", srgb(10, 120, 200), 0.04, coat=1.0)
LEAF = mat("Leaf", srgb(60, 170, 60), 0.6)
TRUNK = mat("Trunk", srgb(120, 80, 50), 0.8)
SKIN = mat("Skin", srgb(255, 206, 150), 0.5)
SHIRT = mat("Shirt", srgb(30, 200, 180), 0.6)
PANTS = mat("Pants", srgb(40, 70, 140), 0.7)
HAT = mat("Hat", srgb(255, 200, 30), 0.25, coat=0.8)
BLACK = mat("Black", srgb(20, 20, 26), 0.3)
MOUTH = mat("Mouth", srgb(120, 20, 30), 0.5)
WINDOW = mat("Window", srgb(255, 220, 140), 0.3, emit=srgb(255, 200, 110), strength=0.0)
BEACON = mat("Beacon", srgb(255, 40, 30), 0.3, emit=srgb(255, 40, 30), strength=0.0)
WALLS = [mat(f"Wall{i}", srgb(*c), 0.6) for i, c in enumerate(((255, 240, 220), (200, 230, 255), (255, 214, 200), (230, 250, 210)))]
ROOFS = [mat(f"Roof{i}", srgb(*c), 0.5) for i, c in enumerate(((230, 70, 60), (60, 110, 220), (250, 150, 40), (40, 170, 160)))]
BOLT = mat("Bolt", (0.8, 0.9, 1), 0.2, emit=(0.7, 0.85, 1), strength=60)

# ---------- Hilfen ----------
groups = {}


def group(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    groups[name] = c
    return c


def link(ob, coll):
    for c in ob.users_collection:
        c.objects.unlink(ob)
    coll.objects.link(ob)
    return ob


def bevel(ob, w=0.15, seg=3):
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = w
    m.segments = seg
    m.limit_method = "ANGLE"
    return ob


def smooth(ob):
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def box(coll, loc, size, material, rot=(0, 0, 0), bev=0.12):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    ob = bpy.context.object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(material)
    if bev:
        bevel(ob, bev)
    return link(ob, coll)


def cyl(coll, loc, r, depth, material, rot=(0, 0, 0), verts=32, bev=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    ob = bpy.context.object
    ob.data.materials.append(material)
    smooth(ob)
    if bev:
        bevel(ob, bev)
    return link(ob, coll)


def sphere(coll, loc, r, material, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=r, location=loc)
    ob = bpy.context.object
    ob.scale = scale
    ob.data.materials.append(material)
    smooth(ob)
    return link(ob, coll)


def roof(coll, loc, w, d, h, material, rot_z=0.0):
    """Satteldach als Prisma ueber w (quer) x d (lang)."""
    me = bpy.data.meshes.new("Roof")
    bm = bmesh.new()
    pts = [(-w / 2, -d / 2, 0), (w / 2, -d / 2, 0), (0, -d / 2, h), (-w / 2, d / 2, 0), (w / 2, d / 2, 0), (0, d / 2, h)]
    v = [bm.verts.new(p) for p in pts]
    for f in ((0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)):
        bm.faces.new([v[i] for i in f])
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Roof", me)
    ob.location = loc
    ob.rotation_euler = (0, 0, rot_z)
    ob.data.materials.append(material)
    coll.objects.link(ob)
    return bevel(ob, 0.08, 2)


# ---------- Windrad aus dem Modell ----------
src = bpy.data.collections.new("TurbineSrc")
for name in ("Body", "Hub", "Blades"):
    ob = bpy.data.objects[name]
    for c in ob.users_collection:
        c.objects.unlink(ob)
    src.objects.link(ob)
    ob.data.materials.clear()
    ob.data.materials.append(RED if name == "Hub" else WHITE)
    smooth(ob)
hub_loc = bpy.data.objects["Hub"].location.copy()
beacon = sphere(src, hub_loc + Vector((0, 3.0, 1.6)), 0.8, BEACON)
scene.collection.children.link(src)
bpy.context.view_layer.layer_collection.children["TurbineSrc"].exclude = True
HUB_Z = hub_loc.z


def turbine(coll, x, y, z=0.0, scale=1.0, rot=0.0):
    inst = bpy.data.objects.new("T", None)
    inst.instance_type = "COLLECTION"
    inst.instance_collection = src
    inst.location = (x, y, z)
    inst.rotation_euler = (0, 0, rot)
    inst.scale = (scale, scale, scale)
    coll.objects.link(inst)
    return inst


# ---------- Insel (Diorama) ----------
island = group("Island")
R = 60
top = cyl(island, (0, 0, -1.5), R, 3, GRASS, verts=96, bev=1.2)
for k, (r, z, m) in enumerate(((R - 1, -6, DIRT), (R - 6, -12, DIRT2), (R - 16, -18, DIRT), (R - 30, -23, DIRT2))):
    cyl(island, (0, 0, z), r, 8, m, verts=64, bev=1.5)
beach = cyl(island, (0, 0, -1.9), R + 3, 2.4, SAND, verts=96, bev=1.0)
# Strasse quer ueber die Insel mit Mittelstreifen
box(island, (0, -6, 0.05), (2 * R - 8, 7, 0.3), ROAD, bev=0.05)
for i in range(-6, 7):
    box(island, (i * 8, -6, 0.25), (3.5, 0.5, 0.1), LINE, bev=0)
# Haeuser an der Strasse
for i, x in enumerate((-40, -26, -12, 14, 28)):
    w, d, h = 9, 8, 6 + (i % 2) * 3
    y = -18
    box(island, (x, y, h / 2), (w, d, h), WALLS[i % 4], bev=0.2)
    roof(island, (x, y, h), w + 1.2, d + 1.2, 4, ROOFS[i % 4], rot_z=math.pi / 2)
    box(island, (x, y + d / 2 + 0.05, 2), (1.8, 0.2, 3.6), ROOFS[(i + 1) % 4], bev=0.05)
    for wx in (-2.6, 2.6):
        for side in (1, -1):  # Strassen- und Kameraseite
            box(island, (x + wx, y + side * (d / 2 + 0.06), h - 2.2), (1.8, 0.2, 1.6), WINDOW, bev=0.05)
    box(island, (x, y - d / 2 - 0.06, 2.4), (1.8, 0.2, 1.6), WINDOW, bev=0.05)
# Baeume
for _ in range(26):
    a = rng.uniform(0, 2 * math.pi)
    r = rng.uniform(20, R - 6)
    x, y = r * math.cos(a), r * math.sin(a)
    if -14 < y < 2 or (y < -10 and abs(x) < 46):
        continue
    s = rng.uniform(0.8, 1.4)
    cyl(island, (x, y, 1.5 * s), 0.5 * s, 3 * s, TRUNK)
    sphere(island, (x, y, 4.2 * s), 2.4 * s, LEAF, (1, 1, 1.15))
# Windraeder auf der Insel (hinten) und im Meer
for x, y, s in ((-30, 26, 0.55), (0, 36, 0.62), (30, 24, 0.55), (-48, 4, 0.45), (48, 6, 0.45)):
    turbine(island, x, y, 0, s, math.radians(rng.uniform(-10, 10)))
sea = group("Sea")
bpy.ops.mesh.primitive_plane_add(size=2000, location=(0, 0, -1.2))
link(bpy.context.object, sea).data.materials.append(WATER)
for x, y in ((-140, 160), (-70, 190), (0, 210), (70, 190), (140, 160), (-200, 110), (200, 110)):
    turbine(sea, x, y, -1.2, 0.9, math.radians(rng.uniform(-15, 15)))

# ---------- Charakter ----------
hero = group("Hero")


def character(coll, loc, rot=0.0, scale=1.0):
    root = bpy.data.objects.new("Char", None)
    root.location = loc
    root.rotation_euler = (0, 0, rot)
    root.scale = (scale,) * 3
    coll.objects.link(root)

    def part(ob):
        ob.parent = root
        return ob

    part(box(coll, (-0.55, 0, 1), (1, 1, 2), PANTS, bev=0.12))
    part(box(coll, (0.55, 0, 1), (1, 1, 2), PANTS, bev=0.12))
    part(box(coll, (0, 0, 3), (2.2, 1.1, 2), SHIRT, bev=0.15))
    # Arme jubelnd nach oben
    for s in (-1, 1):
        part(box(coll, (s * 1.35, 0, 3.75), (0.95, 0.95, 0.9), SHIRT, bev=0.15))  # Schulter
        part(box(coll, (s * 1.85, 0, 4.9), (0.9, 0.9, 2.0), SKIN, rot=(0, math.radians(-s * 32), 0), bev=0.15))
    head = part(box(coll, (0, 0, 4.9), (1.6, 1.4, 1.5), SKIN, bev=0.35))
    smooth(head)
    for s in (-1, 1):
        part(sphere(coll, (s * 0.36, -0.72, 5.1), 0.17, BLACK, (1, 0.5, 1.5)))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.45, minor_radius=0.11, location=(0, -0.71, 4.65), rotation=(math.radians(90), 0, 0))
    smile = link(bpy.context.object, coll)
    smile.data.materials.append(MOUTH)
    bm = bmesh.new()
    bm.from_mesh(smile.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > -0.05], context="VERTS")  # untere Haelfte = Laecheln
    bm.to_mesh(smile.data)
    bm.free()
    part(smile)
    part(sphere(coll, (0, 0, 5.7), 0.95, HAT, (1.05, 1.05, 0.7)))
    part(cyl(coll, (0, -0.15, 5.55), 1.1, 0.12, HAT))
    return root


# ---------- Geld ----------
money = group("Money")


def coin(coll, loc, rot):
    c = cyl(coll, loc, 1.1, 0.28, GOLD, rot=rot, verts=40, bev=0.08)
    return c


def coin_burst(coll, center, n, spread, seed):
    r = random.Random(seed)
    for _ in range(n):
        off = Vector((r.uniform(-1, 1) * spread[0], r.uniform(-1, 1) * spread[1], r.uniform(-1, 1) * spread[2]))
        coin(coll, center + off, (r.uniform(0, 6.3), r.uniform(0, 6.3), r.uniform(0, 6.3)))


def cash_stack(coll, loc, layers=5, rot=0.0):
    for k in range(layers):
        box(coll, (loc[0], loc[1], loc[2] + 0.35 + k * 0.62), (3.2, 1.6, 0.58), CASH, rot=(0, 0, rot + 0.06 * k), bev=0.05)
        box(coll, (loc[0], loc[1], loc[2] + 0.35 + k * 0.62), (0.7, 1.64, 0.6), BAND, rot=(0, 0, rot + 0.06 * k), bev=0.02)


# ---------- Himmel, Licht, Kamera ----------
world = bpy.data.worlds.new("Sky")
scene.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
bg = wn["Background"]
# Verlaufshimmel: Horizont hell, Zenit kraeftiges Blau (Farben je Motiv in sky())
coord = wn.new("ShaderNodeTexCoord")
sep = wn.new("ShaderNodeSeparateXYZ")
ramp = wn.new("ShaderNodeValToRGB")
wl.new(coord.outputs["Generated"], sep.inputs[0])
wl.new(sep.outputs["Z"], ramp.inputs["Fac"])
wl.new(ramp.outputs["Color"], bg.inputs["Color"])


def sky(horizon, zenith):
    ramp.color_ramp.elements[0].position = 0.5
    ramp.color_ramp.elements[0].color = (*horizon, 1)
    ramp.color_ramp.elements[1].position = 0.75
    ramp.color_ramp.elements[1].color = (*zenith, 1)

sun_data = bpy.data.lights.new("Sun", "SUN")
sun = bpy.data.objects.new("Sun", sun_data)
scene.collection.objects.link(sun)
cam_data = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def light(elev, azim, energy, color=(1, 0.96, 0.9), sky_strength=1.0):
    sun.rotation_euler = (math.radians(90 - elev), 0, math.radians(azim))
    sun_data.energy = energy
    sun_data.color = color
    sun_data.angle = math.radians(3)
    bg.inputs["Strength"].default_value = sky_strength


def aim(loc, target, lens, dof=None):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = lens
    cam_data.dof.use_dof = dof is not None
    if dof:
        cam_data.dof.focus_distance = (Vector(dof) - cam.location).length
        cam_data.dof.aperture_fstop = 2.8


def night(on):
    WINDOW.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 14 if on else 0
    BEACON.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 30 if on else 0
    WATER.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.2 if on else 0.04
    sun.visible_glossy = not on  # nachts keine grelle Mondspiegelung im Wasser (Cycles)


DAY = (srgb(170, 220, 255), srgb(30, 110, 235))
SUNSET = (srgb(255, 150, 80), srgb(90, 60, 160))
NIGHT = (srgb(40, 60, 130), srgb(8, 12, 40))
sky(*DAY)

# Bloom im Compositor (Glanz auf Muenzen und Fenstern)
scene.use_nodes = True
try:
    tree = scene.node_tree
    rl = tree.nodes.get("Render Layers") or tree.nodes.new("CompositorNodeRLayers")
    comp = tree.nodes.get("Composite") or tree.nodes.new("CompositorNodeComposite")
    glare = tree.nodes.new("CompositorNodeGlare")
    glare.glare_type = "FOG_GLOW"
    glare.threshold = 0.9
    tree.links.new(rl.outputs["Image"], glare.inputs[0])
    tree.links.new(glare.outputs[0], comp.inputs[0])
except Exception as e:  # Compositor-API aendert sich zwischen Blender-Versionen; ohne Bloom geht es auch
    print("NO BLOOM", e)

# ---------- Motive ----------
shots = []


def shot(fn):
    shots.append(fn)
    return fn


def only(*names):
    for n, c in groups.items():
        c.hide_render = n not in names
        c.hide_viewport = n not in names


def clear(coll):
    for ob in list(coll.objects):
        bpy.data.objects.remove(ob)


def render(name, w, h):
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.resolution_percentage = int(os.environ.get("PROMO_PCT", "100"))
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)


@shot
def icon_hero():
    """Jubelnder Charakter vorne, Insel und Windraeder dahinter, Muenzregen."""
    only("Island", "Sea", "Hero", "Money")
    clear(hero)
    clear(money)
    night(False)
    character(hero, (2, -44, 0.2), math.radians(-12), 1.6)
    turbine(hero, 14, -22, 0, 0.75, math.radians(-20))  # grosses Windrad direkt hinter dem Charakter
    cash_stack(money, (-6, -46, 0.2), 6, 0.3)
    cash_stack(money, (9, -47, 0.2), 4, -0.4)
    coin_burst(money, Vector((2, -40, 14)), 34, (12, 5, 6), 1)
    light(38, -35, 4.5)
    aim((0, -68, 5), (4, -30, 12.5), 28, dof=(2, -44, 5))
    render("promo_icon_1_hero", 512, 512)


@shot
def icon_island():
    """Ganze Insel als Diorama von schraeg oben, Muenzen ueber dem Park."""
    only("Island", "Sea", "Money")
    clear(money)
    night(False)
    cash_stack(money, (36, -16, 0.2), 6, 0.4)
    cash_stack(money, (40, -22, 0.2), 4, -0.2)
    coin_burst(money, Vector((38, -18, 7)), 16, (5, 5, 4), 2)
    light(45, -40, 4.5)
    aim((-92, -120, 92), (0, 4, 2), 42)
    render("promo_icon_2_island", 512, 512)


@shot
def icon_coins():
    """Windrad-Nabe nah, Muenzen fliegen aus dem Rotor."""
    only("Island", "Sea", "Money")
    clear(money)
    night(False)
    hub = Vector((0, 36, HUB_Z * 0.62))
    coin_burst(money, hub + Vector((0, -10, -2)), 40, (9, 6, 8), 3)
    light(30, -60, 4.5)
    aim(hub + Vector((-8, -34, -4)), hub + Vector((0, 0, -1)), 36, dof=hub + Vector((0, -10, -2)))
    render("promo_icon_3_coins", 512, 512)


@shot
def icon_night():
    """Insel bei Nacht: leuchtende Fenster und Warnlichter."""
    only("Island", "Sea", "Hero")
    clear(hero)
    night(True)
    sky(*NIGHT)
    character(hero, (14, -30, 0.2), math.radians(-30), 1.4)
    light(30, 150, 1.4, (0.6, 0.7, 1.0), sky_strength=1.5)
    aim((-60, -96, 40), (0, 0, 6), 38)
    render("promo_icon_4_night", 512, 512)
    night(False)
    sky(*DAY)


@shot
def icon_storm():
    """Sturm: Blitz hinter der Insel, Muenzen trotzdem."""
    only("Island", "Sea", "Money", "Storm")
    clear(money)
    night(True)
    coin_burst(money, Vector((-4, -26, 12)), 18, (10, 4, 5), 4)
    sky(srgb(70, 80, 100), srgb(20, 24, 36))
    light(25, -20, 0.9, (0.75, 0.8, 1.0))
    aim((-30, -88, 22), (0, 10, 14), 32)
    render("promo_icon_5_storm", 512, 512)
    night(False)
    sky(*DAY)


storm = group("Storm")
pts = [(0, 0, 120), (-8, 0, 95), (3, 0, 88), (-10, 0, 58), (0, 0, 54), (-12, 0, 18)]
me = bpy.data.meshes.new("Bolt")
bm = bmesh.new()
prev = None
for p in pts:
    a = bm.verts.new((p[0] - 0.8, p[1], p[2]))
    b = bm.verts.new((p[0] + 0.8, p[1], p[2]))
    if prev:
        bm.faces.new((prev[0], prev[1], b, a))
    prev = (a, b)
bm.to_mesh(me)
bm.free()
bolt = bpy.data.objects.new("Bolt", me)
bolt.location = (40, 80, 0)
bolt.data.materials.append(BOLT)
storm.objects.link(bolt)


@shot
def header_day():
    """Breit: Insel, Charakter links vorne, Geld, Windparks im Meer."""
    only("Island", "Sea", "Hero", "Money")
    clear(hero)
    clear(money)
    night(False)
    character(hero, (-30, -50, 0.2), math.radians(18), 1.8)
    cash_stack(money, (-20, -52, 0.2), 7, 0.2)
    cash_stack(money, (-38, -55, 0.2), 5, -0.3)
    coin_burst(money, Vector((-12, -40, 20)), 40, (26, 8, 10), 5)
    light(36, -40, 4.5)
    aim((-14, -112, 18), (0, 10, 12), 30, dof=(-30, -50, 6))
    render("promo_header_1_day", 1920, 1080)


@shot
def header_sunset():
    only("Island", "Sea", "Hero", "Money")
    clear(hero)
    clear(money)
    night(True)
    character(hero, (24, -48, 0.2), math.radians(-25), 1.8)
    cash_stack(money, (12, -50, 0.2), 6, 0.1)
    coin_burst(money, Vector((14, -40, 18)), 30, (20, 6, 8), 6)
    sky(*SUNSET)
    light(8, 160, 3.0, (1.0, 0.6, 0.35))
    aim((-10, -104, 20), (10, 10, 12), 30, dof=(24, -48, 6))
    render("promo_header_2_sunset", 1920, 1080)
    night(False)
    sky(*DAY)


@shot
def header_night():
    only("Island", "Sea")
    night(True)
    sky(*NIGHT)
    light(30, 140, 1.4, (0.6, 0.7, 1.0), sky_strength=1.5)
    aim((-150, -170, 70), (0, 20, 0), 34)
    render("promo_header_3_night", 1920, 1080)
    night(False)
    sky(*DAY)


wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for fn in shots:
    if not wanted or fn.__name__ in wanted:
        fn()
