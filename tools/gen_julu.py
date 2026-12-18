# -*- coding: utf-8 -*-
"""Generates data/maps/julu_fortress.json — 거록성 공략전: a city of nested walls.

Rings, outside in: 옹성(barbican) -> 외성 -> 중성 -> 내성 -> 궁성. Five closed gates on the main
avenue must be broken in turn; side gates and one-way posterns (inside -> out) make flanks.
Run: python tools/gen_julu.py
"""
import json
import os

C, R = 40, 50
g = [['g'] * C for _ in range(R)]
S = []
occ = {}


def fill(c0, r0, c1, r1, ch):
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            g[r][c] = ch


def add(kind, c, r, w=1, h=1, **kw):
    cells = [(c + i, r + j) for i in range(w) for j in range(h)]
    for x in cells:
        if x in occ:
            raise SystemExit("overlap %s at %s with %s" % (kind, x, occ[x]))
    for x in cells:
        occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)


def try_add(kind, c, r, w=1, h=1, **kw):
    if all((c + i, r + j) not in occ for i in range(w) for j in range(h)):
        add(kind, c, r, w, h, **kw)


def ring(c0, r0, c1, r1, special):
    """Wall rectangle; `special` maps cells to (kind, extra) for gates / towers / posterns."""
    skip = set()
    for (c, r), (k, kw) in special.items():
        if k.startswith("gate2"):
            skip.add((c + 1, r))
    for c in range(c0, c1 + 1):
        for r in (r0, r1):
            if (c, r) in skip:
                continue
            if (c, r) in ((c0, r0), (c1, r0), (c0, r1), (c1, r1)):
                add("wall_corner", c, r)
            elif (c, r) in special:
                k, kw = special[(c, r)]
                add(k, c, r, 2 if k.startswith("gate2") else 1, 1, **kw)
            else:
                add("wall", c, r)
    for r in range(r0 + 1, r1):
        for c in (c0, c1):
            if (c, r) in special:
                k, kw = special[(c, r)]
                add(k, c, r, rot=90, **kw)
            else:
                add("wall", c, r, rot=90)


# ---------------------------------------------------------------- terrain
fill(0, 0, 39, 2, 'F'); fill(0, 0, 5, 2, 'M'); fill(34, 0, 39, 2, 'M')
fill(3, 4, 36, 38, 'e')                                   # inside the outer wall: packed earth
fill(19, 4, 20, 49, 'p')                                  # main avenue (paving) north-south
fill(4, 34, 35, 34, 'p'); fill(9, 13, 30, 13, 'p'); fill(4, 21, 35, 21, 'p')
fill(16, 18, 22, 22, 'p')                                 # palace court
fill(4, 23, 7, 30, 'y')                                   # training ground (sand)
fill(2, 3, 37, 3, 'F')
fill(2, 3, 2, 42, 'm'); fill(37, 3, 37, 42, 'm'); fill(2, 42, 37, 42, 'm')   # moat
fill(0, 3, 1, 49, 'F'); fill(38, 3, 39, 49, 'F')
fill(16, 39, 22, 41, 'e')                                 # barbican yard
fill(3, 43, 15, 49, 'c'); fill(23, 43, 36, 46, 'f'); fill(24, 47, 36, 49, 'g')
fill(19, 43, 20, 49, 'r')

# ---------------------------------------------------------------- walls and gates
G = lambda label, hp: ("gate_closed", {"label": label, "hp": hp})          # 1-tile side gates
G2 = lambda label, hp: ("gate2_closed", {"label": label, "hp": hp})       # 2-tile main gates
T = ("archer_tower", {})
ring(3, 4, 36, 38, {(19, 38): G2("외성 남문", 200), (17, 38): T, (21, 38): T,
                    (3, 21): G("외성 서문", 140), (36, 21): G("외성 동문", 140),
                    (3, 30): ("postern", {"exit": "W"}), (36, 12): ("postern", {"exit": "E"}),
                    (9, 38): ("wall_half", {}), (29, 38): ("wall_breach", {})})
# barbican (옹성): a walled yard in front of the south gate, its own gate first
for c in range(16, 23):
    if c == 20:
        continue
    if c == 19:
        add("gate2_closed", c, 41, 2, 1, label="옹성문", hp=160)
    elif c in (16, 22):
        add("wall_corner", c, 41)
    else:
        add("wall", c, 41)
for r in (39, 40):
    add("wall", 16, r, rot=90); add("wall", 22, r, rot=90)
ring(8, 10, 31, 31, {(19, 31): G2("중성문", 220), (17, 31): T, (21, 31): T,
                     (8, 26): ("postern", {"exit": "W"}), (31, 16): ("postern", {"exit": "E"}),
                     (8, 19): ("wall_breach", {}), (14, 10): ("wall_half", {})})
ring(12, 15, 27, 27, {(19, 27): G2("내성문", 240), (17, 27): T, (21, 27): T, (12, 21): G("내성 서문", 170),
                      (27, 23): ("wall_half", {})})
ring(15, 17, 24, 24, {(19, 24): G2("궁문", 260)})
# bridges over the moat, stairs up to the wall walks (inside each ring, next to the towers)
add("bridge", 19, 42); add("bridge", 20, 42); add("bridge", 2, 21); add("bridge", 37, 21)
for c in (16, 22):
    add("stairs", c, 37, rot=180); add("stairs", c, 30, rot=180); add("stairs", c, 26, rot=180)
# stairs on every side of every ring (inside), so troops can always reach the wall walks
for c, r, rot in ((10, 5, 0), (28, 5, 0), (4, 10, 90), (35, 30, -90),           # 외성
                  (12, 11, 0), (25, 11, 0), (9, 21, 90), (30, 21, -90),          # 중성
                  (16, 16, 0), (23, 16, 0), (13, 23, 90), (26, 21, -90),         # 내성
                  (16, 23, 180), (22, 23, 180)):                                 # 궁성
    add("stairs", c, r, rot=rot)
# assault: two more bridges over the moat, a scaling ladder against the outer south wall
add("bridge", 9, 42); add("bridge", 29, 42); add("ladder_assault", 12, 39)

# ---------------------------------------------------------------- districts
# palace
add("palace", 18, 18, 3, 2)
for c, r in ((17, 21), (21, 21), (17, 23), (21, 23)): add("lantern", c, r)
add("paifang", 19, 22)
add("pagoda", 16, 18); add("pagoda", 23, 18); add("pavilion", 22, 22); add("well", 16, 22)
# inner band (between 내성 and 궁성)
for c, r in ((13, 16), (13, 18), (26, 16), (26, 18)): add("office", c, r)
add("library", 13, 24); add("library", 26, 24); add("stele", 17, 25); add("stele", 21, 25)
add("shrine", 14, 26); add("granary", 25, 26); add("lantern", 18, 26); add("lantern", 20, 26)
# middle band (between 중성 and 내성): administration
add("govt_hall", 10, 11, 2, 1); add("govt_hall", 27, 11, 2, 1); add("office", 14, 11); add("office", 24, 11)
add("library", 16, 12); add("library", 22, 12); add("paifang", 19, 14)
add("barracks", 9, 16, 1, 2, rot=90); add("barracks", 29, 18, 1, 2, rot=90)
add("supplies", 10, 23); add("supplies", 29, 24); add("war_drum", 10, 28); add("granary", 29, 28)
add("shophouse", 14, 29); add("inn", 24, 29); add("minga", 11, 29); add("minga", 27, 29)
add("barricade", 18, 29); add("barricade", 20, 29)
# outer north: stores and beacon
for c in (6, 8, 10): add("granary", c, 6)
add("supplies", 13, 6); add("supply_cart", 15, 7); add("beacon_tower", 33, 6); add("horse_rail", 24, 7)
add("barracks", 27, 6, 2, 1); add("weapon_rack", 30, 7)
# outer west: training ground (y)
for c, r in ((5, 24), (5, 26), (6, 28)): add("training_dummy", c, r)
add("archery_target", 4, 23); add("archery_target", 4, 25); add("weapon_rack", 7, 24)
add("barracks", 4, 14, 1, 2, rot=90); add("horse_rail", 6, 18); add("war_drum", 7, 29)
# outer east: residential
for c, r in ((33, 9), (35, 9), (33, 15), (35, 17), (33, 24), (35, 26), (33, 28)): add("minga", c, r)
add("well", 34, 19); add("shrine", 35, 23); add("hut_thatch", 35, 31); add("scarecrow", 34, 30)
# outer south: market streets (시가전)
shops = [(5, 33, "shophouse"), (7, 33, "minga"), (9, 33, "inn"), (11, 33, "house"), (13, 33, "shophouse"),
         (15, 33, "market_stall"), (23, 33, "market_stall"), (25, 33, "shophouse"), (27, 33, "house_burning"),
         (29, 33, "inn"), (31, 33, "minga"), (33, 33, "shophouse"),
         (5, 36, "minga"), (8, 36, "house"), (11, 36, "shophouse"), (14, 36, "house_burning"),
         (24, 36, "minga"), (27, 36, "shophouse"), (30, 36, "house"), (33, 36, "inn"),
         (6, 32, "library"), (12, 32, "minga"), (27, 32, "minga"), (32, 32, "govt_hall")]
for c, r, k in shops:
    if k == "govt_hall":
        add(k, c, r, 2, 1)
    else:
        add(k, c, r)
for c, r in ((18, 35), (20, 33), (10, 34), (28, 34), (6, 37), (33, 37)): try_add("barricade", c, r)
for c, r in ((22, 35), (16, 34), (24, 32)): add("burnt_ruin", c, r)
add("supplies", 17, 36); add("well", 21, 36)
# barbican yard and outside: Cao siege camp
add("lantern", 17, 39); add("lantern", 21, 39)
for c, r in ((5, 45), (8, 45), (5, 48), (11, 48), (14, 46)): add("tent_cao", c, r)
add("command_tent", 9, 47); add("siege_ram", 17, 44); add("catapult", 14, 43); add("catapult", 24, 43)
add("siege_tower", 22, 45); add("siege_ladder", 12, 44); add("supply_cart", 7, 47); add("war_drum", 16, 47)
add("watchtower", 4, 43); add("watchtower", 34, 44); add("weapon_rack", 13, 48)
for c in (15, 16, 17): add("barricade", c, 46)
for c in range(4, 15): add("palisade", c, 49, edge="S")
add("banner_cao", 18, 45); add("banner_cao", 20, 45); add("banner_cao", 10, 44)
add("tomb_mound", 30, 48); add("dead_tree", 27, 47); add("boulder_big", 36, 48)

# ---------------------------------------------------------------- units
def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": [c, r], "yaw": 3.1416 if side == "player" else 0.0,
         "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


YT = "unit_yellowturban.glb"
units = [
    U("caocao", "조조", "player", "unit_caocao.glb", 19, 47, 150, 36),
    U("xiahoudun", "하후돈", "player", "unit_xiahoudun.glb", 18, 44, 150, 40),
    U("guanyu", "관우", "player", "unit_guanyu.glb", 21, 44, 160, 42),
    U("xiahouyuan", "하후연", "player", "unit_xiahoudun.glb", 20, 47, 120, 32, range=2),
    U("caoren", "조인", "player", "unit_caocao.glb", 18, 48, 160, 30),
    U("ram", "충차대", "player", "unit_caocao.glb", 19, 45, 110, 22, move=4, siege=3.0),
]
E = []
def e(name, c, r, hp, atk, **kw):
    E.append(U("e%d" % len(E), name, "enemy", YT, c, r, hp, atk, move=kw.pop("move", 4), **kw))
# towers (archers), gate guards
for c, r in ((17, 38), (21, 38)): e("성루 궁수", c, r, 55, 18, range=2, hold=True)
for c, r in ((17, 31), (21, 31)): e("성루 궁수", c, r, 60, 20, range=2, hold=True)
for c, r in ((17, 27), (21, 27)): e("성루 궁수", c, r, 65, 22, range=2, hold=True)
e("옹성 수비", 18, 40, 70, 20, hold=True); e("옹성 수비", 20, 40, 70, 20, hold=True)
# troops on the wall walks
for c, r in ((13, 38), (25, 38), (12, 31), (26, 31), (15, 27), (24, 27), (3, 25), (36, 16)): e("성벽 수비", c, r, 65, 20, hold=True)
# outer city streets
for c, r in ((19, 36), (12, 35), (26, 35), (9, 32), (30, 32), (22, 34)): e("황건적", c, r, 65, 20)
e("황건 궁수", 15, 35, 50, 18, range=2); e("황건 궁수", 25, 34, 50, 18, range=2)
# sally parties by the posterns and the training ground
e("돌격대", 4, 31, 70, 22); e("돌격대", 35, 13, 70, 22); e("교관", 6, 25, 80, 24); e("돌격대", 9, 27, 70, 22)
# middle band, inner band
for c, r in ((19, 30), (15, 28), (23, 28), (19, 12), (11, 14), (28, 15)): e("황건 정병", c, r, 80, 24)
e("황건 궁수", 13, 28, 55, 20, range=2); e("황건 궁수", 25, 28, 55, 20, range=2)
for c, r in ((19, 26), (14, 20), (25, 20)): e("황건 친위", c, r, 90, 26, hold=True)
# palace
e("장각", 19, 20, 160, 30, boss=True, hold=True, move=3)
e("장보", 17, 20, 110, 26, hold=True); e("장량", 21, 20, 110, 26, hold=True)

for u in units + E:
    k = occ.get(tuple(u["tile"]))
    if k and k not in ("archer_tower", "stairs", "training_dummy", "bridge", "wall", "wall_half", "wall_breach", "ladder_assault"):
        raise SystemExit("unit %s on %s" % (u["name"], k))

m = {"_doc": "거록성 공략전: 옹성·외성·중성·내성·궁성의 다중 성곽 도시. 정면 성문 5개(옹성문→외성 남문→중성문→내성문→궁문)를 "
             "차례로 부숴야 하며, 성문 하나를 부술 때마다 제한 턴 +3. 성루 궁수탑(사거리 +1), 성 안→밖으로만 열리는 샛길, "
             "훈련장·병영·서고·정무소·관청·민가·상가·객잔 등 시가전 구역.",
     "name": "거록성 공략전", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains",
     "objective": "궁성의 장각 격파 (성문을 부숴 길을 연다) / 제한 턴 초과·조조 퇴각 시 패배",
     "rules": {"turn_limit": 16, "gate_bonus": 3},
     "camera": {"focus": [19, 44], "zoom": 24},
     "field": {"legend": {"g": ["grass", 0.0], "F": ["forest", 0.0], "M": ["mountain", 0.7], "e": ["road", 0.0],
                          "p": ["plaza", 0.0], "y": ["sand", 0.0], "m": ["moat", -0.3], "c": ["camp", 0.0],
                          "f": ["field", 0.0], "r": ["road", 0.0]},
               "rows": [''.join(r) for r in g]},
     "structures": S, "units": units + E}
out = os.path.join(os.path.dirname(__file__), "..", "data", "maps", "julu_fortress.json")
json.dump(m, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("structures", len(S), "enemies", len(E))
