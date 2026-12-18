# -*- coding: utf-8 -*-
"""Generates data/maps/hulao_pass.json — 호뢰관 공략전: a fortified pass between mountains.

Two pass walls span the valley wall-to-cliff: the outer wall (half-collapsed section you can scramble
up, a scaling ladder, archer towers, gate) and the main pass (gate between two archer towers, a
broken-through section by the east cliff). Stairs inside each wall lead up to the wall walks.
Run: python tools/gen_hulao.py
"""
import json
import math
import os

C, R = 30, 38
g = [['g'] * C for _ in range(R)]
S = []
occ = {}


def add(kind, c, r, w=1, h=1, **kw):
    cells = [(c + i, r + j) for i in range(w) for j in range(h)]
    for x in cells:
        if x in occ:
            raise SystemExit("overlap %s at %s with %s" % (kind, x, occ[x]))
        if g[x[1]][x[0]] == 'M':
            raise SystemExit("%s on mountain at %s" % (kind, x))
    for x in cells:
        occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)


# valley edges: cliffs close in at the two walls, open out to the south
def edges(r):
    if r in (14, 24):
        return 9, 20
    w = 8.6 + 0.9 * math.sin(r * 0.9) - (max(r - 27, 0) * 0.45)
    e = 20.4 - 0.9 * math.sin(r * 0.7 + 1.3) + (max(r - 27, 0) * 0.45)
    return max(int(round(w)), 2), min(int(round(e)), 27)


for r in range(R):
    lo, hi = edges(r)
    for c in range(C):
        if c < lo or c > hi:
            g[r][c] = 'M'
        elif c in (lo, hi) and r not in (14, 24):
            g[r][c] = 'h'
    for c in range(lo + 1, hi):
        if r <= 13:
            g[r][c] = 'e'
for r in range(R):
    lo, hi = edges(r)
    for c in (14, 15):
        if lo < c < hi:
            g[r][c] = 'r'
for c in range(10, 20):
    g[19][c] = 'w'                                    # mountain stream across the killing ground
for r, c in ((17, 11), (17, 12), (21, 17), (21, 18), (22, 18)):
    g[r][c] = 'H'
for r in range(26, 31):
    for c in range(edges(r)[0] + 1, 12):
        g[r][c] = 'F'
for r in range(31, R):
    lo, hi = edges(r)
    for c in range(lo + 1, hi):
        g[r][c] = 'c' if c < 13 else ('f' if c > 17 else g[r][c])


def pass_wall(r, special):
    lo, hi = edges(r)
    for c in range(lo, hi + 1):
        if c in (lo, hi):
            add("wall_corner", c, r)
        elif c in special:
            k, kw = special[c]
            add(k, c, r, 2 if k.startswith("gate2") else 1, 1, **kw)
        elif c - 1 in special and special[c - 1][0].startswith("gate2"):
            continue
        else:
            add("wall", c, r)


# main pass (north) and outer pass wall (south)
pass_wall(14, {13: ("archer_tower", {}), 14: ("gate2_closed", {"label": "호뢰관문", "hp": 260}),
               16: ("archer_tower", {}), 19: ("wall_breach", {})})
pass_wall(24, {10: ("wall_half", {}), 12: ("archer_tower", {}), 14: ("gate2_closed", {"label": "외관문", "hp": 200}),
               17: ("archer_tower", {})})
for c in (11, 17):
    add("stairs", c, 13, rot=180)
for c in (11, 18):
    add("stairs", c, 23, rot=180)
add("ladder_assault", 16, 25)
add("stone_bridge", 14, 19); add("stone_bridge", 15, 19); add("bridge", 11, 19)

# fortress inside the pass
add("govt_hall", 12, 5, 2, 1); add("barracks", 16, 5, 2, 1); add("command_tent", 14, 8)
add("beacon_tower", 10, 4); add("beacon_tower", 19, 4); add("granary", 11, 8); add("supplies", 12, 10)
add("war_drum", 17, 10); add("weapon_rack", 18, 8); add("horse_rail", 16, 11); add("training_dummy", 11, 11)
add("banner_dong", 13, 12); add("banner_dong", 16, 12); add("watchtower", 18, 11); add("well", 13, 3)
# killing ground between the walls
for c, r in ((12, 16), (17, 16), (13, 21), (16, 22)): add("barricade", c, r)
add("burnt_ruin", 18, 17); add("boulder_big", 10, 21); add("dead_tree", 19, 21); add("reeds", 12, 19, ) if False else None
add("rock_cluster", 11, 16); add("stele", 15, 17)
# approach: Cao camp
for c, r in ((9, 33), (11, 35), (8, 36), (20, 34)): add("tent_cao", c, r)
add("command_tent", 12, 36); add("catapult", 11, 31); add("catapult", 18, 31); add("siege_ram", 16, 32)
add("siege_tower", 19, 30); add("supply_cart", 10, 34); add("banner_cao", 13, 33); add("banner_cao", 16, 33)
add("watchtower", 21, 36); add("dead_tree", 20, 27); add("boulder_big", 18, 28)


def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": [c, r],
         "yaw": 3.1416 if side == "player" else 0.0, "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


units = [U("caocao", "조조", "player", "unit_caocao.glb", 14, 34, 150, 36),
         U("xiahoudun", "하후돈", "player", "unit_xiahoudun.glb", 13, 31, 150, 40),
         U("guanyu", "관우", "player", "unit_guanyu.glb", 15, 30, 160, 42),
         U("xiahouyuan", "하후연", "player", "unit_xiahoudun.glb", 17, 33, 120, 32, range=2),
         U("caoren", "조인", "player", "unit_caocao.glb", 12, 32, 160, 30),
         U("ram", "충차대", "player", "unit_caocao.glb", 15, 33, 110, 22, move=4, siege=3.0)]
E = []
YT = "unit_yellowturban.glb"
def e(name, c, r, hp, atk, **kw):
    E.append(U("e%d" % len(E), name, "enemy", YT, c, r, hp, atk, move=kw.pop("move", 4), **kw))
# 동탁군: 황건 모형이 아니라 서량·관중의 정규군 병종 (장수는 HeroModels 가 무기별 모형으로 바꾼다)
for c, r in ((12, 24), (17, 24), (13, 14), (16, 14)): e("관루 궁수", c, r, 60, 20, range=2, hold=True, troop="crossbow")
for c, r in ((11, 24), (16, 24), (12, 14), (18, 14)): e("성벽 수비", c, r, 70, 22, hold=True, troop="heavy")
for c, r in ((14, 22), (12, 18), (17, 18), (14, 16), (18, 20)): e("동탁군", c, r, 75, 24, troop="spear")
e("동탁군 궁수", 16, 16, 55, 20, range=2, troop="bow")
for c, r in ((14, 12), (12, 9), (17, 9)): e("동탁군 정병", c, r, 90, 26, hold=True, troop="halberd", level=2)
e("화웅", 14, 6, 170, 32, boss=True, hold=True, move=3, troop="heavy", level=3)        # 사수관의 맹장: 중갑 대도
e("이각", 13, 7, 110, 26, hold=True, troop="xiliang_cav", level=2)                       # 서량 출신 기병 장수
e("곽사", 15, 7, 110, 26, hold=True, troop="xiliang_cav", level=2)
walkable = ("archer_tower", "stairs", "training_dummy", "bridge", "stone_bridge", "wall", "wall_half", "wall_breach", "ladder_assault")
for u in units + E:
    k = occ.get(tuple(u["tile"]))
    t = g[u["tile"][1]][u["tile"][0]]
    if (k and k not in walkable) or t in "Mw":
        raise SystemExit("unit %s on %s/%s" % (u["name"], k, t))

m = {"_doc": "호뢰관 공략전: 양쪽 산지 사이 골짜기를 가로막은 이중 관문. 외관(반파 성벽으로 기어오르기·공성 사다리·궁수탑) → "
             "개울이 흐르는 살상지대 → 호뢰관(궁수탑 사이 관문, 동쪽 절벽 옆 끊어진 성벽) → 관 안 요새. 성벽 안쪽 계단으로 성벽 위 이동.",
     "name": "호뢰관 공략전", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains",
     "objective": "관 안의 화웅 격파 / 제한 턴 초과·조조 퇴각 시 패배",
     "rules": {"turn_limit": 14, "gate_bonus": 3, "disasters": [{"type": "earthquake", "chance": 0.08, "from_turn": 5}]}, "camera": {"focus": [14, 27], "zoom": 24},
     "field": {"legend": {"g": ["grass", 0.0], "M": ["mountain", 0.9], "h": ["hill", 0.3], "H": ["hill_high", 0.6],
                          "e": ["road", 0.0], "r": ["road", 0.0], "w": ["river", -0.3], "F": ["forest", 0.0],
                          "c": ["camp", 0.0], "f": ["field", 0.0]},
               "rows": [''.join(r) for r in g]},
     "structures": S, "units": units + E}
json.dump(m, open(os.path.join(os.path.dirname(__file__), "..", "data", "maps", "hulao_pass.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)
print("structures", len(S), "enemies", len(E))
print("\n".join(''.join(r) for r in g))
