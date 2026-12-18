# -*- coding: utf-8 -*-
"""Painted structures, seen from the game's default camera (pitch 34, yaw -32).

    blender --background --factory-startup --python render_cards.py -- render  <root> <out_dir> name ...
    blender --background --factory-startup --python render_cards.py -- project <root> <paint_dir> name ...

Pieces come from <root>/assets/structures/<name>.glb, or from <root>/assets/structures/src/<name>.glb
when that exists (unpainted sources of pieces that are only shipped painted).

render : -> <out_dir>/<name>.png, orthographic, transparent background, 768 px (fire / smoke hidden).
         Paint over it (NovelAI img2img), keeping the silhouette.
project: projects <paint_dir>/<name>.png back onto the model from that same camera (UVs from the
         view) and writes assets/structures/painted/<name>.glb. The 3D shape stays, so long pieces
         such as bridges and walls still line up when the camera turns, but it wears the painting.
"""
import math
import os
import sys

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
MODE, ROOT, DIR, NAMES = argv[0], argv[1], argv[2], argv[3:]
PITCH, YAW = math.radians(34), math.radians(-32)   # game camera (battle.gd)
RES = 768


def is_fx(o):
    names = [o.name.lower()] + [m.name.lower() for m in o.data.materials if m]
    return any(("fire" in n or "smoke" in n or "flame" in n) for n in names)


def src_path(name):
    s = os.path.join(ROOT, "assets", "structures", "src", name + ".glb")
    return s if os.path.exists(s) else os.path.join(ROOT, "assets", "structures", name + ".glb")


def setup(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path(name))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    vis = [o for o in meshes if not is_fx(o)]
    pts = [o.matrix_world @ Vector(c) for o in vis for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    centre = (lo + hi) / 2
    scn = bpy.context.scene
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scn.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max((hi - lo).length, 0.5) * 1.05
    # glTF +Z (south) is Blender -Y; the game camera sits south-west of its target
    d = Vector((math.sin(YAW) * math.cos(PITCH), -math.cos(YAW) * math.cos(PITCH), math.sin(PITCH)))
    cam.location = centre + d * 30
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scn.camera = cam
    scn.render.resolution_x = scn.render.resolution_y = RES
    bpy.context.view_layer.update()
    return scn, cam, meshes


def render(name):
    scn, cam, meshes = setup(name)
    for o in meshes:
        o.hide_render = is_fx(o)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(-40))
    scn.collection.objects.link(sun)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scn.world = world
    scn.render.engine = "BLENDER_EEVEE_NEXT"
    scn.render.film_transparent = True
    os.makedirs(os.path.dirname(os.path.join(DIR, name + ".png")), exist_ok=True)
    scn.render.filepath = os.path.join(DIR, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("[cards] render", name)


def project(name):
    scn, cam, meshes = setup(name)
    img = bpy.data.images.load(os.path.join(DIR, name + ".png"))
    img.pack()
    mat = bpy.data.materials.new("painted_" + name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = img
    tx.extension = "EXTEND"
    nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
    for o in meshes:
        if is_fx(o):
            continue                      # effects keep their own material
        me = o.data
        while me.uv_layers:
            me.uv_layers.remove(me.uv_layers[0])
        uv = me.uv_layers.new(name="proj")
        mw = o.matrix_world
        for poly in me.polygons:
            for li in poly.loop_indices:
                p = world_to_camera_view(scn, cam, mw @ me.vertices[me.loops[li].vertex_index].co)
                uv.data[li].uv = (p.x, p.y)
        me.materials.clear()
        me.materials.append(mat)
    bpy.data.objects.remove(cam)
    for o in list(bpy.data.objects):
        if o.name.startswith("ctx_"):          # painting context only
            bpy.data.objects.remove(o)
    out = os.path.join(ROOT, "assets", "structures", "painted", name + ".glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_cameras=False, export_lights=False)
    print("[cards] project", name, "->", out)


os.makedirs(DIR, exist_ok=True)
for n in NAMES:
    (render if MODE == "render" else project)(n)
