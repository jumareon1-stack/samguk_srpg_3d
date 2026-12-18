# -*- coding: utf-8 -*-
"""Generates data/maps/wancheng_night.json — 완성 야습 (197): 조조 must escape the burning city at night.

장수 has revolted. His troops pour in through the broken north gate and the west gate; the city is a maze of
houses, alleys and a few avenues, several houses already burning. 조조 starts in the 관아 compound (north-west).
Escape = reach the open ground south of the city wall:
  남문 (south-east, open 2-tile gate)   the obvious way; two archer towers on the wall cover it.
  무너진 성벽 (south-west breach)        cost 2, guarded by a blocking squad and wall archers.
  동문 (closed gate, 150)               break it and run down the outside of the east wall.
Night: bows lose 1 range, so wall archers only bite from the towers (+1) or point blank.
Run: python tools/gen_wancheng_night.py   (prints an ASCII preview; checks units and the escape route)
"""
import json
import os
import random

C, R = 36, 34
CLIMB = 0.65
rng = random.Random(197)

TER = {"g": ("grass", 0.0), "r": ("road", 0.0), "p": ("plaza", 0.0), "v": ("village", 0.0),
       "f": ("field", 0.0), "F": ("forest", 0.0)}
T = [["g"] * C for _ in range(R)]


def fill(c0, r0, c1, r1, ch):
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            T[r][c] = ch


# ---------------------------------------------------------------- terrain
W0, W1, N0, S1 = 1, 34, 1, 29                 # wall ring: cols 1..34, rows 1..29
fill(W0, N0, W1, S1, "v")                    # inside: packed village ground
fill(2, 2, 33, 2, "r"); fill(2, 28, 33, 28, "r"); fill(2, 2, 2, 28, "r"); fill(33, 2, 33, 28, "r")   # ring lanes
for r in (8, 15, 22):
    fill(2, r, 33, r, "r")                   # east-west streets (15: west gate -> east gate)
fill(17, 0, 18, 28, "r")                     # main avenue from the north gate
fill(6, 2, 6, 28, "r"); fill(12, 9, 12, 28, "r"); fill(25, 8, 26, 29, "r"); fill(30, 2, 30, 28, "r")
fill(7, 3, 15, 7, "p")                       # 관아 compound
fill(19, 16, 24, 21, "p")                    # market square
# outside: north strip, east/west margins, the south fields
fill(17, 0, 18, 0, "r")
fill(0, 30, 35, 33, "g")
fill(25, 29, 26, 33, "r"); fill(8, 29, 8, 31, "r")
fill(2, 31, 6, 33, "f"); fill(11, 31, 15, 33, "f"); fill(29, 32, 33, 33, "F"); fill(19, 32, 21, 33, "F")
fill(0, 15, 0, 15, "r"); fill(35, 15, 35, 15, "r")

# ---------------------------------------------------------------- structures
S, occ = [], {}


def add(kind, c, r, w=1, h=1, **kw):
    cells = [(c + i, r + j) for i in range(w) for j in range(h)]
    for x in cells:
        if x in occ or not (0 <= x[0] < C and 0 <= x[1] < R):
            return False
    for x in cells:
        occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)
    return True


def must(kind, c, r, w=1, h=1, **kw):
    if not add(kind, c, r, w, h, **kw):
        raise SystemExit("overlap %s at %d,%d with %s" % (kind, c, r, occ.get((c, r))))


# wall ring with gates, towers, breach
special = {(17, N0): ("gate2", {}),                                   # 북문: 장수군이 부수고 들어옴
           (25, S1): ("gate2", {}),                                   # 남문: 열려 있음 (탈출로)
           (23, S1): ("archer_tower", {}), (28, S1): ("archer_tower", {}),
           (8, S1): ("wall_breach", {}),                              # 남서 무너진 성벽
           (W0, 15): ("gate", {"rot": 90}),                           # 서문: 열림 (장수군 진입)
           (W1, 15): ("gate_closed", {"rot": 90, "label": "동문", "hp": 150})}
skip = {(18, N0), (26, S1)}
for c in range(W0, W1 + 1):
    for r in (N0, S1):
        if (c, r) in skip:
            continue
        if (c, r) in ((W0, N0), (W1, N0), (W0, S1), (W1, S1)):
            must("wall_corner", c, r)
        elif (c, r) in special:
            k, kw = special[(c, r)]
            must(k, c, r, 2 if k.startswith("gate2") else 1, 1, **kw)
        else:
            must("wall", c, r)
for r in range(N0 + 1, S1):
    for c in (W0, W1):
        if (c, r) in special:
            k, kw = special[(c, r)]
            must(k, c, r, **kw)
        else:
            must("wall", c, r, rot=90)
# stairs up to the wall walks (inside, against the wall)
for c, r, rot in ((5, 2, 0), (28, 2, 0), (20, 2, 0), (2, 6, 90), (2, 24, 90), (33, 10, -90), (33, 23, -90),
                  (22, 28, 180), (29, 28, 180), (11, 28, 180)):
    must("stairs", c, r, rot=rot)

# 관아 compound (조조's quarters): 정무소, 관청, 병영, lanterns, banners
must("govt_hall", 10, 3, 2, 1); must("office", 8, 3); must("office", 13, 3); must("barracks", 14, 5, 2, 1)
must("horse_rail", 7, 6); must("well", 15, 3)
for c, r in ((9, 5), (12, 5)):
    must("lantern", c, r)
must("banner_cao", 8, 5); must("banner_cao", 13, 5)
must("paifang", 11, 7)
for c in range(7, 16):
    if c != 11:
        add("wall_low", c, 7, edge="S")
# market square
for c, r in ((20, 17), (23, 17), (20, 20), (23, 20)):
    must("market_stall", c, r)
must("well", 21, 19); must("lantern", 19, 16); must("lantern", 24, 16); must("lantern", 19, 21); must("lantern", 24, 21)
must("burnt_ruin", 22, 18)
# street lanterns, barricades (half the road, never the whole width), fires
for c, r in ((16, 8), (19, 8), (16, 15), (19, 15), (24, 22), (27, 22), (5, 15), (7, 22), (29, 8), (31, 15),
             (24, 27), (27, 27)):
    add("lantern", c, r)
for c, r in ((17, 12), (18, 19), (25, 24), (12, 18), (6, 25), (30, 11), (9, 22), (21, 15), (14, 22), (3, 15)):
    add("barricade", c, r)
for c, r in ((17, 5), (4, 15), (10, 15), (22, 8), (31, 22)):
    add("burnt_ruin", c, r)
for c, r in ((17, 0), (18, 0)):
    pass

STREET = set((c, r) for r in range(R) for c in range(C) if T[r][c] in ("r", "p"))
# houses: a grid of single buildings with one-cell alleys between them, inside every city block
def house_kind(c, r):
    near_fire = r <= 13 or c <= 10                      # the revolt started north and west
    x = rng.random()
    if x < (0.12 if near_fire else 0.03):
        return "house_burning"
    if c in (16, 19) or r in (14, 16, 21, 23):          # fronting the avenues: shops and inns
        return rng.choice(["shophouse", "shophouse", "inn", "house", "market_stall"])
    if c <= 5 or r >= 25:
        return rng.choice(["hut_thatch", "minga", "minga", "hut_thatch", "house"])
    return rng.choice(["house", "minga", "minga", "house", "shophouse", "inn"])


for r in range(3, 28):
    for c in range(3, 33):
        if T[r][c] != "v" or (c, r) in occ:
            continue
        if c % 2 == 0 or r % 2 == 0 or rng.random() < 0.12:
            continue
        add(house_kind(c, r), c, r)
# yard clutter in a few alleys
for _ in range(14):
    c, r = rng.randrange(3, 33), rng.randrange(3, 28)
    if T[r][c] == "v" and (c, r) not in occ:
        add(rng.choice(["hay", "supply_cart", "hay", "supplies"]), c, r)
# outside: the south road and fields, trees, the scattered camp of the revolt in the north
for c, r in ((3, 30), (14, 30), (32, 31), (22, 31), (35, 25)):
    add("dead_tree", c, r)
add("burnt_ruin", 29, 30); add("hay", 4, 32); add("scarecrow", 13, 32); add("campfire", 15, 0); add("campfire", 21, 0)

# ---------------------------------------------------------------- passability (mirrors BattleGrid)
KINDS = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "structure_kinds.json"), encoding="utf-8"))
TT = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "terrain_types.json"), encoding="utf-8"))
PASS = [[TT[TER[T[r][c]][0]]["pass"] for c in range(C)] for r in range(R)]
H = [[TER[T[r][c]][1] for c in range(C)] for r in range(R)]
for s in S:
    k = KINDS[s["kind"]]
    w, h = k.get("size", [1, 1])
    if int(round(s.get("rot", 0) / 90)) % 2:
        w, h = h, w
    for i in range(w):
        for j in range(h):
            c, r = s["cell"][0] + i, s["cell"][1] + j
            assert occ.get((c, r)) == s["kind"], (s, occ.get((c, r)))
            if k.get("blocks"):
                PASS[r][c] = False
            if k.get("bridge") or k.get("passage"):
                PASS[r][c] = True
            if "stand_h" in k:
                H[r][c] = k["stand_h"]


def passable(c, r):
    return 0 <= c < C and 0 <= r < R and PASS[r][c]


def reach(start):
    seen, q = {start}, [start]
    while q:
        c, r = q.pop()
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if n not in seen and passable(*n) and abs(H[n[1]][n[0]] - H[r][c]) <= CLIMB:
                seen.add(n)
                q.append(n)
    return seen


STAND = ("wall", "stairs", "archer_tower", "wall_breach", "gate", "gate2")
taken = set()


def snap(c, r):
    """nearest passable cell free of any structure (wall tops / towers allowed), spiralling out"""
    for d in range(0, 5):
        for dc in range(-d, d + 1):
            for dr in range(-d, d + 1):
                if max(abs(dc), abs(dr)) != d:
                    continue
                n = (c + dc, r + dr)
                if passable(*n) and n not in taken and occ.get(n) in (None,) + STAND:
                    taken.add(n)
                    return list(n)
    raise SystemExit("no room near %d,%d" % (c, r))


# ---------------------------------------------------------------- units
def U(i, name, side, glb, c, r, hp, atk, move=5, yaw=None, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": snap(c, r),
         "yaw": yaw if yaw is not None else 0.0, "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


GV, GC, GX, YT = "unit_guanyu.glb", "unit_caocao.glb", "unit_xiahoudun.glb", "unit_yellowturban.glb"
N, SO = 3.1416, 0.0                     # yaw: face north / face south
P = [U("caocao", "조조", "player", GC, 10, 5, 150, 34, move=6, troop="cavalry"),
     U("dianwei", "전위", "player", GX, 14, 7, 190, 44, move=4, troop="heavy", yaw=N),
     U("caoang", "조앙", "player", GC, 9, 6, 120, 30, move=6, troop="cavalry"),
     U("caoanmin", "조안민", "player", GX, 12, 6, 100, 28, troop="spear"),
     U("cao_guard1", "친위대", "player", GX, 8, 7, 100, 26, troop="spear"),
     U("cao_guard2", "친위대", "player", GV, 13, 6, 90, 24, range=2, troop="bow"),
     U("yujin", "우금", "player", GX, 12, 20, 150, 36, troop="spear"),
     U("yujin_bow", "우금 궁병대", "player", GV, 12, 21, 90, 24, range=2, troop="bow"),
     U("yujin_inf", "우금 보병대", "player", GX, 13, 22, 110, 26, troop="halberd")]
E = []


def e(name, c, r, hp, atk, yaw=N, **kw):
    kw.setdefault("move", 4)
    E.append(U(kw.pop("id", "e%d" % len(E)), name, "enemy", kw.pop("glb", YT), c, r, hp, atk, yaw=yaw, **kw))


# leaders: 장수 storms in through the north gate, 가후 watches from the wall, 호거아 cuts in from the west
e("장수", 18, 0, 180, 40, id="zhangxiu", boss=True, hold=False, move=6, troop="cavalry", glb=GC, yaw=SO)
e("가후", 20, 1, 110, 32, id="jiaxu", hold=True, range=2, troop="strategist", glb="", yaw=SO, move=3)
e("호거아", 3, 13, 160, 40, id="huchuer", move=5, troop="halberd", glb=GX, yaw=SO)
# the flood through the north gate
e("장수군 기병", 17, 2, 100, 30, move=6, troop="cavalry", glb=GC, yaw=SO)
e("장수군", 18, 3, 90, 26, troop="spear", yaw=SO)
e("장수군", 16, 0, 90, 26, troop="spear", yaw=SO)
e("장수군 궁병", 22, 2, 70, 22, range=2, troop="bow", glb=GV, yaw=SO)
# the west gate
e("장수군 기병", 0, 15, 100, 30, move=6, troop="cavalry", glb=GC, yaw=SO)
e("장수군 중보병", 2, 16, 120, 28, troop="heavy", yaw=SO)
e("장수군", 4, 9, 90, 26, troop="spear", yaw=SO)
# blocking squads at the crossroads (hold)
for c, r, t in ((17, 15, "heavy"), (18, 15, "spear"), (25, 22, "heavy"), (26, 22, "spear"), (6, 22, "heavy"),
                (30, 22, "spear")):
    e("차단대", c, r, 120 if t == "heavy" else 95, 28, troop=t, hold=True)
# men loose in the streets
for c, r in ((22, 9), (27, 13), (9, 17), (33, 18), (20, 25), (15, 26)):
    e("장수군", c, r, 90, 26, troop="spear")
e("장수군 궁병", 28, 18, 70, 22, range=2, troop="bow", glb=GV)
e("장수군 궁병", 8, 19, 70, 22, range=2, troop="bow", glb=GV)
# the south: tower archers over the gate, wall archers, gate and breach guards
e("성루 궁수", 23, 29, 70, 22, range=2, troop="bow", glb=GV, hold=True, yaw=N)
e("성루 궁수", 28, 29, 70, 22, range=2, troop="bow", glb=GV, hold=True, yaw=N)
e("성벽 궁수", 13, 29, 65, 20, range=2, troop="bow", glb=GV, hold=True)
e("성벽 궁수", 34, 21, 65, 20, range=2, troop="bow", glb=GV, hold=True)
e("성벽 궁수", 1, 22, 65, 20, range=2, troop="bow", glb=GV, hold=True)
e("남문 수비", 25, 26, 130, 30, troop="heavy", hold=True)
e("남문 수비", 26, 30, 100, 28, troop="spear", hold=True, yaw=N)
e("성벽 수비", 8, 28, 110, 28, troop="heavy", hold=True)

# ---------------------------------------------------------------- checks
WIN = [0, 30, C - 1, R - 1]
ids = set()
for u in P + E:
    c, r = u["tile"]
    assert u["id"] not in ids, u["id"]
    ids.add(u["id"])
    if not passable(c, r):
        raise SystemExit("unit %s on blocked %s/%s" % (u["name"], T[r][c], occ.get((c, r))))
start = tuple(P[0]["tile"])
seen = reach(start)
win_cells = [(c, r) for r in range(WIN[1], WIN[3] + 1) for c in range(WIN[0], WIN[2] + 1) if (c, r) in seen]
assert win_cells, "no escape route"
for u in P + E:
    if tuple(u["tile"]) not in seen:
        raise SystemExit("unit %s at %s cannot reach 조조" % (u["name"], u["tile"]))


def bfs_dist(start, goal_rect):
    dist, q = {start: 0}, [start]
    for x in q:
        if goal_rect[0] <= x[0] <= goal_rect[2] and goal_rect[1] <= x[1] <= goal_rect[3]:
            return dist[x], x
        c, r = x
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if n not in dist and passable(*n) and abs(H[n[1]][n[0]] - H[r][c]) <= CLIMB:
                dist[n] = dist[x] + 1
                q.append(n)
    return None, None


d, at = bfs_dist(start, WIN)
print("shortest escape: %d steps to %s (조조 move 6 -> %.1f turns unopposed)" % (d, at, d / 6))

# ---------------------------------------------------------------- write
legend = {ch: [t, h] for ch, (t, h) in TER.items()}
m = {"_doc": "완성 야습(197): 장수가 반란을 일으킨 밤, 불타는 완성 시가지에서 조조가 관아를 빠져나와 남쪽 성 밖으로 탈출해야 한다 "
             "— 열린 남문(성루 궁수 둘), 남서 무너진 성벽, 닫힌 동문(부수면 성 밖 동쪽 길) 세 갈래.",
     "name": "완성 야습", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains",
     "objective": "조조를 남쪽 성 밖으로 탈출시켜라 / 조조 퇴각 또는 10턴 초과 시 패배",
     "rules": {"time": {"start": "night", "cycle": True, "per_phase": 4}, "weather": "night", "turn_limit": 10,
               "win": [{"type": "reach", "rect": WIN, "ids": ["caocao"], "text": "승리! 조조가 완성을 빠져나갔다"}],
               "lose": [{"type": "dead", "ids": ["caocao"], "text": "패배 — 조조가 완성에서 쓰러졌다"}],
               "timeout_text": "시간 초과 — 장수군에 포위되어 조조가 빠져나가지 못했다"},
     "camera": {"focus": [14, 10], "zoom": 26},
     "field": {"legend": legend, "rows": ["".join(row) for row in T]},
     "structures": S, "units": P + E}
out = os.path.join(os.path.dirname(__file__), "..", "data", "maps", "wancheng_night.json")
json.dump(m, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("structures", len(S), "units", len(P), "+", len(E), "win cells reachable", len(win_cells))

# ---------------------------------------------------------------- ASCII preview
SYM = {"wall": "#", "wall_corner": "O", "gate": "G", "gate2": "G", "gate_closed": "X", "archer_tower": "T",
       "wall_breach": "%", "stairs": "s", "house_burning": "*", "barricade": "x", "lantern": "'", "govt_hall": "A",
       "office": "A", "barracks": "A", "paifang": "^", "well": "o", "market_stall": "m", "burnt_ruin": ","}
pos = {tuple(u["tile"]): ("@" if u["id"] == "caocao" else "P" if u["side"] == "player" else
                          "B" if u.get("boss") else "e") for u in P + E}
print("legend: @조조 P아군 e적 B장수 #성벽 G성문 X닫힌문 T궁수탑 %%붕괴 s계단 *불타는집 H건물 x방책 A관아")
for r in range(R):
    row = ""
    for c in range(C):
        if (c, r) in pos:
            row += pos[(c, r)]
        elif (c, r) in occ:
            k = occ[(c, r)]
            row += SYM.get(k, "H" if KINDS[k].get("blocks") else ".")
        else:
            row += {"r": "=", "p": "+", "v": " ", "g": ".", "f": "\"", "F": "♣"}[T[r][c]]
    print(row)
