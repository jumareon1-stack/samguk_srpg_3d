# -*- coding: utf-8 -*-
"""Generates data/maps/dingjun_mountain.json — 정군산 전투 (219): a mountain battle built from height.

Heights are multiples of 0.25 and the map sets "smooth_ground", so the renderer draws continuous slopes. Neighbours
within 0.5 are walkable slope; 0.75 or more is a sheer cliff (unclimbable). A slope limiter removes accidental
cliffs, so the only cliffs are the designed ones (정군산 west face, 대치 고지 mesa, 잔도 ledges).

  정군산 본산 (east)  a broad dome to a flat summit (사거리 +1). The west face is a cliff; a switchback path
                      cut into it (잔도) is the quick way down. 촉군 starts on the upper terraces.
  대치 고지 (centre)   a small high table ringed by cliffs, one ramp on its north side — it overlooks the
                      Wei camp, so whoever holds it shoots down into the valley.
  하후연 진영 (west)   a raised camp ringed with 녹각(거마 방책), tents, command tent. 하후연 is the target.
  장합 진영 (south-east) a low hill camp with a palisade.
  계곡                 the stream and road run down the valley to a narrow gorge out of the map in the south.
Run: python tools/gen_dingjun.py   (prints an ASCII height map and checks that every unit can reach 하후연)
"""
import json
import math
import os
import random

C, R = 34, 44
CLIMB = 0.65
rng = random.Random(219)


def noise(x, y, s=0.0):
    return (math.sin(x * 1.7 + s) * math.cos(y * 1.3 - s * 0.7) + math.sin(x * 0.53 + y * 0.71 + s * 2.1)) * 0.25 + 0.5


H = [[0.0] * C for _ in range(R)]
T = [["g"] * C for _ in range(R)]          # terrain type per tile (filled from height later, overrides kept)
fixed = {}                                  # (c, r) -> (type, h) set by hand (paths, water, camps)


Q = 0.25                     # heights are multiples of 0.25: neighbours within 0.5 walk/slope smoothly,
CLIFF = 0.75                 # 0.75 or more is a cliff (unclimbable, drawn as a sheer face) — nothing in between


def q(h):
    return round(h / Q) * Q


def sstep(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def ell(c, r, cx, cy, rx, ry, seed, wob=0.12, rxw=None):
    """normalised distance from an irregular ellipse centre (1 = rim)"""
    a = math.atan2(r + 0.5 - cy, c + 0.5 - cx)
    k = 1.0 + wob * (noise(math.cos(a) * 2 + seed, math.sin(a) * 2 + seed, seed) * 2 - 1)
    dx = (c + 0.5 - cx) / ((rxw if (rxw and c + 0.5 < cx) else rx) * k)
    return math.hypot(dx, (r + 0.5 - cy) / (ry * k))


zone = [[""] * C for _ in range(R)]

# --- impassable mountains: west wall, north rim, east rim, gorge walls in the south
for r in range(R):
    for c in range(C):
        w = 2.4 + 1.3 * math.sin(r * 0.37) + 0.8 * noise(r * 0.5, 1.0)
        e = C - 2.2 - 1.0 * math.sin(r * 0.29 + 1.0)
        n = 1.4 + 0.9 * noise(c * 0.6, 2.0)
        gorge = r >= 37 and not (13 <= c <= 18)
        if c < w or c > e or r < n or gorge:
            fixed[(c, r)] = ("mountain", 4.0)

# --- foothills: the ground rises toward the mountain walls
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
        H[r][c] = max(0.0, 0.75 - 0.25 * dm[(c, r)] + 0.25 * (noise(c * 0.7, r * 0.7, 4.0) - 0.5))

# --- 정군산 본산: a broad dome, 3.0 at a flat summit; its west face is cut by a cliff line
for r in range(R):
    for c in range(C):
        d = ell(c, r, 26.5, 11.0, 9.0, 10.5, 3, rxw=8.0)
        if d < 1.0:
            h = 3.0 * sstep((1.0 - d) / 0.8) * (0.92 + 0.16 * noise(c * 0.5, r * 0.5, 7.0))
            if c + 0.5 < 23.2 + 0.8 * math.sin(r * 0.6):
                h *= 0.33
                zone[r][c] = "west"
            else:
                zone[r][c] = "jung"
            H[r][c] = max(H[r][c], h)
# --- 대치 고지: a 2.0 mesa (cliffs all round) on a low apron
for r in range(R):
    for c in range(C):
        d = ell(c, r, 11.5, 14.5, 2.6, 2.3, 12, wob=0.08)
        d2 = ell(c, r, 11.5, 14.5, 4.4, 4.0, 11)
        if d < 1.0:
            H[r][c], zone[r][c] = 2.0, "mesa"
        elif d2 < 1.0:
            H[r][c] = max(H[r][c], 0.75 * sstep((1.0 - d2) / 0.6))
# --- 하후연 진영: a broad flat-topped hill; 장합 진영: a low rise
for r in range(R):
    for c in range(C):
        d = ell(c, r, 9.5, 25.0, 5.6, 4.6, 21)
        if d < 1.0:
            H[r][c] = max(H[r][c], 1.25 * sstep((1.0 - d) / 0.6))
            if d < 0.55:
                zone[r][c] = "camp"
        d = ell(c, r, 25.5, 31.0, 4.8, 3.8, 31)
        if d < 1.0:
            H[r][c] = max(H[r][c], 1.0 * sstep((1.0 - d) / 0.7))
            if d < 0.45:
                zone[r][c] = "camp"
for r in range(R):
    for c in range(C):
        H[r][c] = q(H[r][c])

# --- the stream: from the north rim, between 대치 고지 and 정군산, past both camps into the gorge
stream = [(16.5, 1), (16.0, 8), (16.2, 14), (15.5, 20), (16.5, 27), (15.0, 33), (14.2, 38), (14.2, 44)]
# --- the road: gorge -> valley -> between the camps -> foot of 정군산
road = [(15.5, 43), (16.0, 37), (17.5, 33), (18.5, 28), (19.5, 23), (20.0, 19), (19.0, 12), (18.5, 6)]
def lerp_path(pts, step=0.25):
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / step))
        for i in range(n):
            t = i / n
            out.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
    out.append(pts[-1])
    return out
for x, y in lerp_path(stream):
    c, r = int(x), int(y)
    if 0 <= r < R and (c, r) not in fixed and zone[r][c] == "":
        fixed[(c, r)] = ("river", -0.3)
        for cc in (c - 1, c + 1):                          # the stream cuts its bed: banks come down to it
            if 0 <= cc < C and (cc, r) not in fixed:
                H[r][cc] = min(H[r][cc], 0.25)
roadcells = set()
for x, y in lerp_path(road):
    c, r = int(x), int(y)
    for cc in (c, c + 1):
        if 0 <= cc < C and 0 <= r < R and fixed.get((cc, r), ("",))[0] != "mountain" and zone[r][cc] in ("", "west"):
            roadcells.add((cc, r))
            H[r][cc] = min(H[r][cc], 0.5)
            if fixed.get((cc, r), ("",))[0] == "river":
                del fixed[(cc, r)]
                H[r][cc] = 0.0

# --- 잔도: a ledge path from the summit down the west cliff to the valley, 0.25 per cell
zig = [(25, 10), (22, 10), (22, 12), (20, 12), (20, 14), (21, 16), (20, 18)]
cells = []
for (x0, y0), (x1, y1) in zip(zig, zig[1:]):
    n = max(abs(x1 - x0), abs(y1 - y0))
    for i in range(n):
        cells.append((x0 + (x1 - x0) * i // n, y0 + (y1 - y0) * i // n))
cells.append(zig[-1])
top = H[zig[0][1]][zig[0][0]]
for i, (c, r) in enumerate(cells):
    H[r][c] = q(top * (1 - i / (len(cells) - 1)))
    zone[r][c] = "path"
# --- 대치 고지 ramp on its north side, 0.5 a step up to the mesa
for (c, r, h) in ((11, 9, 0.5), (12, 9, 0.5), (11, 10, 1.0), (12, 10, 1.0), (11, 11, 1.5), (12, 11, 1.5)):
    if zone[r][c] != "mesa":
        H[r][c], zone[r][c] = h, "path"

# --- slope limiter: away from designed cliffs, no step of CLIFF or more between neighbours
def designed_cliff(a, b):
    za, zb = zone[a[1]][a[0]], zone[b[1]][b[0]]
    pair = {za, zb}
    return ("mesa" in pair and za != zb) or pair == {"jung", "west"} or ("path" in pair and za != zb)
def fixed_h(c, r):
    return (c, r) in fixed or zone[r][c] == "path" or zone[r][c] == "mesa"
for _ in range(60):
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
        elif zn == "camp":
            T[r][c] = "camp"
        elif zn == "jung" and h >= 2.75:
            T[r][c] = "knoll_top"
        elif h >= 1.5:
            T[r][c] = "scree" if z < 0.3 else ("forest" if z > 0.72 else "hill_high")
        elif h >= 0.5:
            T[r][c] = "forest" if z > 0.68 else "hill"
        else:
            T[r][c] = "forest" if z > 0.74 else "grass"

# --- structures
S, occ = [], {}
def add(kind, c, r, w=1, h=1, **kw):
    cells = [(c + i, r + j) for i in range(w) for j in range(h)]
    for x in cells:
        if x in occ or T[x[1]][x[0]] == "mountain" or (T[x[1]][x[0]] == "river" and kind != "bridge"):
            return False
    for x in cells:
        occ[x] = kind
    d = {"kind": kind, "cell": [c, r]}
    d.update(kw)
    S.append(d)
    return True

# 녹각 ring on the rim of 하후연's camp table, with gaps on the east (gate) and north
for a in range(0, 360, 20):
    if 60 <= a <= 100 or 330 <= a or a <= 10:
        continue
    c = int(round(9.5 + 4.9 * math.cos(math.radians(a)) - 0.5))
    r = int(round(25 + 4.0 * math.sin(math.radians(a)) - 0.5))
    if 0 <= c < C and 0 <= r < R and T[r][c] not in ("mountain", "river"):
        add("barricade", c, r)
for c, r in ((8, 24), (11, 23), (7, 27), (11, 27)):
    add("tent_cao", c, r)
add("command_tent", 9, 25); add("banner_cao", 10, 23); add("banner_cao", 8, 26); add("supplies", 12, 26)
add("war_drum", 10, 27); add("campfire", 9, 23); add("watchtower", 6, 24)
# 장합's camp
for c, r in ((24, 30), (26, 31)):
    add("tent_cao", c, r)
add("banner_cao", 25, 29); add("campfire", 25, 32)
for c in range(22, 29):
    add("palisade", c, 34, edge="S")
# 대치 고지: a watch post
add("watchtower", 12, 15); add("rock_cluster", 10, 14)
# 정군산 summit: 법정's signal post
add("beacon_tower", 27, 10); add("war_drum", 26, 12); add("banner_yt", 25, 9) if False else None
# fords / bridges where the road crosses the stream
for r in range(R):
    for c in range(C):
        if T[r][c] == "river" and ((c - 1 >= 0 and T[r][c - 1] == "road") or (c + 1 < C and T[r][c + 1] == "road")):
            if not any(s["kind"] == "bridge" and abs(s["cell"][1] - r) < 4 for s in S):
                add("bridge", c, r)
# plank bridges over the stream: below 대치 고지, between the camps, south of 하후연's camp
for row in (8, 21, 30):
    for c in range(C):
        if T[row][c] == "river":
            add("bridge", c, row)
            break
# dressing on the slopes
for _ in range(60):
    c, r = rng.randrange(C), rng.randrange(R)
    if T[r][c] in ("hill", "hill_high", "scree") and (c, r) not in occ:
        add(rng.choice(["rock_cluster", "boulder_big", "dead_tree", "rock_cluster"]), c, r)

BLOCKERS = ("tent_cao", "command_tent", "watchtower", "beacon_tower", "war_drum", "supplies", "rock_cluster",
            "boulder_big", "dead_tree", "barricade", "palisade", "banner_cao", "campfire")
taken = set()
def passable(c, r):
    return 0 <= c < C and 0 <= r < R and T[r][c] not in ("mountain", "river") and occ.get((c, r)) not in BLOCKERS


def snap(c, r):
    """nearest passable, unoccupied cell at the same height (spiral out)"""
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


# --- units
def U(i, name, side, glb, c, r, hp, atk, move=5, **kw):
    d = {"id": i, "name": name, "side": side, "glb": glb, "tile": snap(c, r),
         "yaw": 3.1416 if side == "player" else 0.0, "move": move, "hp": hp, "atk": atk}
    d.update(kw)
    return d

GV, GC, GX = "unit_guanyu.glb", "unit_caocao.glb", "unit_xiahoudun.glb"
P = [U("liubei", "유비", "player", GX, 27, 12, 150, 34, troop="spear"),
     U("huangzhong", "황충", "player", GV, 25, 11, 150, 42, range=2, troop="bow"),
     U("fazheng", "법정", "player", "", 27, 11, 100, 30, move=4, range=2, troop="strategist"),
     U("zhaoyun", "조운", "player", GX, 28, 13, 160, 44, troop="spear"),
     U("weiyan", "위연", "player", GV, 25, 13, 160, 42, troop="halberd"),
     U("chenshi", "진식", "player", GX, 29, 15, 130, 32, troop="spear"),
     U("shu_bow", "촉군 궁병대", "player", GV, 24, 14, 110, 26, range=2, troop="bow"),
     U("shu_inf", "촉군 보병대", "player", GX, 26, 15, 120, 26, troop="spear")]
E = []
def e(name, c, r, hp, atk, **kw):
    kw.setdefault("move", 4)
    E.append(U(kw.pop("id", "e%d" % len(E)), name, "enemy", kw.pop("glb", GX), c, r, hp, atk, **kw))
e("하후연", 9, 24, 190, 40, id="xiahouyuan", boss=True, hold=True, range=2, troop="bow", glb=GV)
e("하후상", 10, 26, 140, 32, id="xiahoushang", hold=True, troop="cavalry", glb=GC, move=6)
e("장합", 25, 31, 170, 40, id="zhanghe", hold=True, troop="spear")
e("한호", 13, 27, 130, 30, id="hanhao", troop="spear")
e("하후덕", 13, 19, 130, 30, id="xiahoude", troop="halberd", glb=GV)
for c, r in ((11, 14), (12, 14)):
    e("위군 궁수", c, r, 70, 22, range=2, troop="bow", glb=GV, hold=True)
for c, r in ((17, 21), (20, 25), (12, 31), (21, 29)):
    e("위군 정병", c, r, 90, 26, troop="spear")
for c, r in ((7, 22), (6, 28)):
    e("녹각 수비", c, r, 80, 24, troop="heavy", hold=True)
e("위군 기병", 18, 32, 95, 28, troop="cavalry", glb=GC, move=6)

# --- checks: units on passable free ground, everyone can walk to 하후연's camp
for u in P + E:
    c, r = u["tile"]
    if not passable(c, r):
        raise SystemExit("unit %s on %s/%s" % (u["name"], T[r][c], occ.get((c, r))))
def reach(start):
    seen, q = {start}, [start]
    while q:
        c, r = q.pop()
        for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (c + dc, r + dr)
            if n in seen or not (0 <= n[0] < C and 0 <= n[1] < R):
                continue
            if (passable(*n) or T[n[1]][n[0]] == "river" and occ.get(n) == "bridge") and abs(H[n[1]][n[0]] - H[r][c]) <= CLIMB:
                seen.add(n)
                q.append(n)
    return seen
goal = reach(tuple(P[0]["tile"]))
for u in P + E:
    if tuple(u["tile"]) not in goal:
        raise SystemExit("unit %s at %s cannot reach the player start" % (u["name"], u["tile"]))
cliffs = sum(1 for r in range(R) for c in range(C - 1) if abs(H[r][c] - H[r][c + 1]) > CLIMB and "mountain" not in (T[r][c], T[r][c + 1]) and "river" not in (T[r][c], T[r][c + 1]))
bad = [(c, r) for r in range(R) for c in range(C - 1) if 0.5 < abs(H[r][c] - H[r][c + 1]) < CLIFF
       and not {"mountain", "river"} & {T[r][c], T[r][c + 1]}]
assert not bad, bad

# --- legend: one char per (type, height)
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

m = {"_doc": __doc__.split("\n\n")[0] + " — 정군산 본산(완만한 동·남사면, 서쪽 절벽, 잔도), 대치 고지(절벽·북쪽 비탈 한 곳), "
             "하후연 진영(녹각), 장합 진영, 계곡 개울과 남쪽 협곡.",
     "name": "정군산 전투", "cols": C, "rows": R, "tile_size": 1.0, "origin": [0, 0, 0],
     "backdrop": "grand_plains_mountains",
     "objective": "하후연 격파 / 제한 턴 초과·유비 퇴각 시 패배",
     "rules": {"time": {"start": "day", "cycle": True, "per_phase": 3}, "weather_random": {"chance": 0.15, "pool": ["clear", "fog", "rain"]}, "turn_limit": 18, "smooth_ground": True,
               "win": [{"type": "defeat", "ids": ["xiahouyuan"], "text": "승리! 황충이 하후연을 베었다"}],
               "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 쓰러졌다"}]}, "camera": {"focus": [19, 18], "zoom": 22},
     "field": {"legend": legend, "rows": rows},
     "structures": S, "units": P + E,
     "paths": [{"kind": "zhandao", "cells": [list(c) for c in cells]}]}
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack",
  "when": [
   {
    "if": {
     "army_hp_below": 0.5
    },
    "then": {
     "stance": "defend",
     "target": "xiahouyuan",
     "groups": {
      "center": "army"
     }
    }
   }
  ]
 },
 "groups": [
  {
   "id": "hq",
   "name": "하후연 본진",
   "units": [
    "xiahouyuan",
    "xiahoushang",
    "hanhao",
    "e11",
    "e12"
   ],
   "order": "guard",
   "target": [
    5,
    21,
    13,
    29
   ],
   "radius": 1
  },
  {
   "id": "north",
   "name": "북쪽 진채",
   "units": [
    "e5",
    "e6",
    "xiahoude"
   ],
   "order": "guard",
   "radius": 2,
   "trigger": {
    "group": "hq",
    "attacked": True
   },
   "then": {
    "order": "reinforce",
    "target": "hq"
   }
  },
  {
   "id": "center",
   "name": "위군 정병",
   "units": [
    "e7",
    "e8",
    "e9"
   ],
   "order": "advance"
  },
  {
   "id": "zhanghe",
   "name": "장합 별동대",
   "units": [
    "zhanghe",
    "e10",
    "e13"
   ],
   "order": "hold",
   "trigger": [
    {
     "turn": 3
    },
    {
     "player_near": 5
    }
   ],
   "then": {
    "order": "flank",
    "waypoint": [
     29,
     22
    ],
    "target": "liubei"
   }
  }
 ]
}
m["rules"]["ai"] = ENEMY_AI
json.dump(m, open(os.path.join(os.path.dirname(__file__), "..", "data", "maps", "dingjun_mountain.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)
print("structures", len(S), "units", len(P), "+", len(E), "cliff edges", cliffs, "legend", len(legend))
digits = {i * 0.25: ".123456789ABCD"[i] for i in range(14)}
for r in range(R):
    print("".join("M" if T[r][c] == "mountain" else "~" if T[r][c] == "river" else "=" if T[r][c] == "road" else
                  "/" if T[r][c] == "ramp" else digits.get(round(H[r][c], 2), "?") for c in range(C)))
