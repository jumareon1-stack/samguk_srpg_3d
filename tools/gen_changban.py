# -*- coding: utf-8 -*-
"""Generates data/maps/changban.json — 장판파 추격전 (208): a west→east gorge pursuit ending at 장판교.

Heights are multiples of 0.25 and the map sets "smooth_ground" (same scheme as gen_dingjun.py): neighbours within
0.5 are walkable slope, 0.75 or more is a sheer cliff. A slope limiter removes accidental cliffs; the only designed
cliff is the 북쪽 벼랑 (a ledge on the north gorge side where Cao archers overlook the road, one ramp at its west end).

  서쪽 입구   조운 starts here, ringed by 호표기. 조조 and 허저 watch from a knoll (경산) in the north-west.
  피난길      the road runs east along the valley floor past refugee huts, carts and burnt ruins.
  협곡 목     mountains pinch the valley in the middle (문빙 blocks it); the 남쪽 개울 with reed banks runs
              along the south side and joins the main river.
  장판교      the main river runs north→south at the east end; the only crossing is the bridge, held by 장비.
              Reaching any cell of the east bank with 조운 wins.
Run: python tools/gen_changban.py   (prints an ASCII height map; checks units and that 조운 can reach the east bank)
"""
import json
import math
import os
import random

C, R = 40, 28
CLIMB = 0.65
Q, CLIFF = 0.25, 0.75
rng = random.Random(208)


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


def lerp_path(pts, step=0.25):
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / step))
        for i in range(n):
            t = i / n
            out.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
    out.append(pts[-1])
    return out


H = [[0.0] * C for _ in range(R)]
T = [["grass"] * C for _ in range(R)]
zone = [[""] * C for _ in range(R)]
fixed = {}                                   # (c, r) -> (type, h)

# --- gorge walls: north and south mountains, pinching in around cols 18-25
def pinch2(c):
    return sstep(1.0 - abs(c - 21.0) / 3.5)


def pinch(c):
    return sstep(1.0 - abs(c - 21.5) / 5.0)
for r in range(R):
    for c in range(C):
        n = 1.6 + 0.9 * noise(c * 0.6, 2.0) + 7.2 * pinch(c)
        s = R - 2.4 - 0.9 * noise(c * 0.5, 5.0) - 6.0 * pinch2(c)
        if r < n or r > s:
            # the south wall faces the camera: keep it low (rocky crags) so it does not hide the valley
            fixed[(c, r)] = ("mountain", 4.0 if r < n else (1.75 if r < R - 2 else 2.25))

# --- foothills: the gorge sides rise toward the walls (broad, so the sides read as slopes)
dm = {k: 0 for k in fixed}
frontier = list(fixed)
while frontier:
    nxt = []
    for (c, r) in frontier:
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nb = (c + dc, r + dr)
            if 0 <= nb[0] < C and 0 <= nb[1] < R and nb not in dm:
                dm[nb] = dm[(c, r)] + 1
                nxt.append(nb)
    frontier = nxt
for r in range(R):
    for c in range(C):
        H[r][c] = max(0.0, 1.25 - 0.3 * dm[(c, r)] + 0.4 * (noise(c * 0.7, r * 0.7, 4.0) - 0.5))
        H[r][c] = max(H[r][c], 0.3 * noise(c * 0.31 + 1.0, r * 0.37, 6.0))

# --- 경산: a knoll in the north-west where 조조 watches; 북쪽 벼랑: a ledge on the north gorge side
for r in range(R):
    for c in range(C):
        d = ell(c, r, 5.0, 5.5, 3.2, 2.6, 4)
        if d < 1.0:
            H[r][c] = max(H[r][c], 1.5 * sstep((1.0 - d) / 0.7))
            if d < 0.45:
                zone[r][c] = "knoll"
        d = ell(c, r, 14.5, 5.0, 3.6, 1.9, 9, wob=0.06)
        if d < 1.0 and (c, r) not in fixed:
            H[r][c], zone[r][c] = 1.75, "mesa"
for r in range(R):
    for c in range(C):
        H[r][c] = q(H[r][c])

# --- main river (north→south) and the 남쪽 개울 (west→east, joins the river)
river = set()
for r in range(R):
    x = 31.0 + 0.5 * math.sin(r * 0.45)
    for c in range(int(x) - 1, int(x) + 2):
        river.add((c, r))
for x, y in lerp_path([(0, 21.3), (6, 20.6), (11, 21.4), (14, 22.2), (16, 24.5), (17, 27)]):
    c, r = int(x), int(y)
    if (c, r) not in fixed:
        river.add((c, r))
for (c, r) in river:
    if 0 <= c < C and 0 <= r < R:
        fixed[(c, r)] = ("river", -0.3)
RIVER_E = max(c for (c, r) in river if (c, r) in fixed and fixed[(c, r)][0] == "river")
RIVER_W = min(c for (c, r) in river if r < 15 and fixed.get((c, r), ("",))[0] == "river")
# banks come down to the water
for (c, r) in list(river):
    for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        n = (c + dc, r + dr)
        if 0 <= n[0] < C and 0 <= n[1] < R and n not in fixed:
            H[n[1]][n[0]] = min(H[n[1]][n[0]], 0.25)
            if zone[n[1]][n[0]] == "":
                zone[n[1]][n[0]] = "bank"

# --- the road: west entrance → valley floor → through the pinch → 장판교 → east bank
road_pts = [(0, 12.6), (6, 12.4), (11, 13.2), (16, 12.6), (21, 12.4), (26, 12.9), (29, 12.4), (34, 12.4), (40, 11.6)]
roadcells = set()
for x, y in lerp_path(road_pts):
    c = min(int(x), C - 1)
    for rr in {int(y), int(y + 0.6)}:
        if fixed.get((c, rr), ("",))[0] == "mountain":
            continue
        if fixed.get((c, rr), ("",))[0] == "river":
            continue
        roadcells.add((c, rr))
        H[rr][c] = min(H[rr][c], 0.25)
BRIDGE_ROW = 12
bridge_cells = [(c, BRIDGE_ROW) for c in range(C) if fixed.get((c, BRIDGE_ROW), ("",))[0] == "river" and c >= 25]

# --- slope limiter: away from the designed cliff (mesa rim), no step of CLIFF or more between neighbours
RAMP = [(9, 5, 0.5), (10, 5, 1.0), (11, 5, 1.25)]       # the 벼랑 ramp climbs from the west
for c, r, h in RAMP:
    H[r][c], zone[r][c] = h, "path"


def designed_cliff(a, b):
    za, zb = zone[a[1]][a[0]], zone[b[1]][b[0]]
    if "mesa" in (za, zb) and za != zb:
        return not ("path" in (za, zb))
    return False


def fixed_h(c, r):
    return (c, r) in fixed or zone[r][c] in ("path", "mesa")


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
# the mesa must stand clear of its surroundings (a real cliff), except at the ramp
for r in range(R):
    for c in range(C):
        if zone[r][c] == "mesa":
            for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                n = (c + dc, r + dr)
                if 0 <= n[0] < C and 0 <= n[1] < R and n not in fixed and zone[n[1]][n[0]] not in ("mesa", "path"):
                    H[n[1]][n[0]] = min(H[n[1]][n[0]], 1.0)

# --- terrain types
ash = set()
for r in range(R):
    for c in range(C):
        if (c, r) in fixed:
            T[r][c] = fixed[(c, r)][0]
            continue
        h, zn = H[r][c], zone[r][c]
        z = noise(c * 0.45 + 3.0, r * 0.45, 1.7)
        if zn == "path":
            T[r][c] = "ramp"
        elif (c, r) in roadcells:
            T[r][c] = "road"
        elif zn == "mesa":
            T[r][c] = "plateau"
        elif zn == "knoll":
            T[r][c] = "knoll_top" if h >= 1.25 else "knoll"
        elif zn == "bank" and r >= 15 and c < RIVER_W:
            T[r][c] = "reed_bank"
        elif zn == "bank" and (c, r) not in roadcells and noise(c * 0.9, r * 0.9, 2.2) > 0.55:
            T[r][c] = "reed_bank"
        elif h >= 1.25:
            T[r][c] = "scree" if z < 0.3 else ("forest" if z > 0.6 else "hill_high")
        elif h >= 0.5:
            T[r][c] = "forest" if z > 0.55 else "hill"
        else:
            T[r][c] = "forest" if z > 0.78 else ("meadow" if z < 0.25 else "grass")
# a few fields by the refugee hamlet and patches of ash by the burnt huts
for c, r in ((14, 15), (15, 15), (16, 15), (14, 16), (15, 16), (16, 16), (35, 15), (36, 15), (35, 16), (36, 16), (37, 16)):
    if T[r][c] in ("grass", "meadow"):
        T[r][c] = "field"

# --- structures
S, occ = [], {}


def add(kind, c, r, **kw):
    if not (0 <= c < C and 0 <= r < R):
        return False
    x = (c, r)
    if x in occ or T[r][c] == "mountain" or (T[r][c] == "river") != (kind in ("bridge", "stone_bridge")):
        return False
    occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)
    return True


for c, r in bridge_cells:
    add("bridge", c, r, label="장판교")
# a plank bridge over the 남쪽 개울 near the hamlet
for c in range(7, 14):
    if any(T[r][c] == "river" for r in range(17, 24)):
        rr = next(r for r in range(17, 24) if T[r][c] == "river")
        if T[rr - 1][c] != "river" and T[rr + 1][c] != "river":
            add("bridge", c, rr)
            SMALL_BRIDGE = (c, rr)
            break
# refugee road: huts, carts, hay, burnt ruins (non-blocking ruins may sit on the road)
for kind, c, r in (("hut_thatch", 8, 15), ("hut_thatch", 13, 14), ("hut_thatch", 17, 15), ("hut_thatch", 26, 15),
                   ("house_burning", 12, 10), ("hut_thatch", 36, 14), ("hut_thatch", 37, 10),
                   ("supply_cart", 10, 11), ("supply_cart", 19, 14), ("supply_cart", 24, 11), ("supply_cart", 7, 11),
                   ("hay", 14, 11), ("hay", 9, 15), ("hay", 18, 15), ("hay", 27, 15), ("hay", 36, 16),
                   ("burnt_ruin", 11, 12), ("burnt_ruin", 16, 11), ("burnt_ruin", 23, 13), ("burnt_ruin", 4, 15),
                   ("well", 15, 14), ("scarecrow", 15, 16), ("dead_tree", 20, 15), ("dead_tree", 6, 9),
                   ("banner_cao", 4, 4), ("banner_cao", 6, 4), ("war_drum", 3, 6), ("tent_cao", 6, 7),
                   ("stele", 34, 9), ("fence", 35, 14, ), ("horse_rail", 37, 12), ("campfire", 35, 11)):
    kw = {"edge": "W"} if kind == "fence" else {}
    if not add(kind, c, r, **kw):
        print("skip", kind, c, r, T[r][c], occ.get((c, r)))
for c, r in ((11, 12), (16, 11), (23, 13), (4, 15)):
    if T[r][c] in ("grass", "meadow", "road", "field"):
        T[r][c] = "ash" if T[r][c] != "road" else "road"
# reeds along the water
for r in range(R):
    for c in range(C):
        if T[r][c] == "reed_bank" and (c, r) not in occ and rng.random() < 0.45:
            add("reeds", c, r)
# rocks on the gorge sides
for _ in range(70):
    c, r = rng.randrange(C), rng.randrange(R)
    if T[r][c] in ("hill", "hill_high", "scree") and (c, r) not in occ and zone[r][c] == "":
        add(rng.choice(["rock_cluster", "boulder_big", "dead_tree", "rock_cluster"]), c, r)
# the ledge: a rock or two at its back
add("rock_cluster", 16, 4)

BLOCKERS = {k for k, v in json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "structure_kinds.json"),
                                          encoding="utf-8")).items() if k != "_doc" and v.get("blocks")}
taken = set()


def passable(c, r):
    if not (0 <= c < C and 0 <= r < R):
        return False
    if occ.get((c, r)) in ("bridge", "stone_bridge"):
        return True
    return T[r][c] not in ("mountain", "river", "thicket") and occ.get((c, r)) not in BLOCKERS


def snap(c, r):
    for d in range(0, 6):
        for dc in range(-d, d + 1):
            for dr in range(-d, d + 1):
                if max(abs(dc), abs(dr)) != d:
                    continue
                n = (c + dc, r + dr)
                if passable(*n) and n not in taken and occ.get(n) not in ("bridge", "stone_bridge"):
                    taken.add(n)
                    return list(n)
    raise SystemExit("no room near %d,%d" % (c, r))


# --- units  (yaw: 0 faces south, 3.1416 north, 1.5708 east, -1.5708 west)
EAST, WEST = 1.5708, -1.5708


def U(i, name, side, glb, c, r, hp, atk, move=5, yaw=None, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": snap(c, r),
         "yaw": yaw if yaw is not None else (WEST if side == "player" else EAST), "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


GV, GC, GX, GY = "unit_guanyu.glb", "unit_caocao.glb", "unit_xiahoudun.glb", "unit_yellowturban.glb"
P = [U("zhaoyun", "조운", "player", GX, 5, 13, 190, 44, move=7, troop="cavalry", yaw=EAST, traits_add=["ilsin"]),   # 장판: 아두를 품고 홀로 적진을 꿰뚫음
     U("zhangfei", "장비", "player", GV, RIVER_E + 1, BRIDGE_ROW, 185, 44, move=4, troop="halberd"),
     U("jianyong", "간옹", "player", GY, 16, 14, 100, 28, move=4, range=2, troop="strategist"),
     U("mizhu", "미축", "player", GX, 18, 13, 130, 30, troop="spear"),
     U("mifang", "미방", "player", GV, 15, 13, 120, 30, range=2, troop="bow"),
     U("shu_guard1", "유비군 호위병", "player", GX, 17, 12, 110, 26, troop="heavy"),
     U("shu_guard2", "유비군 호위병", "player", GX, 36, 12, 110, 26, troop="spear")]
E = []


def e(name, c, r, hp, atk, **kw):
    kw.setdefault("move", 4)
    E.append(U(kw.pop("id", "e%d" % len(E)), name, "enemy", kw.pop("glb", GC), c, r, hp, atk, **kw))


# 경산: 조조 and 허저 watch (hold until approached)
e("조조", 5, 5, 170, 36, id="caocao", hold=True, troop="cavalry", move=6)
e("허저", 6, 6, 185, 42, id="xuchu", hold=True, troop="heavy", glb=GX)
# the pursuit: 조순's 호표기 behind and around 조운
e("조순", 2, 13, 175, 40, id="caochun", troop="cavalry", move=6)
e("하후은", 8, 15, 140, 34, id="xiahouen", troop="cavalry", move=6)
for c, r in ((1, 11), (1, 15), (4, 10), (3, 16), (0, 13)):
    e("호표기", c, r, 100, 30, troop="cavalry", move=6)
# ahead on the road and at the pinch
e("순우도", 12, 13, 140, 34, id="chunyudao", troop="cavalry", move=6)
e("문빙", 21, 12, 165, 38, id="wenpin", troop="spear")
e("장합", 25, 14, 170, 40, id="zhanghe", troop="spear")
for c, r in ((22, 14), (20, 10)):
    e("조조군 창병", c, r, 90, 26, troop="spear", glb=GX)
# archers on the gorge sides
for c, r in ((13, 5), (15, 5), (17, 5)):
    e("조조군 궁병", c, r, 70, 24, range=2, troop="bow", glb=GV, hold=True)
for c, r in ((27, 18), (24, 9)):
    e("조조군 궁병", c, r, 70, 24, range=2, troop="bow", glb=GV, hold=True)

# --- checks
for u in P + E:
    c, r = u["tile"]
    if not passable(c, r) or occ.get((c, r)) in ("bridge",):
        raise SystemExit("unit %s on %s/%s" % (u["name"], T[r][c], occ.get((c, r))))
ids = [u["tile"][0] * 1000 + u["tile"][1] for u in P + E]
assert len(ids) == len(set(ids)), "units overlap"


def reach(start):
    seen, qq = {start}, [start]
    while qq:
        c, r = qq.pop()
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if n in seen or not passable(*n):
                continue
            hn = 0.05 if occ.get(n) == "bridge" else H[n[1]][n[0]]
            hc = 0.05 if occ.get((c, r)) == "bridge" else H[r][c]
            if abs(hn - hc) <= CLIMB:
                seen.add(n)
                qq.append(n)
    return seen


WIN = [RIVER_E + 1, 0, C - 1, R - 1]
zy = tuple(P[0]["tile"])
seen = reach(zy)
goal = [x for x in seen if WIN[0] <= x[0] <= WIN[2] and WIN[1] <= x[1] <= WIN[3]]
assert goal, "east bank unreachable from 조운"
for u in P + E:
    if tuple(u["tile"]) not in seen:
        raise SystemExit("unit %s at %s cannot reach 조운" % (u["name"], u["tile"]))
# the river really is a barrier: without the bridge the east bank is cut off
for b in bridge_cells:
    occ[b] = "_cut"
assert not any(x[0] > RIVER_E for x in reach(zy)), "river crossable without 장판교"
for b in bridge_cells:
    occ[b] = "bridge"
bad = [(c, r) for r in range(R) for c in range(C - 1) if 0.5 < abs(H[r][c] - H[r][c + 1]) < CLIFF
       and not {"mountain", "river"} & {T[r][c], T[r][c + 1]}]
assert not bad, bad
cliffs = sum(1 for r in range(R) for c in range(C - 1) if abs(H[r][c] - H[r][c + 1]) > CLIMB
             and not {"mountain", "river"} & {T[r][c], T[r][c + 1]})

# --- legend
CH = iter("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLNOPQRSTUVXYZ0123456789!#$%&()*+,-.:;<>?@[]^_{|}" + "".join(chr(i) for i in range(0xC0, 0x180)))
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

m = {"_doc": "장판파 추격전(208): 서→동 협곡. 서쪽 입구에서 호표기에 둘러싸인 조운이 피난길(초가·수레·불탄 터)을 따라 "
             "협곡 목(문빙)을 지나, 북→남 강 위 장판교(장비)를 건너 동쪽 강변에 닿으면 승리. 북쪽 벼랑에 궁병, 경산에 조조·허저, "
             "남쪽 개울과 갈대 강가.",
     "name": "장판파 추격전", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains",
     "objective": "조운이 아두를 품고 장판교를 건너 동쪽 강변에 닿으면 승리 / 조운 전사·14턴 초과 시 패배",
     "rules": {"time": {"start": "dusk", "cycle": True, "per_phase": 4}, "turn_limit": 14, "smooth_ground": True, "weather": "clear",
               "win": [{"type": "reach", "rect": WIN, "ids": ["zhaoyun"], "text": "승리! 조운이 아두를 품고 장판교를 건넜다"}],
               "lose": [{"type": "dead", "ids": ["zhaoyun"], "text": "패배 — 조운이 쓰러졌다"}],
               "timeout_text": "패배 — 조조군의 포위를 벗어나지 못했다"},
     "camera": {"focus": [12, 13], "zoom": 22},
     "field": {"legend": legend, "rows": rows},
     "structures": S, "units": P + E}
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "objective": {
  "block": {
   "ids": [
    "zhaoyun"
   ],
   "rect": [
    33,
    0,
    39,
    27
   ]
  },
  "kill": [
   "zhaoyun"
  ]
 },
 "groups": [
  {
   "id": "hq",
   "name": "조조 본진",
   "units": [
    "caocao",
    "xuchu"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "chase",
   "name": "호표기 추격대",
   "units": [
    "caochun",
    "xiahouen",
    "e4",
    "e5",
    "e6",
    "e7",
    "e8"
   ],
   "order": "pursue",
   "target": "zhaoyun"
  },
  {
   "id": "block",
   "name": "장판 길목",
   "units": [
    "chunyudao",
    "wenpin",
    "zhanghe",
    "e12",
    "e13"
   ],
   "order": "block"
  },
  {
   "id": "ridge",
   "name": "북쪽 궁병",
   "units": [
    "e14",
    "e15",
    "e16"
   ],
   "order": "hold"
  },
  {
   "id": "bridge",
   "name": "다리목 궁병",
   "units": [
    "e17",
    "e18"
   ],
   "order": "guard",
   "radius": 2
  }
 ]
}
m["rules"]["ai"] = ENEMY_AI
json.dump(m, open(os.path.join(os.path.dirname(__file__), "..", "data", "maps", "changban.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)
print("size", C, "x", R, "structures", len(S), "units", len(P), "+", len(E), "cliff edges", cliffs, "legend", len(legend))
print("bridge", bridge_cells, "small bridge", SMALL_BRIDGE, "win rect", WIN, "east-bank cells reachable", len(goal))
digits = {i * 0.25: ".123456789ABCDEFGH"[i] for i in range(18)}
um = {tuple(u["tile"]): ("Z" if u["id"] == "zhaoyun" else "P" if u["side"] == "player" else "e") for u in P + E}
for r in range(R):
    print("".join(um.get((c, r)) or ("M" if T[r][c] == "mountain" else "#" if occ.get((c, r)) == "bridge" else
                  "~" if T[r][c] == "river" else "=" if T[r][c] == "road" else
                  "/" if T[r][c] == "ramp" else digits.get(round(H[r][c], 2), "?")) for c in range(C)))
