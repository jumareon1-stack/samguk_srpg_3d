# -*- coding: utf-8 -*-
"""Generates data/maps/chibi.json — 적벽대전: the Yangtze between Cao's camp at 오림 (north) and the
allied camp under the red cliffs (south).

Cao's fleet is chained (연환): rows of 투함/몽충 joined by iron-chain planks into one walkable raft
around the flagship 누선. Allied boarding lanes of 강동 ships reach it from the south bank. On the
wind turn (동남풍, rules.wind_turn) 황개's fire ships drift into the fleet and the fire runs along
the chains a ring per turn. Run: python tools/gen_chibi.py
"""
import json
import math
import os

C, R = 48, 40
g = [['w'] * C for _ in range(R)]
S = []
occ = {}


def fill(c0, r0, c1, r1, ch):
    for r in range(r0, r1 + 1):
        for c in range(c0, c1 + 1):
            g[r][c] = ch


def footprint(kind, w, h):
    return [(c, r) for c in range(w) for r in range(h)]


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


# ---- banks: meandering shores with bays and points; the strand changes texture along the river
import random
rnd = random.Random(5)


def north_edge(c):
    v = 6.2 + 1.5 * math.sin(c * 0.19 + 0.4) + 0.8 * math.sin(c * 0.53 + 2.0)
    v -= 2.6 * math.exp(-((c - 43) / 2.5) ** 2)        # a bay east of the fleet
    v += 1.4 * math.exp(-((c - 2) / 2.0) ** 2)         # a point in the west
    return int(round(min(v, 8.0) if 5 <= c <= 42 else v))


def south_edge(c):
    v = 30.5 + 1.8 * math.sin(c * 0.17 + 1.0) + 0.9 * math.sin(c * 0.61)
    v -= 3.2 * math.exp(-((c - 5) / 3.0) ** 2)         # the red cliffs jut into the river
    v += 2.2 * math.exp(-((c - 20) / 2.5) ** 2)        # a sheltered bay
    v -= 1.5 * math.exp(-((c - 44) / 2.0) ** 2)
    return int(round(v))


def strand(c, side):
    """strand texture by stretch of shore: sand, reeds, shingle, tidal mud, rock under the cliffs."""
    if side == "S" and (c <= 9 or 39 <= c):
        return 'k'
    z = math.sin(c * 0.37 + (0 if side == "N" else 2.5)) + 0.6 * math.sin(c * 0.11 + 1.0)
    return 'S' if z > 0.8 else ('m' if z > 0.1 else ('p' if z > -0.6 else 'u'))


for c in range(C):
    n, s_ = north_edge(c), south_edge(c)
    for r in range(0, n + 1):
        g[r][c] = 'g'
    for r in range(s_, R):
        g[r][c] = 'g'
    for side, r0, step in (("N", n, -1), ("S", s_, 1)):
        t = strand(c, side)
        width = 1 + (rnd.random() < 0.45) + (t in 'um' and rnd.random() < 0.5)
        for k in range(width):
            g[r0 + step * k][c] = t
# tidal mud and reeds also creep into the water in patches
for c in range(C):
    for side, r in (("N", north_edge(c) + 1), ("S", south_edge(c) - 1)):
        t = strand(c, side)
        if t in 'um' and rnd.random() < 0.55 and not (6 <= c <= 41 and side == "N"):
            g[r][c] = t
NORTH = {c: max(r for r in range(0, 12) if g[r][c] != 'w') for c in range(C)}
SOUTH = {c: next(r for r in range(R) if r > 18 and g[r][c] != 'w') for c in range(C)}
fill(0, 0, 47, 1, 'h'); fill(0, 0, 5, 4, 'F'); fill(40, 0, 47, 3, 'F'); fill(0, 0, 47, 0, 'H')
for c in range(14, 34):
    g[2][c] = 'c'; g[3][c] = 'c'; g[4][c] = 'c'
fill(0, 37, 47, 39, 'H'); fill(0, 38, 47, 39, 'F'); fill(0, 34, 9, 36, 'h'); fill(38, 34, 47, 36, 'F')
fill(14, 33, 33, 35, 'c')
# reed sandbar in mid river
for r in range(20, 24):
    for c in range(30 + (r == 20), 39 - (r == 23)):
        g[r][c] = 'S'

# ---- Cao's chained fleet (rows 10..16), flagship in the middle
add("louchuan", 23, 12, 3, 2, label="조조 기함")
SHIP_ROWS = (10, 12, 14, 16)
for r in SHIP_ROWS:
    c = 8
    i = 0
    while c + 1 <= 39:
        kind = ("doujian", "mengchong")[(i + r // 2) % 2]
        add(kind, c, r, 2, 1)
        add("chain_plank", c + 2, r)
        c += 3
        i += 1
for r in (11, 13, 15):
    for c in range(10, 40, 6):
        add("chain_plank", c, r, rot=90)
    add("chain_plank", 22, r, rot=90) if r != 13 else None
# links to the north bank: docks across the strand gap
for c in (10, 19, 28, 37):
    for r in range(NORTH[c] + 1, 10):
        g[r][c] = 'w'
        add("dock", c, r)
# river camp palisade on the fleet's flanks
for r in range(9, 18):
    add("water_palisade", 6, r); add("water_palisade", 41, r)

# ---- allied boarding lanes (강동 ships end-on) from the south bank up to the fleet
for c in (11, 26, 35):
    r = SOUTH[c] - 2
    k = 0
    while r >= 18:
        add(("doujian", "mengchong")[k % 2], c, r, 1, 2, rot=90, style="jiangdong", flammable=False)
        r -= 2
        k += 1
    for rr in range(r + 2 - 1, 16, -1):
        add("chain_plank", c, rr, rot=90, flammable=False)
    for rr in range(SOUTH[c] - 0, SOUTH[c]):
        pass
    for rr in range(r + 2, SOUTH[c]):
        if (c, rr) not in occ:
            add("dock", c, rr)
# fire ships (황개) waiting south-east of the fleet
for c, r in ((14, 18), (17, 18), (20, 18), (29, 18), (32, 18), (38, 18), (8, 18)):
    add("fire_ship", c, r)
# reeds on the sandbar, a few allied scouts boats
for c, r in ((31, 21), (33, 22), (36, 21), (37, 22)):
    add("reeds", c, r)
add("boat", 20, 25, style="jiangdong"); add("boat", 42, 24)
for r in range(R):
    for c in range(C):
        if g[r][c] == 'm' and rnd.random() < 0.35:
            add("reeds", c, r)

# ---- north bank: Cao camp at 오림
for c in range(14, 34, 3):
    add("tent_cao", c, 2)
add("command_tent", 23, 3); add("granary", 15, 4); add("granary", 31, 4); add("supplies", 18, 4)
add("supplies", 28, 4); add("beacon_tower", 8, 2); add("beacon_tower", 39, 2)
for c in (12, 21, 28, 35):
    add("banner_cao", c, NORTH[c] - 1)
add("watchtower", 13, 5); add("watchtower", 34, 5); add("horse_rail", 20, 5); add("war_drum", 25, 5)
add("supply_cart", 30, 5); add("weapon_rack", 17, 5)
# ---- south bank: allied camp under the red cliffs
for c in (0, 2, 4, 6, 40, 42, 44):
    add("red_cliff", c, SOUTH[c] + 1 if SOUTH[c] + 1 < 37 else SOUTH[c], 2, 1)
add("seven_star_altar", 4, 34, 2, 2)
for c in (15, 18, 21, 29, 32):
    add("command_tent" if c == 21 else "tent_yt", c, 34)
add("beacon_tower", 12, 33); add("beacon_tower", 36, 33); add("war_drum", 24, 33)
add("supplies", 27, 35); add("banner_sun", 13, 32); add("banner_sun", 34, 32); add("weapon_rack", 30, 33)


def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": [c, r],
         "yaw": 3.1416 if side == "player" else 0.0, "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


def land(c, r):
    return (c, r)


units = [U("zhouyu", "주유", "player", "unit_caocao.glb", 26, SOUTH[26] + 1, 150, 36, troop="naval", level=2),
         U("huanggai", "황개(화공)", "player", "unit_xiahoudun.glb", 25, SOUTH[25] + 1, 140, 30, fire=True, troop="naval", level=2),
         U("ganning", "감녕", "player", "unit_guanyu.glb", 11, SOUTH[11] + 1, 150, 40, move=6, troop="naval", level=3),
         U("zhuge", "제갈량", "player", "unit_caocao.glb", 5, 33, 100, 26, range=2, troop="strategist"),
         U("lusu", "노숙", "player", "unit_caocao.glb", 27, SOUTH[27] + 1, 120, 26, troop="strategist"),
         U("taishici", "태사자", "player", "unit_guanyu.glb", 35, SOUTH[35] + 1, 150, 38, range=2, troop="bow", level=2),
         U("lingtong", "능통(화공)", "player", "unit_xiahoudun.glb", 12, SOUTH[12] + 1, 130, 30, fire=True, troop="naval"),
         # 조조가 달아날 때 오림 서쪽 숲에서 나타난다 (연의의 조운 매복)
         U("zhaoyun", "조운", "player", "unit_caocao.glb", 5, 6, 202, 47, move=6, troop="cavalry", level=2, hidden=True),
         U("zy1", "조운 기병", "player", "unit_caocao.glb", 4, 6, 100, 28, move=6, troop="cavalry", hidden=True),
         U("zy2", "조운 기병", "player", "unit_caocao.glb", 5, 7, 100, 28, move=6, troop="cavalry", hidden=True)]
E = []
YT = "unit_yellowturban.glb"


GROUPS = {}


def e(group, name, c, r, hp, atk, **kw):
    i = "e%d" % len(E)
    GROUPS.setdefault(group, []).append(i)
    E.append(U(i, name, "enemy", kw.pop("glb", YT), c, r, hp, atk, move=kw.pop("move", 4), **kw))


XH = "unit_xiahoudun.glb"
e("hq", "조조", 24, 3, 180, 32, glb="unit_caocao.glb", boss=True, move=4)
# 연환 선단: 배마다 군사가 탔다. 연의대로 가운데 기함 모개·우금(채모·장윤은 반간계로 이미
# 처형됐다), 앞줄 장합, 서쪽 날개 문빙, 동쪽 날개 여통, 강변 여건. 허저는 조조를 지키고 장료·서황이 퇴로를 연다
e("center", "모개(수군도독)", 24, 12, 120, 27, glb=XH, troop="naval", level=2)
e("center", "우금", 25, 13, 140, 31, glb=XH, troop="heavy", level=2)
e("west", "문빙", 11, 12, 140, 31, glb=XH, troop="naval", level=2)
e("east", "여통", 33, 12, 125, 29, glb=XH, troop="naval", level=2)
e("van", "장합", 24, 16, 145, 32, glb=XH, troop="spear", level=2)


def wing(c):
    return "west" if c < 19 else ("center" if c < 30 else "east")


for c in (9, 15, 32, 38):                                        # 뒷줄: 형주 수군
    e(wing(c), "조조 수군", c, 10, 62, 21, troop="naval")
for c in (12, 18, 23, 27, 35):                                    # 뒷줄: 물에 서툰 북군 보병 (배에서 내리지 못한다)
    e(wing(c), "북군 보병", c, 10, 74, 22, troop="spear")
for c in (14, 20, 29, 36):
    e(wing(c), "수군 궁수", c, 12, 52, 19, range=2, troop="bow")
for c in (9, 12, 18, 21, 27, 30, 36, 39):
    e(wing(c), "조조 수군", c, 14, 62, 21, troop="naval")
for c in (15, 24, 33):
    e(wing(c), "수군 노병", c, 14, 52, 20, range=2, troop="crossbow")
for c in (9, 12, 20, 26, 32, 36):                                 # 앞줄: 선봉
    e("van", "선봉 수군", c, 16, 72, 22, troop="naval", level=2)
for c, r in ((19, 6), (28, 6), (10, 6), (37, 6)):
    e("bank", "오림 수비", c, r, 80, 23, troop="spear")
e("bank", "여건", 16, 3, 115, 27, glb=XH, troop="spear")
e("hq", "허저", 22, 4, 160, 34, glb=XH, troop="heavy", level=2)
e("strike", "장료", 26, 4, 150, 32, glb=XH, troop="cavalry", level=2)
e("strike", "서황", 27, 4, 145, 33, glb=XH, troop="halberd", level=2)
e("hq", "호위 중보병", 22, 3, 100, 26, troop="heavy", move=4)
e("hq", "호위 중보병", 25, 3, 100, 26, troop="heavy", move=4)

walk_kinds = ("doujian", "mengchong", "louchuan", "chain_plank", "dock", "seven_star_altar", "bridge")
for u in units + E:
    k = occ.get(tuple(u["tile"]))
    t = g[u["tile"][1]][u["tile"][0]]
    if (k and k not in walk_kinds) or (t in "wM" and k not in walk_kinds):
        raise SystemExit("unit %s on %s/%s at %s" % (u["name"], k, t, u["tile"]))

m = {"_doc": "적벽대전: 장강을 사이에 둔 오림(조조 진영)과 적벽(연합군 진영). 조조의 배는 쇠사슬로 묶인 연환선(걸을 수 있는 거대 선단). "
             "강동 배를 이은 공격로로 선단에 오르고, 동남풍이 부는 턴에 황개의 화선이 선단에 불을 붙인다. 불은 매 턴 사슬로 이어진 배를 타고 번진다.",
     "name": "적벽대전", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "yangtze_river", "region": "jiangdong",
     "objective": "조조 격파 / 제한 턴 초과·주유 퇴각 시 패배 — 4턴째 동남풍이 불면 화공, 9턴째 조조가 서쪽 화용도로 달아난다",
     "rules": {"turn_limit": 20, "wind_turn": 4, "wind": {"from": "NW", "strength": 1, "fixed": True}}, "camera": {"focus": [24, 22], "zoom": 30},
     "field": {"legend": {"g": ["grass", 0.0], "M": ["mountain", 0.9], "h": ["hill", 0.3], "H": ["hill_high", 0.6], "F": ["forest", 0.0],
                          "w": ["river", -0.3], "S": ["sand", 0.0], "c": ["camp", 0.0],
                          "m": ["reed_bank", 0.0], "p": ["shingle", 0.0], "u": ["tidal_flat", 0.0], "k": ["rocky_shore", 0.0]},
               "rows": [''.join(r) for r in g]},
     "structures": S, "units": units + E}
m["rules"]["lose"] = [{"type": "dead", "ids": ["zhouyu"], "text": "패배 — 도독 주유가 쓰러졌다"}]
m["rules"]["timeout_text"] = "시간 초과 — 조조가 화용도로 달아났다"
# 이야기의 고비마다 목표가 바뀐다: 동남풍을 기다린다 → 화공 → 화용도로 달아나는 조조를 쫓는다
LOSE = " / 주유 퇴각·20턴 초과 시 패배 — 조조를 쓰러뜨리면 언제든 이긴다"
m["objective"] = "4턴의 동남풍을 기다리며 강을 건널 채비를 하라" + LOSE
m["events"] = [
    {"turn": 4, "message": "동남풍이다! 황개의 화선이 나아간다 — 문빙이 막으러 나온다",
     "objective": "연환선에 불을 놓아 조조의 선단을 무너뜨려라" + LOSE},
    {"unit_dead": "e3", "message": "문빙이 상처를 입고 물러났다 — 화공을 막을 자가 없다"},
    {"when": [{"turn": 9}, {"group": "center", "group_hp_below": 0.4}],
     "message": "선단을 잃은 조조가 화용도로 달아난다! 서쪽 숲에서 조운이 길을 막는다",
     "spawn": ["zhaoyun", "zy1", "zy2"], "look": [9, 5],
     "objective": "서쪽 화용도로 달아나는 조조를 잡아라" + LOSE,
     "orders": {"hq": {"order": "guard", "target": [6, 3, 9, 5], "radius": 1},
                "strike": {"order": "guard", "target": "e0", "radius": 3},
                # 무너진 선단은 조조를 따라가지 못하고 동쪽 강변으로 흩어진다
                "van": {"order": "retreat", "target": [28, 2, 38, 6]},
                "center": {"order": "retreat", "target": [28, 2, 38, 6]},
                "east": {"order": "retreat", "target": [28, 2, 38, 6]}}}]
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md). 동남풍이 불면 문빙(서쪽)이 먼저 나와 화공을 막고, 나머지는 7턴까지 배 위에서
# 대열을 지킨다. 장료·서황은 선단이 뚫리면 반격하다가, 조조가 달아나면(위 이벤트) 그 곁을 지킨다.


def G(i, name, order, target, **kw):
    d = {"id": i, "name": name, "units": GROUPS[i], "order": order, "target": target, "radius": 1, "lure": False}
    d.update(kw)
    return d


ENEMY_AI = {"army": {"stance": "attack"}, "groups": [
    G("van", "선봉 수군", "guard", [8, 14, 39, 17], trigger=[{"player_in_rect": [8, 17, 39, 21]}, {"turn": 7}], then="advance"),
    G("west", "서쪽 선단", "guard", [8, 10, 18, 15], trigger=[{"wind": True}, {"turn": 7}], then="advance"),
    G("center", "기함 선단", "guard", [19, 10, 29, 15], trigger={"turn": 7}, then="advance"),
    G("east", "동쪽 선단", "guard", [30, 10, 39, 15], trigger={"turn": 7}, then="advance"),
    G("bank", "오림 수비", "guard", [8, 2, 39, 7]),
    G("strike", "장료·서황", "guard", [18, 3, 32, 7], trigger=[{"turn": 7}, {"player_in_rect": [8, 2, 39, 13]}], then="advance"),
    G("hq", "조조 본영", "guard", [20, 2, 28, 4])]}
m["rules"]["ai"] = ENEMY_AI
json.dump(m, open(os.path.join(os.path.dirname(__file__), "..", "data", "maps", "chibi.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)
print("structures", len(S), "enemies", len(E))
grid = [list(r) for r in g]
for (c, r), k in occ.items():
    grid[r][c] = {"chain_plank": "=", "doujian": "D", "mengchong": "D", "louchuan": "L", "dock": "#", "fire_ship": "*"}.get(k, "o")
print("\n".join(''.join(r) for r in grid))
