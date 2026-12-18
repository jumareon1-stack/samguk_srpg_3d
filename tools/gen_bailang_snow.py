# -*- coding: utf-8 -*-
"""Generates data/maps/bailang_snow.json — 백랑산 전투 (207, 오환 원정): a snowfield battle built from height.

Heights are multiples of 0.25 and the map sets "smooth_ground". Neighbours within 0.5 are walkable slope; 0.75 or
more is a sheer cliff. A slope limiter removes accidental cliffs, so the only cliffs are the designed ones.

  백랑산 (north)       the impassable range; white foothills (snow / snow_forest) rise toward it.
  답돈 고원 (north-east) a broad snow plateau; the camp (yurts, horse rails, campfires) sits on its flat top.
                      Its south and east faces are cliffs — one switchback track (0.5 a step) climbs the south
                      face; the west and north slopes are gentle, so the long way round walks up.
  얼어붙은 강·호수      a river from the mountains runs south-east into a lake; a ford (trampled track) and a
                      plank bridge cross it.
  서남 구릉 (south-west) rolling hills: 조조's tired army comes over them on the march road.
  바위 고대 (centre-west) a small rock table ringed by cliffs, one ramp on its east side.
Run: python tools/gen_bailang_snow.py   (prints an ASCII height map and checks that every unit can reach 답돈)
"""
import json
import math
import os
import random

C, R = 40, 34
CLIMB = 0.65
rng = random.Random(207)
Q = 0.25
CLIFF = 0.75


def noise(x, y, s=0.0):
    return (math.sin(x * 1.7 + s) * math.cos(y * 1.3 - s * 0.7) + math.sin(x * 0.53 + y * 0.71 + s * 2.1)) * 0.25 + 0.5


def q(h):
    return round(h / Q) * Q


def sstep(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def ell(c, r, cx, cy, rx, ry, seed, wob=0.12):
    a = math.atan2(r + 0.5 - cy, c + 0.5 - cx)
    k = 1.0 + wob * (noise(math.cos(a) * 2 + seed, math.sin(a) * 2 + seed, seed) * 2 - 1)
    return math.hypot((c + 0.5 - cx) / (rx * k), (r + 0.5 - cy) / (ry * k))


H = [[0.0] * C for _ in range(R)]
T = [["snow"] * C for _ in range(R)]
zone = [[""] * C for _ in range(R)]
fixed = {}                                   # (c, r) -> (type, h)

# --- 백랑산: the impassable range along the north edge (and a shoulder down the east edge)
for r in range(R):
    for c in range(C):
        n = 2.2 + 1.3 * noise(c * 0.45, 3.0) + (1.5 if 14 <= c <= 22 else 0.0) * sstep(1 - abs(c - 18) / 4.0)
        e = C - 1.6 - 1.2 * noise(r * 0.5, 7.0) if r < 16 else C + 1
        if r < n or c > e:
            fixed[(c, r)] = ("mountain", 4.0)

# --- foothills: the ground rises toward the range, rolling snow elsewhere
dm = {k: 0 for k in fixed}
frontier = list(fixed)
while frontier:
    nxt = []
    for (c, r) in frontier:
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if 0 <= n[0] < C and 0 <= n[1] < R and n not in dm:
                dm[n] = dm[(c, r)] + 1
                nxt.append(n)
    frontier = nxt
for r in range(R):
    for c in range(C):
        roll = 0.5 * (noise(c * 0.33, r * 0.33, 2.0) - 0.35)
        H[r][c] = max(0.0, 1.25 - 0.3 * dm[(c, r)] + 0.0, roll)

# --- 답돈 고원: a dome to a 2.0 flat top; south and east faces cut to cliffs
PCX, PCY = 28.0, 9.5
for r in range(R):
    for c in range(C):
        if (c, r) in fixed:
            continue
        d = ell(c, r, PCX, PCY, 9.0, 6.5, 5)
        if d < 1.0:
            h = 2.0 * sstep((1.0 - d) / 0.45)
            south = c >= 24 and r + 0.5 > 13.2 + 0.7 * math.sin(c * 0.7)
            east = c + 0.5 > 34.0 + 0.6 * math.sin(r * 0.8)
            if south or east:
                h = min(h, 0.75) * 0.6
                zone[r][c] = "low"
            else:
                zone[r][c] = "plat"
                if d < 0.6:
                    h = 2.0
                    zone[r][c] = "camp"
            H[r][c] = max(H[r][c], h)

# --- 바위 고대: a small 1.75 rock table (cliffs all round) on a low apron
for r in range(R):
    for c in range(C):
        d = ell(c, r, 12.0, 15.0, 2.3, 2.0, 17, wob=0.08)
        d2 = ell(c, r, 12.0, 15.0, 4.2, 3.8, 18)
        if d < 1.0:
            H[r][c], zone[r][c] = 1.75, "mesa"
        elif d2 < 1.0:
            H[r][c] = max(H[r][c], 0.5 * sstep((1.0 - d2) / 0.6))

# --- 서남 구릉: the hills Cao's army crosses, and a low rise by the lake
for (cx, cy, rx, ry, hh, sd) in ((7.0, 24.5, 6.5, 4.5, 1.25, 31), (15.0, 29.0, 4.5, 3.0, 0.75, 33),
                                 (22.0, 25.5, 3.5, 2.6, 0.75, 35), (4.0, 10.0, 4.0, 5.0, 1.0, 37)):
    for r in range(R):
        for c in range(C):
            if (c, r) in fixed or zone[r][c]:
                continue
            d = ell(c, r, cx, cy, rx, ry, sd)
            if d < 1.0:
                H[r][c] = max(H[r][c], hh * sstep((1.0 - d) / 0.7))
for r in range(R):
    for c in range(C):
        H[r][c] = q(H[r][c])


def lerp_path(pts, step=0.25):
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / step))
        for i in range(n):
            t = i / n
            out.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
    out.append(pts[-1])
    return out


# --- the frozen lake (south-east) and the river feeding it from the range
for r in range(R):
    for c in range(C):
        d = ell(c, r, 33.5, 25.5, 5.0, 4.0, 41)
        if d < 1.0:
            fixed[(c, r)] = ("river", -0.3)
        elif d < 1.35 and (c, r) not in fixed:
            H[r][c] = min(H[r][c], 0.25)
            zone[r][c] = zone[r][c] or "shore"
river = [(17.5, 3.0), (17.0, 7.0), (18.5, 11.0), (20.5, 15.0), (23.0, 18.5), (26.5, 21.0), (30.0, 23.5)]
for x, y in lerp_path(river):
    c, r = int(x), int(y)
    if 0 <= r < R and (c, r) not in fixed and zone[r][c] not in ("mesa", "camp", "plat"):
        fixed[(c, r)] = ("river", -0.3)
        for cc in (c - 1, c + 1):
            if 0 <= cc < C and (cc, r) not in fixed:
                H[r][cc] = min(H[r][cc], 0.25)

# --- the march road: SW map edge -> over the hills -> ford -> up the plateau's west slope into the camp
road = [(1.0, 32.5), (4.5, 29.5), (9.0, 28.0), (13.0, 24.0), (16.5, 21.0), (19.0, 17.5), (21.5, 14.5),
        (22.5, 11.5), (24.0, 9.5), (26.0, 9.0)]
roadcells = []
for x, y in lerp_path(road):
    c, r = int(x), int(y)
    if 0 <= c < C and 0 <= r < R and fixed.get((c, r), ("",))[0] != "mountain" and zone[r][c] not in ("mesa",):
        if (c, r) not in roadcells:
            roadcells.append((c, r))
        if fixed.get((c, r), ("",))[0] == "river":                  # the ford: a trampled crossing on the ice
            del fixed[(c, r)]
            H[r][c] = 0.0
            for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):       # banks come down to it
                n = (c + dc, r + dr)
                if 0 <= n[0] < C and 0 <= n[1] < R and n not in fixed:
                    H[n[1]][n[0]] = min(H[n[1]][n[0]], 0.5)

# --- switchback track up the plateau's south cliff (0.5 per step), and the 바위 고대 east ramp
zig = [(30, 17), (30, 15), (28, 15), (28, 13), (29, 13)]
track = []
for (x0, y0), (x1, y1) in zip(zig, zig[1:]):
    n = max(abs(x1 - x0), abs(y1 - y0))
    for i in range(n):
        track.append((x0 + (x1 - x0) * i // n, y0 + (y1 - y0) * i // n))
track.append(zig[-1])
for i, (c, r) in enumerate(track):
    H[r][c] = q(min(2.0, 0.25 * i))
    zone[r][c] = "path"
for (c, r, h) in ((14, 14, 1.25), (14, 15, 1.25), (15, 14, 0.75), (15, 15, 0.75), (16, 14, 0.25), (16, 15, 0.25)):
    if zone[r][c] != "mesa":
        H[r][c], zone[r][c] = h, "path"


# --- slope limiter: away from designed cliffs, no step of CLIFF or more between neighbours
def designed_cliff(a, b):
    za, zb = zone[a[1]][a[0]], zone[b[1]][b[0]]
    pair = {za, zb}
    if "path" in pair and za != zb:
        return True
    if "mesa" in pair and za != zb:
        return True
    return "low" in pair and bool(pair & {"plat", "camp"})


def fixed_h(c, r):
    return (c, r) in fixed or zone[r][c] in ("path", "mesa", "camp")


for _ in range(200):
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
                if not fixed_h(*lo):          # raise the low side: heights only grow, so this settles
                    H[lo[1]][lo[0]] = H[hi[1]][hi[0]] - 0.5
                    changed = True
                elif not fixed_h(*hi):        # below a fixed low cell (mesa foot, track) the hill comes down
                    H[hi[1]][hi[0]] = H[lo[1]][lo[0]] + 0.5
                    changed = True
    if not changed:
        break
else:
    raise SystemExit("slope limiter did not settle")
for (c, r), (t, h) in fixed.items():
    H[r][c] = h

# --- terrain types
for r in range(R):
    for c in range(C):
        if (c, r) in fixed:
            T[r][c] = fixed[(c, r)][0]
            continue
        h, zn = H[r][c], zone[r][c]
        z = noise(c * 0.5 + 3.0, r * 0.5, 1.3)
        if zn == "path":
            T[r][c] = "ramp"
        elif (c, r) in roadcells:
            T[r][c] = "snow_road"
        elif zn == "camp":
            T[r][c] = "camp" if ell(c, r, PCX, PCY, 9.0, 6.5, 5) < 0.2 else "snow_plateau"
        elif zn == "shore":
            T[r][c] = "marsh" if z < 0.45 else "snow"
        elif zn == "mesa":
            T[r][c] = "snow_plateau"
        elif zn == "low" and z < 0.5:
            T[r][c] = "scree"              # rock fall below the plateau cliffs
        elif h >= 0.75 and zn == "":
            T[r][c] = "snow_forest" if z > 0.7 else ("scree" if z < 0.22 and h >= 1.0 else "snow")
        else:
            T[r][c] = "snow_forest" if z > 0.8 else "snow"

# --- structures
S, occ = [], {}


def add(kind, c, r, w=1, h=1, **kw):
    cells = [(c + i, r + j) for i in range(w) for j in range(h)]
    for x in cells:
        if not (0 <= x[0] < C and 0 <= x[1] < R) or x in occ or T[x[1]][x[0]] == "mountain" \
                or (T[x[1]][x[0]] == "river" and kind != "bridge") or zone[x[1]][x[0]] == "path" \
                or (T[x[1]][x[0]] == "snow_road" and kind not in ("bridge", "banner_cao", "banner_yt", "banner_wuhuan", "dead_tree")):
            return False
    for x in cells:
        occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)
    return True


# 답돈's camp on the plateau top: a ring of yurts round the great yurt, horse lines, fires, banners
add("yurt", 28, 8)                                                   # 답돈's own
for c, r in ((25, 7), (31, 7), (26, 11), (31, 11), (29, 6), (24, 10)):
    add("yurt", c, r)
for c, r in ((32, 9), (33, 10), (23, 8)):
    add("horse_rail", c, r)
for c, r in ((28, 10), (26, 9), (30, 9)):
    add("campfire", c, r)
add("horse_rail", 33, 8); add("campfire", 29, 12); add("banner_wuhuan", 31, 9)    # 오환 군기(코드로 그린 깃발)
add("weapon_rack", 30, 10); add("supplies", 32, 12); add("war_drum", 27, 6)
# the plank bridge where the river bends below 바위 고대, and a second near the lake mouth
for row in (12, 20):
    for c in range(C):
        if T[row][c] == "river":
            add("bridge", c, row)
            if c + 1 < C and T[row][c + 1] == "river":     # 강이 두 칸이면 끝까지 잇는다
                continue
            break
# Cao's column coming over the hills: banners and the baggage at the map edge
add("banner_cao", 3, 30); add("banner_cao", 7, 27); add("supply_cart", 1, 30); add("supply_cart", 2, 33)
# 바위 고대: a cairn and a lone dead tree on the table
add("stele", 12, 14); add("dead_tree", 11, 16)
# a 오환 burial mound on the north slope behind the camp
add("tomb_mound", 23, 5)
# sparse dead trees, rock outcrops and boulders across the snow
for _ in range(220):
    c, r = rng.randrange(C), rng.randrange(R)
    if T[r][c] not in ("snow", "scree") or (c, r) in occ or zone[r][c] in ("camp", "path", "shore"):
        continue
    if any((c + dc, r + dr) in occ for dc in (-1, 0, 1) for dr in (-1, 0, 1)):
        continue
    if H[r][c] >= 0.75:
        k = rng.choice(["rock_cluster", "boulder_big", "dead_tree", "rock_cluster"])
    else:
        k = rng.choice(["dead_tree", "dead_tree", "rock_cluster"])
    add(k, c, r)
    if sum(1 for s in S if s["kind"] in ("rock_cluster", "boulder_big", "dead_tree")) >= 34:
        break

BLOCKERS = ("yurt", "horse_rail", "supplies", "war_drum", "rock_cluster", "boulder_big", "stele", "tomb_mound",
            "supply_cart")
taken = set()


def passable(c, r):
    return 0 <= c < C and 0 <= r < R and T[r][c] not in ("mountain", "river") and occ.get((c, r)) not in BLOCKERS


def snap(c, r):
    for d in range(0, 6):
        for dc in range(-d, d + 1):
            for dr in range(-d, d + 1):
                if max(abs(dc), abs(dr)) != d:
                    continue
                n = (c + dc, r + dr)
                if passable(*n) and n not in taken:
                    taken.add(n)
                    return list(n)
    raise SystemExit("no room near %d,%d" % (c, r))


def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": snap(c, r),
         "yaw": 3.1416 if side == "player" else 0.0, "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


GV, GC, GX, GY = "unit_guanyu.glb", "unit_caocao.glb", "unit_xiahoudun.glb", "unit_yellowturban.glb"
P = [U("caocao", "조조", "player", GC, 3, 31, 150, 34, troop="spear"),
     U("zhangliao", "장료", "player", GX, 10, 26, 170, 44, move=7, troop="cavalry"),
     U("xuchu", "허저", "player", GV, 6, 29, 180, 42, troop="heavy"),
     U("xuhuang", "서황", "player", GV, 8, 30, 165, 40, troop="halberd"),
     U("caochun", "조순", "player", GC, 9, 28, 155, 38, move=7, troop="cavalry"),
     U("guojia", "곽가", "player", "", 2, 32, 70, 32, move=4, range=2, troop="strategist"),
     U("wei_bow", "위군 궁병대", "player", GV, 5, 31, 110, 26, range=2, troop="bow"),
     U("wei_inf", "위군 보병대", "player", GX, 7, 32, 120, 26, troop="spear"),
     U("wei_cav", "위군 기병대", "player", GC, 11, 28, 115, 28, move=6, troop="cavalry")]
E = []


def e(name, c, r, hp, atk, **kw):
    kw.setdefault("move", 6)
    E.append(U(kw.pop("id", "e%d" % len(E)), name, "enemy", kw.pop("glb", GY), c, r, hp, atk, **kw))


e("답돈", 28, 9, 190, 40, id="tadun", boss=True, hold=True, troop="cavalry", glb=GC)
e("누반", 25, 9, 140, 34, id="louban", hold=True, range=2, troop="horse_bow", glb=GV)
e("소복연", 30, 11, 145, 34, id="supuyan", troop="cavalry", glb=GX, move=7)
e("원상", 21, 13, 150, 36, id="yuanshang", troop="cavalry", glb=GX, move=7)
e("원희", 23, 12, 140, 32, id="yuanxi", troop="spear", glb=GV, move=5)
for c, r in ((18, 20), (21, 18), (14, 19), (24, 15), (29, 16), (16, 9)):
    e("오환 기병", c, r, 95, 28, troop="cavalry", move=7)
for c, r in ((19, 16), (26, 17), (13, 13), (23, 21)):
    e("오환 궁기병", c, r, 85, 26, range=2, troop="horse_bow", move=7)
e("오환 친위기병", 27, 11, 110, 30, troop="cavalry", hold=True, move=7)

# --- checks: units on passable free ground, everyone can walk to 답돈's camp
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
            if n in seen or not (0 <= n[0] < C and 0 <= n[1] < R):
                continue
            hn = 0.05 if occ.get(n) == "bridge" else H[n[1]][n[0]]
            hc = 0.05 if occ.get((c, r)) == "bridge" else H[r][c]
            if (passable(*n) or T[n[1]][n[0]] == "river" and occ.get(n) == "bridge") and abs(hn - hc) <= CLIMB:
                seen.add(n)
                qq.append(n)
    return seen


TADUN = tuple(E[0]["tile"])
goal = reach(TADUN)
for u in P + E:
    if tuple(u["tile"]) not in goal:
        raise SystemExit("unit %s at %s cannot reach 답돈" % (u["name"], u["tile"]))
cliffs = sum(1 for r in range(R) for c in range(C - 1) if abs(H[r][c] - H[r][c + 1]) > CLIMB
             and "mountain" not in (T[r][c], T[r][c + 1]) and "river" not in (T[r][c], T[r][c + 1]))
bad = [(c, r) for r in range(R) for c in range(C - 1) if 0.5 < abs(H[r][c] - H[r][c + 1]) < CLIFF
       and not {"mountain", "river"} & {T[r][c], T[r][c + 1]}]
bad += [(c, r) for r in range(R - 1) for c in range(C) if 0.5 < abs(H[r][c] - H[r + 1][c]) < CLIFF
        and not {"mountain", "river"} & {T[r][c], T[r + 1][c]}]
assert not bad, bad

# --- legend
CH = iter("abcdefghijklmnopqrstuvxyzABCDEFGHIJKLNOPQRSTUVXYZ0123456789!#$%&()*+,-.:;<>?@[]^_{|}"
          + "".join(chr(i) for i in range(0xC0, 0x180)))
legend, code = {}, {}
for r in range(R):
    for c in range(C):
        k = (T[r][c], round(H[r][c], 2))
        if k not in code:
            ch = "M" if k[0] == "mountain" else ("w" if k[0] == "river" else next(CH))
            while ch in legend and legend[ch] != list(k):
                ch = next(CH)
            code[k] = ch
            legend[ch] = [k[0], k[1]]
rows = ["".join(code[(T[r][c], round(H[r][c], 2))] for c in range(C)) for r in range(R)]

m = {"_doc": "백랑산 전투(207, 오환 원정) — 눈 덮인 고원: 북쪽 백랑산, 답돈의 고원 진영(남·동 절벽, 남쪽 갈지자 길, "
             "서·북 완사면), 얼어붙은 강과 호수(여울·나무다리), 서남 구릉으로 넘어오는 조조군, 바위 고대.",
     "name": "백랑산 전투", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains",
     "objective": "오환 선우 답돈 격파 / 조조가 쓰러지거나 15턴을 넘기면 패배",
     "rules": {"time": {"start": "dawn", "cycle": True, "per_phase": 4}, "disasters": [{"type": "landslide", "chance": 0.12, "from_turn": 4, "rect": [0, 0, 39, 12]}], "weather": "snow", "turn_limit": 15, "smooth_ground": True,
               "win": [{"type": "defeat", "ids": ["tadun"], "text": "승리! 장료가 답돈을 베었다"}],
               "lose": [{"type": "dead", "ids": ["caocao"], "text": "패배 — 조조가 쓰러졌다"}]},
     "camera": {"focus": [16, 21], "zoom": 22},
     "field": {"legend": legend, "rows": rows},
     "structures": S, "units": P + E,
     "paths": []}
json.dump(m, open(os.path.join(os.path.dirname(__file__), "..", "data", "maps", "bailang_snow.json"), "w",
                  encoding="utf-8"), ensure_ascii=False, indent=1)
print("structures", len(S), "units", len(P), "+", len(E), "cliff edges", cliffs, "legend", len(legend))
digits = {i * 0.25: ".123456789ABCD"[i] for i in range(14)}
umap = {tuple(u["tile"]): ("P" if u["side"] == "player" else "E") for u in P + E}
for r in range(R):
    print("".join(umap.get((c, r)) or ("M" if T[r][c] == "mountain" else "~" if T[r][c] == "river" else
                  "#" if occ.get((c, r)) in BLOCKERS else "=" if T[r][c] == "snow_road" else
                  "/" if T[r][c] == "ramp" else digits.get(round(H[r][c], 2), "?")) for c in range(C)))
