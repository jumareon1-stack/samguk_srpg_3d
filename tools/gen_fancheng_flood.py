# -*- coding: utf-8 -*-
"""Generates data/maps/fancheng_flood.json — 번성 수몰 (219): 관우의 칠군 수공, built on flood water.

The 한수 has burst its banks in the autumn rains. Nearly the whole lowland is under water (river cells are
impassable); what is left dry is mud, paddy, marsh and reed banks, a few raised dykes (road on 0.5) and small
islands of high ground. Heights are multiples of 0.25, "smooth_ground" draws them as slopes.

  번성 (north)          the city wall with its closed gate behind the swollen 한수 channel — scenery / backdrop.
  우금 진영 (centre)     the 칠군 camp on a low dry patch, palisade half drowned, supplies in the water at its rim.
                        우금 (boss, holds) sits in the command tent area.
  방덕 제방 (west)       방덕 stands on a high islet (동산 마루, 사거리 +1) at the end of the west dyke, 동형·동초 with him.
  제방 (dykes)          three raised causeways: south (to the camp and on to 방덕), east (from 관우's hills), and the
                        old north road toward 번성 — each breached in places, the breaches spanned by 관우's boats.
  관우군 (south / east)  the hills above the flood; 형주 수군 투함·몽충 lie moored in lanes across the water,
                        walkable decks that serve as stepping platforms.
Rules: rain (fire ×0.5, water/thunder ×1.3), defeat 우금 and 방덕, 관우 must survive, 14 turns.
Run: python tools/gen_fancheng_flood.py   (prints an ASCII map and checks 관우 can reach 우금 and 방덕)
"""
import json
import math
import os
import random

C, R = 40, 32
CLIMB = 0.65
Q = 0.25
rng = random.Random(219)
WATER_H = -0.3


def noise(x, y, s=0.0):
    return (math.sin(x * 1.7 + s) * math.cos(y * 1.3 - s * 0.7) + math.sin(x * 0.53 + y * 0.71 + s * 2.1)) * 0.25 + 0.5


def q(h):
    return round(h / Q) * Q


def ell(c, r, cx, cy, rx, ry, seed, wob=0.14):
    a = math.atan2(r + 0.5 - cy, c + 0.5 - cx)
    k = 1.0 + wob * (noise(math.cos(a) * 2 + seed, math.sin(a) * 2 + seed, seed) * 2 - 1)
    return math.hypot((c + 0.5 - cx) / (rx * k), (r + 0.5 - cy) / (ry * k))


T = [["river"] * C for _ in range(R)]
H = [[WATER_H] * C for _ in range(R)]
zone = [[""] * C for _ in range(R)]


def setc(c, r, t, h, z=None):
    if 0 <= c < C and 0 <= r < R:
        T[r][c], H[r][c] = t, (WATER_H if t == "river" else h)
        if z is not None:
            zone[r][c] = z


# --- 번성: city ground behind the wall (rows 0-2); the wall itself stands on row 2
for r in range(0, 3):
    for c in range(5, 35):
        setc(c, r, "plaza" if r < 2 else "road", 0.25, "city")

# --- the drowned lowland: scattered mud / paddy / marsh / reed patches in the flood (rows 8-26)
for r in range(8, 27):
    for c in range(C):
        n = noise(c * 0.42, r * 0.42, 1.3) * 0.65 + noise(c * 0.9 + 4.0, r * 0.9, 5.1) * 0.35
        if n > 0.66:
            z = noise(c * 0.3 + 7.0, r * 0.3, 2.2)
            setc(c, r, "paddy" if z > 0.6 else ("marsh" if z > 0.38 else "tidal_flat"), 0.0)
        elif n > 0.62:
            setc(c, r, "reed_bank", 0.0)


# the flood's main currents: a channel along the old south bank and one down the east side of the plain.
# They cut 관우's hills off from the camp — only dykes (breached) and boats cross them.
def south_channel(c, r):
    return abs(r + 0.5 - (22.8 + 0.9 * math.sin(c * 0.35 + 0.5))) < 1.25


def east_channel(c, r):
    return 7 <= r <= 23 and abs(c + 0.5 - (30.8 + 0.7 * math.sin(r * 0.5))) < 1.2
# a few reed bars in the 한수 channel
for c, r in ((8, 5), (9, 5), (10, 6), (27, 6), (28, 6), (29, 5), (16, 7), (34, 7)):
    setc(c, r, "reed_bank", 0.0)


# --- 관우's high ground: the south shore and the eastern hills, rising away from the water
def south_edge(c):
    return 26.6 + 1.1 * math.sin(c * 0.37 + 0.6) + 0.7 * math.sin(c * 0.9 + 2.0) - 2.5 * math.exp(-((c - 33) / 4.0) ** 2)


def east_edge(r):
    return 33.2 + 1.0 * math.sin(r * 0.45 + 1.0) + 0.6 * math.sin(r * 1.1)


high = set()
for r in range(R):
    for c in range(C):
        if r >= south_edge(c) or (r >= 11 and c >= east_edge(r)):
            high.add((c, r))
# distance from the water's edge -> height
dist = {}
frontier = [p for p in high if any((p[0] + dc, p[1] + dr) not in high and 0 <= p[0] + dc < C and 0 <= p[1] + dr < R
                                    for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
for p in frontier:
    dist[p] = 0
while frontier:
    nxt = []
    for (c, r) in frontier:
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if n in high and n not in dist:
                dist[n] = dist[(c, r)] + 1
                nxt.append(n)
    frontier = nxt
for (c, r), d in dist.items():
    h = q(min(1.25, 0.25 * d + 0.25 * (noise(c * 0.6, r * 0.6, 9.0) - 0.4)))
    h = max(0.0, min(h, 0.25 * d))
    z = noise(c * 0.5 + 2.0, r * 0.5, 3.3)
    if d == 0:
        t = "reed_bank" if z > 0.55 else "shingle"
    elif h >= 1.0:
        t = "forest" if z > 0.72 else "hill_high" if h >= 1.25 else "hill"
    elif h >= 0.5:
        t = "forest" if z > 0.74 else "hill"
    else:
        t = "grass"
    setc(c, r, t, h, "high")
# lookout crowns on the eastern hills (관우's command knoll)
for (cx, cy) in ((36.5, 21.5), (37.5, 14.5)):
    for r in range(R):
        for c in range(C):
            d = math.hypot(c + 0.5 - cx, r + 0.5 - cy)
            if (c, r) in high and d < 1.6 and H[r][c] >= 1.0:
                setc(c, r, "knoll_top", 1.25, "high")
# 관우 camp on the south-east slope
for r in range(26, 30):
    for c in range(28, 33):
        if (c, r) in high and 0.25 <= H[r][c] <= 0.75:
            setc(c, r, "camp", 0.5, "high")

# --- the currents (carved before the high ground and islands, which override them)
for r in range(8, 27):
    for c in range(C):
        if (south_channel(c, r) or east_channel(c, r)) and zone[r][c] != "high":
            setc(c, r, "river", WATER_H, "current")

# --- islands, each ringed by open water (so only dykes and boats reach them)
def island(cx, cy, rx, ry, seed, ring=1.3, wob=0.14):
    out = []
    for r in range(R):
        for c in range(C):
            d = ell(c, r, cx, cy, rx, ry, seed, wob)
            if d < ring and zone[r][c] not in ("high",):
                out.append((c, r, d))
    for c, r, d in out:
        if d >= 1.0:
            setc(c, r, "river", WATER_H, "")
    return [(c, r, d) for c, r, d in out if d < 1.0]


# 우금 진영: a low dry patch in the middle of the flood; its rim is drowned mud
for c, r, d in island(18.0, 16.0, 5.6, 3.6, 21, ring=1.25):
    if d < 0.78:
        setc(c, r, "camp", 0.25, "camp")
    else:
        setc(c, r, "tidal_flat" if noise(c, r, 4.4) > 0.42 else "river", 0.0, "rim")
# 방덕's islet (west): knoll with a crown
for c, r, d in island(6.5, 18.0, 3.4, 2.8, 31, ring=1.25):
    if d < 0.42:
        setc(c, r, "knoll_top", 1.0, "pang")
    elif d < 0.75:
        setc(c, r, "knoll", 0.5, "pang")
    else:
        setc(c, r, "reed_bank", 0.0, "pang")
# stranded 위군 patches: small hillocks / mud
PATCHES = ((10.5, 10.0, 2.4, 1.8, 0.5, 41), (26.5, 10.0, 2.4, 1.9, 0.5, 42), (25.5, 19.5, 1.9, 1.5, 0.25, 43),
           (21.5, 8.8, 1.8, 1.2, 0.25, 45), (3.0, 11.5, 1.8, 1.5, 0.25, 46))
for (cx, cy, rx, ry, top, s_) in PATCHES:
    for c, r, d in island(cx, cy, rx, ry, s_):
        if d < 0.55 and top >= 0.5:
            setc(c, r, "hill", top, "islet")
        else:
            setc(c, r, "grass" if top >= 0.5 else "marsh", 0.25 if top >= 0.5 else 0.0, "islet")


# --- dykes (raised causeways, road at 0.5); where one crosses a current it is breached
def line(pts):
    """4-connected polyline: along x first, then y"""
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        x, y = x0, y0
        while x != x1:
            out.append((x, y))
            x += 1 if x1 > x else -1
        while y != y1:
            out.append((x, y))
            y += 1 if y1 > y else -1
    out.append(pts[-1])
    return out


DYKES = {
    # south dyke: from the south shore north across the current to a fork below the camp
    "south": line([(15, 28), (15, 20), (17, 20), (17, 19)]),
    # west dyke: from the fork west to 방덕's islet
    "west": line([(15, 20), (9, 20), (9, 19)]),
    # east dyke: from 관우's hills west to the camp's east side
    "east": line([(34, 15), (23, 15)]),
    # old north road: from the camp north toward 번성 (drowned at its far end)
    "north": line([(18, 13), (18, 7)]),
}
BREACH = {(18, 9), (18, 10), (12, 20)}
dykecells = set()
for name, cells in DYKES.items():
    for (c, r) in cells:
        if zone[r][c] in ("camp", "pang"):
            continue
        if (c, r) in BREACH or zone[r][c] == "current":
            setc(c, r, "river", WATER_H, "breach")
            continue
        if zone[r][c] == "high":
            if H[r][c] <= 0.75:
                setc(c, r, "road", max(0.5, H[r][c]), "high")
                dykecells.add((c, r))
            continue
        setc(c, r, "road", 0.5, "dyke")
        dykecells.add((c, r))

# --- slope check (no accidental cliffs between walkable land)
WATERY = ("river",)
for _ in range(20):
    changed = False
    for r in range(R):
        for c in range(C):
            for dc, dr in ((1, 0), (0, 1)):
                n = (c + dc, r + dr)
                if n[0] >= C or n[1] >= R or T[r][c] in WATERY or T[n[1]][n[0]] in WATERY:
                    continue
                a, b = H[r][c], H[n[1]][n[0]]
                if abs(a - b) > 0.5:
                    hi, lo = ((c, r), n) if a > b else (n, (c, r))
                    H[lo[1]][lo[0]] = H[hi[1]][hi[0]] - 0.5
                    changed = True
    if not changed:
        break

# --- structures
S, occ = [], {}
KINDS = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "structure_kinds.json"), encoding="utf-8"))
WATER_OK = ("doujian", "mengchong", "louchuan", "chain_plank", "dock", "bridge", "boat", "water_palisade", "reeds")


def add(kind, c, r, w=1, h=1, **kw):
    if kw.get("rot", 0) in (90, 270):
        w, h = h, w
    cells = [(c + i, r + j) for i in range(w) for j in range(h)]
    for x in cells:
        if not (0 <= x[0] < C and 0 <= x[1] < R) or x in occ:
            return False
        if T[x[1]][x[0]] == "river" and kind not in WATER_OK:
            return False
    for x in cells:
        occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)
    return True


# 번성 wall: corner towers, wall, a closed great gate in the middle
add("wall_corner", 5, 2); add("wall_corner", 34, 2)
for c in range(6, 34):
    if c in (19, 20):
        continue
    add("wall", c, 2)
add("gate2_closed", 19, 2, 2, 1, label="번성 남문")
for c in (9, 15, 24, 30):
    add("banner_cao", c, 1)
for c, k in ((7, "house"), (11, "granary"), (13, "house"), (17, "office"), (22, "govt_hall"), (26, "house"),
             (28, "granary"), (32, "house")):
    add(k, c, 0)
add("watchtower", 8, 1); add("watchtower", 31, 1)

# 형주 수군: wherever a dyke is breached or a boat lane crosses open water, ships lie moored end to end
# (walkable decks, stepping platforms); a single-cell gap gets a plank bridge.
SHIPS = ("mengchong", "doujian")
nship = [0]


def span(cells):
    """fill each run of open water along a straight line of cells with ships (2 cells) and plank bridges"""
    runs, cur = [], []
    for x in cells + [None]:
        if x is not None and T[x[1]][x[0]] == "river" and x not in occ:
            cur.append(x)
        else:
            if cur:
                runs.append(cur)
            cur = []
    for run in runs:
        i = 0
        while i < len(run):
            if i + 1 < len(run):
                (c0, r0), (c1, r1) = run[i], run[i + 1]
                rot = 90 if c0 == c1 else 0
                kind = SHIPS[nship[0] % 2]
                nship[0] += 1
                if not add(kind, min(c0, c1), min(r0, r1), 2, 1, rot=rot, style="jingzhou", flammable=False):
                    raise SystemExit("ship at %s does not fit" % (run[i],))
                i += 2
            else:
                add("bridge", *run[i])
                i += 1


for name in ("south", "west", "east", "north"):
    span([x for x in DYKES[name] if zone[x[1]][x[0]] == "breach"])
LANES = [[(23, r) for r in range(18, 28)],          # south lane: south shore -> camp's south-east rim
         [(7, r) for r in range(20, 28)],           # west lane: south-west shore -> 방덕's islet
         [(c, 12) for c in range(24, 35)]]          # north-east lane: eastern hills -> stranded patch
for ln in LANES:
    span(ln)
# 우금 진영
add("command_tent", 18, 16)
for c, r in ((15, 15), (21, 15), (14, 17), (20, 17), (17, 14), (22, 16)):
    add("tent_cao", c, r)
for c, r in ((16, 16), (19, 14), (21, 18)):
    add("banner_cao", c, r)
add("watchtower", 15, 14); add("war_drum", 19, 17); add("weapon_rack", 16, 18); add("horse_rail", 20, 14)
# the palisade along the dry patch's rim, with gaps where the dykes come in
for r in range(R):
    for c in range(C):
        if zone[r][c] != "camp":
            continue
        for dc, dr, e in ((0, -1, "N"), (0, 1, "S"), (-1, 0, "W"), (1, 0, "E")):
            n = (c + dc, r + dr)
            if 0 <= n[0] < C and 0 <= n[1] < R and zone[n[1]][n[0]] != "camp" and n not in dykecells \
                    and (c, r) not in occ and rng.random() < 0.7:
                add("palisade", c, r, edge=e)
                break
# supplies and carts half under water at the rim; the camp's drowned outer fence in the flood
for r in range(R):
    for c in range(C):
        if zone[r][c] == "rim" and T[r][c] == "tidal_flat" and rng.random() < 0.35:
            add(rng.choice(["supplies", "supplies", "supply_cart", "hay"]), c, r)
for r in range(R):
    for c in range(C):
        if T[r][c] == "river" and zone[r][c] == "" and 0.0 < ell(c, r, 18.0, 16.0, 5.6, 3.6, 21) - 1.15 < 0.12 \
                and rng.random() < 0.55:
            add("water_palisade", c, r)
# 방덕's islet
add("banner_cao", 6, 17); add("rock_cluster", 4, 19); add("dead_tree", 8, 17)
# stranded patches
add("banner_cao", 27, 10); add("dead_tree", 10, 9); add("hut_thatch", 29, 11); add("dead_tree", 28, 20)
add("hut_thatch", 11, 11)

# 관우's side: camp on the south-east slope, command knoll banners
add("weapon_rack", 29, 27); add("horse_rail", 31, 28); add("war_drum", 32, 27); add("supply_cart", 30, 28)
add("watchtower", 37, 15); add("campfire", 36, 23)
add("beacon_tower", 38, 22)

# loose boats drifting in the flood, a sunk 위군 boat
for c, r in ((4, 12), (33, 9), (12, 15), (25, 22), (36, 5), (2, 26)):
    add("boat", c, r, style="jingzhou")
# reeds on reed banks and marsh
for r in range(R):
    for c in range(C):
        if T[r][c] in ("reed_bank", "marsh") and (c, r) not in occ and rng.random() < 0.3:
            add("reeds", c, r)
for _ in range(30):
    c, r = rng.randrange(C), rng.randrange(R)
    if T[r][c] in ("hill", "hill_high") and (c, r) not in occ:
        add(rng.choice(["rock_cluster", "dead_tree", "boulder_big"]), c, r)

# --- passability (mirrors BattleGrid: terrain pass, blocks, bridge/passage override, stand_h)
TT = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "terrain_types.json"), encoding="utf-8"))
cellk = {}
for i, s in enumerate(S):
    k = KINDS[s["kind"]]
    sz = k.get("size", [1, 1])
    w, h = sz
    if s.get("rot", 0) in (90, 270):
        w, h = h, w
    for i2 in range(w):
        for j2 in range(h):
            cellk.setdefault((s["cell"][0] + i2, s["cell"][1] + j2), []).append(k)


def tinfo(c, r):
    p, h = TT[T[r][c]]["pass"], H[r][c]
    for k in cellk.get((c, r), []):
        if k.get("blocks"):
            p = False
        if k.get("bridge") or k.get("passage"):
            p = True
        if "stand_h" in k:
            h = k["stand_h"]
    return p, h


taken = set()


def free(c, r):
    return 0 <= c < C and 0 <= r < R and tinfo(c, r)[0] and (c, r) not in taken and zone[r][c] != "city"


def snap(c, r):
    for d in range(0, 6):
        for dc in range(-d, d + 1):
            for dr in range(-d, d + 1):
                if max(abs(dc), abs(dr)) != d:
                    continue
                n = (c + dc, r + dr)
                if free(*n):
                    taken.add(n)
                    return list(n)
    raise SystemExit("no room near %d,%d" % (c, r))


def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": snap(c, r),
         "yaw": 3.1416 if side == "player" else 0.0, "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


GV, GC, GX = "unit_guanyu.glb", "unit_caocao.glb", "unit_xiahoudun.glb"
P = [U("guanyu", "관우", "player", GV, 31, 25, 190, 44, troop="halberd", tactics=["water"]),
     U("guanping", "관평", "player", GX, 29, 25, 150, 36, troop="spear", tactics=["water", "thunder"]),
     U("zhoucang", "주창", "player", GV, 33, 18, 150, 38, troop="halberd"),
     U("liaohua", "요화", "player", GX, 34, 15, 140, 34, troop="spear"),
     U("wangfu", "왕보", "player", "", 33, 27, 100, 30, move=4, range=2, troop="strategist"),
     U("jing_navy1", "형주 수군", "player", GX, 23, 24, 110, 26, troop="spear"),
     U("jing_navy2", "형주 수군 궁병", "player", GV, 23, 22, 100, 26, range=2, troop="bow"),
     U("jing_bow", "형주 궁병대", "player", GV, 36, 21, 100, 26, range=2, troop="bow")]
E = []


def e(name, c, r, hp, atk, **kw):
    kw.setdefault("move", 4)
    E.append(U(kw.pop("id", "e%d" % len(E)), name, "enemy", kw.pop("glb", GX), c, r, hp, atk, **kw))


e("우금", 18, 15, 190, 38, id="yujin", boss=True, hold=True, troop="heavy", glb=GC)
e("방덕", 6, 18, 180, 44, id="pangde", range=2, troop="bow", glb=GV, move=5)
e("동형", 8, 19, 130, 32, id="dongheng", troop="spear")
e("동초", 5, 20, 130, 32, id="dongchao", troop="halberd", glb=GV)
e("성하", 16, 17, 130, 30, id="chengha", troop="spear", hold=True)
for c, r in ((14, 16), (21, 16), (19, 18)):
    e("칠군 정병", c, r, 90, 26, troop="spear", hold=True)
for c, r in ((17, 13), (22, 14)):
    e("칠군 궁수", c, r, 70, 22, range=2, troop="bow", glb=GV, hold=True)
for c, r in ((10, 10), (27, 10), (28, 19), (12, 23), (21, 9)):
    e("고립된 위군", c, r, 75, 22, troop="spear", move=3)
e("위군 궁수", 11, 11, 65, 20, range=2, troop="bow", glb=GV, move=3)
e("위군 기병", 16, 21, 95, 28, troop="cavalry", glb=GC, move=6)

# --- checks
for u in P + E:
    c, r = u["tile"]
    if not tinfo(c, r)[0]:
        raise SystemExit("unit %s on %s" % (u["name"], T[r][c]))


def reach(start):
    seen, qq = {start}, [start]
    while qq:
        c, r = qq.pop()
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if n in seen or not (0 <= n[0] < C and 0 <= n[1] < R):
                continue
            p, h = tinfo(*n)
            if p and abs(h - tinfo(c, r)[1]) <= CLIMB:
                seen.add(n)
                qq.append(n)
    return seen


ERR = []
gy = reach(tuple(P[0]["tile"]))
for tid in ("yujin", "pangde"):
    u = next(x for x in E if x["id"] == tid)
    if tuple(u["tile"]) not in gy:
        ERR.append("관우 cannot reach %s at %s" % (u["name"], u["tile"]))
for u in P:
    if tuple(u["tile"]) not in gy:
        ERR.append("player %s cut off at %s" % (u["name"], u["tile"]))
bad = [(c, r) for r in range(R) for c in range(C - 1) if 0.5 < abs(H[r][c] - H[r][c + 1]) < 0.75
       and "river" not in (T[r][c], T[r][c + 1])]
assert not bad, bad
water = sum(1 for r in range(3, R) for c in range(C) if T[r][c] == "river")
wet = sum(1 for r in range(3, R) for c in range(C) if T[r][c] in ("river", "marsh", "paddy", "tidal_flat", "reed_bank"))

# --- legend
CH = iter("abcdefghijklmnopqrstuvxyzABCDEFGHIJKLNOPQRSTUVXYZ0123456789!#$%&()*+,-.:;<>?@[]^_{|}")
legend, code = {}, {}
for r in range(R):
    for c in range(C):
        k = (T[r][c], round(H[r][c], 2))
        if k not in code:
            ch = "w" if k[0] == "river" else next(CH)
            code[k] = ch
            legend[ch] = [k[0], k[1]]
rows = ["".join(code[(T[r][c], round(H[r][c], 2))] for c in range(C)) for r in range(R)]

m = {"_doc": "번성 수몰(219): 장마에 한수가 범람해 저지대가 물바다가 되었다. 우금의 칠군 진영은 한가운데 마른 땅에 고립되고, "
             "방덕은 서쪽 둑 끝 높은 섬에서 버틴다. 끊긴 제방과 관우 수군의 투함·몽충을 디딤판 삼아 건너야 한다.",
     "name": "번성 수몰", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "yangtze_river", "region": "jingzhou",
     "objective": "우금·방덕 격파 / 관우 퇴각·제한 턴 초과 시 패배 (비: 수계·낙뢰 강화)",
     "rules": {"disasters": [{"type": "flood", "turn": 4, "stages": 3, "max_h": 0.25}, {"type": "typhoon", "turn": 8, "turns": 2}], "turn_limit": 14, "smooth_ground": True, "weather": "rain",
               "win": [{"type": "defeat", "ids": ["yujin", "pangde"],
                        "text": "승리! 칠군이 물에 잠기고 우금이 항복, 방덕이 사로잡혔다"}],
               "lose": [{"type": "dead", "ids": ["guanyu"], "text": "패배 — 관우가 쓰러졌다"}]},
     "camera": {"focus": [22, 18], "zoom": 30},
     "field": {"legend": legend, "rows": rows},
     "structures": S, "units": P + E}
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack"
 },
 "groups": [
  {
   "id": "hq",
   "name": "우금 칠군 본진",
   "units": [
    "yujin",
    "chengha",
    "e5",
    "e6",
    "e7",
    "e8",
    "e9"
   ],
   "order": "guard",
   "target": [
    13,
    12,
    22,
    19
   ],
   "radius": 1
  },
  {
   "id": "pangde",
   "name": "방덕 부대",
   "units": [
    "pangde",
    "dongheng",
    "dongchao"
   ],
   "order": "advance",
   "target": "guanyu"
  },
  {
   "id": "cav",
   "name": "위군 기병",
   "units": [
    "e16"
   ],
   "order": "reinforce",
   "target": "hq"
  }
 ]
}
UNIT_AI = {
 "pangde": {
  "focus": "guanyu"
 }
}
for _u in E:
    if _u["id"] in UNIT_AI:
        _u["ai"] = UNIT_AI[_u["id"]]
m["rules"]["ai"] = ENEMY_AI
json.dump(m, open(os.path.join(os.path.dirname(__file__), "..", "data", "maps", "fancheng_flood.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)
print("size %dx%d structures %d units %d+%d legend %d water %.0f%% wet %.0f%%" % (
    C, R, len(S), len(P), len(E), len(legend), 100 * water / (C * (R - 3)), 100 * wet / (C * (R - 3))))
grid = []
for r in range(R):
    row = []
    for c in range(C):
        t, h = T[r][c], H[r][c]
        ch = {"river": "~", "road": "=", "camp": "c", "marsh": ",", "paddy": "\"", "tidal_flat": ";", "reed_bank": "'",
              "plaza": "#", "knoll_top": "^", "shingle": "_"}.get(t, ".123456"[int(round(h / Q))] if h >= 0 else "?")
        k = occ.get((c, r))
        if k in ("doujian", "mengchong"):
            ch = "D"
        elif k == "chain_plank":
            ch = "+"
        elif k in ("wall", "wall_corner", "gate2_closed"):
            ch = "W"
        row.append(ch)
    grid.append("".join(row))
units_at = {tuple(u["tile"]): ("G" if u["id"] == "guanyu" else "Y" if u["id"] == "yujin" else "B" if u["id"] == "pangde"
                               else "p" if u["side"] == "player" else "e") for u in P + E}
for r in range(R):
    print("%3d " % r + "".join(units_at.get((c, r), grid[r][c]) for c in range(C)))
# --- every ship / plank must touch walkable land or another deck at both ends (a stepping platform, not a dead end)
for s in S:
    if s["kind"] not in ("doujian", "mengchong", "chain_plank"):
        continue
    k = KINDS[s["kind"]]
    w, h = k.get("size", [1, 1])
    if s.get("rot", 0) in (90, 270):
        w, h = h, w
    cells = {(s["cell"][0] + i, s["cell"][1] + j) for i in range(w) for j in range(h)}
    out = {(c + dc, r + dr) for (c, r) in cells for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1))} - cells
    touch = [n for n in out if 0 <= n[0] < C and 0 <= n[1] < R and tinfo(*n)[0]]
    if len(touch) < 2:
        print("WARN dead-end deck", s["kind"], s["cell"], touch)
print("    " + "".join(str(c % 10) for c in range(C)))
if ERR:
    raise SystemExit("\n".join(ERR))
