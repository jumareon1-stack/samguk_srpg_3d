# -*- coding: utf-8 -*-
"""Export the Yingchuan map pieces one by one, so maps can be assembled from data.

    blender --background --factory-startup --python export_kits.py -- <map_builder.py> <project_root>

Reuses the primitive builders (tree, house, tent, banner, bridge ...) of the v13 map builder and writes
each piece, centred on its cell, to:
    assets/field/       field dressing scattered by terrain type (trees, small rocks)
    assets/structures/  pieces placed on cells by the map data (houses, tents, palisade, bridge, banners ...)
Convention: origin = cell centre on the ground, 1 tile = 1 m, glTF +Y up, north (row 0 side) = -Z.
Edge pieces (palisade, fence) stand on the north edge of their cell; rotate them for other edges.
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, ROOT = argv[0], argv[1]
ns = {"__file__": SRC, "__name__": "map_builder"}
code = open(SRC, encoding="utf-8").read()
code = code[: code.rindex("\nmain()")] + "\n"      # import the helpers without building the map
exec(compile(code, SRC, "exec"), ns)
T = ns["T"]
V0 = Vector((0, 0, 0))


def reset(seed):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ns["COLL"].clear()
    ns["R"].seed(seed)


def export(sub, name, build, seed=7):
    reset(seed)
    build()
    for o in bpy.data.objects:
        o.select_set(o.type == "MESH")
    T.all_principled()
    out = os.path.join(ROOT, "assets", sub)
    os.makedirs(out, exist_ok=True)
    p = os.path.join(out, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_materials="EXPORT", export_animations=False)
    print("[kits]", sub, name, os.path.getsize(p))


def palisade_edge():
    m = ns["M"]("stake", (150, 110, 66))
    for k in range(6):
        q = Vector((-0.5 + (k + 0.5) / 6, 0.5 + 0.04, 0.17))
        ns["add_prim"]("cone", "stake", q, (0.03, 0.03, 0.17), Euler((0.25, 0, 0)), m, vertices=5)


def rock_cluster():
    rock = ns["rock"]
    rock(V0, 1.6)
    rock(Vector((0.25, 0.15, 0)), 1.0)
    rock(Vector((-0.2, 0.2, 0)), 0.8)


def bridge():
    ns["bridge"](0, 0)
    for o in bpy.data.objects:          # builder puts the span at x c-0.12.., y -(r+0.5): recentre
        o.location += Vector((-0.5, 0.5, 0))


M = lambda *a, **k: ns["M"](*a, **k)  # noqa: E731

# ---- field dressing
export("field", "tree_round_a", lambda: ns["tree"](V0, 1.0, "round"), 11)
export("field", "tree_round_b", lambda: ns["tree"](V0, 1.0, "round"), 23)
export("field", "tree_pine", lambda: ns["tree"](V0, 1.0, "pine"), 5)
export("field", "rock_small", lambda: ns["rock"](V0, 0.7), 3)

# ---- structures
export("structures", "house", lambda: ns["house"](V0, 0.0, False), 7)
export("structures", "house_burning", lambda: ns["house"](V0, 0.0, True), 7)
export("structures", "tent_yt", lambda: ns["tent"](V0, (236, 194, 46), "tent_yellow"))
export("structures", "tent_cao", lambda: ns["tent"](V0, (66, 104, 196), "tent_blue"))
export("structures", "palisade_edge", palisade_edge)
export("structures", "fence_edge", lambda: ns["fence_line"](Vector((-0.5, 0.5, 0)), Vector((0.5, 0.5, 0)), 3))
export("structures", "hay", lambda: ns["add_prim"]("cone", "hay", Vector((0, 0, 0.18)), (0.25, 0.25, 0.2),
                                                    mat=M("hay", (226, 192, 98)), vertices=8))
export("structures", "campfire", lambda: ns["add_prim"]("cone", "campfire", Vector((0, 0, 0.08)), (0.12, 0.12, 0.08),
                                                         mat=M("fire", (255, 120, 30), 4.0), vertices=6))
export("structures", "bridge", bridge)
export("structures", "banner_cao", lambda: ns["banner"](V0, (58, 86, 170), "曹", "flag_cao"))
export("structures", "banner_yt", lambda: ns["banner"](V0, (236, 196, 40), "黃", "flag_yt"))
export("structures", "rock_cluster", rock_cluster)
print("[kits] done")
