# -*- coding: utf-8 -*-
"""Generates data/maps/xiapi_defense.json — 유비전 3장 하비성 수비 (198, 가상), 난이도 4.

유비 holds 하비성 against a 조조·여포 siege. The walled city (wall walks reached by inner stairs, archer
towers over the gates) has three ways in: the open 남문 (2-tile gate) facing the 조조 camp, the open 서문
by the 사수 (a stone bridge outside it), and a collapsed stretch of the east wall (끊어진 성벽). Assault
ladders lean on the south and west walls. 조조's main army comes up from the camp in the south, 여포's
cavalry sweeps in from the east hills a little later (they start farther out), 고순's 함진영 marches on the
west gate. Win: hold until the end of turn 7 (or rout them). Lose: 유비 falls.
Run: python tools/gen_xiapi_defense.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from liubei_maps import Field, unit, check, write, preview, GC, GX, GV, NORTH, SOUTH, EAST, WEST

C, R = 32, 30
F = Field(C, R, "grass")
W0, W1, N0, S1 = 7, 23, 3, 15                    # wall ring
# 사수 (west river) and 기수 (north), the east hills, the south fields and the 조조 camp
for r in range(R):
    F.set(1, r, "river", -0.3); F.set(2, r, "river", -0.3)
    F.set(0, r, "reed_bank"); F.set(3, r, "reed_bank" if r % 3 else "grass")
F.fill(0, 0, C - 1, 0, "river", -0.3)
F.fill(25, 2, 31, 6, "hill", 0.3); F.fill(27, 3, 30, 5, "hill_high", 0.6)
F.fill(26, 16, 31, 20, "forest"); F.fill(25, 8, 26, 13, "hill", 0.3)
F.fill(4, 18, 12, 22, "field"); F.fill(19, 18, 23, 21, "field")
F.fill(9, 24, 22, 29, "camp")
F.fill(W0 + 1, N0 + 1, W1 - 1, S1 - 1, "village")
for c in range(14, 16):
    for r in range(N0 + 1, R):
        F.set(c, r, "road")
F.fill(W0 + 1, 9, W1 - 1, 9, "road"); F.fill(3, 9, W0, 9, "road")
F.fill(12, 4, 17, 6, "plaza")                        # 관아 마당
F.fill(W1 + 1, 10, 26, 10, "road")

# --- wall ring
special = {(14, S1): ("gate2", {"label": "남문"}), (12, S1): ("archer_tower", {}), (17, S1): ("archer_tower", {}),
           (W0, 9): ("gate", {"rot": 90, "label": "서문"}), (W0, 7): ("archer_tower", {}),
           (W1, 9): ("wall_breach", {}), (W1, 10): ("wall_breach", {}), (14, N0): ("archer_tower", {})}
skip = {(15, S1)}
for c in range(W0, W1 + 1):
    for r in (N0, S1):
        if (c, r) in skip:
            continue
        if c in (W0, W1):
            F.add("wall_corner", c, r)
        elif (c, r) in special:
            k, kw = special[(c, r)]
            F.add(k, c, r, **kw)
        else:
            F.add("wall", c, r)
for r in range(N0 + 1, S1):
    for c in (W0, W1):
        if (c, r) in special:
            k, kw = special[(c, r)]
            F.add(k, c, r, **kw)
        else:
            F.add("wall", c, r, rot=90)
for c, r, rot in ((10, S1 - 1, 180), (19, S1 - 1, 180), (W0 + 1, 5, 90), (W0 + 1, 12, 90), (W1 - 1, 5, -90),
                  (W1 - 1, 13, -90), (11, N0 + 1, 0), (18, N0 + 1, 0)):
    F.add("stairs", c, r, rot=rot)
for c, r in ((10, S1 + 1), (20, S1 + 1), (W0 - 1, 12), (W0 - 1, 5)):
    F.add("ladder_assault", c, r)
F.add("stone_bridge", 1, 9); F.add("stone_bridge", 2, 9)

# --- inside: 관아, houses in blocks, granary, barricades behind the gates
F.add("govt_hall", 14, 4); F.add("office", 12, 4); F.add("office", 17, 4); F.add("banner_liu", 13, 6)
F.add("banner_liu", 16, 6); F.add("war_drum", 17, 6); F.add("well", 12, 6)
houses = [(9, 6), (10, 6), (9, 7), (19, 6), (20, 6), (20, 7), (9, 11), (10, 11), (11, 12), (18, 11), (19, 11),
          (20, 12), (12, 8), (17, 8), (11, 7), (18, 7), (21, 11), (12, 13), (17, 12)]
for i, (c, r) in enumerate(houses):
    F.add(["minga", "house", "shophouse", "hut_thatch"][i % 4], c, r, must=False)
F.add("granary", 21, 5); F.add("supplies", 21, 7); F.add("barracks", 9, 13)
F.add("barricade", 13, 12); F.add("barricade", 16, 12); F.add("barricade", 9, 10)
for c, r in ((11, 10), (18, 10), (13, 7), (16, 7)):
    F.add("lantern", c, r)
# --- outside: 조조 camp, siege engines, the east hills, burnt farmsteads
for c, r in ((10, 26), (12, 28), (18, 26), (20, 28), (17, 29)):
    F.add("tent_cao", c, r)
F.add("command_tent", 14, 28); F.add("banner_cao", 13, 26); F.add("banner_cao", 16, 26)
F.add("catapult", 11, 23); F.add("catapult", 19, 23); F.add("siege_tower", 8, 19); F.add("siege_ram", 21, 22)
F.add("supply_cart", 22, 26)
for c, r in ((5, 23), (24, 18), (6, 16), (28, 9), (27, 24), (3, 26)):
    F.add("dead_tree", c, r, must=False)
F.add("burnt_ruin", 6, 20); F.add("burnt_ruin", 22, 19); F.add("hut_thatch", 5, 19); F.add("rock_cluster", 29, 13)
F.add("rock_cluster", 26, 7); F.add("boulder_big", 30, 22)
for r in range(R):
    for c in (0, 3):
        if F.T[r][c] == "reed_bank" and r % 2:
            F.add("reeds", c, r, must=False)

P = [unit("liubei", "유비", "player", 14, 7, "spear"),
     unit("guanyu", "관우", "player", 14, 13, "halberd"),
     unit("zhangfei", "장비", "player", 21, 10, "spear"),
     unit("chendeng", "진등", "player", 15, 10, "crossbow"),
     unit("xz_bow1", "서주 궁병", "player", 12, S1, "bow", level=2),
     unit("xz_bow2", "서주 궁병", "player", 17, S1, "bow", level=2),
     unit("xz_heavy", "서주 중보병", "player", 8, 9, "heavy", level=2),
     unit("xz_inf", "서주 보병", "player", 15, 13, "spear", level=2),
     unit("xz_inf2", "서주 보병", "player", 9, 8, "spear", level=2)]
E = []


def e(i, name, c, r, troop, level=1, **kw):
    E.append(unit(i or "e%d" % len(E), name, "enemy", c, r, troop, level, yaw=kw.pop("yaw", NORTH), **kw))


# 조조's main army from the south camp (조조 himself stays in the camp)
e("caocao", "조조", 14, 27, "tiger_cav", 1, hold=True, glb=GC)
e("xuchu", "허저", 15, 22, "spear", 1)
e("xiahoudun", "하후돈", 13, 21, "spear", 1)
for c, r in ((11, 20), (17, 20)):
    e(None, "조조군 보병", c, r, "spear")
e(None, "조조군 궁병", 14, 23, "bow")
# 고순's 함진영 on the west gate
e("gaoshun", "고순", 5, 11, "xianzhen", 1, yaw=EAST)
# 여포's cavalry from the east (farther out: arrives a turn or two later)
e("lvbu", "여포", 30, 10, "cavalry", 1, glb=GC, yaw=WEST)

m = F.map_dict(
    _doc="유비전 3장 하비성 수비(198, 가상): 유비가 지키는 하비성을 조조·여포 연합군이 친다. 성문 셋(열린 남문·서문, "
         "동쪽 끊어진 성벽), 남·서 성벽의 공성 사다리, 성 안 계단으로 오르는 성벽 길과 궁수탑. 조조 본대는 남쪽 진영에서, "
         "고순의 함진영은 사수 다리 건너 서문으로, 여포 기병은 동쪽 언덕 너머에서 늦게 닥친다. 7턴을 버티면 승리.",
    name="하비성 수비", backdrop="grand_plains_mountains",
    objective="7턴 동안 하비성을 지켜라 (적을 모두 물리쳐도 승리) / 유비 퇴각 시 패배",
    rules={"time": {"start": "day", "cycle": True, "per_phase": 3}, "weather": "clear",
           "win": [{"type": "survive", "turns": 7, "text": "승리! 하비성을 끝까지 지켜 냈다 — 조조·여포가 포위를 풀었다"},
                   {"type": "rout", "text": "승리! 공성군을 모두 물리쳤다"}],
           "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 쓰러지고 하비성이 떨어졌다"}]},
    camera={"focus": [15, 14], "zoom": 26})
m["units"] = P + E
check(m, objective_cells=[(14, 7)])
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack",
  "when": [
   {
    "if": {
     "group": "south",
     "group_hp_below": 0.35
    },
    "then": {
     "groups": {
      "hq": "advance"
     }
    }
   }
  ]
 },
 "groups": [
  {
   "id": "south",
   "name": "하후돈·허저 주공",
   "units": [
    "xiahoudun",
    "xuchu",
    "e3",
    "e4",
    "e5"
   ],
   "order": "advance"
  },
  {
   "id": "west",
   "name": "고순 함진영",
   "units": [
    "gaoshun"
   ],
   "order": "hold",
   "trigger": [
    {
     "turn": 3
    },
    {
     "group": "south",
     "attacked": True
    },
    {
     "player_near": 4
    }
   ],
   "then": {
    "order": "advance",
    "target": "liubei"
   }
  },
  {
   "id": "east",
   "name": "여포 기병",
   "units": [
    "lvbu"
   ],
   "order": "hold",
   "trigger": [
    {
     "turn": 2
    },
    {
     "player_near": 5
    }
   ],
   "then": {
    "order": "pursue",
    "target": "liubei"
   }
  },
  {
   "id": "hq",
   "name": "조조 본진",
   "units": [
    "caocao"
   ],
   "order": "guard",
   "radius": 2
  }
 ]
}
m["rules"]["ai"] = ENEMY_AI
write(m, "xiapi_defense")
print("xiapi_defense", C, "x", R, "structures", len(F.S), "units", len(P), "+", len(E))
preview(m)
