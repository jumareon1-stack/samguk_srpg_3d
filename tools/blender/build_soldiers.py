"""Low-poly soldier models for troop blocks (one merged mesh per troop type, vertex colours).

    blender --background --factory-startup --python build_soldiers.py -- <project_root> [lv=1,2,3] [types...]

Writes assets/units/troops/<type>.glb, and with lv=2 / lv=3 the 병종 단계 variants <type>_lv2.glb /
<type>_lv3.glb (default lv=1 only). Levels add, on top of the same figure (see "병종 단계" below):
  2단계  polished lamellar cuirass with pauldrons, a red-tasselled helmet; horses get a peytral and chamfron
  3단계  gilt lamellar and big pauldrons, gold crest with pheasant tails, a cape and a back flag (배기) in
         the army colour; horses in full gilt barding; carts / beasts / the carriage get their own upgrades
Conventions:
  * metres, about 1.7 m tall, feet at Z=0, facing -Y (Godot +Z after glTF export)
  * colours live in the vertex colours; pure magenta (1,0,1) marks the troop's cloth, which the game
    tints per unit (so one mesh serves every army)
  * flat shaded, a few hundred triangles each
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

TINT = (1.0, 0.0, 1.0)
SKIN = (0.80, 0.64, 0.50)
IRON = (0.30, 0.31, 0.34)
IRON_D = (0.17, 0.17, 0.19)
LEATH = (0.36, 0.24, 0.15)
WOOD = (0.42, 0.30, 0.18)
BLACK = (0.07, 0.06, 0.06)
HORSE = (0.36, 0.25, 0.17)
HORSE_D = (0.13, 0.10, 0.09)
STEEL = (0.75, 0.76, 0.78)
PAPER = (0.86, 0.82, 0.72)
YELLOW = (0.86, 0.68, 0.18)
WHITE = (0.85, 0.84, 0.80)

_parts = []


def _add(obj, col):
    obj.data.materials.clear()
    me = obj.data
    if not me.color_attributes:
        me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    ca = me.color_attributes[0]
    for d in ca.data:
        d.color = (col[0], col[1], col[2], 1.0)
    _parts.append(obj)
    return obj


def box(size, loc, col, rot=(0, 0, 0), taper=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = size
    if taper:   # shrink the top face (x,y factors)
        bpy.ops.object.transform_apply(scale=True, rotation=False, location=False)
        for v in o.data.vertices:
            if v.co.z > 0:
                v.co.x *= taper[0]
                v.co.y *= taper[1]
    return _add(o, col)


def cyl(r, h, loc, col, rot=(0, 0, 0), seg=6, r2=None):
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r if r2 is None else r2, depth=h, location=loc, rotation=rot)
    return _add(bpy.context.object, col)


def ball(r, loc, col, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r, location=loc)
    o = bpy.context.object
    o.scale = scale
    return _add(o, col)


def stick(a, b, r, col, seg=4):
    a, b = Vector(a), Vector(b)
    d = b - a
    o = cyl(r, d.length, (a + b) / 2, col, seg=seg)
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return o


def limb(a, b, r, col):
    return stick(a, b, r, col, seg=5)


def disk(c, normal, r, t, col, seg=8):
    """A flat round plate (shield, wheel) centred at c, facing along normal."""
    c, n = Vector(c), Vector(normal).normalized()
    return stick(c - n * t / 2, c + n * t / 2, r, col, seg=seg)


def ring(c, R, r, col, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=8, minor_segments=3,
                                     location=c, rotation=rot)
    return _add(bpy.context.object, col)


def xform_since(n0, M):
    """Apply a world matrix to every part added since index n0 (lean, scale a sub-model)."""
    bpy.context.view_layer.update()
    for o in _parts[n0:]:
        o.matrix_world = M @ o.matrix_world


def about(pivot, M3):
    p = Vector(pivot)
    return Matrix.Translation(p) @ M3.to_4x4() @ Matrix.Translation(-p)


# ---------------------------------------------------------------- figures

def body(cloth=TINT, armour=None, robe=False, hip=0.9, kneel=False, bulk=1.0, lean=0.0, legs=None):
    """Legs, torso, head. Returns key points for arms/weapons. lean: forward tilt (radians) of the
    upper body about the hip; legs: leg colour (default = cloth)."""
    lc = cloth if legs is None else legs
    if kneel:
        limb((-0.1, 0, 0.5), (-0.1, -0.35, 0.5), 0.07, lc)              # thigh forward
        limb((-0.1, -0.35, 0.5), (-0.1, -0.35, 0.02), 0.06, LEATH)       # shin down
        limb((0.1, 0, 0.5), (0.1, 0.1, 0.1), 0.07, lc)                   # thigh down
        limb((0.1, 0.1, 0.1), (0.1, 0.45, 0.06), 0.06, LEATH)            # knee on ground
        hip = 0.5
    elif not robe:
        limb((-0.1, 0.03, hip), (-0.12, 0.08, 0.05), 0.075 * bulk, lc)
        limb((0.1, -0.03, hip), (0.12, -0.08, 0.05), 0.075 * bulk, lc)
        box((0.12, 0.2, 0.08), (-0.12, 0.04, 0.04), BLACK)
        box((0.12, 0.2, 0.08), (0.12, -0.1, 0.04), BLACK)
    if robe:
        cyl(0.36, hip + 0.05, (0, 0, (hip + 0.05) / 2), cloth, seg=8, r2=0.2)
    torso_top = hip + 0.55
    n0 = len(_parts)
    box((0.42 * bulk, 0.26 * bulk, 0.6), (0, 0, hip + 0.27), cloth, taper=(1.15, 1.1))
    if armour:
        box((0.46 * bulk, 0.3 * bulk, 0.36), (0, 0, hip + 0.36), armour, taper=(1.12, 1.1))
        box((0.5 * bulk, 0.32 * bulk, 0.1), (0, 0, hip + 0.06), LEATH)          # belt
        if not robe:
            box((0.5 * bulk, 0.3 * bulk, 0.22), (0, 0, hip - 0.08), armour, taper=(0.9, 0.9))  # tassets
    ball(0.075, (0, 0, torso_top + 0.04), SKIN)                                  # neck
    ball(0.14, (0, -0.01, torso_top + 0.17), SKIN, (1, 1, 1.12))                 # head
    k = {"sh_r": Vector((-0.25 * bulk, 0, torso_top - 0.05)), "sh_l": Vector((0.25 * bulk, 0, torso_top - 0.05)),
         "head": Vector((0, 0, torso_top + 0.18)), "hip": hip}
    rank_figure(hip, torso_top, bulk, robe=robe, kneel=kneel)                    # 병종 단계 armour / cape / flag
    if lean:
        M = about((0, 0, hip), Matrix.Rotation(lean, 3, "X"))
        xform_since(n0, M)
        for key in ("sh_r", "sh_l", "head"):
            k[key] = M @ k[key]
    return k


def helmet(k, kind="iron", plume=False, col=IRON, plume_col=(0.6, 0.1, 0.08)):
    h = k["head"]
    if kind == "iron":
        cyl(0.17, 0.16, h + Vector((0, 0, 0.07)), col, seg=7, r2=0.06)
        cyl(0.19, 0.04, h + Vector((0, 0, 0.0)), IRON_D, seg=7)
        if plume:
            cyl(0.03, 0.18, h + Vector((0, 0, 0.22)), plume_col, seg=4, r2=0.06)
    elif kind == "hat":        # wide conical straw hat
        cyl(0.3, 0.14, h + Vector((0, 0, 0.1)), (0.55, 0.45, 0.28), seg=8, r2=0.02)
    elif kind == "scarf":      # 황건
        ball(0.16, h + Vector((0, 0.01, 0.05)), YELLOW, (1, 1, 0.75))
        box((0.06, 0.18, 0.05), h + Vector((0, 0.17, 0.02)), YELLOW, rot=(0.6, 0, 0))
    elif kind == "scholar":    # 책사 관모
        box((0.16, 0.2, 0.18), h + Vector((0, 0.02, 0.16)), BLACK)
        box((0.36, 0.05, 0.03), h + Vector((0, 0.1, 0.22)), BLACK)
    elif kind == "cap":
        ball(0.15, h + Vector((0, 0.01, 0.06)), TINT, (1, 1, 0.7))


def arms(k, hand_r, hand_l, col=TINT):
    for sh, hd in ((k["sh_r"], Vector(hand_r)), (k["sh_l"], Vector(hand_l))):
        el = sh.lerp(hd, 0.5) + Vector((0, 0.05, -0.08))
        limb(sh, el, 0.06, col)
        limb(el, hd, 0.05, col)
        ball(0.05, hd, SKIN)


def horse(col=HORSE, mane=HORSE_D, cloth=TINT):
    """Horse standing on Z=0, facing -Y, saddle top at about Z=1.45."""
    box((0.42, 1.25, 0.5), (0, 0.05, 1.05), col, taper=(0.9, 0.95))
    stick((0, -0.5, 1.15), (0, -0.85, 1.6), 0.14, col, seg=6)                 # neck
    box((0.18, 0.5, 0.2), (0, -1.0, 1.62), col, rot=(-0.6, 0, 0), taper=(0.85, 0.7))  # head
    box((0.05, 0.36, 0.14), (0, -0.7, 1.72), mane, rot=(-0.9, 0, 0))        # mane
    for x in (-0.15, 0.15):
        for y, sw in ((-0.45, 0.12), (0.5, -0.1)):
            stick((x, y, 0.9), (x, y + sw, 0.42), 0.07, col)
            stick((x, y + sw, 0.42), (x, y, 0.05), 0.05, col)
            box((0.1, 0.12, 0.08), (x, y, 0.04), HORSE_D)
    stick((0, 0.65, 1.15), (0, 0.95, 0.6), 0.06, mane)                       # tail
    box((0.5, 0.5, 0.08), (0, 0.0, 1.32), cloth)                              # saddle cloth
    box((0.34, 0.42, 0.12), (0, 0.02, 1.39), LEATH)                           # saddle
    rank_horse()


def rider(lean=0.0, hip=1.45, armour=IRON, cloth=TINT, boots=BLACK):
    """Seated figure on the horse (hip at 1.45 on a full-size horse)."""
    kn, ft = hip - 0.4, hip - 0.75
    limb((-0.15, 0, hip), (-0.28, -0.12, kn), 0.075, cloth)
    limb((-0.28, -0.12, kn), (-0.28, 0.05, ft), 0.06, boots)
    limb((0.15, 0, hip), (0.28, -0.12, kn), 0.075, cloth)
    limb((0.28, -0.12, kn), (0.28, 0.05, ft), 0.06, boots)
    torso_top = hip + 0.55
    box((0.42, 0.26, 0.6), (0, lean * 0.2, hip + 0.27), cloth, taper=(1.15, 1.1))
    if armour:
        box((0.46, 0.3, 0.36), (0, lean * 0.2, hip + 0.36), armour, taper=(1.12, 1.1))
    ball(0.075, (0, lean * 0.3, torso_top + 0.04), SKIN)
    ball(0.14, (0, lean * 0.3 - 0.01, torso_top + 0.17), SKIN, (1, 1, 1.12))
    rank_figure(hip, torso_top, 1.0, y0=lean * 0.2, mounted=True, head=Vector((0, lean * 0.3, torso_top + 0.18)))
    return {"sh_r": Vector((-0.25, lean * 0.3, torso_top - 0.05)), "sh_l": Vector((0.25, lean * 0.3, torso_top - 0.05)),
            "head": Vector((0, lean * 0.3, torso_top + 0.18)), "hip": hip}


def bow(center, span=0.55, axis="z", drawn=True):
    """A recurved bow as a chain of sticks around `center` (vertical in the YZ plane)."""
    c = Vector(center)
    pts = []
    for i in range(7):
        t = (i / 6.0) * 2 - 1
        bend = 0.12 * (1 - t * t)
        pts.append(c + Vector((0, -bend, t * span / 2)))
    for a, b in zip(pts, pts[1:]):
        stick(a, b, 0.018, WOOD)
    if drawn:   # string pulled back to the chest
        back = c + Vector((0, 0.32, 0))
        stick(pts[0], back, 0.005, WHITE)
        stick(pts[-1], back, 0.005, WHITE)
        stick(back + Vector((0, 0.05, 0)), c + Vector((0, -0.25, 0)), 0.008, WOOD)   # arrow nocked
    else:
        stick(pts[0], pts[-1], 0.005, WHITE)
    return back if drawn else c


def quiver(at):
    cyl(0.07, 0.5, at, LEATH, rot=(0.3, 0, 0), seg=6)
    for dx in (-0.03, 0.0, 0.03):
        stick(Vector(at) + Vector((dx, 0.08, 0.2)), Vector(at) + Vector((dx, 0.12, 0.36)), 0.01, WHITE)


# ---------------------------------------------------------------- 병종 단계 (troop levels 2·3)

LEVEL = 1                            # set by build(); 1 = the plain model, no extras
PLUME = (0.72, 0.10, 0.08)           # red horsehair tassel (per type: PLUMES)
STEEL_L = (0.50, 0.55, 0.64)         # polished blue-steel lamellar (2단계)
LACQ_K = (0.10, 0.09, 0.10)          # black-lacquered lamellar (3단계, gilt lacing)
FEATHER = (0.80, 0.60, 0.22)         # pheasant tail feathers
DARK = {"tiger_cav", "xianzhen"}    # black-armoured elites keep a dark 2단계 cuirass / barding
ARM2 = STEEL_L                      # 2단계 cuirass + horse armour colour (build() sets it per type)
PLUMES = {"baier": (0.92, 0.92, 0.89), "baima": (0.92, 0.92, 0.89), "peasant": (0.86, 0.68, 0.18),
          "qingzhou": (0.86, 0.68, 0.18)}


def rank_head(h, lean_y=0.0):
    """Head-top marks: a red tassel at 2단계; a gold crest and two long pheasant tails at 3단계."""
    if LEVEL < 2:
        return
    h = Vector(h)
    if LEVEL == 2:
        stick(h + Vector((0, 0.02, 0.16)), h + Vector((0, 0.06, 0.4)), 0.025, IRON_D)
        cyl(0.04, 0.36, h + Vector((0, 0.08, 0.52)), PLUME, seg=5, r2=0.15)           # big tassel flaring up
        cyl(0.17, 0.05, h + Vector((0, 0.0, 0.14)), STEEL_L, seg=7)                  # polished helmet rim
        return
    for sx in (-1, 1):                                                              # gold crest wings
        box((0.04, 0.07, 0.26), h + Vector((0.11 * sx, 0.0, 0.3)), GOLD, rot=(0, 0.45 * sx, 0))
        p = [h + Vector((0.04 * sx, 0.02, 0.22)), h + Vector((0.12 * sx, 0.2, 0.62)),
             h + Vector((0.2 * sx, 0.42, 0.92)), h + Vector((0.26 * sx, 0.66, 1.05))]
        for a, b in zip(p, p[1:]):                                                  # 꿩깃 (pheasant tails)
            stick(a, b, 0.028, FEATHER, seg=4)
    cyl(0.16, 0.12, h + Vector((0, 0.0, 0.2)), GOLD, seg=7, r2=0.07)             # gilt helmet bowl
    ball(0.07, h + Vector((0, 0.0, 0.28)), GOLD)
    cyl(0.035, 0.22, h + Vector((0, 0.04, 0.42)), PLUME, seg=5, r2=0.09)


def rank_figure(hip, top, bulk=1.0, y0=0.0, robe=False, kneel=False, mounted=False, head=None):
    """Armour, cape and back flag of a standing / kneeling / mounted figure at LEVEL 2·3 (called by
    body() and rider() before any lean, so the extras lean and move with the figure)."""
    if LEVEL < 2:
        return
    b = bulk
    gold = LEVEL >= 3
    band = GOLD if gold else IRON_D
    if robe:                         # 책사: white crane-feather mantle on the back, gilt collar
        box((0.5 * b, 0.06, top - 0.3), (0, y0 + 0.16 * b, (top + 0.3) / 2 + 0.05), WHITE, taper=(0.75, 1.0))
        box((0.3 * b, 0.3 * b, 0.06), (0, y0, top - 0.02), GOLD if gold else STEEL_L)
    else:                            # lamellar cuirass: plates with horizontal lacing bands
        box((0.47 * b, 0.31 * b, 0.3), (0, y0, hip + 0.37), LACQ_K if gold else ARM2, taper=(1.1, 1.08))
        for z in (hip + 0.27, hip + 0.38, hip + 0.49):
            box((0.49 * b, 0.33 * b, 0.025), (0, y0, z), STEEL_L if (ARM2 != STEEL_L and not gold) else band)
        if gold:
            box((0.52 * b, 0.34 * b, 0.07), (0, y0, hip + 0.08), GOLD)                # gilt belt
        ps = 1.35 if gold else 1.0
        for sx in (-1, 1):                                                          # pauldrons
            box((0.17 * ps, 0.27 * ps, 0.09 * ps), (sx * (0.27 * b + 0.02 * ps), y0, top - 0.02), GOLD if gold else ARM2,
                rot=(0, 0.35 * sx, 0))
            box((0.18 * ps, 0.28 * ps, 0.03), (sx * (0.29 * b + 0.04 * ps), y0, top - 0.09 * ps), LACQ_K if gold else band,
                rot=(0, 0.35 * sx, 0))
    rank_head(head if head is not None else Vector((0, y0, top + 0.18)))
    if not gold:
        return
    # cape in the army colour (cloth): shoulders down the back
    low = 0.32 if kneel else (hip - 0.05 if mounted else max(0.3, hip - 0.45))
    if mounted:
        box((0.46 * b, 0.05, top - low), (0, y0 + 0.2, (top + low) / 2), TINT, rot=(-0.35, 0, 0), taper=(0.75, 1.0))
    else:
        box((0.46 * b, 0.05, top - low), (0, y0 + 0.17 * b, (top + low) / 2), TINT, taper=(0.7, 1.0))
    # 배기: back flag on a lacquered pole, rising well over the head
    yb = y0 + 0.2 * b + (0.06 if mounted else 0.0)
    stick((0.06, yb, hip + 0.05), (0.06, yb + 0.02, top + 1.25), 0.026, LACQ)
    box((0.42, 0.04, 0.6), (0.06 + 0.22, yb + 0.02, top + 0.9), TINT)
    box((0.46, 0.05, 0.06), (0.06 + 0.22, yb + 0.02, top + 1.22), GOLD)
    box((0.05, 0.05, 0.6), (0.06 + 0.45, yb + 0.02, top + 0.9), GOLD)          # gilt edge
    ball(0.06, (0.06, yb + 0.02, top + 1.3), GOLD)


def rank_horse():
    """Horse armour: peytral and chamfron at 2단계; full gilt-trimmed barding and crinet at 3단계."""
    if LEVEL < 2:
        return
    box((0.5, 0.22, 0.44), (0, -0.6, 1.08), ARM2, taper=(1.0, 0.85))              # peytral
    box((0.52, 0.24, 0.04), (0, -0.6, 0.88), IRON_D if LEVEL == 2 else GOLD)
    box((0.21, 0.38, 0.13), (0, -1.02, 1.72), ARM2, rot=(-0.6, 0, 0))              # chamfron
    cyl(0.03, 0.2, (0, -0.95, 1.98), PLUME, seg=4, r2=0.07)                       # tassel between the ears
    if LEVEL < 3:
        return
    box((0.6, 1.36, 0.46), (0, 0.05, 0.92), ARM2 if ARM2 != STEEL_L else STEEL_L, taper=(0.93, 1.0))   # barding skirt
    for z in (0.7, 0.86, 1.02):
        box((0.62, 1.38, 0.03), (0, 0.05, z), IRON_D)
    box((0.62, 1.38, 0.06), (0, 0.05, 1.16), GOLD)
    box((0.62, 1.38, 0.05), (0, 0.05, 0.68), GOLD)
    stick((0, -0.5, 1.18), (0, -0.82, 1.6), 0.165, ARM2, seg=6)                   # crinet
    box((0.56, 0.46, 0.3), (0, 0.62, 1.2), ARM2, taper=(0.9, 0.9))                # crupper over the rump


# ---------------------------------------------------------------- troop types

def t_spear():          # 보병: helmet, tunic + light armour, spear levelled forward
    k = body(armour=IRON)
    helmet(k)
    arms(k, (-0.18, -0.3, 1.15), (0.08, -0.15, 1.2))
    stick((-0.05, 0.6, 1.0), (-0.1, -1.4, 1.45), 0.022, WOOD)
    cyl(0.04, 0.2, (-0.1, -1.5, 1.47), STEEL, rot=(-math.pi / 2 - 0.02, 0, 0), seg=4, r2=0.0)


def t_heavy():          # 중보병: bulky lamellar, tall shield, broad blade
    k = body(armour=IRON_D, bulk=1.2)
    helmet(k, plume=True)
    arms(k, (-0.3, -0.15, 1.0), (0.22, -0.32, 1.05), col=IRON_D)
    box((0.62, 0.07, 1.05), (0.2, -0.42, 0.85), TINT, taper=(1.0, 1.0))          # shield
    box((0.48, 0.09, 0.85), (0.2, -0.43, 0.85), IRON)
    ball(0.08, (0.2, -0.48, 0.9), STEEL)                                          # boss
    if LEVEL >= 2:                                                                # studs / gilt frame
        for z in (0.42, 1.28):
            box((0.64, 0.1, 0.06), (0.2, -0.44, z), GOLD if LEVEL >= 3 else STEEL_L)
        ball(0.12 if LEVEL >= 3 else 0.1, (0.2, -0.5, 0.9), GOLD if LEVEL >= 3 else STEEL_L)
    stick((-0.3, -0.15, 1.0), (-0.34, -0.25, 1.85), 0.03, WOOD)
    box((0.04, 0.16, 0.42), (-0.35, -0.28, 2.05), STEEL)                          # 대도 blade


def t_halberd():        # 도부수: halberd (극) upright, crescent blade
    k = body(armour=IRON)
    helmet(k)
    arms(k, (-0.25, -0.2, 1.05), (-0.2, -0.2, 1.4))
    stick((-0.25, -0.2, 0.05), (-0.25, -0.25, 2.45), 0.022, WOOD)
    cyl(0.04, 0.22, (-0.25, -0.26, 2.55), STEEL, seg=4, r2=0.0)
    box((0.03, 0.22, 0.1), (-0.25, -0.38, 2.3), STEEL, rot=(0.3, 0, 0))


def t_bow():            # 궁병: straw hat, quiver, bow at full draw
    k = body()
    helmet(k, "hat")
    quiver((0.12, 0.2, 1.4))
    c = Vector((-0.05, -0.55, 1.5))
    back = bow(c)
    arms(k, back, c)


def t_bow_kneel():      # 궁병 앞줄 (무릎쏴)
    k = body(kneel=True)
    helmet(k, "hat")
    quiver((0.12, 0.2, 1.0))
    c = Vector((-0.05, -0.55, 1.05))
    back = bow(c)
    arms(k, back, c)


def t_cavalry():        # 기병: horse, armoured rider, lance couched
    horse()
    k = rider(lean=-0.3)
    helmet(k, plume=True)
    arms(k, (-0.25, -0.25, 1.85), (0.15, -0.4, 1.75))
    stick((-0.28, 0.9, 1.75), (-0.3, -1.9, 2.05), 0.025, WOOD)
    cyl(0.045, 0.24, (-0.3, -2.02, 2.07), STEEL, rot=(-math.pi / 2, 0, 0), seg=4, r2=0.0)
    box((0.02, 0.2, 0.12), (-0.3, 0.55, 2.15), TINT)                              # pennant


def t_horse_bow():      # 기마궁병: rider twisting to shoot to the left of the ride
    horse((0.55, 0.45, 0.33))
    k = rider()
    helmet(k, "cap")
    quiver((0.25, 0.3, 1.8))
    c = Vector((0.6, -0.15, 2.0))
    pts = []
    for i in range(7):
        t = (i / 6.0) * 2 - 1
        pts.append(c + Vector((0.1 * (1 - t * t), 0, t * 0.28)))
    for a, b in zip(pts, pts[1:]):
        stick(a, b, 0.016, WOOD)
    back = c + Vector((-0.4, 0, 0))
    stick(pts[0], back, 0.005, WHITE)
    stick(pts[-1], back, 0.005, WHITE)
    stick(back, c + Vector((0.25, 0, 0)), 0.008, WOOD)
    arms(k, back, c)


def t_strategist():     # 책사: long robe, scholar cap, feather fan, scroll
    k = body(cloth=TINT, robe=True, hip=0.85)
    box((0.5, 0.32, 0.12), (0, 0, 0.9), PAPER)                                    # sash
    helmet(k, "scholar")
    arms(k, (-0.22, -0.3, 1.25), (0.25, -0.2, 1.0), col=TINT)
    for s in (-1, 1):                                                             # wide sleeves
        box((0.2, 0.2, 0.26), (0.28 * s, -0.08, 1.15), TINT)
    stick((-0.22, -0.3, 1.25), (-0.24, -0.36, 1.45), 0.015, WOOD)
    box((0.22, 0.02, 0.3), (-0.25, -0.38, 1.6), WHITE, taper=(1.4, 1.0))           # 우선 (fan)
    cyl(0.04, 0.3, (0.25, -0.22, 1.0), PAPER, rot=(0, math.pi / 2, 0), seg=6)     # scroll


def t_peasant():        # 황건 농민군: headscarf, ragged tunic, pitchfork
    k = body(cloth=(0.45, 0.38, 0.28))
    helmet(k, "scarf")
    box((0.46, 0.28, 0.2), (0, 0, 0.88), TINT, taper=(0.9, 0.9))                 # sash in army colour
    arms(k, (-0.22, -0.25, 1.1), (0.1, -0.2, 1.3), col=(0.45, 0.38, 0.28))
    stick((-0.15, 0.5, 0.8), (-0.25, -1.0, 1.6), 0.02, WOOD)
    for dx in (-0.06, 0.0, 0.06):
        stick((-0.25 + dx, -1.0, 1.6), (-0.26 + dx, -1.25, 1.72), 0.01, IRON)


# ---------------------------------------------------------------- extra troop types (16 + 3)

FUR = (0.55, 0.44, 0.30)
FUR_D = (0.36, 0.27, 0.18)
RATTAN = (0.60, 0.38, 0.10)
RATTAN_D = (0.40, 0.24, 0.07)
BAMBOO = (0.66, 0.58, 0.34)
ROPE = (0.70, 0.60, 0.40)
IVORY = (0.93, 0.90, 0.80)
GREY = (0.50, 0.50, 0.53)
GREY_D = (0.34, 0.34, 0.37)
WHITE_H = (0.92, 0.92, 0.89)        # white horse (kept clear of the magenta tint key)
ORANGE = (0.88, 0.52, 0.12)
GOLD = (0.85, 0.58, 0.08)
IMP_Y = (0.98, 0.76, 0.06)          # imperial yellow
LACQ = (0.45, 0.10, 0.07)           # red lacquer
STRAW = (0.62, 0.50, 0.22)
SACK = (0.70, 0.62, 0.46)
OX = (0.30, 0.22, 0.16)


def crossbow(butt, tip, span=0.62, stock=WOOD, chunky=False):
    """A 쇠뇌: stock from butt to tip, horizontal prod across the tip, string spanned to the nut."""
    b, t = Vector(butt), Vector(tip)
    d = (t - b).normalized()
    side = d.cross(Vector((0, 0, 1))).normalized()
    stick(b, t, 0.05 if chunky else 0.035, stock, seg=4)
    c = t - d * 0.06
    pts = []
    for i in range(5):
        u = (i / 4.0) * 2 - 1
        pts.append(c + side * u * span / 2 - d * 0.12 * u * u)
    for a, e in zip(pts, pts[1:]):
        stick(a, e, 0.022 if chunky else 0.02, WOOD)
    nut = c - d * 0.24
    stick(pts[0], nut, 0.006, WHITE)
    stick(pts[-1], nut, 0.006, WHITE)
    stick(nut, c + d * 0.1, 0.01, STEEL)                                          # bolt
    box((0.03, 0.05, 0.1), b + d * 0.2 + Vector((0, 0, -0.07)), IRON)             # trigger / 망산
    return {"nut": nut, "c": c, "d": d}


def bolt_case(at):
    """Square bolt quiver at the hip, bolt heads showing."""
    box((0.12, 0.09, 0.34), at, LEATH)
    for dx in (-0.03, 0.03):
        stick(Vector(at) + Vector((dx, 0, 0.15)), Vector(at) + Vector((dx, 0, 0.27)), 0.012, WHITE)


def ze(k, col=BLACK):          # 책(幘): black head-wrap with a raised back
    h = k["head"]
    ball(0.15, h + Vector((0, 0.01, 0.05)), col, (1, 1, 0.7))
    box((0.16, 0.1, 0.12), h + Vector((0, 0.08, 0.13)), col, taper=(0.8, 0.8))


def sword(hand, tip, col=STEEL, ring_pommel=True):
    """환수도: straight single-edged blade with a ring pommel behind the hand."""
    h, t = Vector(hand), Vector(tip)
    d = (t - h).normalized()
    stick(h + d * 0.06, t, 0.028, col, seg=3)
    box((0.1, 0.04, 0.03), h + d * 0.05, IRON_D)
    if ring_pommel:
        ring(h - d * 0.1, 0.04, 0.012, IRON_D, rot=(math.pi / 2, 0, 0))


def round_shield(c, normal, r, face, rim, boss=IRON):
    if LEVEL >= 2:                     # 병종 단계: polished boss, gilt rim at 3단계
        boss = GOLD if LEVEL >= 3 else STEEL
        if LEVEL >= 3:
            rim = GOLD
    n = Vector(normal).normalized()
    disk(c, n, r, 0.05, rim)
    disk(Vector(c) + n * 0.02, n, r * 0.78, 0.04, face)
    ball(r * 0.22, Vector(c) + n * 0.05, boss)


def t_crossbow():       # 노병: 쇠뇌 levelled at the shoulder, leather jerkin, bolt case at the hip
    k = body(armour=LEATH)
    ze(k)
    bolt_case((0.26, 0.06, 0.95))
    crossbow((-0.12, 0.05, 1.48), (-0.1, -0.78, 1.5))
    arms(k, (-0.13, -0.14, 1.43), (-0.1, -0.5, 1.44))


def t_crossbow_kneel():  # 노병 앞줄 (무릎쏴)
    k = body(armour=LEATH, kneel=True)
    ze(k)
    bolt_case((0.26, 0.1, 0.55))
    crossbow((-0.12, 0.05, 1.05), (-0.1, -0.78, 1.07))
    arms(k, (-0.13, -0.14, 1.0), (-0.1, -0.5, 1.01))


def t_liannu():         # 연노병: chunky repeating crossbow at the waist, box magazine on top, cocking lever
    k = body(armour=LEATH, lean=0.08)
    helmet(k, "iron", col=(0.36, 0.42, 0.30))
    bolt_case((0.26, 0.08, 0.95))
    b, t = Vector((-0.08, 0.12, 1.22)), Vector((-0.06, -0.7, 1.25))
    crossbow(b, t, span=0.5, chunky=True)
    box((0.12, 0.42, 0.26), (-0.07, -0.33, 1.42), WOOD)                           # magazine
    box((0.14, 0.44, 0.04), (-0.07, -0.33, 1.56), IRON_D)                         # magazine lid
    for y in (-0.2, -0.32, -0.44):                                                # bolt tips in the box
        stick((-0.07, y, 1.56), (-0.07, y, 1.63), 0.012, STEEL)
    stick((-0.07, -0.58, 1.3), (-0.12, -0.05, 1.72), 0.025, WOOD)                 # lever arm
    stick((-0.12, -0.05, 1.72), (-0.16, 0.08, 1.62), 0.025, WOOD)
    arms(k, (-0.16, 0.08, 1.62), (-0.08, -0.45, 1.2))


def t_liannu_kneel():
    k = body(armour=LEATH, kneel=True)
    helmet(k, "iron", col=(0.36, 0.42, 0.30))
    b, t = Vector((-0.08, 0.1, 0.82)), Vector((-0.06, -0.72, 0.85))
    crossbow(b, t, span=0.5, chunky=True)
    box((0.12, 0.42, 0.26), (-0.07, -0.33, 1.02), WOOD)
    box((0.14, 0.44, 0.04), (-0.07, -0.33, 1.16), IRON_D)
    stick((-0.07, -0.58, 0.9), (-0.12, -0.05, 1.32), 0.025, WOOD)
    stick((-0.12, -0.05, 1.32), (-0.16, 0.08, 1.22), 0.025, WOOD)
    arms(k, (-0.16, 0.08, 1.22), (-0.08, -0.45, 0.82))


def t_xiandeng():       # 선등사: crossbowman crouched behind a tall standing pavise, bow resting on its top
    k = body(armour=LEATH, kneel=True)
    ze(k)
    n0 = len(_parts)
    box((0.92, 0.08, 1.3), (0, -0.62, 0.65), (0.30, 0.19, 0.11))                 # pavise
    box((0.32, 0.12, 1.1), (0, -0.62, 0.66), TINT)                                # painted stripe (both faces)
    box((0.96, 0.1, 0.07), (0, -0.62, 1.28), IRON_D)                              # iron top rim
    box((0.96, 0.1, 0.07), (0, -0.62, 0.3), IRON_D)
    xform_since(n0, about((0, -0.62, 0), Matrix.Rotation(-0.08, 3, "X")))         # leans back a little
    stick((0.34, -0.55, 0.9), (0.38, -0.05, 0.0), 0.022, WOOD)                    # prop
    crossbow((-0.1, 0.02, 1.28), (-0.08, -0.85, 1.36))
    arms(k, (-0.11, -0.12, 1.24), (-0.09, -0.48, 1.28))


def t_tiger_cav():      # 호표기: black-armoured elite on an armoured horse, tiger-striped pennant
    horse(HORSE_D, mane=BLACK)
    box((0.48, 0.28, 0.55), (0, -0.55, 1.05), IRON_D, taper=(1.0, 0.8))           # chest plate
    box((0.2, 0.36, 0.12), (0, -1.02, 1.72), IRON, rot=(-0.6, 0, 0))              # chamfron
    k = rider(lean=-0.3, armour=BLACK)
    box((0.56, 0.3, 0.14), (0, -0.09, 1.98), IRON_D)                              # pauldrons
    helmet(k, col=IRON_D, plume=True, plume_col=BLACK)
    arms(k, (-0.25, -0.25, 1.85), (0.15, -0.4, 1.75), col=IRON_D)
    stick((-0.28, 0.9, 1.75), (-0.3, -1.9, 2.05), 0.025, BLACK)
    cyl(0.045, 0.24, (-0.3, -2.02, 2.07), STEEL, rot=(-math.pi / 2, 0, 0), seg=4, r2=0.0)
    for i in range(5):                                                            # tiger stripes
        box((0.02, 0.09, 0.26 - i * 0.03), (-0.3, -1.25 + i * 0.09, 1.88 + i * 0.012),
            ORANGE if i % 2 == 0 else BLACK)
    box((0.02, 0.36, 0.05), (-0.3, -1.07, 2.02), TINT)                            # pennant head in army colour


def t_qingzhou():       # 청주병: ex-황건 regulars: armour and spear, but the yellow scarf kept on the helmet
    k = body(armour=IRON)
    helmet(k)
    h = k["head"]
    cyl(0.2, 0.07, h + Vector((0, 0, 0.04)), YELLOW, seg=7)                       # yellow band
    box((0.05, 0.22, 0.05), h + Vector((-0.05, 0.22, 0.0)), YELLOW, rot=(0.7, 0, 0))   # tails
    box((0.05, 0.2, 0.05), h + Vector((0.06, 0.2, -0.04)), YELLOW, rot=(0.9, 0, 0))
    box((0.5, 0.31, 0.1), (0, 0, 0.96), TINT)                                     # sash
    arms(k, (-0.26, -0.18, 1.05), (-0.24, -0.15, 1.45))
    stick((-0.26, -0.15, 0.05), (-0.25, -0.2, 2.35), 0.022, WOOD)                 # spear upright
    cyl(0.045, 0.24, (-0.25, -0.2, 2.46), STEEL, seg=4, r2=0.0)
    box((0.03, 0.05, 0.1), (-0.25, -0.2, 2.25), YELLOW)                           # tassel


def t_xianzhen():       # 함진영: knee-length lamellar, masked helmet, tall shield, 환수도 raised over it
    k = body(armour=IRON_D, bulk=1.25, legs=BLACK)
    box((0.62, 0.42, 0.5), (0, 0, 0.6), IRON_D, taper=(0.85, 0.85))              # skirt to the knees
    box((0.66, 0.44, 0.06), (0, 0, 0.4), IRON)
    helmet(k, col=IRON_D)
    h = k["head"]
    box((0.22, 0.06, 0.22), h + Vector((0, -0.14, -0.02)), IRON)                  # face mask
    box((0.16, 0.07, 0.025), h + Vector((0, -0.15, 0.03)), BLACK)                 # eye slit
    cyl(0.025, 0.2, h + Vector((0, 0, 0.25)), IRON_D, seg=4, r2=0.0)              # spike
    arms(k, (-0.3, -0.25, 1.65), (0.22, -0.4, 1.0), col=IRON_D)
    box((0.7, 0.09, 1.3), (0.1, -0.5, 0.82), WOOD)                                # shield
    box((0.72, 0.1, 0.2), (0.1, -0.53, 1.12), TINT)                               # painted band
    box((0.72, 0.1, 0.08), (0.1, -0.53, 0.5), IRON_D)
    sword((-0.3, -0.25, 1.65), (-0.32, -0.95, 2.05))


def t_daji():           # 대극사: long 극 held diagonally, big round shield slung on the back
    k = body(armour=IRON)
    helmet(k, plume=True)
    round_shield((0.0, 0.24, 1.3), (0, 1, 0), 0.38, TINT, WOOD)
    arms(k, (-0.22, -0.18, 1.0), (0.12, -0.38, 1.5))
    a, b = Vector((-0.42, 0.55, 0.4)), Vector((0.32, -0.95, 2.55))
    stick(a, b, 0.024, WOOD)
    d = (b - a).normalized()
    cyl(0.045, 0.28, b + d * 0.12, STEEL, seg=4, r2=0.0).rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    side = d.cross(Vector((1, 0, 0))).normalized()
    stick(b - d * 0.15, b - d * 0.15 + side * 0.28, 0.03, STEEL, seg=3)          # 과 side blade
    box((0.06, 0.1, 0.14), b - d * 0.25, TINT)                                    # tassel


def t_baima():          # 백마의종: horse archer on a white horse, white plume
    horse(WHITE_H, mane=(0.72, 0.72, 0.70))
    k = rider(armour=LEATH)
    helmet(k, plume=True, plume_col=WHITE)
    h = k["head"]
    cyl(0.07, 0.3, h + Vector((0, 0.08, 0.4)), WHITE, seg=5, r2=0.02)            # tall white plume
    quiver((0.25, 0.3, 1.8))
    c = Vector((0.58, -0.35, 2.0))
    pts = []
    for i in range(7):
        t = (i / 6.0) * 2 - 1
        pts.append(c + Vector((0.08 * (1 - t * t), -0.05 * (1 - t * t), t * 0.3)))
    for a, b in zip(pts, pts[1:]):
        stick(a, b, 0.016, WOOD)
    back = c + Vector((-0.38, 0.2, 0))
    stick(pts[0], back, 0.005, WHITE)
    stick(pts[-1], back, 0.005, WHITE)
    stick(back, c + Vector((0.22, -0.12, 0)), 0.008, WOOD)
    arms(k, back, c)


def t_xiliang_cav():    # 서량철기: fully barded horse, long lance, Qiang fur collar
    horse((0.42, 0.30, 0.20))
    box((0.56, 1.3, 0.48), (0, 0.05, 0.88), IRON, taper=(0.92, 1.0))              # barding skirt
    box((0.58, 1.32, 0.08), (0, 0.05, 0.66), LACQ)
    box((0.58, 1.32, 0.08), (0, 0.05, 0.96), LACQ)
    stick((0, -0.5, 1.15), (0, -0.82, 1.58), 0.17, IRON, seg=6)                   # crinet
    box((0.2, 0.42, 0.14), (0, -1.02, 1.7), IRON, rot=(-0.6, 0, 0))               # chamfron
    k = rider(lean=-0.2)
    ball(0.2, k["head"] + Vector((0, 0.02, -0.18)), FUR, (1.35, 1.2, 0.45))       # fur collar
    helmet(k)
    arms(k, (-0.25, -0.2, 1.85), (0.12, -0.45, 1.78))
    stick((-0.28, 1.1, 1.7), (-0.3, -2.3, 2.1), 0.025, WOOD)                      # long lance
    cyl(0.05, 0.3, (-0.3, -2.45, 2.12), STEEL, rot=(-math.pi / 2, 0, 0), seg=4, r2=0.0)
    box((0.04, 0.08, 0.1), (-0.3, -2.25, 2.05), (0.5, 0.1, 0.08))                 # red horsehair


def t_wuhuan_cav():     # 오환돌기: unarmoured steppe rider, fur hat, short bow, small shaggy horse
    n0 = len(_parts)
    horse((0.30, 0.25, 0.19), mane=FUR)
    box((0.1, 0.55, 0.26), (0, -0.68, 1.68), FUR, rot=(-0.9, 0, 0))              # shaggy mane
    stick((0, 0.65, 1.1), (0, 1.0, 0.4), 0.12, FUR, seg=5)                        # bushy tail
    ball(0.1, (0, -1.12, 1.78), FUR, (1.2, 1.2, 0.8))                             # forelock
    xform_since(n0, Matrix.Diagonal((0.82, 0.82, 0.82, 1.0)))
    k = rider(hip=1.2, armour=None, cloth=TINT, boots=FUR_D)
    ball(0.2, k["head"] + Vector((0, 0.0, -0.17)), FUR, (1.2, 1.1, 0.4))          # fur trim
    h = k["head"]
    cyl(0.24, 0.12, h + Vector((0, 0, 0.06)), FUR, seg=7)                         # fur hat brim
    cyl(0.15, 0.34, h + Vector((0, 0, 0.26)), FUR_D, seg=6, r2=0.04)              # tall pointed crown
    box((0.04, 0.26, 0.05), h + Vector((0, 0.24, -0.02)), FUR, rot=(0.9, 0, 0))   # fur tails
    quiver((0.25, 0.25, 1.5))
    c = Vector((-0.2, -0.6, 1.8))
    pts = []
    for i in range(5):
        t = (i / 4.0) * 2 - 1
        pts.append(c + Vector((0, -0.1 * (1 - t * t) + 0.05 * t * t, t * 0.22)))
    for a, b in zip(pts, pts[1:]):
        stick(a, b, 0.018, WOOD)
    stick(pts[0], pts[-1], 0.005, WHITE)
    arms(k, (-0.1, -0.15, 1.6), c, col=TINT)


def t_baier():          # 백이병: elite guard, spear + shield, big white yak-tail plume
    k = body(armour=IRON, legs=BLACK)
    helmet(k, col=STEEL)
    h = k["head"]
    stick(h + Vector((0, 0, 0.14)), h + Vector((0, 0.12, 0.34)), 0.03, IRON_D)
    ball(0.14, h + Vector((0, 0.24, 0.32)), WHITE, (0.9, 1.4, 1.0))              # yak tail plume
    ball(0.12, h + Vector((0, 0.36, 0.14)), WHITE, (0.8, 1.0, 1.5))
    box((0.5, 0.31, 0.1), (0, 0, 0.96), TINT)
    arms(k, (-0.26, -0.15, 1.1), (0.22, -0.3, 1.05))
    round_shield((0.24, -0.4, 1.0), (0, -1, 0), 0.3, TINT, IRON_D, boss=STEEL)
    stick((-0.26, 0.1, 0.25), (-0.27, -0.45, 2.3), 0.022, BLACK)                  # spear, slightly forward
    cyl(0.045, 0.24, (-0.27, -0.48, 2.42), STEEL, rot=(-0.27, 0, 0), seg=4, r2=0.0)
    box((0.05, 0.05, 0.12), (-0.27, -0.44, 2.22), WHITE)


def t_wudang():         # 무당비군: lean mountain light troops, bamboo hat, short crossbow, leg wraps
    k = body(lean=0.25, legs=(0.42, 0.36, 0.26))
    for x, y in ((-0.11, 0.06), (0.11, -0.06)):                                   # leg wraps
        for z in (0.18, 0.3, 0.42):
            cyl(0.085, 0.07, (x * 1.05, y, z), WHITE, seg=5)
    h = k["head"]
    cyl(0.34, 0.04, h + Vector((0, 0, 0.08)), BAMBOO, seg=8)                     # flat bamboo hat
    cyl(0.13, 0.12, h + Vector((0, 0, 0.15)), BAMBOO, seg=8, r2=0.02)
    box((0.48, 0.3, 0.08), (0, -0.1, 1.0), TINT)                                  # sash
    bolt_case((0.25, 0.1, 0.9))
    crossbow((-0.1, -0.2, 1.22), (-0.08, -0.75, 1.15), span=0.44)
    arms(k, (-0.11, -0.28, 1.2), (-0.09, -0.55, 1.15))


def t_danyang():        # 단양병: light infantry, headband, round shield, 환수도 raised, lunging
    k = body(lean=0.2, legs=(0.40, 0.33, 0.24))
    h = k["head"]
    cyl(0.155, 0.06, h + Vector((0, 0, 0.04)), TINT, seg=7)                       # headband
    box((0.04, 0.2, 0.04), h + Vector((0, 0.2, 0.02)), TINT, rot=(0.6, 0, 0))
    ball(0.06, h + Vector((0, 0.04, 0.16)), BLACK)                                # topknot
    box((0.46, 0.3, 0.3), k["sh_l"].lerp(k["sh_r"], 0.5) + Vector((0, 0.0, -0.18)), LEATH)  # leather vest
    arms(k, (-0.3, -0.2, 2.0), (0.24, -0.45, 1.25), col=SKIN)
    round_shield((0.24, -0.52, 1.22), (0.2, -1, 0), 0.28, WOOD, TINT)
    sword((-0.3, -0.2, 2.0), (-0.28, -0.75, 2.4))


def t_naval():          # 수군: hook spear (구겸), conical hat, light vest, rope coil over the shoulder
    k = body(legs=(0.40, 0.33, 0.24))
    h = k["head"]
    cyl(0.24, 0.26, h + Vector((0, 0, 0.12)), (0.30, 0.26, 0.18), seg=8, r2=0.0)  # tall conical hat
    box((0.46, 0.29, 0.34), (0, 0, 1.28), LEATH, taper=(1.1, 1.1))               # vest
    ring((0.02, 0.0, 1.2), 0.24, 0.035, ROPE, rot=(0, 0.75, 0))                    # rope coil
    arms(k, (-0.24, -0.2, 1.05), (-0.22, -0.25, 1.5))
    a, b = Vector((-0.24, 0.0, 0.1)), Vector((-0.26, -0.5, 2.4))
    stick(a, b, 0.022, BAMBOO)
    d = (b - a).normalized()
    stick(b, b + d * 0.2, 0.03, STEEL, seg=3)
    hk = b - d * 0.1
    stick(hk, hk + Vector((0, -0.22, 0.02)), 0.025, STEEL, seg=3)                 # 구 hook
    stick(hk + Vector((0, -0.22, 0.02)), hk + Vector((0, -0.24, -0.15)), 0.022, STEEL, seg=3)


def t_rattan():         # 등갑병: bulky layered rattan armour, rattan shield, curved blade, bare legs
    k = body(cloth=SKIN, legs=SKIN, bulk=1.1)
    hip = k["hip"]
    for i, (z, r) in enumerate(((hip - 0.22, 0.3), (hip - 0.06, 0.28), (hip + 0.12, 0.29),
                                (hip + 0.28, 0.31), (hip + 0.44, 0.3))):
        cyl(r, 0.17, (0, 0, z), RATTAN if i % 2 == 0 else RATTAN_D, seg=8, r2=r * 0.86)
    for s in (-1, 1):
        ball(0.13, (0.27 * s, 0, hip + 0.52), RATTAN_D, (1.1, 1, 0.7))            # shoulder pads
    cyl(0.31, 0.08, (0, 0, hip + 0.03), TINT, seg=8)                              # sash
    h = k["head"]
    ball(0.17, h + Vector((0, 0, 0.05)), RATTAN, (1, 1, 0.75))                    # rattan helmet
    cyl(0.23, 0.04, h + Vector((0, 0, 0.02)), RATTAN_D, seg=8)
    arms(k, (-0.3, -0.3, 1.25), (0.26, -0.4, 1.15), col=SKIN)
    disk((0.27, -0.5, 1.15), (0, -1, 0), 0.32, 0.06, RATTAN_D)
    disk((0.27, -0.53, 1.15), (0, -1, 0), 0.2, 0.05, RATTAN)
    ball(0.06, (0.27, -0.57, 1.15), RATTAN_D)
    p = [Vector((-0.3, -0.3, 1.25)), Vector((-0.32, -0.5, 1.5)), Vector((-0.32, -0.62, 1.72)), Vector((-0.31, -0.6, 1.9))]
    for a, b in zip(p, p[1:]):
        stick(a, b, 0.035, STEEL, seg=3)


def t_elephant():       # 상병: war elephant (~1.6x a horse) with a howdah and a spearman
    for x in (-0.42, 0.42):                                                       # legs
        for y in (-0.75, 0.85):
            cyl(0.23, 1.55, (x, y, 0.78), GREY, seg=6, r2=0.2)
            cyl(0.26, 0.12, (x, y, 0.06), GREY_D, seg=6)
    ball(1.0, (0, 0.1, 2.05), GREY, (0.75, 1.35, 0.78))                          # body
    ball(0.58, (0, -1.35, 2.5), GREY, (0.85, 0.8, 0.95))                         # head
    for s in (-1, 1):
        box((0.07, 0.55, 0.8), (0.5 * s, -1.15, 2.45), GREY_D, rot=(0, 0, -0.5 * s))   # ears
    t = [Vector((0, -1.85, 2.35)), Vector((0, -2.0, 1.85)), Vector((0, -2.05, 1.3)), Vector((0, -2.2, 0.95)), Vector((0, -2.35, 1.0))]
    for i, (a, b) in enumerate(zip(t, t[1:])):
        stick(a, b, 0.17 - i * 0.03, GREY, seg=6)                                 # trunk
    for s in (-1, 1):
        stick((0.22 * s, -1.7, 2.15), (0.28 * s, -2.15, 1.82), 0.055, IVORY, seg=5)   # tusks
        stick((0.28 * s, -2.15, 1.82), (0.26 * s, -2.42, 1.98), 0.04, IVORY, seg=5)
    stick((0, 1.4, 2.3), (0, 1.62, 1.4), 0.05, GREY_D)                            # tail
    box((1.62, 1.3, 0.72), (0, 0.15, 2.5), TINT)                                  # drape in army colour
    box((1.66, 1.34, 0.1), (0, 0.15, 2.18), GOLD)
    box((0.95, 0.95, 0.42), (0, 0.15, 3.05), WOOD)                                # howdah
    for x in (-0.44, 0.44):
        for y in (-0.29, 0.59):
            stick((x, y, 3.2), (x, y, 3.55), 0.03, WOOD)
    # rider in the howdah
    box((0.42, 0.26, 0.55), (0, 0.15, 3.45), TINT, taper=(1.15, 1.1))
    box((0.46, 0.3, 0.3), (0, 0.15, 3.52), IRON, taper=(1.12, 1.1))
    ball(0.14, (0, 0.14, 3.88), SKIN, (1, 1, 1.12))
    k = {"head": Vector((0, 0.15, 3.88)), "sh_r": Vector((-0.25, 0.15, 3.65)), "sh_l": Vector((0.25, 0.15, 3.65))}
    helmet(k, "hat")
    arms(k, (-0.3, -0.05, 3.55), (-0.28, -0.05, 3.85))
    stick((-0.3, -0.05, 3.05), (-0.3, -0.1, 4.6), 0.025, WOOD)
    cyl(0.045, 0.24, (-0.3, -0.1, 4.72), STEEL, seg=4, r2=0.0)
    box((0.02, 0.3, 0.2), (-0.3, 0.07, 4.45), TINT)                               # pennant
    # mahout on the neck
    box((0.3, 0.2, 0.4), (0, -0.95, 3.05), TINT)
    ball(0.11, (0, -0.95, 3.38), SKIN)
    if LEVEL >= 2:                   # 갑상: head plate, flank plates, steel tusk caps
        box((0.7, 0.35, 0.6), (0, -1.62, 2.55), STEEL_L, rot=(-0.35, 0, 0))
        for s in (-1, 1):
            box((0.08, 1.0, 0.55), (0.78 * s, 0.1, 1.95), STEEL_L)
            box((0.09, 1.02, 0.05), (0.79 * s, 0.1, 1.7), GOLD if LEVEL >= 3 else IRON_D)
            stick((0.28 * s, -2.15, 1.82), (0.26 * s, -2.42, 1.98), 0.05, GOLD if LEVEL >= 3 else STEEL, seg=5)
        rank_head(k["head"])
    if LEVEL >= 3:                   # 전상 대진: roofed tower with four flags
        for x in (-0.44, 0.44):
            for y in (-0.29, 0.59):
                stick((x, y, 3.55), (x, y, 4.15), 0.03, LACQ)
                stick((x, y, 4.1), (x * 1.1, y + 0.05, 5.0), 0.02, LACQ)
                box((0.03, 0.3, 0.34), (x * 1.1, y + 0.22, 4.78), TINT)
        cyl(0.85, 0.35, (0, 0.15, 4.3), LACQ, seg=4, r2=0.1).rotation_euler[2] = math.pi / 4   # pyramid roof
        box((1.0, 1.0, 0.08), (0, 0.15, 4.12), GOLD)
        ball(0.09, (0, 0.15, 4.5), GOLD)


def wheel(c, r=0.5, col=WOOD):
    """Spoked cart wheel in the YZ plane (axle along X)."""
    c = Vector(c)
    ring(c, r, 0.045, col, rot=(0, math.pi / 2, 0))
    for i in range(4):
        a = i * math.pi / 4
        v = Vector((0, math.cos(a), math.sin(a))) * r
        stick(c - v, c + v, 0.02, col)
    disk(c, (1, 0, 0), 0.08, 0.14, IRON_D, seg=6)


def ox(col=OX):
    """Ox standing on Z=0 facing -Y (shoulder ~1.3)."""
    box((0.6, 1.3, 0.62), (0, 0.0, 0.98), col, taper=(0.95, 0.9))
    ball(0.3, (0, -0.48, 1.12), col, (1, 1, 0.95))                               # hump / shoulder
    box((0.3, 0.42, 0.34), (0, -0.85, 0.92), col, rot=(-0.4, 0, 0), taper=(0.9, 0.8))   # head
    for s in (-1, 1):
        stick((0.12 * s, -0.85, 1.08), (0.32 * s, -0.88, 1.22), 0.035, IVORY, seg=4)  # horns
    for x in (-0.2, 0.2):
        for y in (-0.42, 0.45):
            stick((x, y, 0.75), (x, y, 0.04), 0.075, col)
            box((0.12, 0.14, 0.08), (x, y, 0.04), BLACK)
    stick((0, 0.65, 1.15), (0, 0.72, 0.55), 0.035, BLACK)


def t_supply():         # 수송대: two-wheeled ox cart, grain sacks under a straw cover, a driver
    ox()
    for s in (-1, 1):
        stick((0.18 * s, -0.55, 1.3), (0.3 * s, 0.9, 0.95), 0.035, WOOD)         # shafts
    stick((-0.3, -0.62, 1.32), (0.3, -0.62, 1.32), 0.04, WOOD)                    # yoke
    box((1.05, 1.5, 0.12), (0, 1.55, 0.95), WOOD)                                 # cart bed
    for s in (-1, 1):
        box((0.06, 1.5, 0.28), (0.5 * s, 1.55, 1.12), WOOD)
        wheel((0.62 * s, 1.55, 0.58), 0.58)
    for i, (x, y) in enumerate(((-0.25, 1.1), (0.25, 1.15), (-0.25, 1.6), (0.25, 1.62), (0.0, 2.05), (0.0, 1.35))):
        ball(0.24, (x, y, 1.25 + (0.18 if i == 5 else 0.0)), SACK, (1, 1.15, 0.8))  # grain sacks
    cyl(0.62, 1.5, (0, 1.6, 1.35), STRAW, rot=(math.pi / 2, 0, 0), seg=6, r2=0.62)  # straw cover (half buried)
    box((1.15, 1.6, 0.1), (0, 1.6, 1.25), STRAW)
    box((0.06, 1.0, 0.06), (0, 1.6, 1.98), TINT)                                  # army colour strip
    if LEVEL >= 2:                   # 군량대: a higher load and a cart flag
        for x, y in ((-0.2, 1.3), (0.2, 1.85), (0.0, 1.55)):
            ball(0.22, (x, y, 2.0), SACK, (1, 1.15, 0.8))
        stick((0.5, 2.25, 1.0), (0.5, 2.3, 2.9), 0.025, WOOD)
        box((0.03, 0.4, 0.3), (0.5, 2.5, 2.72), TINT)
    if LEVEL >= 3:                   # 운량도위: lacquered roof, second flag, iron-rimmed wheels
        for x in (-0.5, 0.5):
            for y in (0.9, 2.2):
                stick((x, y, 1.1), (x, y, 2.4), 0.03, LACQ)
        cyl(1.05, 0.35, (0, 1.55, 2.55), LACQ, seg=4, r2=0.15).rotation_euler[2] = math.pi / 4
        box((1.1, 1.4, 0.06), (0, 1.55, 2.38), GOLD)
        stick((-0.5, 2.25, 1.0), (-0.5, 2.3, 2.9), 0.025, WOOD)
        box((0.03, 0.4, 0.3), (-0.5, 2.5, 2.72), TINT)
        for s in (-1, 1):
            ring((0.66 * s, 1.55, 0.58), 0.6, 0.05, IRON_D, rot=(0, math.pi / 2, 0))
    # driver walking beside the ox, goad in hand
    n0 = len(_parts)
    k = body(cloth=(0.45, 0.38, 0.28))
    box((0.46, 0.28, 0.12), (0, 0, 0.92), TINT)
    helmet(k, "hat")
    arms(k, (-0.22, -0.3, 1.2), (0.2, -0.1, 1.0), col=(0.45, 0.38, 0.28))
    stick((-0.22, -0.3, 1.2), (-0.3, -0.9, 1.9), 0.015, WOOD)
    xform_since(n0, Matrix.Translation((-0.65, -0.35, 0.0)))


def t_muniu():          # 목우유마: Shu wooden ox — boxy wooden body on stiff legs, pushed by a soldier
    box((0.55, 1.1, 0.45), (0, 0, 1.0), WOOD)                                     # body
    box((0.3, 0.34, 0.3), (0, -0.72, 1.28), WOOD, rot=(-0.3, 0, 0))               # square head
    for s in (-1, 1):
        stick((0.1 * s, -0.8, 1.42), (0.12 * s, -0.86, 1.56), 0.025, WOOD)        # stubby horns
    for x in (-0.22, 0.22):
        for y in (-0.38, 0.4):
            box((0.1, 0.12, 0.78), (x, y, 0.39), (0.36, 0.25, 0.15))              # plank legs
            box((0.14, 0.2, 0.06), (x, y, 0.03), IRON_D)
    disk((0.0, 0.0, 0.45), (1, 0, 0), 0.28, 0.12, (0.36, 0.25, 0.15), seg=8)      # single wheel under the belly
    box((0.62, 0.9, 0.34), (0, 0.05, 1.4), (0.52, 0.38, 0.22))                    # grain box
    box((0.66, 0.94, 0.06), (0, 0.05, 1.6), IRON_D)
    box((0.64, 0.2, 0.1), (0, 0.05, 1.67), TINT)                                  # army cloth tie
    if LEVEL >= 2:                   # 목우 정대: iron straps on the body, a flag on the load
        for y in (-0.35, 0.35):
            box((0.58, 0.06, 0.48), (0, y, 1.0), IRON_D if LEVEL == 2 else GOLD)
        box((0.32, 0.06, 0.32), (0, -0.88, 1.33), STEEL_L, rot=(-0.3, 0, 0))     # face plate
        stick((0.26, 0.4, 1.6), (0.26, 0.45, 2.7), 0.022, WOOD)
        box((0.03, 0.34, 0.26), (0.26, 0.62, 2.55), TINT)
    if LEVEL >= 3:                   # 제갈 운량대: a second grain box and a big banner
        box((0.56, 0.8, 0.3), (0, 0.05, 1.86), (0.52, 0.38, 0.22))
        box((0.6, 0.84, 0.05), (0, 0.05, 2.03), GOLD)
        stick((-0.26, 0.4, 1.6), (-0.26, 0.45, 3.2), 0.026, LACQ)
        box((0.03, 0.5, 0.7), (-0.26, 0.72, 2.8), TINT)
        ball(0.05, (-0.26, 0.45, 3.24), GOLD)
    for s in (-1, 1):
        stick((0.22 * s, 0.45, 1.05), (0.24 * s, 1.15, 1.1), 0.03, WOOD)          # push handles
    n0 = len(_parts)
    k = body(armour=LEATH, lean=0.3)
    ze(k)
    xform_since(n0, Matrix.Translation((0.0, 1.45, 0.0)))
    k = {kk: (v + Vector((0, 1.45, 0)) if isinstance(v, Vector) else v) for kk, v in k.items()}
    arms(k, (-0.24, 1.15, 1.1), (0.24, 1.15, 1.1))


def t_emperor():        # 황제 어가: yellow carriage under a great yellow parasol (華蓋), four horses
    for x in (-0.27, 0.27):                                                       # white team in yellow trappings
        n0 = len(_parts)
        horse(WHITE_H, mane=(0.7, 0.68, 0.6), cloth=IMP_Y)
        box((0.46, 0.3, 0.2), (0, -0.62, 1.3), IMP_Y)                             # breast collar
        xform_since(n0, Matrix.Translation((x, -1.3, 0)) @ Matrix.Diagonal((0.9, 0.9, 0.9, 1.0)))
    stick((0, -1.0, 1.0), (0, 0.4, 0.95), 0.045, LACQ)                            # pole
    box((0.95, 0.06, 0.06), (0, -1.15, 1.2), LACQ)                                # yoke bar
    box((1.1, 1.3, 0.18), (0, 1.0, 0.95), LACQ)                                   # carriage floor
    for s in (-1, 1):
        box((0.06, 1.2, 0.45), (0.52 * s, 1.0, 1.25), IMP_Y)                      # side rails
        wheel((0.68 * s, 1.0, 0.68), 0.66, LACQ)
    box((0.95, 0.06, 0.45), (0, 1.62, 1.25), IMP_Y)
    # the emperor seated
    box((0.5, 0.4, 0.55), (0, 1.1, 1.35), IMP_Y, taper=(0.8, 0.8))
    box((0.6, 0.45, 0.5), (0, 1.1, 1.55), IMP_Y, taper=(0.8, 0.9))
    ball(0.14, (0, 1.08, 1.98), SKIN, (1, 1, 1.12))
    box((0.3, 0.36, 0.05), (0, 1.08, 2.16), BLACK)                                # 면류관 board
    for x in (-0.12, 0.0, 0.12):
        stick((x, 0.92, 2.15), (x, 0.92, 2.0), 0.008, GOLD)                       # bead strings
    # great yellow parasol on a tall pole
    stick((0, 1.3, 1.0), (0, 1.3, 3.3), 0.035, LACQ)
    cyl(1.15, 0.4, (0, 1.3, 3.3), IMP_Y, seg=8, r2=0.12)                          # canopy
    cyl(1.18, 0.2, (0, 1.3, 3.03), GOLD, seg=8, r2=1.15)                          # valance
    ball(0.1, (0, 1.3, 3.55), GOLD)
    for i in range(4 if LEVEL < 2 else 8):                                        # small pennants in army colour
        a = i * math.pi / (2 if LEVEL < 2 else 4) + math.pi / 4
        box((0.02, 0.16, 0.24), (math.cos(a) * 1.1, 1.3 + math.sin(a) * 1.1, 2.8), TINT)
    if LEVEL >= 2:                   # 법가: gilt rails and a gilt crown
        for s in (-1, 1):
            box((0.08, 1.24, 0.06), (0.52 * s, 1.0, 1.5), GOLD)
        box((0.36, 0.42, 0.06), (0, 1.08, 2.2), GOLD)
    if LEVEL >= 3:                   # 대가: a second, higher canopy tier and four dragon banners at the corners
        stick((0, 1.3, 3.3), (0, 1.3, 4.0), 0.03, LACQ)
        cyl(0.75, 0.3, (0, 1.3, 3.95), IMP_Y, seg=8, r2=0.08)
        cyl(0.78, 0.14, (0, 1.3, 3.76), GOLD, seg=8, r2=0.75)
        ball(0.1, (0, 1.3, 4.18), GOLD)
        for x in (-0.6, 0.6):
            for y in (0.4, 1.7):
                stick((x, y, 1.0), (x, y, 3.0), 0.025, LACQ)
                box((0.03, 0.3, 0.55), (x, y + 0.17, 2.68), IMP_Y)
                stick((x, y + 0.08, 2.5), (x, y + 0.26, 2.82), 0.035, (0.75, 0.12, 0.08), seg=4)


def t_imperial_guard():   # 어가 친위: ornate gilt armour, tall halberd (squad escort, not a troop kind)
    k = body(cloth=LACQ, armour=GOLD, legs=BLACK)
    helmet(k, col=GOLD, plume=True, plume_col=(0.75, 0.12, 0.08))
    box((0.5, 0.31, 0.1), (0, 0, 0.96), TINT)
    box((0.56, 0.3, 0.12), (0, -0.0, 1.42), GOLD)                                 # pauldrons
    arms(k, (-0.25, -0.18, 1.05), (-0.22, -0.18, 1.45), col=LACQ)
    stick((-0.25, -0.18, 0.05), (-0.25, -0.22, 2.75), 0.024, LACQ)
    cyl(0.045, 0.26, (-0.25, -0.22, 2.88), STEEL, seg=4, r2=0.0)
    box((0.03, 0.26, 0.12), (-0.25, -0.38, 2.6), STEEL, rot=(0.3, 0, 0))
    box((0.04, 0.06, 0.14), (-0.25, -0.2, 2.5), (0.75, 0.12, 0.08))


def t_imperial_banner():  # 어가 기수: guard carrying the tall yellow dragon banner
    k = body(cloth=LACQ, armour=GOLD, legs=BLACK)
    helmet(k, col=GOLD)
    arms(k, (-0.2, -0.15, 1.1), (-0.2, -0.15, 1.5), col=LACQ)
    stick((-0.2, -0.15, 0.05), (-0.2, -0.15, 3.2), 0.025, LACQ)
    box((0.03, 0.75, 1.05), (-0.2, 0.25, 2.55), IMP_Y)                            # banner
    box((0.04, 0.77, 0.08), (-0.2, 0.25, 3.05), (0.75, 0.12, 0.08))
    p = [Vector((-0.22, 0.05, 2.25)), Vector((-0.22, 0.3, 2.7)), Vector((-0.22, 0.45, 2.35)), Vector((-0.22, 0.4, 2.15))]
    for a, b in zip(p, p[1:]):                                                    # the dragon (red squiggle)
        stick(a, b, 0.04, (0.75, 0.12, 0.08), seg=4)
    ball(0.06, (-0.2, -0.15, 3.25), GOLD)


EXTRA_TYPES = {"crossbow": t_crossbow, "crossbow_kneel": t_crossbow_kneel, "liannu": t_liannu,
               "liannu_kneel": t_liannu_kneel, "xiandeng": t_xiandeng, "tiger_cav": t_tiger_cav,
               "qingzhou": t_qingzhou, "xianzhen": t_xianzhen, "daji": t_daji, "baima": t_baima,
               "xiliang_cav": t_xiliang_cav, "wuhuan_cav": t_wuhuan_cav, "baier": t_baier, "wudang": t_wudang,
               "danyang": t_danyang, "naval": t_naval, "rattan": t_rattan, "elephant": t_elephant,
               "supply": t_supply, "muniu": t_muniu, "emperor": t_emperor,
               "imperial_guard": t_imperial_guard, "imperial_banner": t_imperial_banner}


TYPES = {"spear": t_spear, "heavy": t_heavy, "halberd": t_halberd, "bow": t_bow, "bow_kneel": t_bow_kneel,
         "cavalry": t_cavalry, "horse_bow": t_horse_bow, "strategist": t_strategist, "peasant": t_peasant}
TYPES.update(EXTRA_TYPES)


def build(name, out_dir, level=1):
    global LEVEL, PLUME, ARM2
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _parts.clear()
    LEVEL = level
    PLUME = PLUMES.get(name.split("_kneel")[0], (0.72, 0.10, 0.08))
    ARM2 = (0.17, 0.17, 0.20) if name in DARK else STEEL_L
    TYPES[name]()
    if level > 1:
        name = name + "_lv%d" % level
    bpy.ops.object.select_all(action='DESELECT')
    for o in _parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = _parts[0]
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    for p in o.data.polygons:
        p.use_smooth = False
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False,
                              export_materials='NONE', export_normals=True)
    h = max(v.co.z for v in o.data.vertices)
    print(f"SOLDIER {name}: {tris} tris, height {h:.2f} -> {path}")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    root = argv[0]
    lvs = [1]
    rest = []
    for a in argv[1:]:
        if a.startswith("lv="):
            lvs = [int(x) for x in a[3:].split(",")]
        else:
            rest.append(a)
    names = rest or list(TYPES)
    out_dir = os.path.join(root, "assets", "units", "troops")
    os.makedirs(out_dir, exist_ok=True)
    for n in names:
        for lv in lvs:
            build(n, out_dir, lv)


main()
