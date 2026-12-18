# -*- coding: utf-8 -*-
"""Generates data/maps/xuchang_siege.json — 유비전 11장 허창 대공성 (220).

관우·장비·조운·마초·제갈량 + 오 원군 감녕 vs 조인·서황·장료.
  외성 (c 6-37, r 3-24)   해자로 둘린 큰 성. 남문(2칸, 내구 높음) 양옆 궁수탑, 서문(1칸), 서·동벽 궁수탑.
  공성 시설 (아군)         서남쪽 토산: 해자를 메우고 쌓은 흙비탈이 성벽 위로 바로 이어진다. 옆 둔덕 위 정란(井闌, 궁수탑)
                          에서 성벽을 쏜다. 동남쪽 메운 해자에 공성 사다리. 충차대(성문 피해 ×3).
  내성 (c 14-29, r 8-17)  내성문(2칸) 양옆 궁수탑, 궁 안에 조인.
  장료 출격대 (동쪽 밖)    성 밖 동쪽 진채의 기병이 공성군 옆구리를 친다. 오 원군(감녕·수군)은 동쪽 영수에서 배로 온다.
승리: 조인 격파(허창 함락).  패배: 제갈량 퇴각, 제한 턴 초과.
Run: python tools/gen_xuchang_siege.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lb_maplib import Map

C, R = 46, 40
m = Map(C, R, "grass")

# ---------------------------------------------------------------- terrain
m.fill(0, 0, 45, 1, "forest", 0.0)
m.fill(4, 2, 39, 26, "moat", -0.3)                         # 해자 (안은 성으로 덮는다)
m.fill(6, 3, 37, 24, "village", 0.0)                        # 외성 안
m.fill(20, 3, 23, 24, "plaza", 0.0); m.fill(7, 20, 36, 21, "plaza", 0.0)
m.fill(14, 8, 29, 17, "plaza", 0.0)                         # 내성 안
m.fill(0, 2, 3, 39, "forest", 0.0); m.fill(0, 30, 6, 39, "hill", 0.3)
m.fill(40, 2, 45, 39, "grass", 0.0)
m.fill(43, 0, 45, 39, "river", -0.3)                        # 영수 (동쪽)
m.fill(42, 0, 42, 39, "reed_bank", 0.0)
m.fill(40, 26, 42, 26, "moat", -0.3)                        # 해자 → 영수 물길
m.fill(40, 26, 41, 26, "moat", -0.3)
m.fill(4, 27, 41, 39, "field", 0.0)
m.fill(8, 30, 36, 39, "grass", 0.0)
m.fill(16, 33, 28, 39, "camp", 0.0)                         # 촉·오 연합 본진
for r in range(27, 40):
    m.set(21, r, "road", 0.0); m.set(22, r, "road", 0.0)
m.fill(4, 27, 41, 27, "road", 0.0)                          # 해자 바깥 순환로
# 토산 (서남): 해자를 메운 흙비탈 c 10-12 → 성벽 위 (12, 24) 높이 0.96
for c in (10, 11, 12):
    m.set(c, 29, "ramp", 0.25); m.set(c, 28, "ramp", 0.5); m.set(c, 27, "ramp", 0.5)
    m.set(c, 26, "ramp", 0.75); m.set(c, 25, "ramp", 0.75)
m.fill(13, 26, 14, 27, "knoll_top", 1.0)                    # 정란 둔덕
m.set(13, 28, "knoll", 0.75)
# 동남: 메운 해자 + 공성 사다리 (31, 25)
m.fill(30, 25, 32, 26, "camp", 0.0)
# 장료 진채 (동쪽 밖)
m.fill(40, 8, 41, 20, "camp", 0.0)

# ---------------------------------------------------------------- walls
G = lambda label, hp: ("gate_closed", {"label": label, "hp": hp})
G2 = lambda label, hp: ("gate2_closed", {"label": label, "hp": hp})
TW = ("archer_tower", {})
m.ring(6, 3, 37, 24, {(21, 24): G2("허창 남문", 200), (18, 24): TW, (25, 24): TW,
                      (6, 12): G("허창 서문", 170), (6, 18): TW, (37, 18): TW, (37, 8): TW,
                      (37, 13): ("postern", {"exit": "E"}), (6, 7): ("postern", {"exit": "W"}),
                      (21, 3): G2("허창 북문", 240)})
m.ring(14, 8, 29, 17, {(21, 17): G2("내성문", 160), (18, 17): TW, (25, 17): TW, (14, 12): G("내성 서문", 150)})
# stairs onto the wall walks (inside)
for c, r, rot in ((17, 23, 180), (26, 23, 180), (7, 15, 90), (7, 21, 90), (36, 16, -90), (36, 10, -90),
                  (10, 4, 0), (32, 4, 0), (17, 16, 180), (26, 16, 180), (15, 14, 90), (28, 10, -90)):
    m.add("stairs", c, r, rot=rot)
# 해자 다리
m.add("stone_bridge", 21, 25, rot=90); m.add("stone_bridge", 22, 25, rot=90)
m.add("stone_bridge", 21, 26, rot=90); m.add("stone_bridge", 22, 26, rot=90)
m.add("bridge", 5, 12); m.add("bridge", 4, 12)
m.add("ladder_assault", 31, 25, rot=180)
for c in range(40, 43):
    m.try_add("bridge", c, 26)
# 정란 (공성 망루) 와 토산 장식
m.add("archer_tower", 14, 26)
m.add("siege_ladder", 9, 28); m.add("catapult", 16, 29); m.add("catapult", 27, 29); m.add("siege_tower", 33, 28)
m.add("siege_ram", 24, 30); m.add("supply_cart", 19, 31)

# ---------------------------------------------------------------- city dressing
m.add("palace", 20, 9); m.add("pagoda", 16, 9); m.add("pagoda", 27, 9); m.add("paifang", 21, 14)
for c, r in ((18, 13), (25, 13), (18, 15), (25, 15)):
    m.add("lantern", c, r)
m.add("library", 16, 11); m.add("office", 27, 12); m.add("shrine", 16, 15); m.add("granary", 27, 15)
m.add("pavilion", 24, 11); m.add("well", 19, 11)
# 외성 구역
for c, r in ((9, 5), (13, 5), (27, 5), (31, 5), (34, 7)):
    m.add("granary", c, r)
m.add("barracks", 9, 8, rot=90); m.add("barracks", 33, 11, rot=90); m.add("govt_hall", 9, 17)
m.add("supplies", 12, 11); m.add("supplies", 31, 15); m.add("war_drum", 20, 22); m.add("weapon_rack", 11, 13)
for c, r, k in ((8, 22, "minga"), (10, 22, "shophouse"), (14, 22, "inn"), (16, 20, "house"), (27, 20, "market_stall"),
                (30, 22, "shophouse"), (33, 22, "minga"), (35, 20, "house"), (11, 19, "minga"), (32, 19, "inn"),
                (13, 19, "house_burning"), (34, 15, "minga"), (8, 9, "minga"), (35, 5, "shophouse")):
    m.add(k, c, r)
for c, r in ((19, 20), (24, 20), (20, 19), (23, 19)):
    m.add("barricade", c, r)
m.add("banner_cao", 19, 23); m.add("banner_cao", 24, 23); m.add("banner_cao", 20, 16); m.add("banner_cao", 23, 16)
# 장료 진채
for c, r in ((41, 9), (41, 12), (41, 18)):
    m.add("tent_cao", c, r)
m.add("banner_cao", 40, 15); m.add("horse_rail", 41, 15); m.add("campfire", 40, 11)
# 연합 본진
for c, r in ((17, 34), (26, 34), (17, 37), (26, 37)):
    m.add("tent_yt", c, r)
m.add("command_tent", 19, 36); m.add("banner_liu", 20, 33); m.add("banner_sun", 23, 33); m.add("banner_han", 24, 36)
m.add("war_drum", 25, 32); m.add("supplies", 18, 32)
# 영수의 오 원군 배
m.add("warship", 44, 30, style="jiangdong"); m.add("boat", 44, 34, style="jiangdong"); m.add("boat", 43, 22)
for c, r in ((8, 34), (36, 31), (3, 25), (40, 30)):
    m.try_add("dead_tree", c, r)

# ---------------------------------------------------------------- units
P = [m.unit("zhugeliang", "제갈량", "player", 21, 34, "strategist", 2),
     m.unit("guanyu", "관우", "player", 21, 30, "halberd", 2),
     m.unit("zhangfei", "장비", "player", 23, 30, "spear", 2),
     m.unit("zhaoyun", "조운", "player", 26, 31, "cavalry", 2),
     m.unit("machao", "마초", "player", 29, 30, "xiliang_cav", 1),
     m.unit("guanping", "관평", "player", 11, 30, "spear", 2),
     m.unit("ram", "충차대", "player", 22, 31, "heavy", 2, siege=3.0),
     m.unit("jinglan", "정란 궁병대", "player", 14, 26, "bow", 2, exact=True),
     m.unit("liannu", "연노병", "player", 15, 31, "liannu", 1),
     m.unit("ganning", "감녕", "player", 42, 31, "naval", 2),
     m.unit("wu_navy", "오 수군", "player", 42, 33, "naval", 2)]
E = []


def e(uid, name, c, r, troop, level=1, **kw):
    E.append(m.unit(uid, name, "enemy", c, r, troop, level, **kw))


# 내성
e("caoren", "조인", 21, 12, "heavy", 3, boss=True, hold=True, exact=True)
e("manchong", "만총", 23, 12, "strategist", 2, hold=True)
e("i_t1", "내성 노병", 18, 17, "crossbow", 2, hold=True, exact=True)
e("i_t2", "내성 노병", 25, 17, "crossbow", 2, hold=True, exact=True)
e("i_guard1", "호위 중보병", 20, 15, "heavy", 3, hold=True)
e("i_guard2", "호위 중보병", 23, 15, "heavy", 2, hold=True)
# 외성 성벽
e("o_t1", "성루 노병", 18, 24, "crossbow", 2, hold=True, exact=True)
e("o_t2", "성루 노병", 25, 24, "crossbow", 2, hold=True, exact=True)
e("o_t3", "성루 궁병", 6, 18, "bow", 2, hold=True, exact=True)
e("o_t4", "성루 궁병", 37, 18, "bow", 2, hold=True, exact=True)
e("o_w1", "성벽 수비병", 12, 24, "heavy", 2, hold=True, exact=True)
e("o_w2", "성벽 수비병", 31, 24, "spear", 2, hold=True, exact=True)
e("o_w3", "성벽 궁병", 10, 24, "bow", 2, hold=True, exact=True)
# 외성 안 (남문 뒤)
e("xuhuang", "서황", 21, 21, "halberd", 3)
e("yuejin", "악진", 15, 21, "spear", 3)
e("lidian", "이전", 28, 21, "spear", 2)
e("y_qz1", "청주병", 18, 21, "qingzhou", 2)
e("y_qz2", "청주병", 25, 21, "qingzhou", 2)
e("y_w", "서문 수비병", 8, 12, "heavy", 2, hold=True)
# 장료 출격대 (동쪽 밖)
e("zhangliao", "장료", 40, 14, "cavalry", 3)
e("s_cav1", "호표기", 41, 16, "tiger_cav", 2)
e("s_hb", "위군 기마궁병", 41, 20, "horse_bow", 2)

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
   "id": "inner",
   "name": "내성 조인",
   "units": [
    "caoren",
    "manchong",
    "i_guard1",
    "i_guard2"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "inner_t",
   "name": "내성 노병",
   "units": [
    "i_t1",
    "i_t2"
   ],
   "order": "hold"
  },
  {
   "id": "walls",
   "name": "외성 성벽",
   "units": [
    "o_t1",
    "o_t2",
    "o_t3",
    "o_t4",
    "o_w1",
    "o_w2",
    "o_w3",
    "y_w"
   ],
   "order": "hold"
  },
  {
   "id": "garrison",
   "name": "외성 수비군",
   "units": [
    "xuhuang",
    "yuejin",
    "lidian",
    "y_qz1",
    "y_qz2"
   ],
   "order": "guard",
   "radius": 3,
   "trigger": {
    "group": "walls",
    "group_hp_below": 0.6
   },
   "then": "advance"
  },
  {
   "id": "sortie",
   "name": "장료 출격대",
   "units": [
    "zhangliao",
    "s_cav1",
    "s_hb"
   ],
   "order": "hold",
   "trigger": [
    {
     "turn": 3
    },
    {
     "player_near": 6
    }
   ],
   "then": {
    "order": "flank",
    "waypoint": [
     33,
     28
    ],
    "target": "zhugeliang"
   }
  }
 ]
}
UNIT_AI = {
 "zhangliao": {
  "focus": "zhugeliang"
 }
}
for _u in E:
    if _u["id"] in UNIT_AI:
        _u["ai"] = UNIT_AI[_u["id"]]
m.write("xuchang_siege", {
    "_doc": "유비전 11장 허창 대공성(220): 해자·외성·내성의 2중 성곽. 남문은 내구가 높아 충차대(성문 ×3)가 필요하고, 서남쪽 토산은 "
            "해자를 메운 흙비탈로 성벽 위에 바로 오른다(옆 둔덕의 정란에서 엄호 사격). 동남쪽엔 공성 사다리, 서문도 있다. "
            "성 밖 동쪽 진채의 장료 기병이 옆구리를 치고, 오 원군 감녕은 영수에서 수군으로 온다.",
    "name": "허창 공략", "backdrop": "grand_plains_mountains",
    "objective": "내성의 조인 격파 / 제갈량 퇴각 또는 22턴 초과 시 패배 — 토산·사다리로 성벽을 넘고, 충차로 성문을 부숴라",
    "rules": {"ai": ENEMY_AI, "turn_limit": 22, "gate_bonus": 1, "weather": "clear",
              "timeout_text": "시간 초과 — 위의 구원군이 허창에 이르렀다",
              "win": [{"type": "defeat", "ids": ["caoren"], "text": "승리! 조인이 무릎 꿇고 허창이 함락되었다"}],
              "lose": [{"type": "dead", "ids": ["zhugeliang"], "text": "패배 — 군사 제갈량이 쓰러져 공성이 무너졌다"}]},
    "camera": {"focus": [22, 28], "zoom": 32}})
