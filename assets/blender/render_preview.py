# Vorschaubild des Windrads (Workbench, schnell):
#   blender --background windrad_turbine.blend --python render_preview.py
import math
import os

import bpy
from mathutils import Vector

OUT = os.path.dirname(os.path.abspath(bpy.data.filepath))
scene = bpy.context.scene
scene.render.use_stamp_filename = False  # sonst steht der lokale Pfad (Benutzername) im PNG-Text
scene.render.use_stamp_note = False
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "SINGLE"
scene.display.shading.single_color = (0.92, 0.93, 0.94)
scene.display.shading.show_shadows = True
scene.display.shading.show_cavity = True
scene.render.resolution_x, scene.render.resolution_y = 900, 1200
scene.render.film_transparent = False
world = bpy.data.worlds.new("Sky")
world.color = (0.55, 0.72, 0.85)
scene.world = world
scene.display.shading.background_type = "WORLD"

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 50
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
target = Vector((0, -2, 22))
cam.location = Vector((-38, -52, 30))
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
scene.render.filepath = os.path.join(OUT, "preview.png")
bpy.ops.render.render(write_still=True)
print("PREVIEW", scene.render.filepath)
