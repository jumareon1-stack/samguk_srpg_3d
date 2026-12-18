# -*- coding: utf-8 -*-
"""Generates data/maps/tongguan.json — 동관 전투, 위수 도하 (211): 조조 survives 마초's charge on the river bank.

Heights are multiples of 0.25 and the map sets "smooth_ground". Neighbours within 0.5 are walkable slope, 0.75 or
more is a sheer cliff. A slope limiter removes accidental cliffs, so the only cliffs are the designed ones: the
loess plateau (황토 대지) stands 1.75–2.0 high over the river flat and the gully floors, so every gully wall and the
plateau front over the 위수 are cliffs. Cavalry must come down the gullies, which open onto the bank at mouths 3
cells wide — the chokepoints the player holds.

  위수 (north)        the river crosses the map west→east. North bank = 조조's main camp (서황·주령·조홍).
                      A boat bridge (나루 + 투함) and a ford (여울, slow mud) link the banks.
  나루터 (centre-east) 조조 has just landed on the south bank with 허저 and a few guards.
  서쪽 강변길          a 2-cell strip between the river and the plateau cliff — 마대 rides in from the west.
  서남 골짜기 (G1)     from the south edge, joined by a western side gully, mouth at c≈14.
  남쪽 골짜기 (G2)     the main gully straight at the landing; 마초 comes down it. 동남 골짜기 (G3) joins it.
  황토 대지            tables between the gullies (대지: 사거리 +1). Ramps: 나루터 → east table (player),
                      G1 → central table, G2 → central table (the overlook between the two mouths).
  동관 (east edge)     the pass fort's wall and gate across the bank — scenery, 조조's line of retreat.
Run: python tools/gen_tongguan.py   (prints an ASCII height map, checks units and that 마초's cavalry reach 조조)
"""
import json
import math
import os
import random

C, R = 40, 30
CLIMB = 0.65
Q, CLIFF = 0.25, 0.75
rng = random.Random(211)


def noise(x, y, s=0.0):
    return (math.sin(x * 1.7 + s) * math.cos(y * 1.3 - s * 0.7) + math.sin(x * 0.53 + y * 0.71 + s * 2.1)) * 0.25 + 0.5


def q(h):
    return round(h / Q) * Q


H = [[0.0] * C for _ in range(R)]
T = [["sand"] * C for _ in range(R)]
zone = [[""] * C for _ in range(R)]       # N north bank, F south flat, P plateau, G gully, ramp, ford, W water
fixed = {}                                  # (c, r) -> (type, h)

# --- 위수: a meandering band 3–4 cells wide
def river_mid(c):
    return 6.6 + 1.1 * math.sin(c * 0.17 + 0.4) + 0.35 * math.sin(c * 0.55 + 1.3)
RIVER_HALF = 2.05
river_top, river_bot = {}, {}
for c in range(C):
    m = river_mid(c)
    rows = [r for r in range(R) if abs(r + 0.5 - m) < RIVER_HALF]
    river_top[c], river_bot[c] = rows[0], rows[-1]
    for r in rows:
        zone[r][c] = "W"
        fixed[(c, r)] = ("river", -0.3)

# --- plateau front: the cliff line south of the flat (narrow strip in the west, wide before the fort in the east)
def front(c):
    if c <= 9:
        w = 2
    elif c <= 12:
        w = 3
    elif c >= 33:
        w = 6 + (c - 33)
    else:
        w = 4 + int(1.3 * noise(c * 0.4, 1.0, 2.0))
    return river_bot[c] + 1 + w          # first plateau row


# --- gullies: polylines (x, y) from the south/west edge (t=0) to the mouth (t=1), floor 0.75 → 0.25
GULLIES = {
    "G1": [(6.5, 30.5), (7.0, 25.0), (10.0, 20.5), (13.0, 17.0), (14.5, 12.0)],
    "G4": [(-0.5, 19.5), (4.0, 20.0), (8.5, 21.5)],
    "G2": [(22.0, 30.5), (21.0, 26.0), (23.0, 21.0), (22.0, 16.5), (22.5, 12.0)],
    "G3": [(33.5, 30.5), (31.5, 26.0), (27.5, 23.0), (23.5, 21.0)],
}
HALF = {"G1": 1.45, "G4": 1.2, "G2": 1.55, "G3": 1.25}


def seg_dist(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    L2 = dx * dx + dy * dy
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / L2))
    return math.hypot(px - ax - t * dx, py - ay - t * dy), t


def poly_info(pts, px, py):
    """(distance, fraction of the way along the polyline)"""
    lens = [math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(pts, pts[1:])]
    tot, acc, best = sum(lens), 0.0, (9e9, 0.0)
    for (a, b), L in zip(zip(pts, pts[1:]), lens):
        d, t = seg_dist(px, py, a[0], a[1], b[0], b[1])
        if d < best[0]:
            best = (d, (acc + t * L) / tot)
        acc += L
    return best


gully_of = {}
for r in range(R):
    for c in range(C):
        if zone[r][c] == "W" or r < river_bot[c]:
            continue
        x, y = c + 0.5, r + 0.5
        for g, pts in GULLIES.items():
            d, t = poly_info(pts, x, y)
            if d < HALF[g] + 0.35 * (noise(x * 0.6, y * 0.6, len(g)) - 0.5) and r >= front(c) - 1:
                gully_of[(c, r)] = (g, t)
                break

for r in range(R):
    for c in range(C):
        if zone[r][c] == "W":
            continue
        if r < river_top[c]:
            zone[r][c] = "N"
            d = river_top[c] - r                  # 1 = water's edge
            H[r][c] = min(0.75, 0.25 * (d - 1)) if d > 1 else 0.0
        elif (c, r) in gully_of:
            g, t = gully_of[(c, r)]
            zone[r][c] = "G"
            if g == "G4":
                t = 0.5 * t                        # joins G1 about half way down
            if g == "G3":
                t = 0.45 * t                       # joins G2 about half way down
            H[r][c] = q(0.25 + 0.5 * (1 - t) + 0.1 * (noise(c * 0.8, r * 0.8, 5.0) - 0.5))
        elif r < front(c):
            zone[r][c] = "F"
            H[r][c] = 0.0 if r <= river_bot[c] + 1 else q(0.25 * noise(c * 0.5, r * 0.5, 3.0) + 0.05)
        else:
            zone[r][c] = "P"
            H[r][c] = 2.0 if noise(c * 0.35, r * 0.35, 9.0) > 0.62 else 1.75

# --- ford (여울): 2 cells wide across the river west of the landing
FORD_C = (16, 17)
for c in FORD_C:
    for r in range(river_top[c], river_bot[c] + 1):
        del fixed[(c, r)]
        zone[r][c] = "ford"
        H[r][c] = 0.0


# --- ramps: from a low cell, walk in `step` direction cutting into the plateau, 0.5 per cell
ramps = []
def ramp(cells_low, step):
    """cells_low: the low cells (gully/flat) the ramp starts from (one per lane)"""
    for (c, r) in cells_low:
        h = H[r][c]
        k, cc, rr = 0, c, r
        while True:
            cc, rr = cc + step[0], rr + step[1]
            if not (0 <= cc < C and 0 <= rr < R):
                break
            if zone[rr][cc] == "P" and H[rr][cc] - h <= 0.5:
                H[rr][cc] = q(H[rr][cc])
                break
            h = min(h + 0.5, 1.5)
            if zone[rr][cc] in ("P", "G", "F", "ramp"):
                H[rr][cc] = h
                zone[rr][cc] = "ramp"
                ramps.append((cc, rr))
            k += 1
            if k > 6:
                break
        # land on the table: the cell beyond the ramp top at 1.75
        if 0 <= cc < C and 0 <= rr < R and zone[rr][cc] == "P":
            H[rr][cc] = 1.75


def last_low(c, r, step):
    """walk from (c, r) in step while the cell is gully/flat; return the last low cell"""
    while zone[r + step[1]][c + step[0]] in ("G", "F"):
        c, r = c + step[0], r + step[1]
    return (c, r)

# R1: 나루터 → east table, going south at c 29–30
R1 = [last_low(c, river_bot[c] + 1, (0, 1)) for c in (29, 30)]
ramp(R1, (0, 1))
# R2: G1 east wall → central table, going east at rows 22–23
R2 = [last_low(9, r, (1, 0)) for r in (23, 24)]
ramp(R2, (1, 0))
# R3: G2 west wall → central table near the mouth, going west at rows 15–16
R3 = [last_low(22, r, (-1, 0)) for r in (15, 16)]
ramp(R3, (-1, 0))

# --- slope limiter: no accidental cliffs inside a zone; cliffs only where plateau/ramp meet something else
def designed_cliff(a, b):
    za, zb = zone[a[1]][a[0]], zone[b[1]][b[0]]
    return za != zb and ("P" in (za, zb) or "ramp" in (za, zb))
def fixed_h(c, r):
    return (c, r) in fixed or zone[r][c] in ("ramp", "ford")
for _ in range(80):
    changed = False
    for r in range(R):
        for c in range(C):
            if (c, r) in fixed:
                continue
            for dc, dr in ((1, 0), (0, 1)):
                n = (c + dc, r + dr)
                if n[0] >= C or n[1] >= R or n in fixed or designed_cliff((c, r), n):
                    continue
                a, b = H[r][c], H[n[1]][n[0]]
                if abs(a - b) < CLIFF:
                    continue
                hi, lo = ((c, r), n) if a > b else (n, (c, r))
                if not fixed_h(*hi):
                    H[hi[1]][hi[0]] = H[lo[1]][lo[0]] + 0.5
                else:
                    H[lo[1]][lo[0]] = H[hi[1]][hi[0]] - 0.5
                changed = True
    if not changed:
        break
for (c, r), (t, h) in fixed.items():
    H[r][c] = h

# --- terrain types
ROADC = set()
for c in range(23, C):                     # bank road from the landing to the 동관 gate
    r = river_bot[c] + 2
    if zone[r][c] == "F":
        ROADC.add((c, r))
tables = set()                             # plateau cells a ramp leads onto
todo = [(c + dc, r + dr) for (c, r) in ramps for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1))
        if 0 <= c + dc < C and 0 <= r + dr < R and zone[r + dr][c + dc] == "P" and abs(H[r + dr][c + dc] - H[r][c]) <= 0.5]
while todo:
    c, r = todo.pop()
    if (c, r) in tables:
        continue
    tables.add((c, r))
    for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        n = (c + dc, r + dr)
        if 0 <= n[0] < C and 0 <= n[1] < R and zone[n[1]][n[0]] == "P" and abs(H[n[1]][n[0]] - H[r][c]) <= 0.5:
            todo.append(n)
for r in range(R):
    for c in range(C):
        if (c, r) in fixed:
            T[r][c] = fixed[(c, r)][0]
            continue
        zn, h = zone[r][c], H[r][c]
        z = noise(c * 0.45 + 3.0, r * 0.45, 1.7)
        z2 = noise(c * 0.9, r * 0.9, 6.3)
        if zn == "ford":
            T[r][c] = "tidal_flat"
        elif zn == "ramp":
            T[r][c] = "ramp"
        elif (c, r) in ROADC:
            T[r][c] = "road"
        elif zn == "N":
            d = river_top[c] - r
            if d == 1:
                T[r][c] = "reed_bank" if z > 0.6 else "shingle"
            elif 24 <= c <= 31 and r <= 3:
                T[r][c] = "camp"
            else:
                T[r][c] = "meadow" if z2 > 0.7 else "sand"
        elif zn == "F":
            if r == river_bot[c] + 1:
                T[r][c] = "reed_bank" if z > 0.62 else "shingle"
            else:
                T[r][c] = "shingle" if z2 > 0.66 else "sand"
        elif zn == "G":
            wall_adj = any(0 <= c + dc < C and 0 <= r + dr < R and zone[r + dr][c + dc] == "P"
                           for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            T[r][c] = "scree" if wall_adj and z2 > 0.72 else ("sand" if z > 0.7 else "shingle")
        elif zn == "P":
            # 황토 대지: ochre loess; only the rims of the tables a ramp reaches are lookouts (대지, 사거리 +1)
            rim = (c, r) in tables and any(0 <= c + dc < C and 0 <= r + dr < R and zone[r + dr][c + dc] in ("G", "F")
                                           for dc in range(-2, 3) for dr in range(-2, 3))
            T[r][c] = "plateau" if rim and z2 < 0.8 else ("dune" if z > 0.66 else "sand")

# --- structures
S, occ = [], {}
KINDS = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "structure_kinds.json"), encoding="utf-8"))
def fp(kind, rot):
    w, h = KINDS[kind].get("size", [1, 1])
    return (h, w) if int(round(rot / 90)) % 2 else (w, h)
WATER_KINDS = ("bridge", "dock", "doujian", "boat")
def add(kind, c, r, **kw):
    w, h = fp(kind, kw.get("rot", 0))
    cells = [(c + i, r + j) for i in range(w) for j in range(h)]
    for x in cells:
        if not (0 <= x[0] < C and 0 <= x[1] < R) or x in occ:
            return False
        on_water = T[x[1]][x[0]] == "river"
        if on_water != (kind in WATER_KINDS) and kind not in ("dock",):
            return False
    for x in cells:
        occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)
    return True

# boat bridge at the landing (나루 + 투함 lashed across), column BC
BC = 27
add("dock", BC, river_bot[BC], rot=90)
add("dock", BC, river_top[BC], rot=90)
mid = [r for r in range(river_top[BC] + 1, river_bot[BC])]
for r in range(mid[0], mid[-1] + 1, 2):
    if r + 1 <= mid[-1]:
        add("doujian", BC, r, rot=90, flammable=False)
    else:
        add("dock", BC, r, rot=90)
# moored and drifting boats
for c, r in ((BC + 2, river_top[BC + 2] + 1), (BC - 7, river_bot[BC - 7]), (BC + 5, river_bot[BC + 5]),
             (8, river_top[8] + 1), (34, river_top[34] + 1), (20, river_top[20])):
    add("boat", c, r, rot=90 if (c % 2) else 0)

# north bank: 조조's main camp
for c, r in ((25, 1), (28, 1), (31, 2), (22, 2)):
    add("tent_cao", c, r)
add("command_tent", 29, 0)
add("banner_cao", 26, 3); add("banner_cao", 30, 3); add("supplies", 24, 3); add("supply_cart", 32, 3)
add("horse_rail", 20, 1); add("campfire", 27, 2); add("weapon_rack", 23, 1)
# south landing: what came over with 조조
add("banner_cao", BC - 1, river_bot[BC] + 2)
add("supplies", BC + 2, river_bot[BC + 2] + 2)
add("supply_cart", BC + 3, river_bot[BC + 3] + 3)

# 동관: wall across the bank at c=37, the gate on the road
FC = 37
lo_r = river_bot[FC] + 1
hi_r = front(FC) - 1
gate_r = river_bot[FC] + 2
for r in range(lo_r, hi_r + 1):
    if r in (gate_r, gate_r + 1):
        continue
    add("wall_corner" if r in (lo_r, hi_r) else "wall", FC, r, rot=90)
add("gate2", FC, gate_r, rot=90)
add("watchtower", 39, hi_r); add("banner_cao", 38, lo_r); add("tent_cao", 39, lo_r + 1)

# plateau dressing: red rock tables (mesa 2x2) and rocks; 서량 camp yurts at the gully heads
def all_zone(c, r, w, h, zn):
    return all(0 <= c + i < C and 0 <= r + j < R and zone[r + j][c + i] == zn and (c + i, r + j) not in occ
               for i in range(-1, w + 1) for j in range(-1, h + 1)
               if 0 <= c + i < C and 0 <= r + j < R)
mesas = 0
for c, r in ((2, 15), (3, 24), (16, 24), (17, 19), (27, 16), (34, 22), (12, 27), (28, 27), (37, 27), (6, 14)):
    for dc, dr in ((0, 0), (1, 0), (0, 1), (-1, 0), (0, -1), (1, 1)):
        if all_zone(c + dc, r + dr, 2, 2, "P"):
            add("mesa", c + dc, r + dr)
            mesas += 1
            break
for c, r in ((5, 28), (9, 29), (19, 29), (24, 29), (35, 29), (37, 25)):
    if zone[r][c] in ("P", "G") and (c, r) not in occ:
        add("yurt", c, r)
for _ in range(70):
    c, r = rng.randrange(C), rng.randrange(R)
    if zone[r][c] == "P" and (c, r) not in occ:
        add(rng.choice(["rock_cluster", "boulder_big", "dead_tree", "dead_tree"]), c, r)
for _ in range(14):                       # a few dead trees in the gullies (do not block)
    c, r = rng.randrange(C), rng.randrange(R)
    if zone[r][c] == "G" and (c, r) not in occ:
        add("dead_tree", c, r)

BLOCKERS = {k for k, v in KINDS.items() if isinstance(v, dict) and v.get("blocks")}
BRIDGES = {k for k, v in KINDS.items() if isinstance(v, dict) and (v.get("bridge") or v.get("passage"))}
STAND = {k: v["stand_h"] for k, v in KINDS.items() if isinstance(v, dict) and "stand_h" in v}
def h_at(c, r):
    k = occ.get((c, r))
    return STAND[k] if k in STAND else H[r][c]
def passable(c, r):
    if not (0 <= c < C and 0 <= r < R):
        return False
    k = occ.get((c, r))
    if k in BRIDGES:
        return True
    return T[r][c] not in ("mountain", "river") and k not in BLOCKERS

taken = set()
def snap(c, r):
    for d in range(0, 6):
        for dc in range(-d, d + 1):
            for dr in range(-d, d + 1):
                if max(abs(dc), abs(dr)) != d:
                    continue
                n = (c + dc, r + dr)
                if passable(*n) and n not in taken and occ.get(n) not in ("wall", "wall_corner") and zone[n[1]][n[0]] != "P":
                    taken.add(n)
                    return list(n)
    raise SystemExit("no room near %d,%d" % (c, r))


# --- units
def U(i, name, side, glb, c, r, hp, atk, move=4, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": snap(c, r),
         "yaw": 3.1416 if side == "player" else 0.0, "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d

GV, GC, GX, GY = "unit_guanyu.glb", "unit_caocao.glb", "unit_xiahoudun.glb", "unit_yellowturban.glb"
LB = river_bot[BC] + 1                       # first dry row at the landing
P = [U("caocao", "조조", "player", GC, BC, LB, 120, 28, troop="spear"),
     U("xuchu", "허저", "player", GX, BC - 1, LB + 1, 190, 44, troop="heavy"),
     U("guard_spear", "호위 창병", "player", GX, BC - 2, LB, 110, 26, troop="spear"),
     U("guard_heavy", "호위 중갑병", "player", GX, BC - 3, LB + 1, 120, 26, troop="heavy"),
     U("guard_bow", "호위 궁병", "player", GV, BC + 1, LB, 80, 24, range=2, troop="bow"),
     U("dingfei", "정비", "player", GC, BC, river_top[BC] + 1, 100, 26, range=2, troop="strategist"),
     U("caohong", "조홍", "player", GC, BC, river_top[BC] - 1, 160, 38, move=6, troop="cavalry"),
     U("xuhuang", "서황", "player", GX, FORD_C[0], river_top[FORD_C[0]] - 1, 170, 40, troop="halberd"),
     U("zhuling", "주령", "player", GX, FORD_C[1] + 1, river_top[FORD_C[1]] - 1, 150, 34, troop="spear")]
E = []
def e(name, c, r, hp, atk, **kw):
    kw.setdefault("move", 6)
    kw.setdefault("troop", "cavalry")
    E.append(U(kw.pop("id", "e%d" % len(E)), name, "enemy", kw.pop("glb", GC), c, r, hp, atk, **kw))
e("마초", 22, 25, 190, 44, id="machao", boss=True)
e("방덕", 8, 25, 170, 40, id="pangde", glb=GX)
e("마대", 1, river_bot[1] + 1, 150, 36, id="madai")
e("한수", 32, 28, 130, 30, id="hansui", move=5, range=2, troop="strategist", glb=GV, hold=True)
e("성의", 31, 26, 140, 34, id="chengyi")
e("양추", 2, 20, 130, 32, id="yangqiu", range=2, troop="horse_bow", glb=GV)
e("후선", 7, 28, 130, 32, id="houxuan", range=2, troop="horse_bow", glb=GV)
for c, r in ((2, river_bot[2] + 2), (21, 28), (23, 27), (9, 27), (30, 27)):
    e("서량 기병", c, r, 95, 28, glb=GY)
for c, r in ((22, 29), (3, river_bot[3] + 1), (5, 20)):
    e("서량 궁기병", c, r, 85, 26, range=2, troop="horse_bow", glb=GY)

def preview():
    digits = {i * 0.25: ".123456789ABCD"[i] for i in range(14)}
    umap = {tuple(u["tile"]): ("@" if u["side"] == "player" else "e") for u in P + E}
    for r in range(R):
        print("%2d " % r + "".join(umap.get((c, r)) or ("~" if T[r][c] == "river" else "=" if T[r][c] == "road" else
                      "/" if T[r][c] == "ramp" else "f" if T[r][c] == "tidal_flat" else
                      "#" if occ.get((c, r)) in BLOCKERS else digits.get(round(H[r][c], 2), "?")) for c in range(C)))


# --- checks
for u in P + E:
    c, r = u["tile"]
    if not passable(c, r):
        raise SystemExit("unit %s on %s/%s" % (u["name"], T[r][c], occ.get((c, r))))
def reach(start):
    seen, qq = {start}, [start]
    while qq:
        c, r = qq.pop()
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if n in seen or not passable(*n) or abs(h_at(*n) - h_at(c, r)) > CLIMB:
                continue
            seen.add(n)
            qq.append(n)
    return seen
cao = tuple(P[0]["tile"])
goal = reach(cao)
for u in P + E:
    if tuple(u["tile"]) not in goal:
        preview()
        raise SystemExit("unit %s at %s cannot reach 조조" % (u["name"], u["tile"]))
# every gully wall is a cliff, the plateau front is a cliff
bad = [(c, r) for r in range(R) for c in range(C - 1) if 0.5 < abs(H[r][c] - H[r][c + 1]) < CLIFF
       and not {"river"} & {T[r][c], T[r][c + 1]}]
assert not bad, bad
cliffs = sum(1 for r in range(R) for c in range(C - 1) if abs(H[r][c] - H[r][c + 1]) > CLIMB and "river" not in (T[r][c], T[r][c + 1]))
cliffs += sum(1 for r in range(R - 1) for c in range(C) if abs(H[r][c] - H[r + 1][c]) > CLIMB and "river" not in (T[r][c], T[r + 1][c]))
# gully mouths: passable width where G1 / G2 meet the flat
def mouth_width(g):
    rows = {}
    for (c, r), (gg, t) in gully_of.items():
        if gg == g and zone[r][c] == "G" and t > 0.8:
            rows.setdefault(r, []).append(c)
    r = max(rows)
    return r, sorted(rows[r])
print("G1 mouth", mouth_width("G1"), "G2 mouth", mouth_width("G2"))
print("ramps", sorted(ramps))
print("river rows at BC", river_top[BC], river_bot[BC], "ford", FORD_C, [(river_top[c], river_bot[c]) for c in FORD_C])
print("front at 14, 22, 29:", front(14), front(22), front(29))

# --- legend
CH = iter("abcdefghijklmnopqrstuvxyzABCDEFGHIJKLNOPQRSTUVXYZ0123456789!#$%&()*+,-.:;<>?@[]^_{|}" + "".join(chr(i) for i in range(0xC0, 0x180)))
legend, code = {}, {}
for r in range(R):
    for c in range(C):
        k = (T[r][c], round(H[r][c], 2))
        if k not in code:
            ch = "w" if k[0] == "river" else next(CH)
            while ch in legend and legend[ch] != list(k):
                ch = next(CH)
            code[k] = ch
            legend[ch] = [k[0], k[1]]
rows = ["".join(code[(T[r][c], round(H[r][c], 2))] for c in range(C)) for r in range(R)]

m = {"_doc": "동관 전투(211) 위수 도하: 위수 남안 나루터에 막 건너온 조조를 마초의 서량 기병이 덮친다. 황토 대지(절벽)를 가른 "
             "골짜기 셋과 서쪽 강변길로 기병이 몰려오고, 골짜기 어귀·나루·여울을 지켜 8턴을 버틴다. 동관 성벽은 동쪽 끝 배경.",
     "name": "동관 전투", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains", "region": "xiliang",
     "objective": "8턴 동안 조조를 지켜라 (또는 마초 격파) / 조조가 쓰러지면 패배",
     "rules": {"weather_plan": [{"turn": 3, "weather": "sandstorm"}, {"turn": 6, "weather": "clear"}], "turn_limit": 0, "smooth_ground": True, "weather": "clear",
               "win_text": "승리! 버텨냈다 — 허저가 조조를 배에 태워 위기를 넘겼다",
               "win": [{"type": "survive", "turns": 8, "text": "승리! 버텨냈다 — 허저가 조조를 배에 태워 위기를 넘겼다"},
                       {"type": "defeat", "ids": ["machao"], "text": "승리! 마초가 물러났다"}],
               "lose": [{"type": "dead", "ids": ["caocao"], "text": "패배 — 조조가 마초에게 쓰러졌다"}]},
     "camera": {"focus": [22, 15], "zoom": 30},
     "field": {"legend": legend, "rows": rows},
     "structures": S, "units": P + E}
json.dump(m, open(os.path.join(os.path.dirname(__file__), "..", "data", "maps", "tongguan.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)
print("structures", len(S), "mesas", mesas, "units", len(P), "+", len(E), "cliff edges", cliffs, "legend", len(legend))
preview()
