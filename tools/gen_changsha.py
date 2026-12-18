# -*- coding: utf-8 -*-
"""Generates data/maps/changsha.json — 유비전 7장 장사 공략 (209), 난이도 6.

장사성 stands in the north with the 상강 (Xiang river) on its west. 관우·장비·조운 come up from the south.
Ways in: the closed 남문 (2-tile, 220) between two archer towers — 황충 (강궁, level 3) stands on the west
tower with the range +1 of the tower; a half-collapsed stretch of the east wall that can be scrambled up,
and an assault ladder on the west wall (both lead onto the wall walk; inner stairs lead down); the closed
동문 (150). Inside, the main avenue runs to the 관아 where 한현 holds with his guard; 위연 waits by the
granary. A vanguard of 장사군 and 양령 meets the attackers in the fields before the walls.
Win: 한현 falls (성 함락 — 황충 surrenders in the story). Lose: 관우 falls / 19 turns (+2 per broken gate).
Run: python tools/gen_changsha.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from liubei_maps import Field, unit, check, write, preview, GC, GX, GV, NORTH, SOUTH, WEST

C, R = 34, 32
F = Field(C, R, "grass")
W0, W1, N0, S1 = 8, 26, 2, 15
# 상강 on the west, its reed banks, paddies and fields south of the city, wooded hills to the east
for r in range(R):
    F.set(1, r, "river", -0.3); F.set(2, r, "river", -0.3); F.set(0, r, "reed_bank")
    F.set(3, r, "reed_bank" if r % 4 else "shingle")
F.fill(4, 18, 10, 24, "paddy"); F.fill(21, 19, 27, 24, "field")
F.fill(29, 3, 33, 10, "hill", 0.3); F.fill(31, 4, 33, 8, "hill_high", 0.6); F.fill(28, 13, 33, 18, "forest")
F.fill(4, 27, 9, 31, "forest")
F.fill(W0 + 1, N0 + 1, W1 - 1, S1 - 1, "village")
for c in (16, 17):
    for r in range(N0 + 1, R):
        F.set(c, r, "road")
F.fill(W0 + 1, 9, W1 + 6, 9, "road")
F.fill(13, 3, 20, 6, "plaza")                       # 관아 마당

special = {(16, S1): ("gate2_closed", {"label": "장사 남문", "hp": 220}), (13, S1): ("archer_tower", {}),
           (20, S1): ("archer_tower", {}), (W1, 9): ("gate_closed", {"rot": 90, "label": "동문", "hp": 150}),
           (W1, 12): ("wall_half", {"rot": 90}), (W1, 5): ("archer_tower", {}), (W0, 6): ("archer_tower", {})}
skip = {(17, S1)}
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
for c, r, rot in ((12, S1 - 1, 180), (22, S1 - 1, 180), (W0 + 1, 11, 90), (W1 - 1, 13, -90), (W1 - 1, 4, -90)):
    F.add("stairs", c, r, rot=rot)
F.add("ladder_assault", W0 - 1, 11)

# inside: 관아 compound, granary, houses in blocks, barricades on the avenue
F.add("govt_hall", 16, 3); F.add("office", 14, 3); F.add("office", 19, 3); F.add("paifang", 16, 7)
F.add("banner_han", 15, 5); F.add("banner_han", 18, 5); F.add("war_drum", 19, 6); F.add("well", 14, 6)
F.add("granary", 10, 4); F.add("granary", 11, 4); F.add("supplies", 10, 6)
F.add("barricade", 16, 11); F.add("barricade", 17, 8, must=False)
houses = [(10, 8), (11, 7), (13, 8), (14, 10), (11, 10), (10, 12), (13, 12), (14, 13), (20, 8), (22, 7),
          (23, 8), (19, 10), (21, 10), (23, 11), (20, 12), (22, 13), (24, 6), (21, 4), (23, 3), (12, 13)]
for i, (c, r) in enumerate(houses):
    F.add(["horsehead_house", "minga", "shophouse", "house"][i % 4], c, r, must=False)
for c, r in ((15, 9), (18, 9), (15, 12), (18, 12)):
    F.add("lantern", c, r)
# outside: the 형주군 camp in the south, farm huts, the ferry on the 상강
for c, r in ((13, 29), (20, 29), (11, 30), (22, 30)):
    F.add("tent_cao", c, r)
F.add("command_tent", 18, 30); F.add("banner_liu", 15, 28); F.add("banner_liu", 18, 28); F.add("siege_ram", 14, 27)
F.add("catapult", 21, 27); F.add("supply_cart", 12, 28)
F.add("hut_thatch", 6, 17); F.add("hut_thatch", 24, 18); F.add("scarecrow", 7, 21); F.add("well", 25, 18)
F.add("dock", 2, 20); F.add("boat", 1, 21, must=False)
for c, r in ((5, 15), (28, 25), (30, 20), (4, 9), (30, 11), (29, 28)):
    F.add("dead_tree", c, r, must=False)
F.add("rock_cluster", 31, 9); F.add("boulder_big", 32, 15)
for r in range(R):
    if F.T[r][0] == "reed_bank" and r % 2:
        F.add("reeds", 0, r, must=False)

P = [unit("guanyu", "관우", "player", 16, 26, "halberd"),
     unit("zhangfei", "장비", "player", 20, 25, "spear"),
     unit("zhaoyun", "조운", "player", 13, 25, "cavalry"),
     unit("guanping", "관평", "player", 17, 27, "spear"),
     unit("zhoucang", "주창", "player", 22, 26, "halberd"),
     unit("jing_bow", "형주 궁병", "player", 15, 27, "bow"),
     unit("jing_xbow", "형주 노병", "player", 19, 27, "crossbow"),
     unit("ram", "충차대", "player", 16, 28, "heavy", siege=3.0)]
E = []


def e(i, name, c, r, troop, level=1, **kw):
    E.append(unit(i or "e%d" % len(E), name, "enemy", c, r, troop, level, **kw))


# the city: 한현 in the 관아, 위연 by the granary, 황충 on the south-west tower
e("hanxuan", "한현", 17, 6, "heavy", 2, boss=True)
e("weiyan", "위연", 12, 6, "spear", 2, hold=True)
e("huangzhong", "황충", 13, 15, "bow", 3, hold=True)
for c, r in ((15, 4), (18, 4)):
    e(None, "장사 친위병", c, r, "heavy", 2, hold=True)
for c, r in ((20, 15), (W1, 5), (W0, 6)):
    e(None, "장사 궁수", c, r, "bow", 2, hold=True)
for c, r in ((15, 15), (19, 15), (W1, 11)):
    e(None, "성벽 수비", c, r, "spear", 1, hold=True)
for c, r in ((16, 13), (17, 12)):
    e(None, "장사 도부수", c, r, "halberd", 2, hold=True)
# the vanguard in the fields: 양령 and the 장사군
e("yangling", "양령", 17, 19, "cavalry", 1, glb=GC)
for c, r in ((14, 18), (20, 18), (12, 20), (22, 20)):
    e(None, "장사군", c, r, "spear")
e(None, "장사군 궁병", 18, 17, "bow")

m = F.map_dict(
    _doc="유비전 7장 장사 공략(209): 북쪽 장사성(서쪽 상강), 남쪽에서 관우·장비·조운이 올라온다. 닫힌 남문(궁수탑 둘, "
         "서쪽 탑 위에 황충), 동쪽 반쯤 무너진 성벽·서쪽 공성 사다리로 성벽 길에 올라 안쪽 계단으로 내려가거나, 닫힌 동문을 "
         "부순다. 성 안 대로 끝 관아에 한현, 곡창 곁에 위연. 성 앞 들판에 양령의 선봉.",
    name="장사 공략", backdrop="grand_plains_mountains", region="jingzhou",
    objective="장사성의 태수 한현을 격파하라 (황충은 항복한다) / 관우 퇴각·제한 턴 초과 시 패배",
    rules={"turn_limit": 19, "gate_bonus": 2, "weather": "clear",
           "win": [{"type": "defeat", "ids": ["hanxuan"], "text": "승리! 한현이 쓰러지고 장사성이 열렸다 — 황충이 칼을 내려놓고 항복했다"}],
           "lose": [{"type": "dead", "ids": ["guanyu"], "text": "패배 — 관우가 쓰러졌다"}],
           "timeout_text": "시간 초과 — 장사성을 떨어뜨리지 못했다"},
    camera={"focus": [17, 19], "zoom": 27})
m["units"] = P + E
check(m, objective_cells=[(17, 6)])
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack",
  "when": [
   {
    "if": {
     "gate_broken": [
      16,
      15
     ]
    },
    "then": {
     "groups": {
      "weiyan": {
       "order": "guard",
       "target": "hanxuan",
       "radius": 3
      }
     }
    }
   }
  ]
 },
 "groups": [
  {
   "id": "field",
   "name": "양령 출격대",
   "units": [
    "yangling",
    "e14",
    "e15",
    "e16",
    "e17",
    "e18"
   ],
   "order": "advance"
  },
  {
   "id": "walls",
   "name": "성벽 수비",
   "units": [
    "huangzhong",
    "e5",
    "e8",
    "e9"
   ],
   "order": "hold"
  },
  {
   "id": "gate",
   "name": "성문 도부수",
   "units": [
    "e11",
    "e12"
   ],
   "order": "guard",
   "target": [
    14,
    11,
    19,
    14
   ],
   "radius": 1
  },
  {
   "id": "hq",
   "name": "한현 친위",
   "units": [
    "hanxuan",
    "e3",
    "e4"
   ],
   "order": "guard",
   "target": [
    14,
    3,
    20,
    8
   ],
   "radius": 1
  },
  {
   "id": "weiyan",
   "name": "위연 부대",
   "units": [
    "weiyan",
    "e7"
   ],
   "order": "reinforce",
   "target": "hq"
  },
  {
   "id": "east",
   "name": "동문 수비",
   "units": [
    "e6",
    "e10"
   ],
   "order": "guard",
   "radius": 2
  }
 ]
}
UNIT_AI = {
 "e3": {
  "role": "bodyguard",
  "of": "hanxuan"
 },
 "e4": {
  "role": "bodyguard",
  "of": "hanxuan"
 }
}
for _u in E:
    if _u["id"] in UNIT_AI:
        _u["ai"] = UNIT_AI[_u["id"]]
m["rules"]["ai"] = ENEMY_AI
write(m, "changsha")
print("changsha", C, "x", R, "structures", len(F.S), "units", len(P), "+", len(E))
preview(m)
