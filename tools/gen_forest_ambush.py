# -*- coding: utf-8 -*-
"""Generates data/maps/forest_ambush.json — 숲길 기습: a streamed 128x128 field.

The march starts on a narrow forest road between thickets (only that corridor is in play). Where the
road enters a clearing, troops hidden in the forest strike and the field widens to the clearing and
the woods around it. Leaving the forest to the north opens the whole 대초원 (grassland, hills, a
lake, a river) with the enemy's horse camp. Rendering is streamed in chunks around the camera.
Run: python tools/gen_forest_ambush.py
"""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import field_blocks as fb

N = 16                                    # 16 x 16 blocks = 128 x 128 tiles
layout = []
for j in range(N):
    row = ""
    for i in range(N):
        if j >= 8:
            row += "T"
        elif j == 7:
            row += "T" if (i + j) % 3 else "F"
        else:
            row += "G"
        layout.append(row) if False else None
    layout.append(row)
# steppe relief: low hills, a lake, a ridge
for (i, j, ch) in ((2, 1, "H"), (3, 1, "H"), (12, 2, "H"), (13, 2, "H"), (13, 3, "H"), (5, 4, "L"), (4, 0, "M"),
                   (5, 0, "H"), (10, 5, "H"), (1, 5, "F"), (14, 6, "F")):
    layout[j] = layout[j][:i] + ch + layout[j][i + 1:]
rivers = [{"path": [(130, 20), (110, 26), (96, 22), (84, 30), (78, 44), (70, 52), (52, 54), (40, 48), (30, 50), (-2, 44)],
           "width": (1.2, 1.6)}]
g, elev = fb.build(layout, rivers, [], [], seed=23)
W = H = N * fb.B

# the forest road: corridor - clearing - corridor - forest edge
road = fb.spline([(64, 128), (66, 120), (63, 112), (65, 104), (63, 98), (62, 90), (60, 80), (62, 72), (60, 64), (61, 56), (63, 48), (62, 40), (64, 34)])
CLEAR, CR = (62.0, 88.0), 9.5
rnd = random.Random(4)
n = fb.Noise(41)
for y in range(56, H):
    for x in range(W):
        if g[y][x] not in ("F", "g", "q", "T", "h"):
            continue
        d = min(math.hypot(x + 0.5 - px, y + 0.5 - py) for px, py in road[::2] if abs(py - y) < 6) if any(abs(py - y) < 6 for px, py in road[::2]) else 99
        dc = math.hypot(x + 0.5 - CLEAR[0], (y + 0.5 - CLEAR[1]) * 1.15)
        rc = CR + (n(x * 0.25, y * 0.25) - 0.5) * 5.0
        if dc < rc:
            g[y][x] = "q" if n(x * 0.4 + 9, y * 0.4) > 0.35 else "g"
        elif d <= 1.0:
            g[y][x] = "e"
        elif d <= 3.4 and dc > rc + 2.5:
            g[y][x] = "T"                               # thicket walls: the road is a narrow alley
        elif y >= 62:
            g[y][x] = "F"
# the road runs on across the grassland (bridged over the river by structures_for)
for px, py in road:
    x, y = int(px), int(py)
    if y < 56 and 0 <= y < H:
        for dx in (0, 1):
            if g[y][x + dx] not in "w~":
                g[y][x + dx] = "e"
# hiding pockets just off the road, in the forest ring around the clearing
pockets = [(55, 95), (70, 94), (52, 86), (72, 84), (56, 79), (69, 78)]
for (px, py) in pockets:
    for y in range(py - 1, py + 2):
        for x in range(px - 1, px + 2):
            g[y][x] = "F"

S, occ = [], set()


def add(kind, c, r, **kw):
    if (c, r) in occ or fb.LEGEND[g[r][c]][0] in ("sea", "river", "mountain", "thicket"):
        return False
    occ.add((c, r))
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)
    return True


S0 = [b for b in fb.structures_for(g, seed=8) if not ("bridge" in b["kind"] and 56 <= b["cell"][0] <= 68 and 44 <= b["cell"][1] <= 58)]
for s in S0:
    occ.add(tuple(s["cell"]))
S += S0
# one straight stone bridge where the road meets the river
for y in range(44, 58):
    if g[y][62] == "w":
        S.append({"kind": "stone_bridge", "cell": [62, y], "rot": 90})
        occ.add((62, y))
    elif any(g[yy][62] == "w" for yy in range(y + 1, min(y + 3, 58))) or any(g[yy][62] == "w" for yy in range(max(y - 2, 44), y)):
        g[y][62] = "e"
# the enemy horse camp on the grassland
for i, (c, r) in enumerate(((58, 24), (62, 22), (66, 24), (70, 22), (60, 28), (68, 28), (56, 20), (72, 26))):
    add("yurt", c, r)
for c, r in ((64, 26), (63, 26)):
    add("campfire", c, r)
add("horse_rail", 58, 30); add("horse_rail", 70, 30); add("banner_yt", 61, 30); add("banner_yt", 67, 30)
add("command_tent", 64, 20); add("supplies", 66, 20); add("war_drum", 62, 20); add("watchtower", 54, 26)
add("watchtower", 75, 24)
# signs of the ambush in the clearing: an abandoned cart, a dead tree, a stele
add("supply_cart", 61, 92); add("dead_tree", 66, 86); add("stele", 59, 84); add("burnt_ruin", 64, 81)


def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": [c, r], "yaw": 3.1416 if side == "player" else 0.0,
         "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d


def road_cell(t):
    fr = [q for q in road if q[1] >= 56]
    px, py = fr[int(t * (len(fr) - 1))]
    c, r = int(px), min(int(py), H - 2)
    for dc in range(0, 4):
        for cc in (c + dc, c - dc):
            if g[r][cc] == "e" and (cc, r) not in occ and (cc, r) not in taken:
                taken.add((cc, r))
                return [cc, r]
    raise SystemExit("no road cell at %s" % t)


taken = set()
units = [U("caocao", "조조", "player", "unit_caocao.glb", *road_cell(0.03), 150, 36, troop="cavalry"),
         U("xiahoudun", "하후돈", "player", "unit_xiahoudun.glb", *road_cell(0.075), 150, 40, troop="spear"),
         U("guanyu", "관우", "player", "unit_guanyu.glb", *road_cell(0.12), 160, 42, troop="halberd",
           color=[0.16, 0.36, 0.22]),
         U("xiahouyuan", "하후연", "player", "unit_xiahoudun.glb", *road_cell(0.0), 120, 32, range=2, move=6,
           troop="horse_bow"),
         U("caoren", "조인", "player", "unit_caocao.glb", *road_cell(0.05), 160, 30, move=4, troop="heavy"),
         U("dianwei", "전위", "player", "unit_guanyu.glb", *road_cell(0.1), 170, 38, move=4, troop="heavy"),
         U("guojia", "곽가", "player", "", *road_cell(0.015), 90, 30, range=2, move=4, troop="strategist"),
         U("archers", "궁병대", "player", "", *road_cell(0.09), 90, 26, range=2, move=4, troop="bow"),
         U("infantry", "보병대", "player", "", *road_cell(0.14), 110, 24, move=4, troop="spear")]
YT = "unit_yellowturban.glb"
E = []


def e(name, c, r, hp, atk, **kw):
    def ok(cc, rr):
        return fb.LEGEND[g[rr][cc]][0] not in ("sea", "river", "mountain", "thicket") and (cc, rr) not in occ \
            and (cc, rr) not in taken
    if not ok(c, r):
        c, r = next((c + dx, r + dy) for k in range(1, 6) for dx in range(-k, k + 1) for dy in range(-k, k + 1)
                    if ok(c + dx, r + dy))
    taken.add((c, r))
    E.append(U("e%d" % len(E), name, "enemy", YT, c, r, hp, atk, move=kw.pop("move", 4), **kw))


rc = road_cell(0.34)
taken.discard(tuple(rc))
e("척후", rc[0], rc[1], 60, 18, troop="peasant")
amb = []
for (px, py) in pockets:
    for (c, r) in ((px, py), (px + (1 if px < 62 else -1), py)):
        e("복병", c, r, 75, 24, hidden=True, troop="peasant")
        amb.append(E[-1]["id"])
e("복병 궁수", 58, 99, 55, 20, range=2, hidden=True, troop="bow"); amb.append(E[-1]["id"])
e("복병 궁수", 68, 99, 55, 20, range=2, hidden=True, troop="bow"); amb.append(E[-1]["id"])
army = []
for (c, r) in ((60, 34), (64, 34), (68, 34), (56, 32), (72, 32), (62, 38), (66, 38), (58, 40), (70, 40)):
    e("초원 기병", c, r, 85, 28, move=6, hidden=True, troop="cavalry")
    army.append(E[-1]["id"])
e("기병 궁수", 64, 30, 60, 22, range=2, move=6, hidden=True, troop="horse_bow"); army.append(E[-1]["id"])
e("황건 두목 장보", 64, 24, 180, 34, boss=True, hidden=True); army.append(E[-1]["id"])

m = {"_doc": "숲길 기습: 128x128 스트리밍 필드. 처음엔 덤불숲 사이 좁은 숲길만 활성. 숲 속 공터에 들어서면 복병이 나타나고 "
             "필드가 공터와 주변 숲으로 넓어짐. 숲을 빠져나가면 대초원 전체가 열리고 적 기병 진영이 드러남.",
     "name": "숲길 기습 — 대초원으로", "cols": W, "rows": H, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains",
     "objective": "숲길을 지나 대초원의 황건 두목 장보 격파",
     "streaming": {"chunk": 16, "radius": 46},
     "active": [57, 101, 71, 127],
     "events": [
         {"trigger": [50, 92, 76, 101], "reveal": [40, 58, 86, 127], "look": [62, 90], "zoom": 26,
          "spawn": amb, "message": "숲에서 복병이다! — 사방의 숲에서 적이 쏟아진다"},
         {"trigger": [0, 0, 127, 61], "reveal": [0, 0, 127, 127], "look": [64, 36], "zoom": 34,
          "spawn": army, "message": "숲을 빠져나오자 눈앞에 대초원이 펼쳐진다 — 적 기병 진영!"}],
     "camera": {"focus": [64, 116], "zoom": 18}, "block_layout": layout,
     "field": {"legend": fb.LEGEND, "rows": ["".join(r) for r in g]}, "structures": S, "units": units + E}
root = os.path.join(os.path.dirname(__file__), "..")
json.dump(m, open(os.path.join(root, "data", "maps", "forest_ambush.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
fb.preview(g, os.path.join(root, "art_tests", "blocks", "forest_ambush_plan.png"), scale=4)
print("map", W, "x", H, "structures", len(S), "enemies", len(E))
