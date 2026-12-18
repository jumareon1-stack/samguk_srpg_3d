"""Hero (장수) models built from primitives, one glb per weapon style, with node-transform animations.

    blender --background --factory-startup --python build_heroes.py -- <project_root> [names...]

Writes assets/units/heroes/<name>.glb (and a matching .import that keeps constant animation tracks).
Style and palette come from build_soldiers.py (its helpers are loaded, not copied), but unlike the
soldiers the heroes carry real materials (one per colour, like unit_guanyu.glb) so Toon.apply gives them
the toon shading and ink outline, and no magenta tint: a general's colours are his own.
Conventions (match the hand-made hero glbs):
  * built at soldier scale (~1.7 m figure, horse saddle at 1.45), feet at Z=0, facing -Y (Godot +Z);
    the root node is scaled so a foot general stands ~0.9 and a mounted one ~1.1 (unit_guanyu ≈ 1.14)
  * rigid parts are separate nodes (legs, torso, arms/weapon, cape, horse legs, head, tail, string,
    arrow/bolt) animated by node transforms in the clips idle, walk (loops), attack and hit
  * attack fits the weapon: spear thrust, bow draw+release, sword slash, halberd sweep, crossbow
    aim+shoot, fan gesture, heavy blade overhead chop
"""
import bpy, math, os, re, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(HERE, "build_soldiers.py"), encoding="utf-8").read()
_src = re.sub(r"^main\(\)\s*$", "", _src, flags=re.M)        # helpers only, don't build the soldiers
L = {"__name__": "build_soldiers_lib", "__file__": os.path.join(HERE, "build_soldiers.py")}
exec(compile(_src, "build_soldiers.py", "exec"), L)

box, cyl, ball, stick, limb, disk, ring = L["box"], L["cyl"], L["ball"], L["stick"], L["limb"], L["disk"], L["ring"]
SKIN, IRON, IRON_D, LEATH, WOOD, BLACK = L["SKIN"], L["IRON"], L["IRON_D"], L["LEATH"], L["WOOD"], L["BLACK"]
STEEL, WHITE, PAPER, GOLD, LACQ, LACQ_K = L["STEEL"], L["WHITE"], L["PAPER"], L["GOLD"], L["LACQ"], L["LACQ_K"]
STEEL_L, FEATHER, FUR, HORSE, HORSE_D, WHITE_H = L["STEEL_L"], L["FEATHER"], L["FUR"], L["HORSE"], L["HORSE_D"], L["WHITE_H"]
TINT = L["TINT"]
PLUME = (0.72, 0.10, 0.08)
HAIR = (0.05, 0.04, 0.04)

S_FOOT = 0.5          # soldier scale -> hero glb scale
S_HORSE = 0.47
CLIPS = {"idle": 48, "walk": 24, "attack": 28, "hit": 20}

_mats = {}
_names = {}
for _k, _v in list(L.items()):
    if _k.isupper() and isinstance(_v, tuple) and len(_v) == 3:
        _names.setdefault(tuple(round(c, 3) for c in _v), _k)
CLOTH = [TINT]          # what magenta means for the hero being built (the soldier helpers default to TINT)
KEYS = {}               # clip -> {node: [(frame, dloc, rot, scale)]}
REST = {}               # node name -> rest location
PIV = {}                # node name -> world pivot (unscaled)


def mat(col):
    key = tuple(round(c, 3) for c in col)
    if key == TINT:
        key = tuple(round(c, 3) for c in CLOTH[0])
    if key not in _mats:
        nm = "M_" + _names.get(key, "%02x%02x%02x" % tuple(int(c * 255) for c in key)).lower()
        m = bpy.data.materials.new(nm)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (key[0], key[1], key[2], 1.0)
        b.inputs["Roughness"].default_value = 0.85
        if "Metallic" in b.inputs:
            b.inputs["Metallic"].default_value = 0.0
        m.diffuse_color = (key[0], key[1], key[2], 1.0)
        _mats[key] = m
    return _mats[key]


def _add(obj, col):
    obj.data.materials.clear()
    obj.data.materials.append(mat(col))
    L["_parts"].append(obj)
    return obj


L["_add"] = _add          # the soldier helpers now give each part a material instead of a vertex colour


def mark():
    return len(L["_parts"])


def since(n0):
    return list(L["_parts"][n0:])


def empty(name, parent=None, pivot=(0, 0, 0)):
    o = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(o)
    pv = Vector(pivot)
    PIV[name] = pv
    if parent is not None:
        o.parent = parent
        o.location = pv - PIV[parent.name]
    else:
        o.location = pv
    REST[name] = o.location.copy()
    return o


def grp(name, objs, pivot, parent):
    """Join parts into one node whose origin is `pivot` (world, unscaled), child of `parent`."""
    L["_parts"][:] = [p for p in L["_parts"] if p not in objs]
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    o.rotation_mode = 'XYZ'          # the first part may be a stick (quaternion): clips key rotation_euler
    pv = Vector(pivot)
    o.data.transform(Matrix.Translation(-pv))
    for p in o.data.polygons:
        p.use_smooth = False
    o.parent = parent
    o.location = pv - PIV[parent.name]
    PIV[name] = pv
    REST[name] = o.location.copy()
    return o


def key(clip, node, f, loc=(0, 0, 0), rot=(0, 0, 0), scl=1.0):
    n = node if isinstance(node, str) else node.name
    s = (scl, scl, scl) if isinstance(scl, (int, float)) else tuple(scl)
    KEYS.setdefault(clip, {}).setdefault(n, []).append((f, Vector(loc), Vector(rot), Vector(s)))


def keys(clip, node, seq):
    """seq: [(frame, loc, rot[, scl])]"""
    for e in seq:
        key(clip, node, e[0], e[1], e[2], e[3] if len(e) > 3 else 1.0)


Z3 = (0, 0, 0)


# ---------------------------------------------------------------- figure parts

def leg(x, hip, col, boots, name, parent, bulk=1.0, armour=None):
    n0 = mark()
    knee = Vector((x * 1.15, -0.02, 0.48))
    limb((x, 0.0, hip), knee, 0.085 * bulk, col)
    limb(knee, (x * 1.2, 0.04, 0.1), 0.07 * bulk, boots)
    box((0.14 * bulk, 0.24, 0.09), (x * 1.2, -0.02, 0.045), boots)
    if armour:
        box((0.15 * bulk, 0.1, 0.24), (x * 1.18, -0.07, 0.3), armour)                # greave
    return grp(name, since(n0), (x, 0, hip), parent)


def upper(P, hip, bulk=1.0, robe=False, y0=0.0):
    """Tunic, cuirass, belt, pauldrons, neck and head (no arms, no helmet). Returns key points."""
    b = bulk
    top = hip + 0.55
    box((0.42 * b, 0.26 * b, 0.6), (0, y0, hip + 0.27), P["cloth"], taper=(1.15, 1.1))
    if P.get("armour"):
        box((0.47 * b, 0.31 * b, 0.32), (0, y0, hip + 0.37), P["armour"], taper=(1.1, 1.08))
        for z in (hip + 0.25, hip + 0.37, hip + 0.49):
            box((0.49 * b, 0.33 * b, 0.025), (0, y0, z), P["band"])
        disk((0, y0 - 0.165 * b, hip + 0.4), (0, -1, 0), 0.085 * b, 0.03, P["trim"], seg=8)   # 호심경
        box((0.52 * b, 0.34 * b, 0.08), (0, y0, hip + 0.06), P["trim"])                     # gilt belt
        box((0.12, 0.04, 0.1), (0, y0 - 0.18 * b, hip + 0.06), P.get("buckle", GOLD))
        for sx in (-1, 1):                                                                # pauldrons
            box((0.2 * b, 0.3 * b, 0.1), (sx * 0.3 * b, y0, top - 0.02), P["pauldron"], rot=(0, 0.4 * sx, 0))
            box((0.21 * b, 0.31 * b, 0.035), (sx * 0.32 * b, y0, top - 0.1), P["trim"], rot=(0, 0.4 * sx, 0))
    elif robe:
        box((0.48 * b, 0.3 * b, 0.1), (0, y0, hip + 0.06), P["band"])                      # sash
        box((0.08, 0.31 * b, 0.55), (0.06, y0 - 0.005, hip + 0.3), P["trim"], rot=(0, -0.25, 0))  # crossed collar
        box((0.08, 0.31 * b, 0.55), (-0.06, y0 - 0.01, hip + 0.3), P["trim"], rot=(0, 0.25, 0))
    else:
        box((0.48 * b, 0.3 * b, 0.08), (0, y0, hip + 0.06), P["band"])
        box((0.12, 0.04, 0.1), (0, y0 - 0.16 * b, hip + 0.06), P.get("buckle", GOLD))
    ball(0.075, (0, y0, top + 0.04), SKIN)
    ball(0.14, (0, y0 - 0.01, top + 0.17), SKIN, (1, 1, 1.12))
    h = Vector((0, y0, top + 0.18))
    if P.get("beard"):
        box((0.16, 0.08, 0.16), h + Vector((0, -0.11, -0.12)), P["beard"], taper=(1.0, 1.0))
        box((0.12, 0.06, 0.1), h + Vector((0, -0.12, -0.25)), P["beard"], taper=(0.4, 1.0))
    for sx in (-1, 1):                                                                    # eyes / brows
        box((0.05, 0.02, 0.02), h + Vector((0.05 * sx, -0.135, 0.02)), HAIR)
    return {"sh_r": Vector((-0.28 * b, y0, top - 0.05)), "sh_l": Vector((0.28 * b, y0, top - 0.05)), "head": h,
            "hip": hip, "top": top}


def skirt(P, hip, bulk=1.0):
    b = bulk
    box((0.5 * b, 0.32 * b, 0.36), (0, 0, hip - 0.12), P.get("armour") or P["cloth"], taper=(0.88, 0.9))
    box((0.52 * b, 0.34 * b, 0.03), (0, 0, hip - 0.29), P["trim"])
    box((0.2 * b, 0.04, 0.5), (0, -0.17 * b, hip - 0.18), P["cloth2"])                    # front apron


def helm(k, P, kind="crest"):
    h = k["head"]
    if kind == "crest":
        cyl(0.18, 0.17, h + Vector((0, 0, 0.09)), P["helm"], seg=8, r2=0.07)
        cyl(0.2, 0.05, h + Vector((0, 0, 0.02)), P["trim"], seg=8)
        box((0.36, 0.08, 0.14), h + Vector((0, 0.12, -0.06)), P["helm"], rot=(0.3, 0, 0))   # neck guard
        box((0.08, 0.03, 0.12), h + Vector((0, -0.17, 0.08)), P["trim"])                  # brow plate
        for sx in (-1, 1):                                                                # gilt horns
            box((0.035, 0.06, 0.24), h + Vector((0.09 * sx, -0.06, 0.24)), P["trim"], rot=(0, 0.35 * sx, 0))
        stick(h + Vector((0, 0, 0.17)), h + Vector((0, 0.03, 0.3)), 0.02, P["trim"])
        cyl(0.04, 0.26, h + Vector((0, 0.06, 0.42)), P["plume"], seg=5, r2=0.13)         # big tassel
    elif kind == "pheasant":                                                              # 여포: 자금관 + 꿩깃
        old = L["LEVEL"]
        L["LEVEL"] = 3
        L["rank_head"](h)
        L["LEVEL"] = old
        cyl(0.19, 0.06, h + Vector((0, 0, 0.06)), P["trim"], seg=8)
    elif kind == "scholar":                                                               # 윤건 / 관모
        ball(0.15, h + Vector((0, 0.01, 0.06)), P["helm"], (1, 1, 0.72))
        box((0.17, 0.2, 0.2), h + Vector((0, 0.03, 0.17)), P["helm"], taper=(0.8, 0.9))
        box((0.4, 0.05, 0.035), h + Vector((0, 0.11, 0.2)), P["helm"])
        box((0.04, 0.12, 0.3), h + Vector((0.06, 0.16, -0.06)), P["helm"], rot=(0.3, 0, 0))  # ribbons
        box((0.04, 0.12, 0.3), h + Vector((-0.06, 0.16, -0.06)), P["helm"], rot=(0.3, 0, 0))
    elif kind == "heavy":                                                                 # masked helm, huge plume
        cyl(0.2, 0.22, h + Vector((0, 0, 0.08)), P["helm"], seg=8, r2=0.09)
        cyl(0.22, 0.05, h + Vector((0, 0, 0.0)), P["trim"], seg=8)
        box((0.22, 0.05, 0.13), h + Vector((0, -0.14, -0.06)), IRON_D)                    # face mask
        box((0.4, 0.2, 0.2), h + Vector((0, 0.08, -0.1)), P["helm"], taper=(0.9, 0.9))
        stick(h + Vector((0, 0, 0.2)), h + Vector((0, 0.05, 0.34)), 0.025, P["trim"])
        cyl(0.05, 0.36, h + Vector((0, 0.1, 0.5)), P["plume"], seg=6, r2=0.2)
    elif kind == "fur":                                                                   # steppe-style fur hat
        cyl(0.16, 0.2, h + Vector((0, 0, 0.12)), P["helm"], seg=8, r2=0.08)
        ring(h + Vector((0, 0, 0.03)), 0.17, 0.05, FUR)
        stick(h + Vector((0.08, 0.05, 0.15)), h + Vector((0.2, 0.25, 0.55)), 0.025, FEATHER)
        stick(h + Vector((-0.08, 0.05, 0.15)), h + Vector((-0.2, 0.25, 0.55)), 0.025, FEATHER)
    elif kind == "royal":                                                                 # 유비: gilt crown helm
        cyl(0.17, 0.15, h + Vector((0, 0, 0.09)), P["helm"], seg=8, r2=0.1)
        cyl(0.19, 0.05, h + Vector((0, 0, 0.02)), P["trim"], seg=8)
        box((0.26, 0.04, 0.16), h + Vector((0, -0.12, 0.17)), P["trim"], taper=(1.3, 1.0))  # front crest plate
        ball(0.05, h + Vector((0, -0.13, 0.3)), (0.85, 0.15, 0.1))
        box((0.06, 0.2, 0.06), h + Vector((0, 0.05, 0.22)), P["trim"])


def cape(P, k, low, name, parent, y0=0.0, bulk=1.0, tilt=0.0):
    n0 = mark()
    top = k["top"]
    hgt = top - low
    box((0.5 * bulk, 0.045, hgt), (0, y0 + 0.19 * bulk, top - hgt / 2), P["cape"], taper=(0.72, 1.0))
    box((0.36 * bulk, 0.06, 0.05), (0, y0 + 0.19 * bulk, top - 0.02), P["trim"])
    box((0.5 * bulk, 0.05, 0.05), (0, y0 + 0.2 * bulk, low + 0.03), P["trim"])
    o = grp(name, since(n0), (0, y0 + 0.19 * bulk, top), parent)
    if tilt:
        o.rotation_euler.x = tilt
    return o


def arm(sh, hand, col, glove=SKIN, bracer=None):
    sh, hd = Vector(sh), Vector(hand)
    el = sh.lerp(hd, 0.5) + Vector((0, 0.06, -0.1))
    limb(sh, el, 0.065, col)
    limb(el, hd, 0.055, col)
    if bracer:
        stick(el.lerp(hd, 0.35), el.lerp(hd, 0.85), 0.065, bracer, seg=6)
    ball(0.055, hd, glove)


def tassel(at, col=PLUME):
    cyl(0.05, 0.14, Vector(at) + Vector((0, 0, -0.07)), col, seg=5, r2=0.015)


def pole_with_head(a, b, P, r=0.026, head="spear", hl=0.42):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    stick(a, b, r, P.get("pole", LACQ), seg=5)
    cyl(r * 1.6, 0.08, b, P["trim"], seg=6).rotation_mode = 'QUATERNION'
    L["_parts"][-1].rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
    tip = b + d * hl
    c = cyl(0.07, hl, b + d * hl / 2, STEEL, seg=4, r2=0.0)
    c.rotation_mode = 'QUATERNION'
    c.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
    tassel(b - d * 0.02, P["plume"])
    ball(r * 1.5, a, P["trim"])
    side = d.cross(Vector((0, 1, 0)))     # blades spread sideways (X), facing the usual camera
    if side.length < 0.1:
        side = d.cross(Vector((1, 0, 0)))
    side.normalize()
    if head in ("ji", "fangtian"):       # 극: crescent blade(s) beside the point
        for s in ((1,) if head == "ji" else (1, -1)):
            p0 = b + d * 0.04
            p1 = b + d * 0.0 + side * 0.26 * s
            p2 = b + d * 0.22 + side * 0.36 * s
            p3 = b + d * 0.4 + side * 0.3 * s
            p4 = b + d * 0.3 + side * 0.06 * s
            for u, v in ((p0, p1), (p1, p2), (p2, p3), (p3, p4), (p4, p0)):
                stick(u, v, 0.035, STEEL, seg=3)
            box((0.05, 0.03, 0.12), b + d * 0.18 + side * 0.2 * s, STEEL)
    if head == "glaive":                 # broad heavy blade (대도)
        bb = b + d * 0.05
        o = box((0.04, 0.2, 0.62), bb + d * 0.31 + side * 0.06, STEEL)
        o.rotation_mode = 'QUATERNION'
        o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
    return tip


def sword_blade(hand, tip, P, w=0.03):
    h, t = Vector(hand), Vector(tip)
    d = (t - h).normalized()
    stick(h + d * 0.07, t, w, STEEL, seg=3)
    box((0.16, 0.05, 0.04), h + d * 0.06, P["trim"])                                     # gilt guard
    stick(h - d * 0.12, h + d * 0.04, 0.025, LEATH, seg=4)
    ball(0.035, h - d * 0.14, P["trim"])
    tassel(h - d * 0.16, P["plume"])


def bow_rig(c, span, P, rig_parent, string_name="string", arrow_name="arrow", hand_name="arm_R",
            sh_r=None, arm_col=None):
    """A grand recurved bow in the YZ plane at c (grip forward), the drawing arm and nocked arrow as
    separate nodes. Returns the nock y offset (draw length)."""
    c = Vector(c)
    pts = []
    for i in range(9):
        t = (i / 8.0) * 2 - 1
        pts.append(c + Vector((0, 0.17 * t * t - 0.0 * t, t * span / 2)))
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        stick(a, b, 0.024, P.get("bowcol", LACQ_K), seg=4)
    for p in (pts[0], pts[-1]):                                                        # recurve tips
        ball(0.03, p, P["trim"])
    box((0.05, 0.06, 0.12), c, P["trim"])                                              # gilt grip
    return pts[0], pts[-1]


# ---------------------------------------------------------------- horse

def horse_parts(P, rig):
    """Horse in nodes: body (child of rig), head, tail and four legs (children of body)."""
    col, mane = P["horse"], P["mane"]
    n0 = mark()
    box((0.44, 1.25, 0.52), (0, 0.05, 1.05), col, taper=(0.9, 0.95))
    box((0.54, 0.56, 0.08), (0, 0.0, 1.32), P["saddle"])                               # saddle cloth
    box((0.56, 0.58, 0.04), (0, 0.0, 1.27), P["trim"])
    box((0.34, 0.42, 0.12), (0, 0.02, 1.39), LEATH)
    box((0.08, 0.1, 0.2), (0, -0.18, 1.48), LEATH)                                     # pommel
    for sx in (-1, 1):
        box((0.04, 0.5, 0.3), (0.29 * sx, 0.0, 1.12), P["saddle"])                     # side drapes
        box((0.045, 0.52, 0.04), (0.29 * sx, 0.0, 0.97), P["trim"])
    if P.get("barding"):
        box((0.52, 0.22, 0.44), (0, -0.6, 1.08), P["barding"], taper=(1.0, 0.85))     # peytral
        box((0.54, 0.24, 0.04), (0, -0.6, 0.88), P["trim"])
    for sx in (-1, 1):                                                                  # chest tassels
        tassel((0.18 * sx, -0.62, 1.02), P["plume"])
    body = grp("horse", since(n0), (0, 0.05, 1.05), rig)
    n0 = mark()
    stick((0, -0.45, 1.15), (0, -0.85, 1.62), 0.15, col, seg=6)                         # neck
    box((0.19, 0.52, 0.21), (0, -1.0, 1.64), col, rot=(-0.6, 0, 0), taper=(0.85, 0.7))  # head
    box((0.06, 0.4, 0.16), (0, -0.68, 1.74), mane, rot=(-0.9, 0, 0))                   # mane
    for sx in (-1, 1):
        cyl(0.03, 0.12, (0.06 * sx, -0.86, 1.86), col, seg=4, r2=0.0)                  # ears
    box((0.21, 0.05, 0.05), (0, -1.08, 1.55), P["trim"], rot=(-0.6, 0, 0))             # bridle
    if P.get("barding"):
        box((0.22, 0.38, 0.13), (0, -1.02, 1.73), P["barding"], rot=(-0.6, 0, 0))       # chamfron
        cyl(0.03, 0.2, (0, -0.93, 1.98), P["plume"], seg=4, r2=0.07)
    grp("horse_head", since(n0), (0, -0.5, 1.2), body)
    n0 = mark()
    stick((0, 0.65, 1.18), (0, 0.85, 0.95), 0.07, mane)
    stick((0, 0.85, 0.95), (0, 0.95, 0.55), 0.06, mane)
    grp("horse_tail", since(n0), (0, 0.65, 1.18), body)
    for nm, x, y, sw in (("leg_FR", -0.15, -0.45, 0.12), ("leg_FL", 0.15, -0.45, 0.12),
                         ("leg_BR", -0.15, 0.5, -0.1), ("leg_BL", 0.15, 0.5, -0.1)):
        n0 = mark()
        stick((x, y, 0.95), (x, y + sw, 0.42), 0.075, col)
        stick((x, y + sw, 0.42), (x, y, 0.06), 0.055, col)
        box((0.11, 0.13, 0.09), (x, y, 0.045), HORSE_D)
        grp(nm, since(n0), (x, y, 0.95), body)
    return body


def horse_anims():
    # idle: breathe, nod, swish
    keys("idle", "horse", [(0, Z3, Z3), (24, (0, 0, 0.015), Z3), (48, Z3, Z3)])
    keys("idle", "horse_head", [(0, Z3, Z3), (16, Z3, (0.12, 0, 0)), (34, Z3, (-0.04, 0, 0)), (48, Z3, Z3)])
    keys("idle", "horse_tail", [(0, Z3, Z3), (20, Z3, (0, 0.35, 0)), (36, Z3, (0, -0.25, 0)), (48, Z3, Z3)])
    # walk: trot, diagonal pairs
    for f, a in ((0, 0.5), (6, 0.0), (12, -0.5), (18, 0.0), (24, 0.5)):
        key("walk", "leg_FR", f, Z3, (a, 0, 0))
        key("walk", "leg_BL", f, Z3, (a * 0.8, 0, 0))
        key("walk", "leg_FL", f, Z3, (-a, 0, 0))
        key("walk", "leg_BR", f, Z3, (-a * 0.8, 0, 0))
    keys("walk", "horse", [(0, Z3, Z3), (3, (0, 0, 0.05), (0.03, 0, 0)), (6, Z3, Z3), (9, (0, 0, -0.01), Z3), (12, Z3, Z3),
                           (15, (0, 0, 0.05), (-0.03, 0, 0)), (18, Z3, Z3), (21, (0, 0, -0.01), Z3), (24, Z3, Z3)])
    keys("walk", "horse_head", [(0, Z3, (0.1, 0, 0)), (6, Z3, (-0.1, 0, 0)), (12, Z3, (0.1, 0, 0)), (18, Z3, (-0.1, 0, 0)), (24, Z3, (0.1, 0, 0))])
    keys("walk", "horse_tail", [(0, Z3, (0.3, 0, 0)), (12, Z3, (0.4, 0.1, 0)), (24, Z3, (0.3, 0, 0))])
    # attack: surge forward
    keys("attack", "horse", [(0, Z3, Z3), (6, (0, 0.06, 0), (-0.08, 0, 0)), (12, (0, -0.16, 0), (0.06, 0, 0)), (20, (0, -0.06, 0), Z3), (28, Z3, Z3)])
    keys("attack", "leg_FR", [(0, Z3, Z3), (6, Z3, (-0.6, 0, 0)), (12, Z3, (0.4, 0, 0)), (20, Z3, Z3), (28, Z3, Z3)])
    keys("attack", "leg_FL", [(0, Z3, Z3), (6, Z3, (-0.4, 0, 0)), (12, Z3, (0.3, 0, 0)), (20, Z3, Z3), (28, Z3, Z3)])
    keys("attack", "horse_head", [(0, Z3, Z3), (6, Z3, (-0.25, 0, 0)), (12, Z3, (0.15, 0, 0)), (28, Z3, Z3)])
    # hit: rear back
    keys("hit", "horse", [(0, Z3, Z3), (4, (0, 0.12, 0.06), (-0.16, 0, 0)), (10, (0, 0.06, 0.02), (-0.05, 0, 0)), (20, Z3, Z3)])
    keys("hit", "leg_FR", [(0, Z3, Z3), (4, Z3, (-0.7, 0, 0)), (12, Z3, Z3), (20, Z3, Z3)])
    keys("hit", "leg_FL", [(0, Z3, Z3), (5, Z3, (-0.5, 0, 0)), (13, Z3, Z3), (20, Z3, Z3)])
    keys("hit", "horse_head", [(0, Z3, Z3), (4, Z3, (-0.4, 0, 0.15)), (12, Z3, Z3), (20, Z3, Z3)])


def rider_legs(P, hip):
    kn, ft = hip - 0.4, hip - 0.75
    for sx in (-1, 1):
        limb((0.15 * sx, 0, hip), (0.29 * sx, -0.12, kn), 0.08, P["cloth"])
        limb((0.29 * sx, -0.12, kn), (0.29 * sx, 0.05, ft), 0.065, P["boots"])
        box((0.12, 0.22, 0.08), (0.29 * sx, 0.0, ft), P["boots"])
        box((0.16, 0.08, 0.26), (0.29 * sx, -0.17, kn - 0.14), P.get("armour") or P["cloth2"])   # greave


# ---------------------------------------------------------------- common foot/rider rigs

def foot_base(P, bulk=1.12, robe=False, helm_kind="crest", cape_low=0.35):
    """rig (empty) > legs, torso (> cape); returns (rig, torso, k)."""
    rig = empty("rig", ROOT[0])
    hip = 0.95
    if not robe:
        leg(-0.11 * bulk, hip, P["cloth"], P["boots"], "leg_R", rig, bulk, P.get("armour"))
        leg(0.11 * bulk, hip, P["cloth"], P["boots"], "leg_L", rig, bulk, P.get("armour"))
    n0 = mark()
    if robe:
        cyl(0.4, hip + 0.05, (0, 0, (hip + 0.05) / 2), P["cloth"], seg=10, r2=0.22)
        cyl(0.41, 0.06, (0, 0, 0.04), P["trim"], seg=10)
        box((0.14, 0.05, hip), (0, -0.21, hip / 2), P["cloth2"], taper=(0.6, 1.0))      # front panel
    else:
        skirt(P, hip, bulk)
    k = upper(P, hip, bulk, robe=robe)
    helm(k, P, helm_kind)
    torso = grp("torso", since(n0), (0, 0, hip), rig)
    if P.get("cape"):
        cape(P, k, cape_low, "cape", torso, bulk=bulk)
    return rig, torso, k


def foot_anims(arms_nodes, robe=False):
    """idle / walk / hit for legs, torso, cape and the given arm nodes (attack is per hero)."""
    keys("idle", "torso", [(0, Z3, Z3), (24, (0, 0, 0.012), (-0.03, 0, 0)), (48, Z3, Z3)])
    keys("idle", "cape", [(0, Z3, Z3), (20, Z3, (0.06, 0, 0.03)), (36, Z3, (0.02, 0, -0.03)), (48, Z3, Z3)])
    for n in arms_nodes:
        keys("idle", n, [(0, Z3, Z3), (24, Z3, (-0.04, 0, 0)), (48, Z3, Z3)])
    if not robe:
        for f, a in ((0, 0.45), (6, 0.0), (12, -0.45), (18, 0.0), (24, 0.45)):
            key("walk", "leg_R", f, Z3, (a, 0, 0))
            key("walk", "leg_L", f, Z3, (-a, 0, 0))
    keys("walk", "rig", [(0, Z3, Z3), (3, (0, 0, 0.035), Z3), (6, Z3, Z3), (9, (0, 0, 0.035), Z3), (12, Z3, Z3),
                         (15, (0, 0, 0.035), Z3), (18, Z3, Z3), (21, (0, 0, 0.035), Z3), (24, Z3, Z3)])
    keys("walk", "torso", [(0, Z3, (0.08, 0, 0.06)), (12, Z3, (0.08, 0, -0.06)), (24, Z3, (0.08, 0, 0.06))])
    keys("walk", "cape", [(0, Z3, (0.25, 0, 0)), (6, Z3, (0.35, 0, 0.05)), (12, Z3, (0.25, 0, 0)), (18, Z3, (0.35, 0, -0.05)), (24, Z3, (0.25, 0, 0))])
    for i, n in enumerate(arms_nodes):
        s = 1 if i % 2 == 0 else -1
        keys("walk", n, [(0, Z3, (0.1 * s, 0, 0)), (12, Z3, (-0.1 * s, 0, 0)), (24, Z3, (0.1 * s, 0, 0))])
    keys("hit", "rig", [(0, Z3, Z3), (3, (0, 0.18, 0), Z3), (12, (0, 0.06, 0), Z3), (20, Z3, Z3)])
    keys("hit", "torso", [(0, Z3, Z3), (3, Z3, (-0.38, 0, 0.12)), (9, Z3, (-0.12, 0, 0.04)), (20, Z3, Z3)])
    keys("hit", "cape", [(0, Z3, Z3), (3, Z3, (-0.2, 0, 0)), (10, Z3, (0.15, 0, 0)), (20, Z3, Z3)])
    for n in arms_nodes:
        keys("hit", n, [(0, Z3, Z3), (3, Z3, (-0.3, 0, 0)), (12, Z3, (-0.05, 0, 0)), (20, Z3, Z3)])
    if not robe:
        keys("hit", "leg_L", [(0, Z3, Z3), (3, Z3, (-0.3, 0, 0)), (12, Z3, Z3), (20, Z3, Z3)])


def mounted_base(P, helm_kind="crest"):
    rig = empty("rig", ROOT[0])
    hb = horse_parts(P, rig)
    hip = 1.45
    n0 = mark()
    rider_legs(P, hip)
    k = upper(P, hip, 1.05)
    helm(k, P, helm_kind)
    torso = grp("torso", since(n0), (0, 0, hip), hb)
    if P.get("cape"):
        cape(P, k, hip - 0.08, "cape", torso, bulk=1.05, tilt=0.35)
    horse_anims()
    return rig, torso, k


def mounted_anims(arms_nodes):
    keys("idle", "torso", [(0, Z3, Z3), (24, (0, 0, 0.01), (-0.03, 0, 0)), (48, Z3, Z3)])
    keys("idle", "cape", [(0, Z3, Z3), (24, Z3, (0.06, 0, 0.04)), (48, Z3, Z3)])
    for n in arms_nodes:
        keys("idle", n, [(0, Z3, Z3), (24, Z3, (-0.04, 0, 0)), (48, Z3, Z3)])
    keys("walk", "torso", [(0, Z3, (0.05, 0, 0)), (6, (0, 0, -0.03), (0.1, 0, 0)), (12, Z3, (0.05, 0, 0)), (18, (0, 0, -0.03), (0.1, 0, 0)), (24, Z3, (0.05, 0, 0))])
    keys("walk", "cape", [(0, Z3, (0.25, 0, 0)), (6, Z3, (0.4, 0, 0.05)), (12, Z3, (0.25, 0, 0)), (18, Z3, (0.4, 0, -0.05)), (24, Z3, (0.25, 0, 0))])
    for n in arms_nodes:
        keys("walk", n, [(0, Z3, Z3), (6, Z3, (0.06, 0, 0)), (12, Z3, Z3), (18, Z3, (0.06, 0, 0)), (24, Z3, Z3)])
    keys("hit", "torso", [(0, Z3, Z3), (4, Z3, (-0.35, 0, 0.15)), (10, Z3, (-0.1, 0, 0)), (20, Z3, Z3)])
    keys("hit", "cape", [(0, Z3, Z3), (4, Z3, (-0.25, 0, 0)), (12, Z3, (0.15, 0, 0)), (20, Z3, Z3)])
    for n in arms_nodes:
        keys("hit", n, [(0, Z3, Z3), (4, Z3, (-0.3, 0, 0)), (12, Z3, Z3), (20, Z3, Z3)])


def chest_pivot(k):
    return Vector((0, k["sh_r"].y, k["top"] - 0.12))


# ---------------------------------------------------------------- weapon rigs (shared foot / mounted)

def rig_spear(P, k, torso, length=3.0, mounted=False):
    """Two-handed spear levelled forward-up; attack = thrust."""
    n0 = mark()
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = k["top"] - 0.42
    hr = Vector((-0.2, sh_r.y - 0.12, z))
    hl = hr + Vector((0.08, -0.22, 0.26))
    arm(sh_r, hr, P["sleeve"], bracer=P["trim"])
    arm(sh_l, hl, P["sleeve"], bracer=P["trim"])
    d = (hl - hr).normalized()
    a = hr - d * (0.75 if not mounted else 0.95)
    b = hr + d * (length - 0.75)
    pole_with_head(a, b, P, head="spear", hl=0.46)
    arms = grp("arms", since(n0), chest_pivot(k), torso)
    s = 1.3 if mounted else 1.0
    keys("attack", arms, [(0, Z3, Z3), (7, (0, 0.28 * s, 0.05), (0.5, 0, 0.05)), (11, (0, -0.55 * s, 0.08), (0.56, 0, -0.03)),
                          (16, (0, -0.5 * s, 0.08), (0.56, 0, -0.03)), (28, Z3, Z3)])
    keys("attack", "torso", [(0, Z3, Z3), (7, Z3, (-0.08, 0, 0.12)), (11, Z3, (0.25, 0, -0.06)), (17, Z3, (0.22, 0, -0.05)), (28, Z3, Z3)])
    return ["arms"]


def rig_halberd(P, k, torso, length=3.0, head="ji", mounted=False):
    """극 / 방천화극 held upright-forward in both hands; attack = wide horizontal sweep."""
    n0 = mark()
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = k["top"] - 0.4
    hr = Vector((-0.32, sh_r.y - 0.3, z))
    hl = Vector((-0.3, sh_r.y - 0.36, z + 0.32))
    arm(sh_r, hr, P["sleeve"], bracer=P["trim"])
    arm(sh_l, hl, P["sleeve"], bracer=P["trim"])
    d = (hl - hr).normalized()
    a = hr - d * 0.9
    b = hr + d * (length - 0.9)
    pole_with_head(a, b, P, head=head, hl=0.4)
    arms = grp("arms", since(n0), chest_pivot(k), torso)
    keys("attack", arms, [(0, Z3, Z3), (8, (0.05, 0.1, 0.05), (0.9, 0, -1.1)), (13, (0, -0.15, 0), (1.15, 0, 0.9)),
                          (18, (0, -0.1, 0), (1.1, 0, 1.15)), (28, Z3, Z3)])
    keys("attack", "torso", [(0, Z3, Z3), (8, Z3, (0.0, 0, -0.35)), (13, Z3, (0.18, 0, 0.35)), (18, Z3, (0.15, 0, 0.4)), (28, Z3, Z3)])
    return ["arms"]


def rig_sword(P, k, torso, shield=False, mounted=False, big=False):
    """Sword in the right hand (shield on the left arm); attack = overhead slash (and shield push)."""
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = k["top"] - 0.45
    n0 = mark()
    hr = Vector((-0.36, sh_r.y - 0.28, z + 0.05))
    arm(sh_r, hr, P["sleeve"], bracer=P["trim"])
    sword_blade(hr, hr + Vector((-0.04, -0.45, 0.75 if not big else 0.95)), P, w=0.034 if not big else 0.045)
    ar = grp("arm_R", since(n0), sh_r, torso)
    n0 = mark()
    hl = Vector((0.3, sh_l.y - 0.3, z + 0.02))
    arm(sh_l, hl, P["sleeve"], bracer=P["trim"])
    if shield:
        c = hl + Vector((0.04, -0.08, 0.06))
        n = Vector((0.15, -1, 0)).normalized()
        disk(c, n, 0.36, 0.06, P["trim"], seg=10)
        disk(c + n * 0.025, n, 0.3, 0.05, P["shield"], seg=10)
        ball(0.08, c + n * 0.06, P["trim"])
        for ang in range(0, 360, 90):                                                    # studs
            v = Vector((math.cos(math.radians(ang)), 0, math.sin(math.radians(ang))))
            ball(0.03, c + n * 0.05 + v * 0.2, P["trim"])
    al = grp("arm_L", since(n0), sh_l, torso)
    keys("attack", ar, [(0, Z3, Z3), (7, Z3, (-1.3, 0.2, -0.25)), (12, Z3, (1.0, -0.2, 0.45)), (17, Z3, (0.85, -0.15, 0.4)), (28, Z3, Z3)])
    keys("attack", al, [(0, Z3, Z3), (7, (0, -0.08, 0), (-0.2, 0, 0)), (12, (0, 0.04, 0), (0.15, 0, 0)), (28, Z3, Z3)])
    keys("attack", "torso", [(0, Z3, Z3), (7, Z3, (-0.1, 0, 0.25)), (12, Z3, (0.25, 0, -0.3)), (17, Z3, (0.2, 0, -0.25)), (28, Z3, Z3)])
    return ["arm_R", "arm_L"]


def rig_twin(P, k, torso):
    """쌍고검: a sword in each hand; attack = right then left slash."""
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = k["top"] - 0.45
    out = []
    for nm, sh, sx in (("arm_R", sh_r, -1), ("arm_L", sh_l, 1)):
        n0 = mark()
        hd = Vector((0.3 * sx, sh.y - 0.3, z + 0.02))
        arm(sh, hd, P["sleeve"], bracer=P["trim"])
        sword_blade(hd, hd + Vector((0.12 * sx, -0.55, 0.62)), P, w=0.03)
        out.append(grp(nm, since(n0), sh, torso))
    ar, al = out
    keys("attack", ar, [(0, Z3, Z3), (5, Z3, (-1.6, 0.3, -0.4)), (10, Z3, (1.1, -0.3, 0.6)), (22, Z3, (0.3, 0, 0.1)), (28, Z3, Z3)])
    keys("attack", al, [(0, Z3, Z3), (6, Z3, (0.1, 0, 0)), (11, Z3, (-1.6, -0.3, 0.4)), (16, Z3, (1.1, 0.3, -0.6)), (28, Z3, Z3)])
    keys("attack", "torso", [(0, Z3, Z3), (5, Z3, (-0.05, 0, 0.25)), (10, Z3, (0.2, 0, -0.25)), (16, Z3, (0.22, 0, 0.25)), (28, Z3, Z3)])
    return ["arm_R", "arm_L"]


def rig_bow(P, k, torso, span=1.25, mounted=False):
    """Bow held out in the left hand, right hand on the string; attack = draw, hold, release."""
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = sh_l.z + 0.02
    y0 = sh_r.y
    c = Vector((0.12, y0 - 0.62, z))                 # grip (forward), tips at c.y + 0.17
    n0 = mark()
    arm(sh_l, c + Vector((0.0, 0.03, 0)), P["sleeve"], bracer=P["trim"])
    t0, t1 = bow_rig(c, span, P, torso)
    bl = grp("arm_L", since(n0), sh_l, torso)
    ty = c.y + 0.17                                  # string line at rest
    draw = 0.5                                       # draw length (nock moves back to the chest)
    n0 = mark()
    nock = Vector((c.x, ty + draw, z))
    stick(t0, nock, 0.008, WHITE)
    stick(t1, nock, 0.008, WHITE)
    st = grp("string", since(n0), (c.x, ty, z), bl)
    st.scale.y = 0.04
    n0 = mark()
    stick((c.x, ty, z), (c.x, ty - 0.85, z), 0.012, WOOD)
    cy = cyl(0.03, 0.09, (c.x, ty - 0.88, z), STEEL, rot=(math.pi / 2, 0, 0), seg=4, r2=0.0)
    box((0.005, 0.08, 0.05), (c.x, ty - 0.04, z), WHITE)                                # fletching
    aw = grp("arrow", since(n0), (c.x, ty, z), torso)
    n0 = mark()
    arm(sh_r, (c.x - 0.03, ty + 0.02, z), P["sleeve"], bracer=P["trim"])
    ar = grp("arm_R", since(n0), sh_r, torso)
    L["quiver"]((-0.18, y0 + 0.24, k["top"] - 0.25))
    grp("quiver", since(mark() - 4), (0, y0 + 0.24, k["top"] - 0.25), torso)
    dz = 0.0
    keys("attack", st, [(0, Z3, Z3, (1, 0.04, 1)), (12, Z3, Z3, (1, 1.0, 1)), (17, Z3, Z3, (1, 1.0, 1)), (19, Z3, Z3, (1, 0.02, 1)),
                        (21, Z3, Z3, (1, 0.12, 1)), (23, Z3, Z3, (1, 0.03, 1)), (28, Z3, Z3, (1, 0.04, 1))])
    keys("attack", aw, [(0, Z3, Z3), (12, (0, draw, dz), Z3), (17, (0, draw, dz), Z3), (21, (0, -4.0, 0.1), Z3, 0.4),
                        (22, (0, -4.0, 0.1), Z3, 0.001), (24, (0, 0.2, 0), Z3, 0.001), (28, Z3, Z3, 1.0)])
    keys("attack", ar, [(0, Z3, Z3), (12, (0, draw, 0), (0, 0, 0.1)), (17, (0, draw + 0.02, 0), (0, 0, 0.1)), (20, (0.06, draw + 0.12, 0.04), (0, 0, 0.3)), (28, Z3, Z3)])
    keys("attack", bl, [(0, Z3, Z3), (12, Z3, (-0.06, 0, 0)), (17, Z3, (-0.06, 0, 0)), (20, (0, -0.03, 0), (-0.02, 0, 0)), (28, Z3, Z3)])
    keys("attack", "torso", [(0, Z3, Z3), (12, Z3, (-0.05, 0, 0.12)), (17, Z3, (-0.05, 0, 0.12)), (20, Z3, (0.04, 0, 0.08)), (28, Z3, Z3)])
    for clip in ("idle", "walk", "hit"):
        n = CLIPS[clip]
        keys(clip, st, [(0, Z3, Z3, (1, 0.04, 1)), (n, Z3, Z3, (1, 0.04, 1))])
    return ["arm_R", "arm_L", "arrow"]


def rig_crossbow(P, k, torso):
    """쇠뇌 held at the hip; attack = raise to the shoulder, aim, loose, recoil."""
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = k["top"] - 0.5
    n0 = mark()
    butt = Vector((-0.14, sh_r.y - 0.02, z))
    tip = Vector((-0.1, sh_r.y - 0.85, z + 0.12))
    cb = L["crossbow"](butt, tip, span=0.85, stock=LACQ, chunky=True)
    bolt_obj = L["_parts"][-2]                                                           # crossbow() adds bolt then trigger
    L["_parts"].remove(bolt_obj)
    box((0.08, 0.3, 0.04), butt + (tip - butt) * 0.45 + Vector((0, 0, 0.04)), P["trim"])   # gilt fittings
    arm(sh_r, butt + (tip - butt) * 0.2 + Vector((0, 0, -0.03)), P["sleeve"], bracer=P["trim"])
    arm(sh_l, butt + (tip - butt) * 0.62 + Vector((0, 0, -0.03)), P["sleeve"], bracer=P["trim"])
    arms = grp("arms", since(n0), chest_pivot(k), torso)
    n0 = mark()
    L["_parts"].append(bolt_obj)
    box((0.03, 0.08, 0.02), Vector(cb["nut"]) + Vector((0, 0.02, 0.01)), WHITE)
    bolt = grp("bolt", since(n0), Vector(cb["nut"]), arms)
    keys("attack", arms, [(0, Z3, Z3), (9, (0, 0.12, 0.2), (-0.18, 0, 0)), (15, (0, 0.12, 0.2), (-0.18, 0, 0)), (17, (0, 0.2, 0.22), (-0.4, 0, 0)),
                          (28, Z3, Z3)])
    keys("attack", bolt, [(0, Z3, Z3), (15, Z3, Z3), (18, (0, -4.0, 0), Z3, 0.5), (19, (0, -4.0, 0), Z3, 0.001),
                          (23, Z3, Z3, 0.001), (28, Z3, Z3, 1.0)])
    keys("attack", "torso", [(0, Z3, Z3), (9, Z3, (-0.04, 0, 0.1)), (15, Z3, (-0.04, 0, 0.1)), (17, Z3, (-0.12, 0, 0.12)), (28, Z3, Z3)])
    return ["arms"]


def rig_fan(P, k, torso):
    """우선(깃털부채) in the right hand, wide sleeves; attack = raise the fan and sweep it forward."""
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = k["top"] - 0.4
    n0 = mark()
    hr = Vector((-0.26, sh_r.y - 0.32, z + 0.05))
    arm(sh_r, hr, P["sleeve"])
    box((0.22, 0.24, 0.3), (sh_r.x - 0.02, sh_r.y - 0.12, z - 0.02), P["sleeve"], rot=(0.4, 0, 0))   # wide sleeve
    stick(hr, hr + Vector((0, -0.04, 0.22)), 0.018, LACQ)
    for i in range(7):                                                                   # feathers fanning out
        a = math.radians(-48 + i * 16)
        d = Vector((math.sin(a), -0.05, math.cos(a)))
        box((0.075, 0.012, 0.42), hr + Vector((0, -0.05, 0.22)) + d * 0.22, WHITE if i % 2 else PAPER, rot=(0, a, 0))
        box((0.08, 0.014, 0.06), hr + Vector((0, -0.05, 0.22)) + d * 0.42, HAIR, rot=(0, a, 0))     # dark tips
    ball(0.035, hr + Vector((0, -0.05, 0.22)), P["trim"])
    ar = grp("arm_R", since(n0), sh_r, torso)
    n0 = mark()
    hl = Vector((0.2, sh_l.y - 0.24, z - 0.1))
    arm(sh_l, hl, P["sleeve"])
    box((0.22, 0.24, 0.3), (sh_l.x + 0.02, sh_l.y - 0.1, z - 0.06), P["sleeve"], rot=(0.4, 0, 0))
    cyl(0.04, 0.32, hl + Vector((0, -0.02, 0)), PAPER, rot=(0, math.pi / 2, 0), seg=6)   # scroll
    al = grp("arm_L", since(n0), sh_l, torso)
    keys("attack", ar, [(0, Z3, Z3), (9, Z3, (-1.25, 0, -0.25)), (13, Z3, (-1.3, 0, -0.2)), (18, Z3, (-0.45, 0, 0.35)), (22, Z3, (-0.4, 0, 0.32)), (28, Z3, Z3)])
    keys("attack", al, [(0, Z3, Z3), (10, Z3, (0.1, 0, 0)), (28, Z3, Z3)])
    keys("attack", "torso", [(0, Z3, Z3), (9, Z3, (-0.08, 0, 0.1)), (18, Z3, (0.12, 0, -0.1)), (28, Z3, Z3)])
    return ["arm_R", "arm_L"]


def rig_heavy(P, k, torso):
    """대도 resting on the right shoulder in both hands; attack = overhead chop."""
    sh_r, sh_l = k["sh_r"], k["sh_l"]
    z = k["top"] - 0.35
    n0 = mark()
    hr = Vector((-0.22, sh_r.y - 0.32, z - 0.1))
    hl = Vector((-0.12, sh_r.y - 0.28, z - 0.32))
    arm(sh_r, hr, P["sleeve"], bracer=P["trim"])
    arm(sh_l, hl, P["sleeve"], bracer=P["trim"])
    d = (hr - hl).normalized()
    a = hl - d * 0.25
    b = hr + d * 0.55
    stick(a, b, 0.035, P.get("pole", LACQ), seg=5)
    ball(0.05, a, P["trim"])
    tassel(b, P["plume"])
    side = d.cross(Vector((1, 0, 0))).normalized()
    if side.dot(Vector((0, -1, 0))) < 0:
        side = -side
    blade_c = b + d * 0.45 + side * 0.08
    o = box((0.05, 0.26, 0.9), blade_c, STEEL)
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
    box((0.12, 0.12, 0.08), b + d * 0.02, P["trim"]).rotation_mode = 'QUATERNION'
    L["_parts"][-1].rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
    arms = grp("arms", since(n0), chest_pivot(k), torso)
    keys("attack", arms, [(0, Z3, Z3), (7, (0, 0.05, 0.05), (-0.35, 0, 0.1)), (12, (0, -0.2, -0.05), (1.75, 0, -0.1)), (18, (0, -0.2, -0.05), (1.7, 0, -0.1)),
                          (28, Z3, Z3)])
    keys("attack", "torso", [(0, Z3, Z3), (7, Z3, (-0.15, 0, 0.1)), (12, Z3, (0.35, 0, -0.05)), (18, Z3, (0.32, 0, -0.05)), (28, Z3, Z3)])
    return ["arms"]


# ---------------------------------------------------------------- the heroes

def pal(**kw):
    P = {"cloth": (0.3, 0.3, 0.3), "cloth2": BLACK, "armour": IRON, "band": GOLD, "trim": GOLD, "pauldron": GOLD,
         "helm": IRON, "plume": PLUME, "cape": (0.2, 0.2, 0.2), "boots": BLACK, "sleeve": None, "pole": LACQ,
         "horse": HORSE, "mane": HORSE_D, "saddle": (0.45, 0.1, 0.08)}
    P.update(kw)
    if P["sleeve"] is None:
        P["sleeve"] = P["cloth"]
    CLOTH[0] = P["cloth"]
    return P


def hero_foot_spear():
    P = pal(cloth=(0.10, 0.32, 0.36), cloth2=(0.06, 0.16, 0.18), armour=STEEL_L, band=GOLD, pauldron=GOLD,
            helm=STEEL_L, cape=(0.88, 0.86, 0.80))
    rig, torso, k = foot_base(P)
    foot_anims(rig_spear(P, k, torso, length=3.1))


def hero_foot_sword_shield():
    P = pal(cloth=(0.45, 0.26, 0.08), cloth2=(0.25, 0.12, 0.05), armour=IRON, band=GOLD, pauldron=IRON_D,
            helm=IRON, cape=(0.10, 0.26, 0.14), shield=(0.12, 0.10, 0.10))
    rig, torso, k = foot_base(P)
    foot_anims(rig_sword(P, k, torso, shield=True))


def hero_foot_bow():
    P = pal(cloth=(0.14, 0.30, 0.12), cloth2=(0.30, 0.20, 0.10), armour=LEATH, band=GOLD, pauldron=(0.30, 0.20, 0.10),
            helm=IRON, cape=(0.55, 0.40, 0.14), bowcol=LACQ)
    rig, torso, k = foot_base(P)
    foot_anims(rig_bow(P, k, torso))


def hero_foot_halberd():
    P = pal(cloth=(0.30, 0.12, 0.36), cloth2=(0.16, 0.06, 0.18), armour=LACQ_K, band=GOLD, pauldron=GOLD,
            helm=LACQ_K, cape=(0.22, 0.08, 0.26))
    rig, torso, k = foot_base(P)
    foot_anims(rig_halberd(P, k, torso, length=3.0, head="ji"))


def hero_foot_twin():
    P = pal(cloth=(0.80, 0.70, 0.42), cloth2=(0.12, 0.30, 0.18), armour=None, band=GOLD, pauldron=GOLD,
            helm=GOLD, trim=GOLD, cape=(0.12, 0.30, 0.18), sleeve=(0.80, 0.70, 0.42), beard=HAIR)
    rig, torso, k = foot_base(P, helm_kind="royal")
    foot_anims(rig_twin(P, k, torso))


def hero_foot_crossbow():
    P = pal(cloth=(0.36, 0.33, 0.16), cloth2=(0.22, 0.20, 0.10), armour=STEEL_L, band=IRON_D, pauldron=IRON,
            helm=IRON, cape=(0.40, 0.08, 0.06))
    rig, torso, k = foot_base(P)
    L["bolt_case"]((0.3, 0.05, 0.85))
    grp("bolt_case", since(mark() - 3), (0.3, 0.05, 0.85), torso)
    foot_anims(rig_crossbow(P, k, torso))


def hero_foot_fan():
    P = pal(cloth=(0.90, 0.89, 0.84), cloth2=(0.12, 0.12, 0.14), armour=None, band=(0.12, 0.12, 0.14),
            trim=(0.12, 0.12, 0.14), helm=(0.15, 0.15, 0.17), cape=None, sleeve=(0.90, 0.89, 0.84), beard=HAIR)
    rig, torso, k = foot_base(P, robe=True, helm_kind="scholar")
    foot_anims(rig_fan(P, k, torso), robe=True)


def hero_foot_heavy():
    P = pal(cloth=(0.30, 0.16, 0.08), cloth2=(0.45, 0.08, 0.06), armour=LACQ_K, band=GOLD, pauldron=GOLD,
            helm=LACQ_K, cape=(0.06, 0.06, 0.07), beard=HAIR)
    rig, torso, k = foot_base(P, bulk=1.35, helm_kind="heavy")
    foot_anims(rig_heavy(P, k, torso))


def hero_horse_spear():
    P = pal(cloth=(0.82, 0.84, 0.86), cloth2=(0.20, 0.36, 0.55), armour=STEEL_L, band=GOLD, pauldron=STEEL,
            helm=STEEL, cape=(0.90, 0.90, 0.88), horse=WHITE_H, mane=(0.75, 0.74, 0.70), saddle=(0.20, 0.36, 0.55),
            barding=STEEL_L)
    rig, torso, k = mounted_base(P)
    mounted_anims(rig_spear(P, k, torso, length=3.6, mounted=True))


def hero_horse_bow():
    P = pal(cloth=(0.55, 0.38, 0.12), cloth2=(0.30, 0.18, 0.08), armour=LEATH, band=GOLD, pauldron=(0.30, 0.20, 0.10),
            helm=(0.35, 0.22, 0.10), cape=(0.16, 0.24, 0.12), horse=(0.50, 0.38, 0.24), saddle=(0.16, 0.24, 0.12))
    rig, torso, k = mounted_base(P, helm_kind="fur")
    mounted_anims(rig_bow(P, k, torso, span=1.1, mounted=True))


def hero_horse_halberd():
    P = pal(cloth=(0.38, 0.08, 0.30), cloth2=(0.20, 0.04, 0.16), armour=GOLD, band=LACQ_K, pauldron=GOLD,
            trim=GOLD, helm=GOLD, cape=(0.32, 0.06, 0.26), horse=(0.55, 0.12, 0.06), mane=(0.15, 0.04, 0.02),
            saddle=(0.32, 0.06, 0.26), barding=LACQ_K, buckle=LACQ)
    rig, torso, k = mounted_base(P, helm_kind="pheasant")
    mounted_anims(rig_halberd(P, k, torso, length=3.4, head="fangtian", mounted=True))


def hero_horse_sword():
    P = pal(cloth=(0.12, 0.22, 0.30), cloth2=(0.06, 0.10, 0.14), armour=IRON, band=GOLD, pauldron=IRON_D,
            helm=IRON, cape=(0.14, 0.14, 0.16), horse=(0.10, 0.09, 0.09), mane=(0.04, 0.04, 0.04), saddle=(0.45, 0.1, 0.08))
    rig, torso, k = mounted_base(P)
    mounted_anims(rig_sword(P, k, torso, mounted=True, big=True))


HEROES = {f.__name__: f for f in (hero_foot_spear, hero_foot_sword_shield, hero_foot_bow, hero_foot_halberd, hero_foot_twin,
                                  hero_foot_crossbow, hero_foot_fan, hero_foot_heavy, hero_horse_spear, hero_horse_bow,
                                  hero_horse_halberd, hero_horse_sword)}
ROOT = [None]


# ---------------------------------------------------------------- bake + export

def bake():
    nodes = sorted({n for c in KEYS.values() for n in c})
    for clip, length in CLIPS.items():
        for n in nodes:
            o = bpy.data.objects.get(n)
            if o is None:
                continue
            ks = KEYS.get(clip, {}).get(n) or [(0, Vector(Z3), Vector(Z3), Vector((1, 1, 1))),
                                                 (length, Vector(Z3), Vector(Z3), Vector((1, 1, 1)))]
            ks = sorted(ks, key=lambda e: e[0])
            if ks[-1][0] < length:
                ks.append((length,) + tuple(ks[-1][1:]) if clip in ("attack", "hit") else (length,) + tuple(ks[0][1:]))
            if o.animation_data is None:
                o.animation_data_create()
            act = bpy.data.actions.new("%s_%s" % (clip, n))
            o.animation_data.action = act
            base_rot = Vector(o.rotation_euler) if n not in BASE_ROT else BASE_ROT[n]
            BASE_ROT[n] = base_rot
            base_scl = BASE_SCL.setdefault(n, Vector(o.scale))
            vals = {"location": [], "rotation_euler": [], "scale": []}
            for f, dl, r, s in ks:
                vals["location"].append((f, REST[n] + dl))
                vals["rotation_euler"].append((f, Vector((base_rot.x + r.x, base_rot.y + r.y, base_rot.z + r.z))))
                vals["scale"].append((f, Vector((base_scl.x * s.x, base_scl.y * s.y, base_scl.z * s.z)) if n not in SCALE_ABS else Vector(s)))
            for path, seq in vals.items():
                # a channel that stays put still gets a tiny wobble, or the exporter drops it and a clip
                # cut short (attack interrupted by hit) would leave the node where it was (e.g. the arrow)
                if all((v - seq[0][1]).length < 1e-6 for _, v in seq):
                    v0 = seq[0][1]
                    eps = {"location": Vector((0, 0, 0.002)), "rotation_euler": Vector((0.004, 0, 0)),
                           "scale": v0 * 0.004}[path]
                    seq = [(0, v0), (length // 2, v0 + eps), (length, v0)]
                for f, v in seq:
                    setattr(o, path, v)
                    o.keyframe_insert(path, frame=f)
            o.animation_data.action = None
            tr = o.animation_data.nla_tracks.new()
            tr.name = clip
            st = tr.strips.new(clip, 0, act)
            st.name = clip
            if hasattr(st, "action_slot") and hasattr(act, "slots") and len(act.slots):
                try:
                    st.action_slot = act.slots[0]
                except Exception:
                    pass
            o.location = REST[n]
            o.rotation_euler = base_rot
            o.scale = base_scl


BASE_ROT = {}
BASE_SCL = {}
SCALE_ABS = {"string"}    # string keys give absolute scale (rest 0.04 = slack)


def write_import(path):
    imp = path + ".import"
    if os.path.exists(imp):
        return
    with open(imp, "w", encoding="utf-8") as f:
        f.write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\n'
                'nodes/apply_root_scale=true\nnodes/root_scale=1.0\nmeshes/generate_lods=false\n'
                'meshes/create_shadow_meshes=true\nanimation/import=true\nanimation/fps=30\n'
                'animation/trimming=false\nanimation/remove_immutable_tracks=false\n'
                'animation/import_rest_as_RESET=false\n')


def build(name, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L["_parts"].clear()
    L["LEVEL"] = 1
    _mats.clear()
    KEYS.clear(); REST.clear(); PIV.clear(); BASE_ROT.clear(); BASE_SCL.clear()
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 0, 64
    root = empty("HERO_" + name)
    ROOT[0] = root
    HEROES[name]()
    left = [p for p in L["_parts"] if p.name in bpy.data.objects]
    if left:
        grp("extra", left, (0, 0, 0), bpy.data.objects["rig"])
    root.scale = (S_HORSE if "horse" in name else S_FOOT,) * 3
    bake()
    tris = 0
    for o in bpy.data.objects:
        if o.type == 'MESH':
            tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=False,
                              export_animation_mode='NLA_TRACKS', export_materials='EXPORT',
                              export_optimize_animation_size=False, export_force_sampling=True,
                              export_yup=True, export_apply=False)
    write_import(path)
    print("HERO %s: %d tris, %d nodes -> %s" % (name, tris, len(bpy.data.objects), path))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    root = argv[0] if argv else os.path.abspath(os.path.join(HERE, "..", ".."))
    names = argv[1:] or list(HEROES)
    out = os.path.join(root, "assets", "units", "heroes")
    for n in names:
        build(n, out)


main()
