# -*- coding: utf-8 -*-
"""Generates data/maps/jianye_final.json — 유비전 13장 강동, 천하통일 (225): 촉 전군 vs 손권·육손·주태·감녕.

화면 아래(남쪽 행)가 유수구 쪽 강북, 위(북쪽 행)가 건업이 있는 강남이다.
  강북 (r 29-43)          유비군 진영. 유수(濡須)가 장강으로 흘러드는 물길(다리 하나)이 진영 동쪽을 가른다.
  장강 (r 20-28)          세 갈래 도하:
                          · 서쪽 모래톱 (c 6-7): 갯벌·모래섬이 이어진 느린 얕은 길 → 강남 서쪽 숲 언덕.
                          · 가운데: 아군 배다리(투함, 불 안 붙음) 셋이 강 가운데까지 → 쇠사슬로 묶은 오 수채 선단(몽충·투함,
                            누선 기함에 육손) → 나루로 강남 물가. 선단은 불에 탄다(제갈량의 화계).
                          · 동쪽 여울 (c 43-44): 곧은 갯벌 여울 → 유수 보루(서성·주연).
                          수군(감녕·한당·능통 / 아군 형주 수군)은 강을 헤엄쳐 건넌다.
  강남 (r 2-19)           물가 → 석두성 강벽(r 15, 수문 2칸 닫힘, 궁수탑 넷; 양 끝은 열려 돌아갈 수 있다) → 시가 → 건업궁
                          (2칸 정문·동서문 닫힘)의 손권과 주태. 강남에 오르면 서쪽 숲에서 반장의 복병이 나온다(이벤트).
승리: 손권 격파(항복).  패배: 유비 퇴각, 제한 턴 초과.
Run: python tools/gen_jianye_final.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lb_maplib import Map

C, R = 50, 44
m = Map(C, R, "grass")
RT, RB = 20, 28                                             # 장강 rows

# ---------------------------------------------------------------- terrain
m.fill(0, 0, 49, 1, "hill", 0.3)
m.fill(0, 2, 11, 19, "forest", 0.0)                         # 강남 서쪽 숲 언덕
for c, r in ((3, 5), (8, 9), (4, 14), (9, 4)):
    m.fill(c - 1, r - 1, c + 1, r + 1, "hill", 0.25)
m.fill(12, 2, 37, 14, "village", 0.0)
m.fill(23, 2, 26, 14, "plaza", 0.0); m.fill(12, 12, 37, 13, "plaza", 0.0)
m.fill(38, 2, 49, 19, "grass", 0.0); m.fill(39, 10, 48, 17, "camp", 0.0)   # 유수 보루
m.fill(12, 16, 37, 19, "sand", 0.0)                         # 석두성 아래 물가
m.fill(0, RT - 1, 49, RT - 1, "shingle", 0.0)
m.fill(0, RT, 49, RB, "river", -0.3)
m.fill(0, RB + 1, 49, RB + 1, "reed_bank", 0.0)
m.fill(0, RB + 2, 49, 43, "grass", 0.0)
for r in range(RB + 2, 44):
    for c in range(C):
        z = math.sin(c * 0.37 + 0.4) * math.cos(r * 0.45) + 0.4 * math.sin(c * 0.11 + r * 0.3)
        if z > 0.75:
            m.set(c, r, "reed_bank", 0.0)
        elif z < -0.8:
            m.set(c, r, "paddy", 0.0)
# 서쪽 모래톱 길 (c 6-7)
for r in range(RT, RB + 1):
    m.set(6, r, "tidal_flat", 0.0); m.set(7, r, "tidal_flat", 0.0)
m.fill(5, 22, 8, 23, "sand", 0.0); m.fill(5, 26, 8, 26, "sand", 0.0)
# 동쪽 여울 (c 43-44)
for r in range(RT, RB + 1):
    m.set(43, r, "tidal_flat", 0.0); m.set(44, r, "tidal_flat", 0.0)
# 유수: 강북에서 장강으로 (c 38-39)
for r in range(RB + 1, 44):
    m.set(38, r, "river", -0.3); m.set(39, r, "river", -0.3)
m.fill(14, 36, 34, 43, "camp", 0.0)                         # 유비 진영
for r in range(RB + 2, 44):
    m.set(24, r, "road", 0.0); m.set(25, r, "road", 0.0)
m.fill(0, 40, 6, 43, "hill", 0.3)

# ---------------------------------------------------------------- 석두성 강벽, 건업궁
G = lambda label, hp: ("gate_closed", {"label": label, "hp": hp})
G2 = lambda label, hp: ("gate2_closed", {"label": label, "hp": hp})
TW = ("archer_tower", {})
# 강벽: r 15, c 12-37 (corners at the ends, open flanks)
for c in range(12, 38):
    if c in (12, 37):
        m.add("wall_corner", c, 15)
    elif c == 24:
        m.add("gate2_closed", 24, 15, label="석두성 수문", hp=240)
    elif c == 25:
        continue
    elif c in (16, 21, 28, 33):
        m.add("archer_tower", c, 15)
    else:
        m.add("wall", c, 15)
for c in (17, 20, 29, 32):
    m.add("stairs", c, 14, rot=180)
m.ring(18, 3, 31, 10, {(24, 10): G2("건업궁 정문", 260), (21, 10): TW, (28, 10): TW,
                       (18, 6): G("건업궁 서문", 170), (31, 6): G("건업궁 동문", 170)})
for c, r, rot in ((20, 9, 180), (29, 9, 180), (19, 4, 90), (30, 4, -90)):
    m.add("stairs", c, r, rot=rot)
m.add("palace", 23, 4); m.add("pagoda", 20, 4); m.add("pagoda", 28, 4); m.add("pavilion", 21, 7)
for c, r in ((22, 7), (27, 7)):
    m.add("lantern", c, r)
m.add("well", 28, 7)
for c, r, k in ((13, 11, "horsehead_house"), (15, 12, "shophouse"), (14, 4, "horsehead_house"), (15, 8, "inn"),
                (34, 4, "horsehead_house"), (35, 8, "shophouse"), (33, 11, "horsehead_house"), (36, 12, "inn"),
                (16, 2, "granary"), (33, 2, "granary"), (13, 7, "minga"), (36, 6, "minga")):
    m.add(k, c, r, style="jiangdong")
m.add("govt_hall", 20, 12); m.add("barracks", 28, 12); m.add("war_drum", 23, 13); m.add("supplies", 31, 13)
m.add("banner_sun", 22, 14); m.add("banner_sun", 27, 14)
# 유수 보루: 목책, 망루, 천막
for c in range(39, 49):
    m.try_add("palisade", c, 18, edge="S")
for r in range(10, 18):
    m.try_add("palisade", 39, r, edge="W")
m.add("watchtower", 47, 11); m.add("watchtower", 40, 11); m.add("tent_yt", 42, 12); m.add("tent_yt", 46, 14)
m.add("command_tent", 44, 11); m.add("banner_sun", 43, 16); m.add("barricade", 42, 17); m.add("barricade", 46, 17)
m.add("beacon_tower", 48, 3)

# ---------------------------------------------------------------- 장강: 오 수채 선단 (r 21-23), 나루, 아군 배다리
m.add("louchuan", 23, 21, label="오 기함")
for r in (21, 23):
    c, i = 13, 0
    while c + 1 <= 35:
        if m.can_add("doujian", c, r) and not (r == 21 and 22 <= c <= 26):
            m.add(("mengchong", "doujian")[(i + r) % 2], c, r, flammable=True)
            m.try_add("chain_plank", c + 2, r)
        c += 3
        i += 1
for c in (14, 19, 29, 34):
    m.try_add("chain_plank", c, 22)
m.try_add("chain_plank", 24, 23)
for c in (15, 24, 25, 33):                                  # 선단 → 강남 나루
    m.try_add("dock", c, RT)
for r in range(RT, RT + 1):
    m.try_add("dock", 15, r)
for r in range(21, 24):
    m.try_add("water_palisade", 11, r); m.try_add("water_palisade", 37, r)
# 아군 배다리 (불 안 붙음): 강북 나루 → 선단 아래
LANES = (17, 24, 31)
for c in LANES:
    m.add("dock", c, RB)
    m.add("doujian", c, 26, rot=90, flammable=False, style="jiangdong")
    m.add("chain_plank", c, 25, flammable=False)
    m.add("chain_plank", c, 24, flammable=False)
for c, r in ((10, 25), (40, 23), (2, 21)):
    m.try_add("boat", c, r)
for c, r in ((5, 24), (8, 25), (4, 27), (9, 21)):
    m.try_add("reeds", c, r)
# 강북 진영
for c, r in ((16, 38), (20, 38), (29, 38), (33, 38), (18, 41), (31, 41)):
    m.add("tent_yt", c, r)
m.add("command_tent", 23, 40); m.add("banner_liu", 22, 37); m.add("banner_han", 27, 37); m.add("war_drum", 26, 40)
m.add("supply_cart", 21, 42); m.add("supplies", 28, 42)
m.add("bridge", 38, 35); m.add("bridge", 39, 35)
m.add("watermill", 40, 39); m.add("dead_tree", 8, 33); m.add("dead_tree", 45, 34)

# ---------------------------------------------------------------- units
P = [m.unit("liubei", "유비", "player", 24, 40, "spear", 2),
     m.unit("zhugeliang", "제갈량", "player", 25, 39, "strategist", 2),
     m.unit("guanyu", "관우", "player", 24, 33, "halberd", 2),
     m.unit("zhangfei", "장비", "player", 17, 32, "spear", 2),
     m.unit("zhaoyun", "조운", "player", 31, 32, "cavalry", 2),
     m.unit("machao", "마초", "player", 43, 32, "xiliang_cav", 1),
     m.unit("huangzhong", "황충", "player", 21, 33, "bow", 2),
     m.unit("jiangwei", "강유", "player", 28, 33, "crossbow", 2),
     m.unit("weiyan", "위연", "player", 7, 32, "spear", 2),
     m.unit("madai", "마대", "player", 45, 33, "cavalry", 2),
     m.unit("wangping", "왕평", "player", 9, 33, "wudang", 1),
     m.unit("baier", "백이병", "player", 23, 38, "baier", 2),
     m.unit("navy1", "형주 수군", "player", 19, 30, "naval", 2),
     m.unit("navy2", "형주 수군", "player", 30, 30, "naval", 2)]
E = []


def e(uid, name, c, r, troop, level=1, **kw):
    E.append(m.unit(uid, name, "enemy", c, r, troop, level, **kw))


# 건업궁
e("sunquan", "손권", 24, 6, "danyang", 3, boss=True, hold=True, exact=True)
e("zhoutai", "주태", 25, 7, "heavy", 3, hold=True)
e("zhugejin", "제갈근", 23, 7, "strategist", 2, hold=True)
e("p_g", "손권 친위", 24, 8, "danyang", 3, hold=True)
e("p_t1", "궁성 노병", 21, 10, "crossbow", 3, hold=True, exact=True)
e("p_t2", "궁성 노병", 28, 10, "crossbow", 3, hold=True, exact=True)
# 석두성 강벽
e("w_t1", "강벽 궁병", 16, 15, "bow", 3, hold=True, exact=True)
e("w_t2", "강벽 노병", 21, 15, "crossbow", 3, hold=True, exact=True)
e("w_t3", "강벽 노병", 28, 15, "crossbow", 3, hold=True, exact=True)
e("w_t4", "강벽 궁병", 33, 15, "bow", 3, hold=True, exact=True)
e("w_d1", "단양병", 24, 13, "danyang", 3, hold=True)
e("w_d2", "단양병", 14, 13, "danyang", 3)
e("w_d3", "단양병", 35, 13, "danyang", 3)
# 수채 선단
e("luxun", "육손", 24, 21, "strategist", 3, hold=True, exact=True)
e("ganning", "감녕", 20, 23, "naval", 3)
e("dingfeng", "정봉", 28, 23, "naval", 3)
e("handang", "한당", 15, 21, "naval", 2)
e("lingtong", "능통", 33, 21, "naval", 2)
e("n_1", "오 수군", 17, 23, "naval", 2)
e("n_2", "오 수군", 31, 23, "naval", 2)
e("n_3", "오 수군", 13, 26, "naval", 3, exact=True)
e("n_4", "오 수군", 35, 26, "naval", 3, exact=True)
e("n_5", "오 수군", 27, 25, "naval", 3, exact=True)
e("n_b1", "수채 궁병", 26, 21, "bow", 2, hold=True)
e("n_b2", "수채 궁병", 19, 21, "bow", 2, hold=True)
# 유수 보루 (동쪽 여울)
e("xusheng", "서성", 44, 15, "spear", 3)
e("zhuran", "주연", 42, 14, "crossbow", 3, hold=True)
e("e_d", "단양병", 45, 18, "danyang", 2)
e("e_b", "오 궁병", 41, 16, "bow", 2, hold=True)
# 반장의 복병 (서쪽 숲)
amb = []
for uid, name, c, r, troop, lv in (("panzhang", "반장", 8, 15, "halberd", 3), ("a_1", "오 복병", 4, 12, "danyang", 2),
                                   ("a_2", "오 복병", 10, 11, "danyang", 2), ("a_3", "오 복병 궁병", 6, 9, "bow", 2),
                                   ("sunhuan", "손환", 9, 6, "spear", 2)):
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
   "name": "손권 친위",
   "units": [
    "sunquan",
    "zhoutai",
    "zhugejin",
    "p_g"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "palace_t",
   "name": "궁성 노병",
   "units": [
    "p_t1",
    "p_t2"
   ],
   "order": "hold"
  },
  {
   "id": "riverwall",
   "name": "석두성 강벽",
   "units": [
    "w_t1",
    "w_t2",
    "w_t3",
    "w_t4",
    "w_d1"
   ],
   "order": "hold"
  },
  {
   "id": "wall_d",
   "name": "강벽 단양병",
   "units": [
    "w_d2",
    "w_d3"
   ],
   "order": "guard",
   "radius": 3
  },
  {
   "id": "fleet",
   "name": "육손 수채 선단",
   "units": [
    "luxun",
    "ganning",
    "dingfeng",
    "handang",
    "lingtong",
    "n_1",
    "n_2",
    "n_3",
    "n_4",
    "n_5",
    "n_b1",
    "n_b2"
   ],
   "order": "guard",
   "target": [
    12,
    19,
    37,
    27
   ],
   "radius": 1,
   "trigger": [
    {
     "attacked": True
    },
    {
     "player_near": 4
    }
   ],
   "then": "advance"
  },
  {
   "id": "ruxu",
   "name": "유수 보루",
   "units": [
    "xusheng",
    "zhuran",
    "e_d",
    "e_b"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "amb",
   "name": "반장 복병",
   "units": [
    "panzhang",
    "a_1",
    "a_2",
    "a_3",
    "sunhuan"
   ],
   "order": "ambush",
   "trigger": {
    "player_in_rect": [
     0,
     2,
     49,
     19
    ]
   },
   "then": {
    "order": "advance",
    "target": "liubei"
   }
  }
 ]
}
m.write("jianye_final", {
    "_doc": "유비전 13장 강동(225): 강북 유수구 진영에서 장강을 건너 건업으로. 서쪽 모래톱 길, 아군 배다리 → 쇠사슬로 묶인 "
            "오 수채 선단(육손의 기함, 불에 탄다) → 강남 나루, 동쪽 여울 → 유수 보루. 수군은 강을 헤엄친다. 강남엔 석두성 강벽(수문)과 "
            "건업궁의 손권·주태. 강남에 오르면 서쪽 숲에서 반장의 복병이 나온다.",
    "name": "강동 — 천하통일", "backdrop": "yangtze_river", "region": "jiangdong",
    "objective": "건업궁의 손권 격파(항복) / 유비 퇴각 또는 23턴 초과 시 패배 — 장강을 건너라: 모래톱·배다리·여울, 수군은 헤엄친다",
    "rules": {"ai": ENEMY_AI, "turn_limit": 23, "gate_bonus": 1, "weather": "clear",
              "timeout_text": "시간 초과 — 강동의 구원군이 몰려와 도하가 꺾였다",
              "win": [{"type": "defeat", "ids": ["sunquan"], "text": "승리! 손권이 항복했다 — 천하가 하나가 되었다"}],
              "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 장강에서 쓰러졌다"}]},
    "events": [{"id": "ambush", "trigger": [0, 2, 49, RT - 1], "spawn": amb, "look": [9, 11], "zoom": 30,
                "message": "강남에 오르자 서쪽 숲에서 반장의 복병이 일어난다!"}],
    "camera": {"focus": [25, 30], "zoom": 36}})
