# -*- coding: utf-8 -*-
"""Kit 2: city, camp and landmark pieces (our own shapes, sized to the 1 m tile grid).

    blender --background --factory-startup --python build_kit2.py -- <project_root> [name ...]

Writes assets/structures/src/<name>.glb. These are blocking-out shapes with flat colours: the look
comes from painting over a render (NovelAI) and projecting it back (render_cards.py).
Blender axes: +Z up, +Y = north (glTF -Z). Origin = centre of the footprint on the ground.
Objects named ctx_* are neighbours shown only for rendering/painting (so repeated pieces such as
walls join without a painted outline at their ends); render_cards.py drops them on export.
"""
import math
import os
import sys

import bpy
import bmesh

argv = sys.argv[sys.argv.index("--") + 1:]
ROOT = argv[0]
STYLE_NAME = next((a.split("=", 1)[1] for a in argv[1:] if a.startswith("--style=")), "")
ONLY = set(a for a in argv[1:] if not a.startswith("--"))
OUT = os.path.join(ROOT, "assets", "structures", "src", STYLE_NAME)

# regional looks (강북 = default kit). colours override COL; flags change shapes.
STYLES = {
    "xiliang": {  # 서량: rammed earth on the desert frontier, flat mud roofs, no crenels
        "col": {"brick": (0.60, 0.45, 0.30), "earth": (0.74, 0.62, 0.44), "tile": (0.56, 0.46, 0.33),
                "plaster": (0.80, 0.70, 0.54), "stone": (0.66, 0.58, 0.46), "redwood": (0.45, 0.28, 0.16)},
        "merlons": False, "flat_roof": True, "flare": 0.0},
    "shu": {  # 서촉: grey-green stone in the mountains, steep dark roofs, timber galleries
        "col": {"brick": (0.42, 0.45, 0.40), "earth": (0.58, 0.59, 0.54), "tile": (0.18, 0.20, 0.18),
                "redwood": (0.34, 0.22, 0.12), "plaster": (0.78, 0.76, 0.68)},
        "merlons": True, "flat_roof": False, "flare": 0.08, "steep": 1.5},
    "jingzhou": {  # 형주: whitewashed walls, black tile copings, river city
        "col": {"brick": (0.36, 0.36, 0.38), "earth": (0.90, 0.89, 0.85), "tile": (0.11, 0.11, 0.12),
                "plaster": (0.93, 0.92, 0.88), "redwood": (0.30, 0.18, 0.10)},
        "merlons": True, "flat_roof": False, "flare": 0.1, "coping": True},
    "jiangdong": {  # 강동: grey brick, red columns, sweeping upturned eaves
        "col": {"brick": (0.36, 0.34, 0.33), "earth": (0.55, 0.53, 0.50), "tile": (0.19, 0.21, 0.26),
                "redwood": (0.62, 0.10, 0.06), "plaster": (0.84, 0.80, 0.72)},
        "merlons": True, "flat_roof": False, "flare": 0.26},
}
ST = STYLES.get(STYLE_NAME, {"merlons": True, "flat_roof": False, "flare": 0.12})
os.makedirs(OUT, exist_ok=True)

COL = {
    "brick": (0.50, 0.22, 0.15), "plaster": (0.86, 0.82, 0.72), "earth": (0.66, 0.55, 0.40),
    "tile": (0.24, 0.25, 0.28), "wood": (0.38, 0.24, 0.14), "redwood": (0.55, 0.13, 0.08),
    "stone": (0.58, 0.57, 0.53), "thatch": (0.72, 0.60, 0.33), "cloth": (0.75, 0.68, 0.52),
    "darkwood": (0.18, 0.12, 0.08), "redrock": (0.62, 0.33, 0.22), "sand": (0.80, 0.68, 0.48),
    "gold": (0.70, 0.55, 0.20), "water": (0.20, 0.25, 0.28),
}
_mats = {}


def mat(n):
    if n not in _mats:
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*ST.get("col", {}).get(n, COL[n]), 1)
        b.inputs["Roughness"].default_value = 0.9
        _mats[n] = m
    return _mats[n]


def _obj(name, bm, m):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(mat(m))
    return o


def box(name, m, size, loc, rot=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    o = _obj(name, bm, m)
    o.location = (loc[0], loc[1], loc[2] + size[2] / 2)
    o.rotation_euler = (0, 0, rot)
    return o


def cyl(name, m, r, h, loc, seg=16, r2=None, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
    o = _obj(name, bm, m)
    o.location = (loc[0], loc[1], loc[2] + h / 2)
    o.rotation_euler = rot
    return o


def sphere(name, m, r, loc, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=r)
    o = _obj(name, bm, m)
    o.location = loc
    o.scale = scale
    return o


def hip_roof(name, m, w, d, h, z, x=0.0, y=0.0, flare=0.12):
    """Hip roof with a ridge along X and slightly upturned corners (style: flare, steepness, flat)."""
    if ST.get("flat_roof") and m == "tile":
        o = box(name, "tile", (w * 0.92, d * 0.92, 0.06), (x, y, z))
        box(name + "_lip", "earth", (w * 0.96, d * 0.96, 0.03), (x, y, z + 0.06))
        return o
    if flare > 0:
        flare = ST.get("flare", flare)
    h *= ST.get("steep", 1.0)
    r = max(w - d, 0.0) / 2
    bm = bmesh.new()
    e = [bm.verts.new((x + sx * w / 2, y + sy * d / 2, z + (flare if True else 0))) for sx, sy in
         ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    mid = [bm.verts.new((x + sx * w * 0.42, y + sy * d * 0.42, z)) for sx, sy in ((0, -1), (0, -1), (0, 1), (0, 1))]
    a = bm.verts.new((x - r, y, z + h))
    b = bm.verts.new((x + r, y, z + h))
    # sag the eave midpoints for a curved roof line
    s0 = bm.verts.new((x, y - d / 2, z))
    s1 = bm.verts.new((x, y + d / 2, z))
    for vs in ((e[0], s0, a), (s0, b, a), (s0, e[1], b), (e[1], e[2], b), (e[2], s1, b), (s1, a, b),
               (s1, e[3], a), (e[3], e[0], a)):
        bm.faces.new(vs)
    for v in mid:
        bm.verts.remove(v)
    bm.faces.new((e[3], s1, e[2], e[1], s0, e[0]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm, m)


def pyramid_roof(name, m, w, h, z, x=0.0, y=0.0, sides=4):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=w / math.sqrt(2) if sides == 4 else w / 2,
                          radius2=0.0, depth=h)
    o = _obj(name, bm, m)
    o.location = (x, y, z + h / 2)
    o.rotation_euler = (0, 0, math.pi / 4 if sides == 4 else 0)
    return o


# ------------------------------------------------------------------ pieces

def wall_seg(p, x):
    if not ST.get("merlons", True):           # 서량: thick battered rammed earth, plain parapet
        box(p + "base", "brick", (1.0, 0.86, 0.5), (x, 0, 0))
        box(p + "body", "earth", (0.98, 0.76, 0.42), (x, 0, 0.5))
        box(p + "walk", "earth", (1.0, 0.7, 0.04), (x, 0, 0.92))
        for sy in (-1, 1):
            box(p + "par%d" % sy, "earth", (1.0, 0.08, 0.14), (x, sy * 0.35, 0.96))
        return
    box(p + "base", "brick", (1.0, 0.8, 0.42), (x, 0, 0))
    box(p + "body", "earth", (0.96, 0.74, 0.5), (x, 0, 0.42))
    box(p + "walk", "stone", (1.0, 0.78, 0.04), (x, 0, 0.92))
    for i in range(4):
        for sy in (-1, 1):
            box(p + "m%d%d" % (i, sy), "earth", (0.15, 0.08, 0.16), (x - 0.375 + i * 0.25, sy * 0.35, 0.96))
    if ST.get("coping"):                      # 형주: black tile caps on the parapets
        for sy in (-1, 1):
            box(p + "cap%d" % sy, "tile", (1.0, 0.1, 0.03), (x, sy * 0.35, 1.12))


def p_wall():
    for x, p in ((-1, "ctx_l_"), (0, "wall_"), (1, "ctx_r_")):
        wall_seg(p, x)


def p_wall_corner():
    box("tower_base", "brick", (1.1, 1.1, 0.5), (0, 0, 0))
    box("tower_body", "earth", (1.04, 1.04, 0.75), (0, 0, 0.5))
    for i in range(4):
        for sx, sy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if sx:
                box("tm%d%d" % (i, sx), "earth", (0.08, 0.15, 0.16), (sx * 0.48, -0.36 + i * 0.24, 1.25))
            else:
                box("tn%d%d" % (i, sy), "earth", (0.15, 0.08, 0.16), (-0.36 + i * 0.24, sy * 0.48, 1.25))
    box("pav_floor", "stone", (0.62, 0.62, 0.05), (0, 0, 1.25))
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("pav_post%d%d" % (sx, sy), "redwood", 0.03, 0.32, (sx * 0.24, sy * 0.24, 1.3))
    pyramid_roof("pav_roof", "tile", 0.8, 0.32, 1.6)
    for x, p in ((1.05, "ctx_r_"),):
        wall_seg(p, x)
    for y, p in ((1.05, "ctx_n_"),):
        o0 = set(bpy.data.objects)
        wall_seg(p, 0)
        for o in [x for x in bpy.data.objects if x not in o0]:
            o.location.y += y
            o.rotation_euler = (0, 0, 0)


def p_gate():
    """One-tile city gate."""
    for x, p in ((-1, "ctx_l_"), (1, "ctx_r_")):
        wall_seg(p, x)
    for sx in (-1, 1):
        box("gate_pier%d" % sx, "brick", (0.3, 0.9, 0.42), (sx * 0.35, 0, 0))
        box("gate_pierup%d" % sx, "earth", (0.3, 0.86, 0.5), (sx * 0.35, 0, 0.42))
    box("gate_lintel", "earth", (0.4, 0.86, 0.32), (0, 0, 0.6))
    for sx in (-1, 1):
        box("gate_door%d" % sx, "darkwood", (0.2, 0.04, 0.58), (sx * 0.17, -0.3, 0.0), rot=sx * 0.9)
    box("gate_top", "stone", (1.0, 0.88, 0.04), (0, 0, 0.92))
    box("tower_plinth", "stone", (1.15, 0.7, 0.05), (0, 0, 0.96))
    for i, x in enumerate((-0.45, -0.15, 0.15, 0.45)):
        for sy in (-1, 1):
            cyl("tower_col%d%d" % (i, sy), "redwood", 0.035, 0.36, (x, sy * 0.26, 1.0))
    box("tower_wall", "plaster", (0.86, 0.44, 0.3), (0, 0, 1.02))
    hip_roof("tower_roof1", "tile", 1.4, 0.95, 0.18, 1.36)
    box("tower_upper", "redwood", (0.66, 0.36, 0.22), (0, 0, 1.46))
    hip_roof("tower_roof2", "tile", 1.1, 0.72, 0.3, 1.66)


def p_gate_closed():
    p_gate()
    for o in list(bpy.data.objects):
        if o.name.startswith("gate_door"):
            bpy.data.objects.remove(o)
    for sx in (-1, 1):
        box("gate_leaf%d" % sx, "darkwood", (0.2, 0.05, 0.6), (sx * 0.1, -0.34, 0.0))
        for i in range(3):
            for j in range(2):
                box("stud%d%d%d" % (sx, i, j), "gold", (0.03, 0.02, 0.03), (sx * 0.1 + (j - 0.5) * 0.09, -0.37, 0.12 + i * 0.16))
    box("bar", "wood", (0.42, 0.03, 0.05), (0, -0.375, 0.3))


def p_gate2():
    """Two-tile city gate (2 m wide): arched passage, open doors, two-storey gate tower."""
    for x, p in ((-1.5, "ctx_l_"), (1.5, "ctx_r_")):
        wall_seg(p, x)
    for sx in (-1, 1):
        box("gate_pier%d" % sx, "brick", (0.5, 0.92, 0.42), (sx * 0.75, 0, 0))
        box("gate_pierup%d" % sx, "earth", (0.5, 0.88, 0.5), (sx * 0.75, 0, 0.42))
    box("gate_lintel", "earth", (1.0, 0.88, 0.36), (0, 0, 0.56))
    box("gate_arch", "brick", (1.04, 0.9, 0.06), (0, 0, 0.54))
    for sx in (-1, 1):
        box("gate_door%d" % sx, "darkwood", (0.48, 0.04, 0.54), (sx * 0.27, -0.3, 0.0), rot=sx * 0.9)
    box("gate_top", "stone", (2.0, 0.9, 0.04), (0, 0, 0.92))
    for i in range(8):
        for sy in (-1, 1):
            box("gate_m%d%d" % (i, sy), "earth", (0.15, 0.08, 0.16), (-0.875 + i * 0.25, sy * 0.36, 0.96))
    box("tower_plinth", "stone", (2.1, 0.74, 0.05), (0, 0, 0.96))
    for i in range(6):
        for sy in (-1, 1):
            cyl("tower_col%d%d" % (i, sy), "redwood", 0.04, 0.42, (-0.9 + i * 0.36, sy * 0.28, 1.0))
    box("tower_wall", "plaster", (1.76, 0.48, 0.34), (0, 0, 1.02))
    hip_roof("tower_roof1", "tile", 2.6, 1.1, 0.22, 1.42)
    box("tower_upper", "redwood", (1.3, 0.42, 0.26), (0, 0, 1.52))
    hip_roof("tower_roof2", "tile", 2.0, 0.86, 0.36, 1.78)


def p_gate2_closed():
    p_gate2()
    for o in list(bpy.data.objects):
        if o.name.startswith("gate_door"):
            bpy.data.objects.remove(o)
    for sx in (-1, 1):
        box("gate_leaf%d" % sx, "darkwood", (0.5, 0.05, 0.54), (sx * 0.25, -0.36, 0.0))
        for i in range(3):
            for j in range(3):
                box("stud%d%d%d" % (sx, i, j), "gold", (0.04, 0.02, 0.04),
                    (sx * 0.25 + (j - 1) * 0.14, -0.39, 0.1 + i * 0.16))
    box("bar", "wood", (0.9, 0.03, 0.06), (0, -0.4, 0.28))


def p_palace():
    box("plat", "stone", (2.9, 1.9, 0.22), (0, 0, 0))
    box("plat2", "stone", (2.5, 1.55, 0.12), (0, 0, 0.22))
    for i in range(3):
        box("step%d" % i, "stone", (0.7, 0.12, 0.08 * (i + 1)), (0, -0.98 - (2 - i) * 0.1, 0))
    box("hall", "plaster", (2.0, 1.05, 0.62), (0, 0, 0.34))
    for i in range(7):
        cyl("col%d" % i, "redwood", 0.045, 0.64, (-0.99 + i * 0.33, -0.6, 0.34))
    box("door", "redwood", (0.4, 0.04, 0.42), (0, -0.54, 0.34))
    hip_roof("roof1", "tile", 2.75, 1.65, 0.28, 0.96)
    box("upper", "redwood", (1.6, 0.75, 0.22), (0, 0, 1.12))
    hip_roof("roof2", "tile", 2.3, 1.2, 0.5, 1.32)
    box("ridge", "tile", (1.2, 0.06, 0.06), (0, 0, 1.8))


def p_office():
    box("plat", "stone", (0.95, 0.85, 0.14), (0, 0, 0))
    box("body", "plaster", (0.72, 0.56, 0.48), (0, 0, 0.14))
    for i in range(4):
        cyl("col%d" % i, "redwood", 0.03, 0.48, (-0.33 + i * 0.22, -0.31, 0.14))
    box("door", "darkwood", (0.2, 0.03, 0.32), (0, -0.29, 0.14))
    hip_roof("roof", "tile", 1.08, 0.86, 0.36, 0.6)


def p_granary():
    box("deck", "wood", (0.95, 0.95, 0.12), (0, 0, 0.08))
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("leg%d%d" % (sx, sy), "darkwood", (0.06, 0.06, 0.08), (sx * 0.4, sy * 0.4, 0))
            cyl("silo%d%d" % (sx, sy), "earth", 0.19, 0.3, (sx * 0.22, sy * 0.22, 0.2))
            cyl("roof%d%d" % (sx, sy), "thatch", 0.24, 0.2, (sx * 0.22, sy * 0.22, 0.5), r2=0.0)


def p_watchtower():
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("leg%d%d" % (sx, sy), "wood", 0.035, 1.55, (sx * 0.28, sy * 0.28, 0))
    for z in (0.45, 0.95):
        for sx, sy, w, d in ((0, -1, 0.6, 0.03), (0, 1, 0.6, 0.03), (-1, 0, 0.03, 0.6), (1, 0, 0.03, 0.6)):
            box("brace%d%d%d" % (int(z * 100), sx, sy), "wood", (w, d, 0.04), (sx * 0.28, sy * 0.28, z))
    box("deck", "wood", (0.78, 0.78, 0.06), (0, 0, 1.5))
    for sx, sy, w, d in ((0, -1, 0.78, 0.04), (0, 1, 0.78, 0.04), (-1, 0, 0.04, 0.78), (1, 0, 0.04, 0.78)):
        box("rail%d%d" % (sx, sy), "wood", (w, d, 0.2), (sx * 0.37, sy * 0.37, 1.56))
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("post%d%d" % (sx, sy), "wood", 0.025, 0.36, (sx * 0.33, sy * 0.33, 1.56))
    pyramid_roof("roof", "thatch", 1.0, 0.3, 1.9)
    box("ladder", "darkwood", (0.16, 0.03, 1.5), (0, -0.32, 0), rot=0.0)


def p_lantern():
    box("base", "stone", (0.26, 0.26, 0.06), (0, 0, 0))
    cyl("shaft", "stone", 0.05, 0.3, (0, 0, 0.06), seg=8)
    box("lamp_box", "stone", (0.2, 0.2, 0.14), (0, 0, 0.36))
    pyramid_roof("cap", "stone", 0.32, 0.12, 0.5)


def p_paifang():
    for x in (-0.42, 0.42):
        box("pillar%d" % (x > 0), "redwood", (0.08, 0.08, 1.0), (x, 0, 0))
        box("foot%d" % (x > 0), "stone", (0.16, 0.22, 0.12), (x, 0, 0))
    for x in (-0.16, 0.16):
        box("inner%d" % (x > 0), "redwood", (0.06, 0.06, 0.82), (x, 0, 0))
    box("beam1", "redwood", (1.0, 0.08, 0.08), (0, 0, 0.8))
    box("plaque", "gold", (0.3, 0.04, 0.14), (0, -0.05, 0.86))
    box("beam2", "redwood", (1.06, 0.1, 0.08), (0, 0, 1.0))
    hip_roof("roof", "tile", 1.3, 0.36, 0.16, 1.08)


def wall_low(p, x, y):
    box(p + "body", "plaster", (1.0, 0.12, 0.5), (x, y, 0))
    box(p + "foot", "stone", (1.02, 0.16, 0.08), (x, y, 0))
    hip_roof(p + "cap", "tile", 1.04, 0.26, 0.08, 0.5, x=x, y=y, flare=0.0)


def p_wall_low_edge():
    for x, p in ((-1, "ctx_l_"), (0, "wl_"), (1, "ctx_r_")):
        wall_low(p, x, 0.5)


def p_barricade():
    for i in range(3):
        x = -0.32 + i * 0.32
        for s in (-1, 1):
            cyl("spike%d%d" % (i, s), "wood", 0.03, 0.75, (x, 0, 0.0), seg=6, r2=0.005,
                rot=(s * 0.75, 0, 0))
    cyl("beam", "darkwood", 0.04, 0.95, (0, 0, 0.25), seg=8, rot=(0, math.pi / 2, 0))
    for o in bpy.data.objects:
        if o.name == "beam":
            o.location = (-0.475 + 0.475, 0, 0.27)
    for i in range(3):
        x = -0.32 + i * 0.32
        for s in (-1, 1):
            cyl("spikeb%d%d" % (i, s), "wood", 0.025, 0.6, (x + 0.14, 0, 0.0), seg=6, r2=0.005,
                rot=(0, s * 0.8, 0))


def p_supplies():
    import random
    r = random.Random(7)
    for i, (x, y, s) in enumerate(((-0.25, -0.2, 0.28), (0.1, -0.25, 0.24), (-0.2, 0.18, 0.26), (0.2, 0.15, 0.3))):
        box("crate%d" % i, "wood", (s, s, s * 0.8), (x, y, 0), rot=r.uniform(-0.3, 0.3))
    box("crate_top", "wood", (0.22, 0.22, 0.18), (-0.2, 0.18, 0.21))
    for i, (x, y) in enumerate(((0.32, -0.3), (0.38, 0.0), (-0.38, -0.05))):
        cyl("barrel%d" % i, "darkwood", 0.09, 0.22, (x, y, 0))
    for i, (x, y) in enumerate(((0.0, 0.35), (0.15, 0.4), (-0.05, -0.42))):
        sphere("sack%d" % i, "cloth", 0.1, (x, y, 0.08), scale=(1.2, 0.9, 0.7))


def p_stele():
    sphere("turtle", "stone", 0.3, (0, 0, 0.1), scale=(0.9, 1.3, 0.45))
    sphere("head", "stone", 0.08, (0, -0.42, 0.13))
    box("slab", "stone", (0.36, 0.1, 0.8), (0, 0.02, 0.18))
    box("cap", "stone", (0.42, 0.14, 0.1), (0, 0.02, 0.98))


def p_ruin_wall():
    box("w1", "brick", (0.5, 0.7, 0.42), (-0.22, 0, 0))
    box("w1u", "earth", (0.46, 0.66, 0.3), (-0.22, 0, 0.42), rot=0.05)
    box("w2", "brick", (0.32, 0.7, 0.28), (0.26, 0.02, 0), rot=-0.08)
    import random
    r = random.Random(3)
    for i in range(9):
        s = r.uniform(0.08, 0.16)
        box("rubble%d" % i, r.choice(("brick", "earth", "stone")), (s, s * 1.2, s * 0.7),
            (r.uniform(-0.45, 0.45), r.uniform(-0.45, 0.45), 0), rot=r.uniform(0, 3))


def p_pavilion():
    box("plat", "stone", (0.9, 0.9, 0.12), (0, 0, 0))
    for i in range(6):
        a = i * math.pi / 3
        cyl("col%d" % i, "redwood", 0.03, 0.5, (math.cos(a) * 0.32, math.sin(a) * 0.32, 0.12))
    box("bench", "wood", (0.3, 0.3, 0.12), (0, 0, 0.12))
    pyramid_roof("roof", "tile", 1.05, 0.42, 0.6, sides=6)
    cyl("finial", "gold", 0.025, 0.12, (0, 0, 1.0))


def p_well():
    cyl("ring", "stone", 0.22, 0.24, (0, 0, 0), seg=12)
    cyl("water", "water", 0.17, 0.25, (0, 0, 0), seg=12)
    for sx in (-1, 1):
        box("post%d" % sx, "wood", (0.05, 0.05, 0.6), (sx * 0.24, 0, 0))
    box("bar", "wood", (0.55, 0.04, 0.04), (0, 0, 0.5))
    hip_roof("roof", "thatch", 0.7, 0.42, 0.18, 0.6, flare=0.0)


def p_mesa():
    import random
    r = random.Random(11)
    for i in range(4):
        w = 1.8 - i * 0.35
        d = 1.7 - i * 0.3
        h = 0.32
        o = box("rock%d" % i, "redrock", (w, d, h), (r.uniform(-0.1, 0.1), r.uniform(-0.1, 0.1), i * h * 0.92),
                rot=r.uniform(-0.15, 0.15))
    box("top", "sand", (1.0, 0.95, 0.04), (0.02, 0.05, 4 * 0.32 * 0.92 - 0.06))
    for i in range(6):
        s = r.uniform(0.12, 0.22)
        box("boulder%d" % i, "redrock", (s, s, s * 0.8), (r.uniform(-1, 1), r.uniform(-1, 1) * 0.9, 0),
            rot=r.uniform(0, 3))


def p_pagoda():
    box("plat", "stone", (0.95, 0.95, 0.12), (0, 0, 0))
    z = 0.12
    for i in range(5):
        w = 0.6 - i * 0.08
        h = 0.3 - i * 0.02
        box("storey%d" % i, "plaster" if i % 2 == 0 else "redwood", (w, w, h), (0, 0, z))
        hip_roof("eave%d" % i, "tile", w + 0.34, w + 0.34, 0.1, z + h, flare=0.06)
        z += h + 0.1
    cyl("spire", "gold", 0.03, 0.35, (0, 0, z))


def p_boat():
    bm = bmesh.new()
    pts = [(-0.95, 0, 0.25), (-0.6, -0.3, 0.0), (0.6, -0.3, 0.0), (0.95, 0, 0.25), (0.6, 0.3, 0.0), (-0.6, 0.3, 0.0)]
    bot = [bm.verts.new((x * 0.85, y * 0.7, -0.05)) for x, y, z in pts]
    top = [bm.verts.new((x, y, 0.22 + z * 0.5)) for x, y, z in pts]
    bm.faces.new(bot[::-1])
    bm.faces.new(top)
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _obj("hull", bm, "wood")
    box("cabin", "plaster", (0.7, 0.42, 0.3), (0.05, 0, 0.22))
    hip_roof("cabin_roof", "tile", 0.95, 0.6, 0.16, 0.52)
    cyl("mast", "darkwood", 0.025, 1.1, (-0.45, 0, 0.22))
    box("sail", "cloth", (0.03, 0.5, 0.6), (-0.45, 0, 0.55))


def p_stairs():
    """Stone ramp-steps on the inner side of a wall, rising north onto the wall walk (0.96)."""
    for i in range(7):
        h = 0.96 * (i + 1) / 7
        box("step%d" % i, "stone", (0.84, 1.0 / 7 + 0.01, h), (0, -0.5 + (i + 0.5) / 7, 0))
    for i in range(7):
        h = 0.96 * (i + 1) / 7
        box("rail%d" % i, "brick", (0.06, 1.0 / 7 + 0.01, 0.1), (0.44, -0.5 + (i + 0.5) / 7, h))
    for x, p in ((-1, "ctx_l_"), (0, "ctx_w_"), (1, "ctx_r_")):
        o0 = set(bpy.data.objects)
        wall_seg(p, x)
        for o in [x for x in bpy.data.objects if x not in o0]:
            o.location.y += 0.9


# ------------------------------------------------------------------ kit 3: siege, camp, village, nature

def wheel(name, x, y, r=0.16, z=None):
    cyl(name, "darkwood", r, 0.06, (x, y, r if z is None else z), seg=12, rot=(0, math.pi / 2, 0))
    for o in bpy.data.objects:
        if o.name == name:
            o.location = (x, y, r if z is None else z)


def p_siege_ram():
    box("frame", "wood", (0.5, 1.2, 0.08), (0, 0, 0.22))
    for sx in (-1, 1):
        for sy in (-1, 1):
            wheel("w%d%d" % (sx, sy), sx * 0.3, sy * 0.42)
    hip_roof("shed", "earth", 0.62, 1.25, 0.42, 0.3, flare=0.0)
    for o in bpy.data.objects:
        if o.name == "shed":
            o.rotation_euler = (0, 0, math.pi / 2)
    cyl("log", "darkwood", 0.07, 1.4, (0, -0.1, 0.35), seg=10, rot=(math.pi / 2, 0, 0))
    for o in bpy.data.objects:
        if o.name == "log":
            o.location = (0, -0.15, 0.36)
    sphere("ram_head", "stone", 0.09, (0, -0.85, 0.36))


def p_catapult():
    box("base", "wood", (0.6, 0.9, 0.08), (0, 0, 0.12))
    for sx in (-1, 1):
        for sy in (-1, 1):
            wheel("w%d%d" % (sx, sy), sx * 0.34, sy * 0.32, r=0.12)
        box("upright%d" % sx, "wood", (0.06, 0.08, 0.7), (sx * 0.2, 0.05, 0.2))
    box("axle", "darkwood", (0.46, 0.06, 0.06), (0, 0.05, 0.82))
    arm = box("arm", "wood", (0.06, 1.2, 0.06), (0, 0, 0.0))
    arm.location = (0, 0.05, 0.86)
    arm.rotation_euler = (0.7, 0, 0)
    box("weight", "stone", (0.24, 0.24, 0.22), (0, 0.45, 0.35))
    sphere("sling", "cloth", 0.06, (0, -0.42, 1.28))


def p_siege_tower():
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("post%d%d" % (sx, sy), "wood", (0.07, 0.07, 1.8), (sx * 0.32, sy * 0.32, 0.12))
            wheel("w%d%d" % (sx, sy), sx * 0.4, sy * 0.3, r=0.12)
    box("hide", "earth", (0.66, 0.66, 1.3), (0, 0, 0.3))
    for z in (0.12, 0.7, 1.3, 1.9):
        box("floor%d" % int(z * 10), "wood", (0.74, 0.74, 0.05), (0, 0, z))
    box("plank", "darkwood", (0.36, 0.06, 0.5), (0, -0.4, 1.45))
    for i in range(4):
        box("crenel%d" % i, "wood", (0.1, 0.06, 0.14), (-0.27 + i * 0.18, -0.36, 1.95))


def p_siege_ladder():
    for sx in (-1, 1):
        box("rail%d" % sx, "wood", (0.05, 0.05, 1.3), (sx * 0.16, 0, 0))
    for i in range(7):
        box("rung%d" % i, "darkwood", (0.32, 0.04, 0.04), (0, 0, 0.12 + i * 0.17))
    for o in bpy.data.objects:
        o.rotation_euler = (-0.45, 0, 0)
        o.location.y += 0.1


def p_command_tent():
    box("floor", "earth", (1.3, 1.0, 0.04), (0, 0, 0))
    box("walls", "cloth", (1.1, 0.8, 0.5), (0, 0, 0.04))
    hip_roof("roof", "redwood", 1.3, 1.0, 0.45, 0.54, flare=0.06)
    box("door", "darkwood", (0.3, 0.02, 0.4), (0, -0.41, 0.04))
    cyl("pole", "darkwood", 0.02, 0.5, (0, 0, 0.95))
    box("pennant", "redwood", (0.02, 0.25, 0.14), (0, 0.12, 1.3))


def p_supply_cart():
    box("bed", "wood", (0.55, 0.9, 0.06), (0, 0, 0.26))
    for sx in (-1, 1):
        wheel("w%d" % sx, sx * 0.32, 0.05, r=0.22)
        box("side%d" % sx, "wood", (0.04, 0.9, 0.14), (sx * 0.26, 0, 0.32))
    for i in range(2):
        box("shaft%d" % i, "darkwood", (0.04, 0.6, 0.04), (-0.18 + i * 0.36, -0.7, 0.24))
    for i, (x, y) in enumerate(((-0.12, -0.2), (0.12, -0.15), (0.0, 0.2), (-0.1, 0.25))):
        sphere("sack%d" % i, "cloth", 0.13, (x, y, 0.42), scale=(1.0, 1.2, 0.7))


def p_horse_rail():
    for x in (-0.42, 0.0, 0.42):
        box("post%d" % int(x * 10), "wood", (0.06, 0.06, 0.55), (x, 0, 0))
    box("rail", "wood", (0.95, 0.05, 0.05), (0, 0, 0.45))
    box("trough", "darkwood", (0.7, 0.18, 0.12), (0, -0.2, 0))
    box("hay", "thatch", (0.3, 0.3, 0.18), (0.3, 0.25, 0))


def p_weapon_rack():
    for sx in (-1, 1):
        box("leg%d" % sx, "wood", (0.05, 0.25, 0.05), (sx * 0.38, 0, 0))
        box("up%d" % sx, "wood", (0.05, 0.05, 0.7), (sx * 0.38, 0, 0))
    box("bar", "wood", (0.82, 0.05, 0.05), (0, 0, 0.6))
    for i in range(6):
        x = -0.3 + i * 0.12
        cyl("spear%d" % i, "darkwood", 0.012, 1.05, (x, 0.04, 0), seg=6)
        cyl("tip%d" % i, "stone", 0.025, 0.1, (x, 0.04, 1.05), seg=6, r2=0.0)


def p_war_drum():
    for sx in (-1, 1):
        box("leg%d" % sx, "redwood", (0.06, 0.06, 0.55), (sx * 0.3, 0, 0))
    cyl("drum", "redwood", 0.26, 0.32, (0, 0, 0.3), seg=20, rot=(math.pi / 2, 0, 0))
    for o in bpy.data.objects:
        if o.name == "drum":
            o.location = (0, 0, 0.5)
    cyl("skin", "cloth", 0.22, 0.34, (0, 0, 0.5), seg=20, rot=(math.pi / 2, 0, 0))
    for o in bpy.data.objects:
        if o.name == "skin":
            o.location = (0, 0, 0.5)
    hip_roof("canopy", "tile", 0.9, 0.6, 0.18, 0.9, flare=0.04)
    for sx in (-1, 1):
        box("cpost%d" % sx, "redwood", (0.04, 0.04, 0.9), (sx * 0.38, 0.22, 0))


def p_beacon_tower():
    box("base", "stone", (0.8, 0.8, 0.3), (0, 0, 0))
    cyl("body", "earth", 0.32, 1.1, (0, 0, 0.3), seg=12, r2=0.26)
    cyl("rim", "brick", 0.3, 0.1, (0, 0, 1.4), seg=12)
    cyl("brazier", "darkwood", 0.16, 0.12, (0, 0, 1.5), seg=10, r2=0.2)


def p_hut_thatch():
    box("walls", "earth", (0.7, 0.55, 0.42), (0, 0, 0))
    box("door", "darkwood", (0.18, 0.03, 0.3), (0.12, -0.28, 0))
    hip_roof("roof", "thatch", 0.95, 0.8, 0.42, 0.4, flare=0.0)
    box("fence", "wood", (0.6, 0.03, 0.2), (0, -0.45, 0))


def p_watermill():
    box("house", "wood", (0.6, 0.6, 0.5), (-0.15, 0, 0))
    hip_roof("roof", "thatch", 0.8, 0.75, 0.3, 0.5, x=-0.15, flare=0.0)
    cyl("wheel", "darkwood", 0.32, 0.1, (0.25, 0, 0.32), seg=16, rot=(0, math.pi / 2, 0))
    for o in bpy.data.objects:
        if o.name == "wheel":
            o.location = (0.25, 0, 0.3)
    for i in range(8):
        a = i * math.pi / 4
        b = box("paddle%d" % i, "wood", (0.08, 0.04, 0.16), (0.3, math.cos(a) * 0.3, 0.3 + math.sin(a) * 0.3 - 0.08))
        b.rotation_euler = (a, 0, 0)


def p_market_stall():
    box("counter", "wood", (0.8, 0.35, 0.3), (0, -0.1, 0))
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("pole%d%d" % (sx, sy), "darkwood", (0.04, 0.04, 0.75), (sx * 0.4, sy * 0.25 - 0.05, 0))
    hip_roof("awning", "cloth", 1.0, 0.7, 0.14, 0.75, flare=0.0)
    for i in range(4):
        sphere("goods%d" % i, ("thatch", "redrock", "earth", "cloth")[i], 0.07, (-0.27 + i * 0.18, -0.12, 0.36))
    cyl("jar", "earth", 0.1, 0.22, (0.32, 0.25, 0), seg=10, r2=0.06)


def p_stone_fence_edge():
    import random
    r = random.Random(5)
    for p, x0 in (("ctx_l_", -1), ("sf_", 0), ("ctx_r_", 1)):
        for i in range(5):
            s = r.uniform(0.16, 0.22)
            box(p + "s%d" % i, "stone", (s, 0.2, s * 0.9), (x0 - 0.4 + i * 0.2, 0.45, 0), rot=r.uniform(-0.2, 0.2))
            s2 = r.uniform(0.12, 0.18)
            box(p + "t%d" % i, "stone", (s2, 0.18, s2 * 0.8), (x0 - 0.3 + i * 0.2, 0.45, 0.17), rot=r.uniform(-0.3, 0.3))


def p_scarecrow():
    box("post", "wood", (0.04, 0.04, 0.75), (0, 0, 0))
    box("arms", "wood", (0.5, 0.04, 0.04), (0, 0, 0.55))
    box("coat", "cloth", (0.3, 0.1, 0.3), (0, 0, 0.32))
    sphere("head", "thatch", 0.09, (0, 0, 0.82))
    cyl("hat", "thatch", 0.17, 0.08, (0, 0, 0.88), seg=12, r2=0.02)


def p_dead_tree():
    cyl("trunk", "darkwood", 0.07, 0.8, (0, 0, 0), seg=7, r2=0.04)
    import random
    r = random.Random(9)
    for i in range(5):
        b = cyl("branch%d" % i, "darkwood", 0.025, 0.45, (0, 0, 0), seg=5, r2=0.006,
                rot=(r.uniform(0.5, 1.1), 0, r.uniform(0, 6.28)))
        b.location = (0, 0, 0.45 + i * 0.08)
    cyl("stump", "darkwood", 0.09, 0.12, (0.32, 0.25, 0), seg=7)


def p_reeds():
    import random
    r = random.Random(4)
    for i in range(22):
        x, y = r.uniform(-0.4, 0.4), r.uniform(-0.4, 0.4)
        h = r.uniform(0.35, 0.65)
        cyl("reed%d" % i, "thatch", 0.012, h, (x, y, 0), seg=4, r2=0.002,
            rot=(r.uniform(-0.25, 0.25), r.uniform(-0.25, 0.25), 0))
        cyl("head%d" % i, "earth", 0.02, 0.08, (x, y, h - 0.02), seg=5)


def p_tomb_mound():
    sphere("mound", "earth", 0.45, (0, 0.05, 0), scale=(1.0, 1.0, 0.6))
    box("tablet", "stone", (0.28, 0.06, 0.4), (0, -0.48, 0))
    box("altar", "stone", (0.4, 0.18, 0.12), (0, -0.62, 0))
    for sx in (-1, 1):
        box("guard%d" % sx, "stone", (0.1, 0.1, 0.3), (sx * 0.4, -0.55, 0))


def p_stone_bridge():
    for i in range(7):
        t = (i - 3) / 3.0
        box("deck%d" % i, "stone", (0.8, 0.16, 0.12), (0, i * 0.15 - 0.45, 0.32 - 0.25 * t * t))
    for sx in (-1, 1):
        for i in range(7):
            t = (i - 3) / 3.0
            box("par%d%d" % (sx, i), "stone", (0.06, 0.16, 0.14), (sx * 0.38, i * 0.15 - 0.45, 0.44 - 0.25 * t * t))
    box("pier", "stone", (0.8, 0.2, 0.25), (0, 0, -0.2))


def p_dock():
    box("deck", "wood", (0.9, 0.9, 0.05), (0, 0, 0.05))
    for sx in (-1, 1):
        for sy in (-1, 0, 1):
            cyl("pile%d%d" % (sx, sy), "darkwood", 0.04, 0.4, (sx * 0.4, sy * 0.4, -0.3), seg=6)
    cyl("bollard", "darkwood", 0.05, 0.15, (0.3, -0.35, 0.1), seg=8)
    cyl("rope", "thatch", 0.08, 0.05, (-0.25, 0.25, 0.1), seg=10)


def p_burnt_ruin():
    box("floor", "darkwood", (0.8, 0.7, 0.04), (0, 0, 0))
    for i, (x, y, h) in enumerate(((-0.35, -0.3, 0.55), (0.35, -0.3, 0.35), (-0.35, 0.3, 0.42), (0.2, 0.3, 0.2))):
        box("post%d" % i, "darkwood", (0.07, 0.07, h), (x, y, 0), rot=0.1 * i)
    b = box("beam", "darkwood", (0.8, 0.07, 0.07), (0, -0.3, 0.3))
    b.rotation_euler = (0, 0.35, 0)
    box("wallbit", "earth", (0.35, 0.06, 0.3), (-0.2, 0.33, 0))
    import random
    r = random.Random(2)
    for i in range(7):
        s = r.uniform(0.06, 0.12)
        box("ash%d" % i, r.choice(("darkwood", "tile")), (s, s, s * 0.6), (r.uniform(-0.35, 0.35), r.uniform(-0.3, 0.3), 0.04),
            rot=r.uniform(0, 3))


def p_boulder_big():
    import random
    r = random.Random(13)
    for i, (x, y, s) in enumerate(((0, 0, 0.55), (0.35, 0.25, 0.32), (-0.3, -0.3, 0.28), (0.3, -0.35, 0.2))):
        b = sphere("rock%d" % i, "stone", s, (x, y, s * 0.45), scale=(1.0, 0.85, 0.75))
        b.rotation_euler = (r.uniform(-0.3, 0.3), r.uniform(-0.3, 0.3), r.uniform(0, 3))


def p_pass_gate():
    for sx in (-1, 1):
        box("tower%d" % sx, "stone", (0.7, 0.9, 1.3), (sx * 0.95, 0, 0))
        hip_roof("troof%d" % sx, "tile", 0.9, 1.0, 0.3, 1.3, x=sx * 0.95)
    box("arch", "stone", (1.2, 0.9, 0.35), (0, 0, 0.75))
    box("hall", "redwood", (1.0, 0.6, 0.3), (0, 0, 1.1))
    hip_roof("roof", "tile", 1.5, 0.95, 0.35, 1.4)
    for sx in (-1, 1):
        box("door%d" % sx, "darkwood", (0.3, 0.04, 0.7), (sx * 0.3, -0.35, 0), rot=sx * 0.8)
    box("plaque", "gold", (0.36, 0.03, 0.12), (0, -0.46, 0.85))


# ------------------------------------------------------------------ kit 4: city life + defences

def p_archer_tower():
    """Tall stone archer tower; its top (1.6) is reached from a wall walk (0.96)."""
    box("base", "brick", (0.95, 0.95, 0.6), (0, 0, 0))
    box("body", "earth", (0.9, 0.9, 0.95), (0, 0, 0.6))
    for z in (0.75, 1.15):
        for sx, sy in ((0, -1), (1, 0)):
            box("slit%d%d%d" % (int(z * 10), sx, sy), "darkwood", (0.04 if sx else 0.06, 0.06 if sx else 0.04, 0.16),
                (sx * 0.45, sy * 0.45, z))
    box("top", "stone", (1.0, 1.0, 0.05), (0, 0, 1.55))
    for i in range(4):
        for sx, sy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if sx:
                box("c%d%d" % (i, sx), "earth", (0.08, 0.14, 0.15), (sx * 0.46, -0.36 + i * 0.24, 1.6))
            else:
                box("d%d%d" % (i, sy), "earth", (0.14, 0.08, 0.15), (-0.36 + i * 0.24, sy * 0.46, 1.6))
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("post%d%d" % (sx, sy), "redwood", 0.025, 0.55, (sx * 0.38, sy * 0.38, 1.6))
    pyramid_roof("roof", "tile", 1.2, 0.35, 2.15)
    wall_seg("ctx_l_", -1)


def p_postern():
    """Small sally-port door through a wall section."""
    wall_seg("pw_", 0)
    for o in list(bpy.data.objects):
        if o.name in ("pw_base",):
            bpy.data.objects.remove(o)
    for sx in (-1, 1):
        box("pw_jamb%d" % sx, "brick", (0.36, 0.8, 0.42), (sx * 0.32, 0, 0))
    box("pw_door", "darkwood", (0.26, 0.05, 0.36), (0, -0.4, 0))
    box("pw_lintel", "stone", (0.36, 0.84, 0.06), (0, 0, 0.36))
    for x, p in ((-1, "ctx_l_"), (1, "ctx_r_")):
        wall_seg(p, x)


def p_training_dummy():
    box("yard", "sand", (0.95, 0.95, 0.02), (0, 0, 0))
    for i, (x, y) in enumerate(((-0.25, -0.2), (0.25, 0.15))):
        box("post%d" % i, "wood", (0.06, 0.06, 0.7), (x, y, 0))
        box("arm%d" % i, "wood", (0.4, 0.04, 0.04), (x, y, 0.5))
        cyl("body%d" % i, "thatch", 0.1, 0.3, (x, y, 0.3), seg=8)
        sphere("head%d" % i, "thatch", 0.08, (x, y, 0.75))
    box("rack", "wood", (0.4, 0.06, 0.05), (0.2, -0.35, 0.35))
    for i in range(3):
        cyl("staff%d" % i, "darkwood", 0.012, 0.7, (0.08 + i * 0.12, -0.33, 0), seg=5)


def p_archery_target():
    for sx in (-1, 1):
        box("leg%d" % sx, "wood", (0.05, 0.05, 0.6), (sx * 0.2, 0.08, 0))
    t = cyl("target", "thatch", 0.28, 0.08, (0, 0, 0.0), seg=20, rot=(math.pi / 2 - 0.25, 0, 0))
    t.location = (0, 0, 0.45)
    r = cyl("ring", "redwood", 0.16, 0.09, (0, 0, 0.0), seg=20, rot=(math.pi / 2 - 0.25, 0, 0))
    r.location = (0, -0.005, 0.45)
    c = cyl("bull", "darkwood", 0.06, 0.1, (0, 0, 0.0), seg=12, rot=(math.pi / 2 - 0.25, 0, 0))
    c.location = (0, -0.01, 0.45)
    for i in range(3):
        a = cyl("arrow%d" % i, "darkwood", 0.008, 0.3, (0, 0, 0), seg=4, rot=(math.pi / 2, 0, 0))
        a.location = (-0.08 + i * 0.08, -0.12, 0.4 + i * 0.04)


def p_library():
    box("plat", "stone", (0.95, 0.85, 0.12), (0, 0, 0))
    box("body", "plaster", (0.78, 0.6, 0.55), (0, 0, 0.12))
    for i in range(3):
        box("shelf%d" % i, "darkwood", (0.2, 0.04, 0.36), (-0.24 + i * 0.24, -0.31, 0.2))
        for j in range(3):
            cyl("scroll%d%d" % (i, j), "cloth", 0.02, 0.16, (-0.3 + i * 0.24 + j * 0.06, -0.33, 0.28), seg=6,
                rot=(0, math.pi / 2, 0))
    box("sign", "gold", (0.28, 0.02, 0.08), (0, -0.31, 0.6))
    hip_roof("roof1", "tile", 1.05, 0.85, 0.2, 0.67)
    box("upper", "plaster", (0.55, 0.42, 0.2), (0, 0, 0.8))
    hip_roof("roof2", "tile", 0.8, 0.6, 0.26, 1.0)


def p_govt_hall():
    """정무소: 2x1 administrative hall behind a small gate wall."""
    box("plat", "stone", (1.9, 0.9, 0.14), (0, 0, 0))
    box("hall", "plaster", (1.4, 0.55, 0.55), (0, 0.1, 0.14))
    for i in range(6):
        cyl("col%d" % i, "redwood", 0.03, 0.55, (-0.65 + i * 0.26, -0.2, 0.14))
    hip_roof("roof", "tile", 1.85, 0.9, 0.4, 0.69)
    box("drum_stand", "redwood", (0.12, 0.12, 0.3), (0.75, -0.35, 0.14))
    cyl("drum", "redwood", 0.1, 0.12, (0.75, -0.35, 0.44), seg=12)
    box("plaque", "gold", (0.4, 0.03, 0.12), (0, -0.2, 0.62))
    for sx in (-1, 1):
        box("lion%d" % sx, "stone", (0.1, 0.14, 0.16), (sx * 0.3, -0.42, 0.14))


def p_barracks():
    """병영: 2x1 long thatched barracks."""
    box("body", "earth", (1.8, 0.6, 0.45), (0, 0, 0))
    for i in range(4):
        box("door%d" % i, "darkwood", (0.16, 0.03, 0.3), (-0.6 + i * 0.4, -0.31, 0))
    hip_roof("roof", "thatch", 1.95, 0.85, 0.35, 0.45, flare=0.0)
    box("rack", "wood", (0.5, 0.06, 0.05), (0.5, -0.45, 0.35))
    for i in range(4):
        cyl("spear%d" % i, "darkwood", 0.012, 0.8, (0.32 + i * 0.12, -0.43, 0), seg=5)


def p_minga():
    """민가: tiled house with a small walled yard."""
    box("body", "plaster", (0.6, 0.45, 0.42), (0.05, 0.15, 0))
    box("door", "darkwood", (0.16, 0.03, 0.3), (0.05, -0.08, 0))
    hip_roof("roof", "tile", 0.85, 0.68, 0.3, 0.42, x=0.05, y=0.15)
    for sx in (-1, 1):
        box("yw%d" % sx, "earth", (0.05, 0.4, 0.25), (sx * 0.45, -0.25, 0))
    box("yw_front_l", "earth", (0.3, 0.05, 0.25), (-0.3, -0.45, 0))
    box("yw_front_r", "earth", (0.3, 0.05, 0.25), (0.3, -0.45, 0))
    cyl("jar", "earth", 0.07, 0.15, (-0.3, -0.25, 0), seg=10, r2=0.05)


def p_shophouse():
    """2-storey shop house with an open front and hanging sign."""
    box("ground", "wood", (0.8, 0.6, 0.42), (0, 0, 0))
    box("counter", "darkwood", (0.6, 0.1, 0.18), (0, -0.33, 0))
    box("upper", "plaster", (0.84, 0.62, 0.36), (0, 0, 0.42))
    hip_roof("eave", "tile", 1.0, 0.8, 0.08, 0.42, flare=0.03)
    hip_roof("roof", "tile", 1.0, 0.82, 0.32, 0.78)
    box("sign", "redwood", (0.06, 0.02, 0.3), (0.34, -0.33, 0.45))
    cyl("lamp", "redwood", 0.05, 0.1, (-0.3, -0.36, 0.38), seg=8)


def p_inn():
    """객잔: 2-storey inn with a balcony and banner."""
    box("ground", "wood", (0.9, 0.7, 0.45), (0, 0, 0))
    box("balcony", "redwood", (0.95, 0.12, 0.05), (0, -0.4, 0.45))
    for i in range(5):
        box("rail%d" % i, "redwood", (0.02, 0.02, 0.14), (-0.44 + i * 0.22, -0.45, 0.5))
    box("upper", "plaster", (0.86, 0.66, 0.38), (0, 0.02, 0.45))
    hip_roof("roof", "tile", 1.12, 0.9, 0.36, 0.83)
    box("pole", "darkwood", (0.03, 0.03, 1.2), (0.5, -0.3, 0))
    box("flag", "cloth", (0.02, 0.2, 0.36), (0.5, -0.2, 0.75))


def p_shrine():
    """사당: small shrine with incense burner."""
    box("plat", "stone", (0.9, 0.9, 0.16), (0, 0, 0))
    box("body", "redwood", (0.6, 0.5, 0.45), (0, 0.1, 0.16))
    hip_roof("roof", "tile", 0.92, 0.8, 0.34, 0.61, y=0.1)
    cyl("burner", "darkwood", 0.08, 0.12, (0, -0.25, 0.16), seg=10, r2=0.1)
    for sx in (-1, 1):
        box("tree%d" % sx, "wood", (0.04, 0.04, 0.3), (sx * 0.35, -0.33, 0.16))


# ------------------------------------------------------------------ regional signatures

def p_yurt():
    """서량: felt yurt."""
    cyl("wall", "plaster", 0.4, 0.38, (0, 0, 0), seg=16)
    cyl("roof", "plaster", 0.42, 0.25, (0, 0, 0.38), seg=16, r2=0.08)
    cyl("crown", "wood", 0.08, 0.05, (0, 0, 0.63), seg=10)
    box("door", "redwood", (0.18, 0.04, 0.28), (0, -0.4, 0))
    for i in range(4):
        a = i * math.pi / 2 + 0.4
        box("band%d" % i, "redwood", (0.02, 0.02, 0.36), (math.cos(a) * 0.405, math.sin(a) * 0.405, 0.01))


def p_stilt_house():
    """서촉: timber house on stilts with a gallery and steep roof."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl("stilt%d%d" % (sx, sy), "wood", 0.04, 0.4, (sx * 0.34, sy * 0.28, 0), seg=6)
    box("floor", "wood", (0.85, 0.7, 0.05), (0, 0, 0.4))
    box("room", "plaster", (0.62, 0.48, 0.38), (0.05, 0.08, 0.45))
    box("gallery", "wood", (0.85, 0.04, 0.12), (0, -0.33, 0.45))
    hip_roof("roof", "tile", 0.95, 0.8, 0.35, 0.83)
    box("ladder", "darkwood", (0.12, 0.04, 0.42), (-0.3, -0.42, 0))


def p_horsehead_house():
    """형주: white house with stepped black-capped gable walls (마두벽)."""
    box("body", "plaster", (0.7, 0.55, 0.5), (0, 0, 0))
    hip_roof("roof", "tile", 0.72, 0.6, 0.22, 0.5, flare=0.0)
    for sx in (-1, 1):
        for i, (h, d) in enumerate(((0.62, 0.6), (0.74, 0.36), (0.84, 0.14))):
            box("gable%d%d" % (sx, i), "plaster", (0.06, d, h), (sx * 0.36, 0, 0))
            box("gcap%d%d" % (sx, i), "tile", (0.1, d + 0.04, 0.04), (sx * 0.36, 0, h))
    box("door", "darkwood", (0.16, 0.03, 0.32), (0, -0.28, 0))
    box("window", "darkwood", (0.12, 0.03, 0.1), (0.2, -0.28, 0.3))


def p_warship():
    """강동: tower ship (누선) moored on a river."""
    bm = bmesh.new()
    pts = [(-1.0, 0), (-0.7, -0.35), (0.7, -0.35), (1.0, 0), (0.7, 0.35), (-0.7, 0.35)]
    bot = [bm.verts.new((x * 0.85, y * 0.7, -0.08)) for x, y in pts]
    top = [bm.verts.new((x, y, 0.22 + (0.12 if abs(x) > 0.9 else 0))) for x, y in pts]
    bm.faces.new(bot[::-1])
    bm.faces.new(top)
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _obj("hull", bm, "wood")
    box("deckhouse", "redwood", (0.9, 0.5, 0.3), (0, 0, 0.22))
    hip_roof("roof1", "tile", 1.1, 0.66, 0.14, 0.52)
    box("tower", "plaster", (0.45, 0.36, 0.26), (0.05, 0, 0.6))
    hip_roof("roof2", "tile", 0.62, 0.5, 0.2, 0.86)
    for i in range(5):
        box("oar%d" % i, "darkwood", (0.03, 0.4, 0.02), (-0.6 + i * 0.3, -0.45, 0.1))
    box("flag", "redwood", (0.02, 0.2, 0.15), (0.05, 0.1, 1.15))
    cyl("mast", "darkwood", 0.02, 0.35, (0.05, 0, 0.86))


# ------------------------------------------------------------------ kit 5: damaged walls

def _rubble(prefix, n, seed, spread=0.5, y0=0.0, zmax=0.0):
    import random
    r = random.Random(seed)
    for i in range(n):
        sz = r.uniform(0.07, 0.17)
        box(prefix + "%d" % i, r.choice(("brick", "earth", "earth", "stone")), (sz, sz * 1.2, sz * 0.7),
            (r.uniform(-0.48, 0.48), y0 + r.uniform(-spread, spread), r.uniform(0, zmax)), rot=r.uniform(0, 3))


def p_wall_half():
    """Half-collapsed wall: the top has fallen in, a broken walk at 0.5 you can scramble onto."""
    box("hw_base", "brick", (1.0, 0.8, 0.42), (0, 0, 0))
    box("hw_body_l", "earth", (0.38, 0.74, 0.36), (-0.3, 0, 0.42))
    box("hw_body_r", "earth", (0.3, 0.6, 0.12), (0.32, 0.04, 0.42), rot=0.08)
    box("hw_slope", "earth", (0.5, 0.7, 0.1), (0.05, 0.0, 0.42), rot=-0.05)
    box("hw_merlon", "earth", (0.15, 0.08, 0.16), (-0.42, 0.35, 0.78))
    _rubble("hw_rub_s", 9, 21, 0.18, -0.52, 0.12)
    _rubble("hw_rub_n", 7, 22, 0.15, 0.52, 0.1)
    for x, p in ((-1, "ctx_l_"), (1, "ctx_r_")):
        wall_seg(p, x)


def p_wall_breach():
    """Wall broken right through: stubs of the base and a rubble mound across the gap."""
    box("br_stub_l", "brick", (0.22, 0.8, 0.3), (-0.39, 0, 0), rot=0.04)
    box("br_stub_r", "brick", (0.18, 0.8, 0.22), (0.41, 0, 0), rot=-0.06)
    box("br_mound", "earth", (0.7, 1.1, 0.12), (0, 0, 0))
    box("br_mound2", "earth", (0.45, 0.8, 0.08), (0, 0, 0.1))
    _rubble("br_rub", 18, 31, 0.6, 0.0, 0.15)
    for x, p in ((-1, "ctx_l_"), (1, "ctx_r_")):
        wall_seg(p, x)


# ------------------------------------------------------------------ kit 6: 적벽 (naval)

def _hull(name, L, W, h, z0=-0.1, bow=0.25, m="wood"):
    """Boat hull along X: L long, W wide, deck at z0 + h; pointed bow (+X) and blunt stern."""
    bm = bmesh.new()
    pts = [(-L / 2, -W * 0.42), (-L / 2 + 0.1, -W / 2), (L / 2 - bow, -W / 2), (L / 2, 0),
           (L / 2 - bow, W / 2), (-L / 2 + 0.1, W / 2), (-L / 2, W * 0.42)]
    bot = [bm.verts.new((x * 0.9, y * 0.72, z0)) for x, y in pts]
    top = [bm.verts.new((x, y, z0 + h + (0.08 if x > L / 2 - 0.05 or x < -L / 2 + 0.05 else 0))) for x, y in pts]
    bm.faces.new(bot[::-1])
    bm.faces.new(top)
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm, m)


def _water(L, W):
    box("ctx_water", "water", (L, W, 0.02), (0, 0, -0.14))


def _oars(n, L, W, z):
    for i in range(n):
        for sy in (-1, 1):
            o = box("oar%d%d" % (i, sy), "darkwood", (0.025, 0.42, 0.02), (-L / 2 + 0.3 + i * (L - 0.6) / max(n - 1, 1), sy * (W / 2 + 0.12), z))
            o.rotation_euler = (sy * 0.35, 0, 0)


def p_doujian():
    """투함 (2x1): fighting ship, open deck behind a plank parapet, small stern cabin, sail."""
    _water(2.2, 1.3)
    _hull("hull", 1.95, 0.8, 0.34)
    box("deck", "wood", (1.6, 0.66, 0.03), (0, 0, 0.22))
    for sy in (-1, 1):
        box("parapet%d" % sy, "redwood", (1.5, 0.04, 0.16), (0.0, sy * 0.36, 0.25))
    box("cabin", "darkwood", (0.42, 0.56, 0.26), (-0.62, 0, 0.25))
    box("cabin_roof", "tile", (0.52, 0.66, 0.05), (-0.62, 0, 0.51))
    box("cabin_roof2", "tile", (0.4, 0.5, 0.06), (-0.62, 0, 0.56))
    cyl("mast", "darkwood", 0.025, 1.0, (0.15, 0, 0.25))
    box("sail", "cloth", (0.03, 0.56, 0.62), (0.15, 0, 0.55))
    box("flag", "redwood", (0.02, 0.2, 0.14), (0.15, 0.1, 1.1))
    _oars(4, 1.8, 0.8, 0.08)


def p_mengchong():
    """몽충 (2x1): assault ship, hull fully roofed with ox-hide, arrow slits, ram bow."""
    _water(2.2, 1.2)
    _hull("hull", 1.95, 0.74, 0.3, bow=0.4)
    bm = bmesh.new()
    for sx in (-1, 1):
        pass
    box("hide_roof", "darkwood", (1.4, 0.66, 0.2), (-0.05, 0, 0.2))
    hip_roof("hide_top", "cloth", 1.45, 0.72, 0.14, 0.4, x=-0.05, flare=0)
    for i in range(5):
        for sy in (-1, 1):
            box("slit%d%d" % (i, sy), "tile", (0.08, 0.02, 0.04), (-0.6 + i * 0.28, sy * 0.335, 0.3))
    box("ram", "darkwood", (0.32, 0.08, 0.06), (0.98, 0, 0.12))
    _oars(5, 1.8, 0.74, 0.06)


def p_louchuan():
    """누선 (3x2): flagship tower ship, three storeys of galleries on a broad hull."""
    _water(3.3, 2.3)
    _hull("hull", 2.95, 1.8, 0.4, bow=0.45)
    box("deck", "wood", (2.4, 1.6, 0.03), (0, 0, 0.28))
    for sy in (-1, 1):
        box("bulwark%d" % sy, "redwood", (2.3, 0.05, 0.16), (0, sy * 0.82, 0.3))
    box("storey1", "redwood", (1.5, 1.1, 0.34), (-0.2, 0, 0.3))
    box("gallery1", "wood", (1.7, 1.3, 0.04), (-0.2, 0, 0.64))
    hip_roof("roof1", "tile", 1.9, 1.45, 0.12, 0.66, x=-0.2)
    box("storey2", "plaster", (1.1, 0.8, 0.28), (-0.2, 0, 0.74))
    hip_roof("roof2", "tile", 1.4, 1.05, 0.14, 1.02, x=-0.2)
    box("storey3", "redwood", (0.66, 0.5, 0.22), (-0.2, 0, 1.12))
    hip_roof("roof3", "tile", 0.95, 0.72, 0.22, 1.34, x=-0.2)
    for i, x in enumerate((0.85, -1.1)):
        cyl("mast%d" % i, "darkwood", 0.03, 1.3, (x, 0, 0.3))
        box("sail%d" % i, "cloth", (0.03, 0.9, 0.7), (x, 0, 0.7))
    for i in range(4):
        box("banner%d" % i, "redwood", (0.02, 0.16, 0.3), (-0.75 + i * 0.36, 0.78, 0.46))
    _oars(7, 2.8, 1.8, 0.08)


def p_chain_plank():
    """연환: planks nailed across, iron chains linking the ships (a walkable deck over water)."""
    _water(1.2, 1.2)
    for i in range(6):
        box("plank%d" % i, "wood", (0.15, 1.0, 0.04), (-0.4 + i * 0.16, 0, 0.12), rot=0.02 * (i % 3 - 1))
    for sy in (-1, 1):
        box("beam%d" % sy, "darkwood", (1.0, 0.06, 0.06), (0, sy * 0.38, 0.06))
    for j in range(2):
        for i in range(7):
            cyl("chain%d%d" % (j, i), "tile", 0.04, 0.03, (-0.45 + i * 0.15, -0.2 + j * 0.4, 0.17), seg=8,
                rot=(1.57, 0, 0))
    for sx in (-1, 1):
        box("float%d" % sx, "darkwood", (0.12, 1.0, 0.1), (sx * 0.5, 0, 0.0))


def p_fire_ship():
    """화선 (황개): small boat heaped with straw and oil, dragon spikes on the bow, a blue-red pennant."""
    _water(1.2, 1.0)
    _hull("hull", 1.0, 0.5, 0.26, bow=0.25)
    import random
    r = random.Random(7)
    for i in range(9):
        sphere("straw%d" % i, "thatch", r.uniform(0.11, 0.16), (r.uniform(-0.3, 0.25), r.uniform(-0.12, 0.12), 0.24 + r.uniform(0, 0.1)),
               scale=(1.3, 1, 0.8))
    for i in range(3):
        cyl("jar%d" % i, "earth", 0.05, 0.1, (-0.38, -0.12 + i * 0.12, 0.16), seg=8)
    for i in range(3):
        c = cyl("spike%d" % i, "darkwood", 0.015, 0.22, (0.42, -0.1 + i * 0.1, 0.22), seg=6, r2=0.0)
        c.rotation_euler = (0, 1.2, 0)
    cyl("pole", "darkwood", 0.015, 0.6, (-0.15, 0, 0.3))
    box("pennant", "redwood", (0.02, 0.18, 0.1), (-0.15, 0.09, 0.78))


def p_water_palisade():
    """수채: palisade on piles in the water, closing the gaps of a river camp."""
    _water(1.2, 1.2)
    for i in range(9):
        cyl("stake%d" % i, "wood", 0.045, 0.62 + 0.06 * (i % 2), (-0.44 + i * 0.11, 0, -0.14), seg=6)
    for z in (0.12, 0.34):
        box("rail%d" % int(z * 100), "darkwood", (1.0, 0.04, 0.04), (0, -0.05, z))
    for sx in (-1, 1):
        o = cyl("brace%d" % sx, "darkwood", 0.03, 0.6, (sx * 0.3, 0.2, -0.14), seg=6)
        o.rotation_euler = (-0.5, 0, 0)


def p_seven_star_altar():
    """칠성단 (2x2): three earthen tiers with stairs, 28 lunar-mansion flags, incense table on top."""
    for i, (w, h) in enumerate(((1.9, 0.18), (1.4, 0.16), (0.9, 0.14))):
        z = sum(x[1] for x in ((1.9, 0.18), (1.4, 0.16), (0.9, 0.14))[:i])
        box("tier%d" % i, "earth", (w, w, h), (0, 0, z))
        box("tier_edge%d" % i, "stone", (w + 0.04, w + 0.04, 0.03), (0, 0, z + h - 0.015))
    for i in range(5):
        box("step%d" % i, "stone", (0.36, 0.12, 0.1 * (i + 1)), (0, -0.98 + i * 0.1, 0))
    box("table", "redwood", (0.32, 0.18, 0.12), (0, 0.05, 0.48))
    cyl("censer", "gold", 0.05, 0.06, (0, 0.05, 0.6), seg=10)
    import math as _m
    for i in range(12):
        a = i / 12 * 2 * _m.pi
        x, y = 0.88 * _m.cos(a), 0.88 * _m.sin(a)
        cyl("fpole%d" % i, "darkwood", 0.012, 0.55, (x, y, 0.18), seg=6)
        box("flag%d" % i, ("redwood", "cloth", "tile", "gold")[i % 4], (0.02, 0.14, 0.2), (x, y + 0.07, 0.5))
    for i in range(7):
        a = i / 7 * 2 * _m.pi
        cyl("star%d" % i, "cloth", 0.03, 0.04, (0.3 * _m.cos(a), 0.3 * _m.sin(a), 0.48), seg=6)


def p_red_cliff():
    """적벽 (2x1): sheer red rock face on the south bank of the Yangtze."""
    import random
    r = random.Random(41)
    for i in range(7):
        x = -0.85 + i * 0.28
        h = r.uniform(1.1, 1.7)
        b = box("cliff%d" % i, "redrock", (0.36, r.uniform(0.5, 0.8), h), (x, r.uniform(-0.1, 0.12), -0.15), rot=r.uniform(-0.15, 0.15))
    for i in range(5):
        sphere("cap%d" % i, "redrock", r.uniform(0.18, 0.26), (-0.8 + i * 0.4, r.uniform(0, 0.15), r.uniform(1.25, 1.55)), scale=(1.3, 1, 0.6))
    for i in range(4):
        sphere("pine%d" % i, "tile", 0.12, (-0.7 + i * 0.45, 0.15, r.uniform(1.6, 1.75)), scale=(1.4, 1.2, 0.5))
    for i in range(6):
        sphere("rock%d" % i, "stone", r.uniform(0.08, 0.14), (r.uniform(-0.9, 0.9), -0.38, -0.08), scale=(1.3, 1, 0.6))


PIECES = {k[2:]: v for k, v in globals().items() if k.startswith("p_")}

for name, fn in PIECES.items():
    if ONLY and name not in ONLY:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    fn()
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB")
    print("[kit2]", name)
