# -*- coding: utf-8 -*-
"""Generates data/maps/bowang_fire.json — 유비전 4장 박망파 화공 (202), 난이도 4.

A long north→south valley (박망파). 하후돈·우금's vanguard marches in from the north along the road. In the
middle the valley pinches between wooded slopes and the floor is thick with dry reeds (마른 갈대밭: walks like
grass, goes up like tinder) on both sides of the road — the fire trap. 관우 waits on the west slope, 장비 on the east
slope, 조운 and 유비 (the bait) stand on the road south of the reeds, 제갈량 watches from a knoll (동산 마루,
range +1) at the south end. 화계 into the reed bed burns the column as it comes through; big fires are walls
nobody can cross. Dusk, turning to night. Win: 하후돈 and 우금 both fall. Lose: 유비 falls / 11 turns.
Run: python tools/gen_bowang_fire.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from liubei_maps import Field, unit, check, write, preview, GC, GX, GV, NORTH, SOUTH

C, R = 26, 34
F = Field(C, R, "grass")


def edges(r):
    """valley floor [lo, hi] per row: wide at both ends, pinched in the middle (rows 12-21)"""
    pinch = max(0.0, 1.0 - abs(r - 16.5) / 6.0)
    lo = 7.5 + 0.8 * math.sin(r * 0.55) + 2.4 * pinch
    hi = 18.5 - 0.8 * math.sin(r * 0.6 + 1.0) - 2.4 * pinch
    return int(round(lo)), int(round(hi))


for r in range(R):
    lo, hi = edges(r)
    for c in range(C):
        if c < lo - 3 or c > hi + 3:
            F.set(c, r, "mountain", 1.2)
        elif c < lo - 1 or c > hi + 1:
            F.set(c, r, "forest" if (c + r) % 3 else "hill_high", 0.6)       # upper slopes
        elif c < lo or c > hi:
            F.set(c, r, "forest" if (c * 7 + r) % 4 else "hill", 0.3)        # lower slopes
# the road, the reed bed in the pinch, meadows at the ends
for r in range(R):
    lo, hi = edges(r)
    for c in range(lo, hi + 1):
        if c in (12, 13):
            F.set(c, r, "road")
        elif 10 <= r <= 22:
            F.set(c, r, "dry_reeds")
        elif r < 6 or r > 26:
            F.set(c, r, "meadow" if (c + r) % 4 else "grass")
# a dry stream bed crossing the south (marsh) and the knoll for 제갈량
for c in range(edges(25)[0], edges(25)[1] + 1):
    if c not in (12, 13):
        F.set(c, 25, "marsh")
for c, r, t, h in ((16, 29, "knoll", 0.3), (17, 29, "knoll", 0.3), (16, 30, "knoll_top", 0.55), (17, 30, "knoll_top", 0.55),
                   (18, 30, "knoll", 0.3), (16, 31, "knoll", 0.3), (17, 31, "knoll", 0.3), (15, 30, "knoll", 0.3)):
    F.set(c, r, t, h)

# structures: reeds clumps, the 劉 camp in the south, abandoned farm in the north, rocks on the slopes
for r in range(10, 23):
    lo, hi = edges(r)
    for c in range(lo, hi + 1):
        if F.T[r][c] == "dry_reeds" and (c * 5 + r * 3) % 4 != 0:
            F.add("reeds", c, r)
F.add("bridge", 12, 25) if False else None
for c, r in ((9, 31), (11, 32), (14, 33), (19, 32)):
    F.add("tent_cao", c, r, must=False) if False else F.add("hut_thatch", c, r, must=False)
F.add("banner_liu", 11, 29); F.add("banner_liu", 14, 29); F.add("campfire", 13, 31); F.add("supply_cart", 10, 30)
F.add("banner_cao", 12, 1); F.add("banner_cao", 14, 1); F.add("supply_cart", 10, 2); F.add("campfire", 16, 3)
for c, r in ((8, 4), (17, 6), (9, 24), (16, 26), (7, 13), (18, 18), (19, 9)):
    F.add("rock_cluster" if (c + r) % 2 else "dead_tree", c, r, must=False)
F.add("hut_thatch", 17, 3); F.add("hay", 18, 4); F.add("scarecrow", 9, 5)

P = [unit("liubei", "유비", "player", 12, 26, "spear"),
     unit("zhugeliang", "제갈량", "player", 16, 30, "strategist"),
     unit("guanyu", "관우", "player", 7, 18, "halberd"),
     unit("zhangfei", "장비", "player", 18, 16, "spear"),
     unit("zhaoyun", "조운", "player", 13, 26, "cavalry"),
     unit("shu_inf", "유비군 보병", "player", 11, 27, "spear"),
     unit("shu_bow", "유비군 궁병", "player", 14, 28, "bow"),
     unit("guanping", "관평", "player", 6, 21, "spear")]
E = []


def e(i, name, c, r, troop, level=1, **kw):
    E.append(unit(i or "e%d" % len(E), name, "enemy", c, r, troop, level, **kw))


# the vanguard column on the road (head already at the reeds), 우금 behind, 이전 with the rear
e("xiahoudun", "하후돈", 12, 9, "cavalry", 2, glb=GC)
for c, r in ((13, 10), (12, 7), (13, 6)):
    e(None, "위군 기병", c, r, "cavalry")
e("yujin", "우금", 12, 4, "spear", 2)
for c, r in ((13, 4), (11, 5), (14, 5), (12, 3)):
    e(None, "위군 보병", c, r, "spear")
e("hanhao", "한호", 13, 8, "spear")
e(None, "위군 궁병", 11, 3, "bow")
e(None, "위군 궁병", 14, 3, "bow")
e("lidian", "이전", 13, 1, "crossbow", 1, hold=True)

m = F.map_dict(
    _doc="유비전 4장 박망파 화공(202): 북→남으로 긴 골짜기. 하후돈·우금의 선봉이 북쪽에서 길 따라 내려오고, 가운데 "
         "골이 좁아지는 곳 길 양옆은 마른 갈대밭(불이 잘 붙음), 양쪽 비탈은 숲. 서쪽 비탈에 관우·관평, 동쪽에 장비가 숨고, "
         "길 남쪽에 유비(미끼)·조운, 남쪽 끝 동산 마루에 제갈량. 화계로 갈대밭의 적 행렬을 태운다. 황혼에서 밤으로.",
    name="박망파 화공", backdrop="grand_plains_mountains",
    objective="화계로 적 선봉을 태우고 하후돈·우금을 격파하라 / 유비 퇴각·11턴 초과 시 패배",
    rules={"wind": {"from": "SE", "strength": 1, "fixed": True}, "time": {"start": "dusk", "cycle": True, "per_phase": 4}, "weather": "clear", "turn_limit": 11,
           "win": [{"type": "defeat", "ids": ["xiahoudun", "yujin"], "text": "승리! 박망파가 불바다가 되고 하후돈·우금이 패주했다"}],
           "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 쓰러졌다"}],
           "timeout_text": "시간 초과 — 하후돈의 선봉이 신야로 밀고 들어갔다"},
    camera={"focus": [13, 20], "zoom": 24})
m["units"] = P + E
check(m, objective_cells=[(12, 9), (12, 4)])
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack"
 },
 "groups": [
  {
   "id": "van",
   "name": "하후돈 선봉",
   "units": [
    "xiahoudun",
    "e1",
    "e2",
    "e3",
    "hanhao"
   ],
   "order": "pursue",
   "target": "liubei",
   "trigger": {
    "group_hp_below": 0.3
   },
   "then": {
    "order": "guard",
    "target": "yujin",
    "radius": 3
   }
  },
  {
   "id": "main",
   "name": "우금 본대",
   "units": [
    "yujin",
    "e5",
    "e6",
    "e7",
    "e8",
    "e10",
    "e11"
   ],
   "order": "reinforce",
   "target": "van"
  },
  {
   "id": "rear",
   "name": "이전 후군",
   "units": [
    "lidian"
   ],
   "order": "guard",
   "radius": 2
  }
 ]
}
UNIT_AI = {
 "xiahoudun": {
  "focus": "liubei"
 }
}
for _u in E:
    if _u["id"] in UNIT_AI:
        _u["ai"] = UNIT_AI[_u["id"]]
m["rules"]["ai"] = ENEMY_AI
write(m, "bowang_fire")
print("bowang_fire", C, "x", R, "structures", len(F.S), "units", len(P), "+", len(E))
preview(m)
