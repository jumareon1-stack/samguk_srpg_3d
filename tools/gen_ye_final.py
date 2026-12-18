# -*- coding: utf-8 -*-
"""Generates data/maps/ye_final.json — 유비전 12장 업성 결전 (222): 유비 본대 + 강유·제갈량 vs 조비·사마의·장합.

  남쪽 벌판 (r 22-45)   유비군 출발. 넓은 들판에 동산 몇 개(동산 마루: 사거리 +1), 가운데를 장수(漳水)가 가로지른다 —
                       돌다리 하나와 여울 셋. 강 북쪽에 장합·조진·조휴의 위군 야전군이 진을 친다.
                       강을 건너면 사마의가 숨겨 둔 양 날개 복병(곽회·하후패)이 숲에서 나온다(이벤트).
  업성 (c 8-37, r 3-19) 성벽·각루, 남문(2칸) 양옆 궁수탑, 서문(1칸), 서벽 남쪽은 지난 싸움에 무너진 끊어진 성벽.
                       성 안 서쪽 동작대(대지, 높이 0.75: 사거리 +1)에 궁병, 궁궐에 조비와 허저.
승리: 조비 격파.  패배: 유비 퇴각, 제한 턴 초과.
Run: python tools/gen_ye_final.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lb_maplib import Map

C, R = 46, 46
m = Map(C, R, "grass")

# ---------------------------------------------------------------- terrain
m.fill(0, 0, 45, 1, "forest", 0.0)
m.fill(0, 0, 3, 45, "forest", 0.0); m.fill(42, 0, 45, 45, "forest", 0.0)
m.fill(0, 0, 1, 20, "mountain", 0.9); m.fill(44, 0, 45, 20, "mountain", 0.9)
m.fill(8, 3, 37, 19, "village", 0.0)
m.fill(21, 3, 24, 19, "plaza", 0.0); m.fill(9, 15, 36, 16, "plaza", 0.0)
m.fill(4, 20, 41, 21, "road", 0.0)                        # 성 앞 길
# 벌판: 풀밭·밭, 동산
for r in range(22, 46):
    for c in range(4, 42):
        z = math.sin(c * 0.41 + 1.3) * math.cos(r * 0.37) + 0.5 * math.sin(c * 0.13 + r * 0.21)
        m.set(c, r, "meadow" if z > 0.55 else ("field" if z < -0.75 else "grass"), 0.0)


def knoll(cx, cy, rad):
    for r in range(cy - rad - 1, cy + rad + 2):
        for c in range(cx - rad - 1, cx + rad + 2):
            d = math.hypot(c - cx, (r - cy) * 1.2)
            if d <= rad * 0.55:
                m.set(c, r, "knoll_top", 0.5)
            elif d <= rad:
                m.set(c, r, "knoll", 0.25)


knoll(12, 26, 3); knoll(33, 25, 3); knoll(22, 25, 2); knoll(8, 38, 2); knoll(37, 37, 2)
# 장수 (r 30-31) 굽이쳐 흐른다
RIV = {}
for c in range(0, 46):
    r0 = 30 + int(round(0.9 * math.sin(c * 0.25)))
    RIV[c] = r0
    m.set(c, r0, "river", -0.3); m.set(c, r0 + 1, "river", -0.3)
    for rr in (r0 - 1, r0 + 2):
        if m.T[rr][c] in ("grass", "meadow", "field"):
            m.set(c, rr, "reed_bank" if (c * 7) % 5 == 0 else "shingle", 0.0)
FORDS = (9, 10), (31, 32), (40, 41)
for pair in FORDS:
    for c in pair:
        m.set(c, RIV[c], "tidal_flat", 0.0); m.set(c, RIV[c] + 1, "tidal_flat", 0.0)
# 큰길: 남쪽 진영 → 돌다리 (c 22-23) → 남문
for r in range(20, 46):
    m.set(22, r, "road", 0.0); m.set(23, r, "road", 0.0)
for c in (22, 23):
    m.set(c, RIV[c], "river", -0.3); m.set(c, RIV[c] + 1, "river", -0.3)
# 양 날개 숲 (복병 자리)
m.fill(4, 22, 7, 29, "forest", 0.0); m.fill(38, 22, 41, 29, "forest", 0.0)
m.fill(4, 40, 41, 45, "grass", 0.0); m.fill(15, 41, 30, 45, "camp", 0.0)
for r in range(40, 46):
    m.set(22, r, "road", 0.0); m.set(23, r, "road", 0.0)
# 동작대: 성 안 서쪽 대지 (0.75), 비탈 두 줄
m.fill(10, 5, 14, 9, "plateau", 0.75)
for c in (11, 12):
    m.set(c, 10, "ramp", 0.5); m.set(c, 11, "ramp", 0.25)

# ---------------------------------------------------------------- 업성
G = lambda label, hp: ("gate_closed", {"label": label, "hp": hp})
G2 = lambda label, hp: ("gate2_closed", {"label": label, "hp": hp})
TW = ("archer_tower", {})
m.ring(8, 3, 37, 19, {(22, 19): G2("업성 남문", 240), (19, 19): TW, (26, 19): TW, (32, 19): TW,
                      (8, 12): G("업성 서문", 170), (8, 16): ("wall_breach", {}), (8, 17): ("wall_breach", {}),
                      (37, 12): G("업성 동문", 200), (37, 7): TW, (13, 19): ("wall_half", {})})
for c, r, rot in ((18, 18, 180), (27, 18, 180), (33, 18, 180), (9, 9, 90), (36, 9, -90), (36, 15, -90), (16, 4, 0), (29, 4, 0)):
    m.add("stairs", c, r, rot=rot)
# 궁성: 궁궐을 두른 안쪽 성벽, 궁성문(2칸) 양옆 궁수탑
m.ring(17, 4, 28, 12, {(22, 12): G2("업성 궁성문", 200), (19, 12): TW, (26, 12): TW})
for c, r, rot in ((18, 11, 180), (27, 11, 180)):
    m.add("stairs", c, r, rot=rot)
m.add("palace", 21, 5); m.add("pagoda", 18, 5); m.add("pagoda", 26, 5); m.add("paifang", 22, 10)
for c, r in ((20, 8), (25, 8), (20, 10), (25, 10)):
    m.add("lantern", c, r)
m.add("pavilion", 12, 6); m.add("beacon_tower", 14, 5)                 # 동작대 위 누각·봉수대
m.add("stele", 10, 8)
m.add("govt_hall", 30, 6); m.add("library", 33, 7); m.add("office", 34, 5); m.add("granary", 34, 9)
m.add("barracks", 30, 10); m.add("war_drum", 25, 13); m.add("supplies", 31, 12)
for c, r, k in ((11, 14, "minga"), (14, 13, "shophouse"), (17, 13, "inn"), (16, 17, "house"), (28, 17, "market_stall"),
                (30, 14, "shophouse"), (33, 13, "minga"), (35, 17, "house"), (12, 17, "burnt_ruin"), (10, 13, "minga")):
    m.add(k, c, r)
for c, r in ((20, 17), (25, 17)):
    m.add("barricade", c, r)
m.add("banner_cao", 21, 18); m.add("banner_cao", 24, 18)
# 장수 돌다리, 위군 진채 (강 북쪽)
for c in (22, 23):
    for r in (RIV[c], RIV[c] + 1):
        m.add("stone_bridge", c, r, rot=90)
for c, r in ((15, 23), (29, 23), (18, 27), (27, 27)):
    m.try_add("tent_cao", c, r)
m.add("command_tent", 25, 22); m.add("banner_cao", 20, 23); m.add("banner_cao", 26, 23); m.add("horse_rail", 30, 27)
for c in range(16, 30):
    if c not in (22, 23):
        m.try_add("palisade", c, 28, edge="S")
# 유비 본진
for c, r in ((16, 42), (28, 42), (18, 44), (26, 44)):
    m.add("tent_yt", c, r)
m.add("command_tent", 20, 43); m.add("banner_liu", 21, 41); m.add("banner_han", 24, 41); m.add("supply_cart", 25, 43)
m.add("war_drum", 19, 41)
for c, r in ((6, 33), (15, 35), (30, 34), (38, 33), (12, 40), (34, 41)):
    m.try_add("dead_tree", c, r)
m.try_add("boulder_big", 28, 36); m.try_add("rock_cluster", 16, 37)

# ---------------------------------------------------------------- units
P = [m.unit("liubei", "유비", "player", 22, 43, "spear", 2),
     m.unit("zhugeliang", "제갈량", "player", 23, 43, "strategist", 2),
     m.unit("jiangwei", "강유", "player", 20, 39, "crossbow", 2),
     m.unit("zhaoyun", "조운", "player", 25, 39, "cavalry", 2),
     m.unit("machao", "마초", "player", 30, 39, "xiliang_cav", 1),
     m.unit("huangzhong", "황충", "player", 17, 40, "bow", 2),
     m.unit("weiyan", "위연", "player", 13, 39, "spear", 2),
     m.unit("madai", "마대", "player", 33, 40, "cavalry", 2),
     m.unit("guanxing", "관흥", "player", 22, 38, "halberd", 2),
     m.unit("zhangbao", "장포", "player", 24, 38, "halberd", 2),
     m.unit("baier", "백이병", "player", 21, 42, "baier", 2),
     m.unit("ram", "충차대", "player", 23, 40, "heavy", 2, siege=3.0)]
E = []


def e(uid, name, c, r, troop, level=1, **kw):
    E.append(m.unit(uid, name, "enemy", c, r, troop, level, **kw))


# 업성 안
e("caopi", "조비", 22, 8, "heavy", 3, boss=True, hold=True, exact=True)
e("xuchu", "허저", 23, 9, "heavy", 3, hold=True)
e("chenqun", "진군", 21, 9, "strategist", 2, hold=True)
e("c_hb", "호위 중보병", 22, 10, "heavy", 3, hold=True)
e("c_pt1", "궁성 노병", 19, 12, "crossbow", 3, hold=True, exact=True)
e("c_pt2", "궁성 노병", 26, 12, "crossbow", 3, hold=True, exact=True)
e("c_t1", "성루 노병", 19, 19, "crossbow", 3, hold=True, exact=True)
e("c_t2", "성루 노병", 26, 19, "crossbow", 3, hold=True, exact=True)
e("c_t3", "성루 궁병", 32, 19, "bow", 2, hold=True, exact=True)
e("c_tq", "동작대 궁병", 13, 8, "bow", 3, hold=True, exact=True)
e("c_tq2", "동작대 노병", 11, 7, "crossbow", 2, hold=True)
e("c_g1", "업성 수비병", 10, 16, "heavy", 2, hold=True)
e("c_g2", "업성 수비병", 22, 16, "qingzhou", 3, hold=True)
e("c_g3", "업성 수비병", 30, 16, "qingzhou", 2, hold=True)
# 야전군 (강 북쪽)
e("simayi", "사마의", 22, 25, "strategist", 3, hold=True)
e("zhanghe", "장합", 18, 25, "cavalry", 3)
e("caozhen", "조진", 26, 26, "spear", 3)
e("caoxiu", "조휴", 31, 24, "cavalry", 3)
e("xiahoushang", "하후상", 12, 25, "spear", 3)
e("f_tb1", "호표기", 15, 26, "tiger_cav", 2)
e("f_tb2", "호표기", 29, 26, "tiger_cav", 2)
e("f_tb3", "호표기", 17, 22, "tiger_cav", 3)
e("f_tb4", "호표기", 28, 22, "tiger_cav", 3)
e("f_qz1", "청주병", 20, 28, "qingzhou", 3)
e("f_qz2", "청주병", 25, 28, "qingzhou", 3)
e("f_x1", "위군 노병", 12, 26, "crossbow", 3, hold=True)
e("f_x2", "위군 노병", 33, 25, "crossbow", 3, hold=True)
e("f_x3", "위군 노병", 22, 23, "crossbow", 2, hold=True)
# 사마의의 복병 (양 날개 숲)
amb = []
for uid, name, c, r, troop, lv in (("guohuai", "곽회", 5, 24, "spear", 3), ("w_amb1", "위군 복병", 6, 27, "halberd", 2),
                                   ("xiahouba", "하후패", 39, 24, "cavalry", 3), ("w_amb2", "위군 복병", 40, 27, "halberd", 2),
                                   ("w_amb3", "위군 복병 노병", 6, 22, "crossbow", 2), ("w_amb4", "위군 복병 노병", 39, 22, "crossbow", 2)):
    e(uid, name, c, r, troop, lv, hidden=True, exact=True)
    amb.append(uid)

goal = tuple(E[0]["tile"])
m.check(goal)
m.preview()
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack"
 },
 "groups": [
  {
   "id": "palace",
   "name": "조비 친위",
   "units": [
    "caopi",
    "xuchu",
    "chenqun",
    "c_hb"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "walls",
   "name": "업성 성루",
   "units": [
    "c_pt1",
    "c_pt2",
    "c_t1",
    "c_t2",
    "c_t3",
    "c_tq",
    "c_tq2"
   ],
   "order": "hold"
  },
  {
   "id": "city",
   "name": "업성 수비병",
   "units": [
    "c_g1",
    "c_g2",
    "c_g3"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "field",
   "name": "위 야전군",
   "units": [
    "zhanghe",
    "caozhen",
    "caoxiu",
    "xiahoushang",
    "f_tb1",
    "f_tb2",
    "f_tb3",
    "f_tb4",
    "f_qz1",
    "f_qz2"
   ],
   "order": "advance",
   "trigger": {
    "group_hp_below": 0.35
   },
   "then": {
    "order": "guard",
    "target": "simayi",
    "radius": 3
   }
  },
  {
   "id": "simayi",
   "name": "사마의 본영",
   "units": [
    "simayi",
    "f_x1",
    "f_x2",
    "f_x3"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "amb_w",
   "name": "곽회 복병",
   "units": [
    "guohuai",
    "w_amb1",
    "w_amb3"
   ],
   "order": "ambush",
   "trigger": {
    "player_in_rect": [
     4,
     20,
     41,
     29
    ]
   },
   "then": {
    "order": "advance",
    "target": "liubei"
   }
  },
  {
   "id": "amb_e",
   "name": "하후패 복병",
   "units": [
    "xiahouba",
    "w_amb2",
    "w_amb4"
   ],
   "order": "ambush",
   "trigger": {
    "player_in_rect": [
     4,
     20,
     41,
     29
    ]
   },
   "then": {
    "order": "advance",
    "target": "liubei"
   }
  }
 ]
}
m.write("ye_final", {
    "_doc": "유비전 12장 업성 결전(222): 남쪽 벌판(동산·장수와 돌다리·여울 셋)에서 위 야전군(장합·조진·조휴, 사마의)을 깨고, "
            "강을 건너면 양 날개 숲에서 사마의의 복병이 나온다. 업성은 남문·서문·동문(닫힘), 무너진 서벽, 반쯤 무너진 남벽, "
            "성 안 서쪽 동작대(높은 대지, 사거리 +1). 궁궐의 조비를 격파하면 승리.",
    "name": "업성 결전", "backdrop": "grand_plains_mountains",
    "objective": "업성의 조비 격파 / 유비 퇴각 또는 24턴 초과 시 패배 — 강을 건너면 사마의의 복병을 조심하라",
    "rules": {"ai": ENEMY_AI, "turn_limit": 24, "gate_bonus": 1, "weather": "clear",
              "timeout_text": "시간 초과 — 조비가 업성을 버리고 북으로 달아났다",
              "win": [{"type": "defeat", "ids": ["caopi"], "text": "승리! 조비가 항복하고 업성이 함락되었다 — 위가 무너졌다"}],
              "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 쓰러졌다"}]},
    "events": [{"id": "ambush", "trigger": [4, 20, 41, 29], "spawn": amb, "look": [22, 25], "zoom": 34,
                "message": "사마의의 복병이다! — 양 날개 숲에서 곽회·하후패가 쏟아져 나온다"}],
    "camera": {"focus": [22, 33], "zoom": 34}})
