# -*- coding: utf-8 -*-
"""Generates data/maps/zhuo_yt.json — 유비전 1장 도원결의: 탁현 의용군 (184), 난이도 1.

A small first battle. 탁현 마을 (south) where 유비·관우·장비 gathered the 의용군; a stream with two plank
bridges crosses the middle (its east end runs dry — a third, open way round); fields and a low hill on the
west bank, a copse on the east; the 황건 camp of 정원지 in the north. 등무 leads the 황건적 down to the
stream and 정원지 follows (no hold: the fight comes to the village quickly). Win: 정원지 falls. Lose: 유비 falls / 12 turns.
Run: python tools/gen_zhuo_yt.py
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from liubei_maps import Field, unit, check, write, preview, NORTH, SOUTH

C, R = 22, 18
F = Field(C, R, "grass")
# 황건 camp in the north
F.fill(6, 0, 16, 4, "camp")
# low hill on the west, copse on the east, fields round the village
F.fill(1, 5, 4, 7, "hill", 0.3); F.fill(2, 6, 3, 6, "hill_high", 0.55)
F.fill(16, 9, 20, 12, "forest")
F.fill(1, 10, 5, 12, "field"); F.fill(14, 14, 18, 16, "field")
# the stream (row 8), dry from col 17 on
for c in range(0, 17):
    F.set(c, 8, "river", -0.3)
F.set(16, 9, "reed_bank"); F.set(15, 9, "reed_bank"); F.set(0, 9, "reed_bank"); F.set(1, 7, "reed_bank")
# road: village → north bridge → camp gate
for r in range(0, R):
    if r != 8:
        F.set(10, r, "road")
for c in range(4, 11):
    F.set(c, 13, "road")
F.fill(6, 13, 15, 17, "village")
for r in range(13, R):
    F.set(10, r, "road")
F.fill(6, 13, 9, 13, "road")
# structures
F.add("bridge", 10, 8, label="탁현 나무다리")
F.add("bridge", 4, 8)
for c, r in ((7, 1), (13, 1), (15, 3), (7, 3)):
    F.add("tent_yt", c, r)
F.add("command_tent", 11, 0)
for c, r in ((9, 2), (12, 3)):
    F.add("banner_yt", c, r)
F.add("campfire", 10, 4); F.add("supplies", 14, 2); F.add("hay", 6, 4)
for c in (6, 8, 12, 14, 16):
    F.add("palisade", c, 5, edge="S")
# 탁현 village: huts, well, 의용군 banners (劉)
for c, r in ((6, 15), (8, 16), (12, 15), (14, 17), (7, 17), (13, 13)):
    F.add("hut_thatch", c, r)
F.add("well", 11, 16); F.add("banner_liu", 9, 14); F.add("banner_liu", 11, 14); F.add("weapon_rack", 12, 14)
F.add("horse_rail", 8, 14)
# 도원: peach-garden pavilion west of the village
F.add("pavilion", 3, 15)
for c, r in ((2, 14), (4, 14), (2, 16), (4, 16)):
    F.add("dead_tree", c, r)                # 복숭아나무 대용 (꽃나무 소품 없음)
F.add("scarecrow", 3, 11); F.add("rock_cluster", 19, 7); F.add("boulder_big", 1, 3); F.add("dead_tree", 18, 3)
F.add("reeds", 15, 9); F.add("reeds", 0, 9)

P = [unit("liubei", "유비", "player", 10, 11, "spear"),
     unit("guanyu", "관우", "player", 9, 10, "halberd"),
     unit("zhangfei", "장비", "player", 11, 10, "spear"),
     unit("yy1", "의용군", "player", 7, 10, "peasant", level=2),
     unit("yy2", "의용군", "player", 13, 10, "peasant", level=2),
     unit("yy3", "의용군", "player", 5, 10, "peasant", level=2)]
# tutorial: the rabble is thinned explicitly (hp/atk below the troop formula) so the first fight is short
E = [unit("chengyuanzhi", "정원지", "enemy", 11, 5, "halberd", hp=120, atk=28),
     unit("dengmao", "등무", "enemy", 10, 6, "spear", hp=100, atk=24)]
for i, (c, r) in enumerate(((8, 6), (13, 6))):
    E.append(unit("yt%d" % i, "황건적", "enemy", c, r, "peasant", hp=70, atk=17))

m = F.map_dict(
    _doc="유비전 1장 도원결의 — 탁현 의용군(184). 남쪽 탁현 마을의 의용군이 가운데 개울(나무다리 둘, 동쪽 끝은 마른 땅)을 "
         "건너 북쪽 황건 진영의 정원지를 친다. 서쪽 낮은 언덕·밭, 동쪽 숲. 첫 전투(난이도 1).",
    name="도원결의 — 탁현 의용군", backdrop="grand_plains_mountains",
    objective="황건 두목 정원지를 격파하라 / 유비 퇴각·12턴 초과 시 패배",
    rules={"turn_limit": 12, "weather": "clear",
           "win": [{"type": "defeat", "ids": ["chengyuanzhi"], "text": "승리! 관우가 정원지를 베고 탁현 의용군이 황건을 물리쳤다"}],
           "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 쓰러졌다"}],
           "timeout_text": "시간 초과 — 황건적이 탁현을 휩쓸었다"},
    camera={"focus": [10, 9], "zoom": 18})
m["units"] = P + E
check(m, objective_cells=[(11, 5)])
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack"
 },
 "groups": [
  {
   "id": "van",
   "name": "황건 선봉",
   "units": [
    "yt0",
    "yt1"
   ],
   "order": "advance"
  },
  {
   "id": "hq",
   "name": "정원지 본진",
   "units": [
    "chengyuanzhi",
    "dengmao"
   ],
   "order": "guard",
   "target": [
    8,
    3,
    14,
    7
   ],
   "trigger": [
    {
     "group": "van",
     "group_hp_below": 0.5
    },
    {
     "attacked": True
    }
   ],
   "then": "advance"
  }
 ]
}
m["rules"]["ai"] = ENEMY_AI
write(m, "zhuo_yt")
print("zhuo_yt", C, "x", R, "structures", len(F.S), "units", len(P), "+", len(E))
preview(m)
