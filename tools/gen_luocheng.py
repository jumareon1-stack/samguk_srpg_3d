# -*- coding: utf-8 -*-
"""Generates data/maps/luocheng.json — 유비전 8장 낙성 공략 (213): 유비·방통·황충·위연 vs 장임·유괴·냉포.

  남쪽 들판        유비군 출발. 두 갈래 길이 낙성으로 간다.
  큰길 (동)        논밭 사이로 북동쪽 낙수 돌다리 → 낙성 남문(2칸, 닫힘). 다리 앞에 냉포의 진채, 다리목에 노병.
                   동쪽 끝 여울(갯벌, 느림)로 돌아 건널 수도 있다.
  낙봉파 (서)      서쪽 산과 가운데 능선 사이 좁은 숲길(양옆 덤불숲). 지름길이지만 숲 언덕에 장임의 복병이 숨어 있다
                   — 길에 들어서면 등현의 복병이 나타난다(이벤트). 고개를 넘으면 낙성 서문(1칸, 닫힘).
  낙성 (북동)      성벽·각루, 남문 양옆 궁수탑, 서벽 궁수탑, 동남쪽 반쯤 무너진 성벽(기어오를 수 있음). 관아의 장임 격파 = 함락.
승리: 장임 격파.  패배: 유비 또는 방통 퇴각, 제한 턴 초과.
Run: python tools/gen_luocheng.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lb_maplib import Map

C, R = 40, 34
m = Map(C, R, "grass")

# ---------------------------------------------------------------- terrain
m.fill(0, 0, 39, 0, "mountain", 0.9)
m.fill(0, 0, 2, 33, "mountain", 0.9)                       # 서쪽 산
m.fill(3, 1, 3, 26, "hill", 0.3)
# 가운데 능선: 낙봉파와 큰길을 가른다. 고개(낙봉파 정상) 는 r 6-7
m.fill(13, 2, 16, 25, "mountain", 0.9)
m.fill(12, 9, 12, 25, "hill", 0.3); m.fill(17, 9, 17, 22, "hill", 0.3)
m.fill(12, 26, 15, 27, "hill", 0.3)
m.fill(13, 5, 16, 8, "hill", 0.5); m.fill(13, 6, 16, 7, "road", 0.5)   # 고개 길
m.fill(12, 5, 12, 8, "hill", 0.3); m.fill(17, 5, 17, 8, "hill", 0.3)
m.set(12, 6, "road", 0.3); m.set(12, 7, "road", 0.3); m.set(17, 6, "road", 0.3); m.set(17, 7, "road", 0.3)
# 낙봉파 숲길 (c 4-11): 숲 언덕, 가운데 좁은 길, 양옆 덤불숲 벽 (복병이 숨은 숲 주머니만 남긴다)
m.fill(4, 1, 11, 27, "forest", 0.25)
for r in range(1, 28):
    m.set(7, r, "road", 0.25); m.set(8, r, "road", 0.25)
m.fill(4, 10, 5, 22, "thicket", 0.25); m.fill(10, 10, 11, 22, "thicket", 0.25)
for c0, r0 in ((4, 12), (10, 13), (4, 17), (10, 18), (4, 21), (10, 21)):   # 복병 주머니
    m.fill(c0, r0, c0 + 1, r0 + 1, "forest", 0.5)
for r in range(5, 9):                                       # 숲길 → 고개 (동쪽으로 꺾임)
    for c in range(9, 12):
        m.set(c, r, "forest", 0.25)
m.fill(8, 6, 12, 7, "road", 0.25); m.set(12, 6, "road", 0.3); m.set(12, 7, "road", 0.3)
# 고개 동쪽: 성 서쪽 숲 언덕 (c 17-21)
m.fill(18, 1, 21, 15, "forest", 0.0)
m.fill(18, 6, 21, 7, "road", 0.0)
m.fill(17, 9, 17, 15, "hill", 0.3)
# 낙수 (r 16-17), 서쪽 끝은 능선
m.fill(15, 16, 39, 17, "river", -0.3)
m.fill(36, 16, 37, 17, "tidal_flat", 0.0)                  # 여울
m.fill(17, 14, 39, 15, "grass", 0.0)                       # 성 앞 강둑
m.fill(18, 15, 39, 15, "reed_bank", 0.0)
m.fill(17, 18, 39, 18, "shingle", 0.0)
# 남쪽 들판: 논·밭, 큰길
m.fill(18, 19, 39, 33, "paddy", 0.0)
m.fill(3, 28, 17, 33, "grass", 0.0)
m.fill(24, 28, 31, 33, "field", 0.0)
m.fill(30, 19, 38, 23, "camp", 0.0)                        # 냉포 진채
road = [(9, 33), (9, 32), (10, 31), (11, 30), (12, 29), (13, 29), (14, 29), (15, 29), (16, 28), (17, 28), (18, 27),
        (19, 26), (20, 26), (21, 25), (22, 24), (23, 24), (24, 23), (25, 22), (26, 21), (27, 20), (28, 19), (29, 19),
        (29, 18), (30, 18), (29, 15), (30, 15), (29, 14), (30, 14)]
for c, r in road:
    m.set(c, r, "road", 0.0)
for r in range(27, 34):
    m.set(8, r, "road", 0.25 if r < 28 else 0.0)
    m.set(7, r, "road", 0.25 if r < 28 else 0.0)
m.fill(3, 28, 12, 28, "grass", 0.0); m.set(7, 28, "road", 0.0); m.set(8, 28, "road", 0.0)
m.fill(4, 27, 11, 27, "forest", 0.25); m.set(7, 27, "road", 0.25); m.set(8, 27, "road", 0.25)
# 낙성 안: 돌바닥
m.fill(22, 1, 37, 13, "village", 0.0)
m.fill(29, 2, 30, 13, "plaza", 0.0); m.fill(23, 7, 36, 7, "plaza", 0.0)
m.fill(38, 1, 39, 15, "forest", 0.0)

# ---------------------------------------------------------------- 낙성
G = lambda label, hp: ("gate_closed", {"label": label, "hp": hp})
G2 = lambda label, hp: ("gate2_closed", {"label": label, "hp": hp})
TW = ("archer_tower", {})
m.ring(22, 1, 37, 13, {(29, 13): G2("낙성 남문", 140), (27, 13): TW, (32, 13): TW,
                       (22, 7): G("낙성 서문", 100), (22, 10): TW, (35, 13): ("wall_half", {}),
                       (37, 7): ("postern", {"exit": "E"})})
for c, r, rot in ((26, 12, 180), (33, 12, 180), (23, 9, 90), (23, 4, 90), (30, 2, 0), (36, 10, -90)):
    m.add("stairs", c, r, rot=rot)
m.add("govt_hall", 29, 3); m.add("office", 26, 3); m.add("office", 33, 3)
m.add("granary", 24, 2); m.add("granary", 35, 2); m.add("paifang", 29, 9)
for c, r in ((25, 5), (27, 5), (32, 5), (34, 5)):
    m.add("lantern", c, r) if (c, r) not in m.occ else None
for c, r in ((24, 9), (26, 10), (33, 9), (35, 8), (25, 11), (34, 11)):
    m.add("stilt_house", c, r)
m.add("well", 27, 8); m.add("market_stall", 31, 10); m.add("supplies", 36, 4); m.add("barracks", 32, 8)
m.add("banner_faction", 28, 12, glyph="劉", cloth=[0.55, 0.35, 0.2]); m.add("banner_faction", 31, 12, glyph="劉", cloth=[0.55, 0.35, 0.2])
m.add("war_drum", 28, 5)

# 낙수 돌다리 + 다리목
for r in (16, 17):
    m.add("stone_bridge", 29, r, rot=90); m.add("stone_bridge", 30, r, rot=90)
m.add("barricade", 27, 14); m.add("barricade", 32, 14)
# 냉포 진채
for c, r in ((32, 20), (35, 20), (37, 22), (33, 23)):
    m.add("tent_yt", c, r)
m.add("command_tent", 36, 19); m.add("supplies", 31, 22); m.add("watchtower", 38, 20)
m.add("banner_faction", 30, 20, glyph="冷", cloth=[0.55, 0.35, 0.2]); m.add("campfire", 34, 22)
for c in range(30, 39):
    m.add("palisade", c, 23, edge="S") if (c, 23) not in m.occ else None
# 낙봉파: 쓰러진 고목, 비석(낙봉파), 고개 위 바위
m.add("stele", 9, 24); m.add("dead_tree", 6, 15); m.add("dead_tree", 9, 19); m.add("dead_tree", 6, 9)
m.add("boulder_big", 14, 5); m.add("boulder_big", 15, 8); m.add("rock_cluster", 13, 8)
# 들판: 농가, 물레방아, 유비군 진영
for c, r in ((21, 30), (34, 27), (37, 30), (22, 21), (36, 25)):
    m.add("stilt_house", c, r)
m.add("watermill", 33, 18); m.add("scarecrow", 26, 30); m.add("scarecrow", 35, 31); m.add("hay", 28, 29)
m.add("command_tent", 4, 31); m.add("banner_liu", 6, 30); m.add("banner_liu", 13, 31); m.add("supply_cart", 5, 33)
m.add("campfire", 4, 29)

# ---------------------------------------------------------------- units
P = [m.unit("liubei", "유비", "player", 10, 31, "spear", 2),
     m.unit("pangtong", "방통", "player", 7, 31, "strategist", 2),
     m.unit("huangzhong", "황충", "player", 14, 30, "bow", 2),
     m.unit("weiyan", "위연", "player", 12, 30, "spear", 2),
     m.unit("chendao", "진도", "player", 11, 32, "baier", 2),
     m.unit("jing_bow", "형주 궁병", "player", 15, 31, "bow", 2),
     m.unit("jing_cav", "형주 기병", "player", 16, 30, "cavalry", 2),
     m.unit("liufeng", "유봉", "player", 8, 32, "spear", 2)]
E = []


def e(uid, name, c, r, troop, level=1, **kw):
    E.append(m.unit(uid, name, "enemy", c, r, troop, level, **kw))


# 낙성
e("zhangren", "장임", 29, 6, "crossbow", 2, boss=True, hold=True, exact=True)
e("liugui", "유괴", 29, 11, "spear", 2, hold=True, exact=True)
e("t_bow1", "성루 노병", 27, 13, "crossbow", 1, hold=True, exact=True)
e("t_bow2", "성루 노병", 32, 13, "crossbow", 1, hold=True, exact=True)
e("t_bow3", "성루 궁병", 22, 10, "bow", 1, hold=True, exact=True)
e("guard1", "낙성 수비병", 24, 7, "heavy", 2, hold=True)
# 큰길: 다리목과 냉포 진채
e("lengbao", "냉포", 33, 21, "spear", 2)
e("f_spear1", "서촉 창병", 28, 21, "spear", 1)
e("f_spear2", "서촉 창병", 35, 21, "spear", 1)
e("f_bow1", "서촉 궁병", 31, 21, "bow", 1)
e("f_xbow", "다리목 노병", 31, 15, "crossbow", 1, hold=True)
# 낙봉파: 척후 하나만 보이고, 나머지는 숲에 숨어 있다
e("scout", "서촉 척후", 8, 20, "spear", 1, hold=True)
amb = []
for uid, name, c, r, troop, lv in (("dengxian", "등현", 4, 17, "spear", 2), ("a_bow1", "복병 궁병", 4, 12, "bow", 1),
                                   ("a_bow2", "복병 궁병", 10, 13, "bow", 1), ("a_bow3", "복병 궁병", 10, 18, "bow", 1),
                                   ("a_spear", "복병 창병", 10, 21, "spear", 1)):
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
   "id": "castle",
   "name": "낙성 수비",
   "units": [
    "zhangren",
    "liugui",
    "guard1"
   ],
   "order": "guard",
   "radius": 2
  },
  {
   "id": "towers",
   "name": "성루 노병",
   "units": [
    "t_bow1",
    "t_bow2",
    "t_bow3",
    "f_xbow"
   ],
   "order": "hold"
  },
  {
   "id": "camp",
   "name": "냉포 진채",
   "units": [
    "lengbao",
    "f_spear1",
    "f_spear2",
    "f_bow1"
   ],
   "order": "guard",
   "radius": 2,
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
   "id": "ambush",
   "name": "낙봉파 복병",
   "units": [
    "scout",
    "dengxian",
    "a_bow1",
    "a_bow2",
    "a_bow3",
    "a_spear"
   ],
   "order": "ambush",
   "trigger": {
    "player_in_rect": [
     4,
     9,
     11,
     26
    ]
   },
   "then": {
    "order": "pursue",
    "target": "pangtong"
   }
  }
 ]
}
UNIT_AI = {
 "dengxian": {
  "focus": "pangtong"
 },
 "a_bow1": {
  "focus": "pangtong"
 },
 "a_bow2": {
  "focus": "pangtong"
 },
 "a_bow3": {
  "focus": "pangtong"
 }
}
for _u in E:
    if _u["id"] in UNIT_AI:
        _u["ai"] = UNIT_AI[_u["id"]]
m.write("luocheng", {
    "_doc": "유비전 8장 낙성 공략(213): 남쪽 들판에서 두 길 — 동쪽 큰길(냉포 진채·낙수 돌다리·여울 → 낙성 남문)과 "
            "서쪽 낙봉파 숲길(좁은 지름길, 숲 언덕에 장임의 복병 → 낙성 서문). 방통이 쓰러지면 패배.",
    "name": "낙성 공략", "backdrop": "grand_plains_mountains", "region": "shu",
    "objective": "낙성의 장임 격파 / 유비·방통 퇴각 또는 28턴 초과 시 패배 — 낙봉파의 복병을 조심하라",
    "rules": {"ai": ENEMY_AI, "turn_limit": 28, "gate_bonus": 2, "weather": "clear",
              "timeout_text": "시간 초과 — 낙성을 끝내 떨어뜨리지 못했다",
              "win": [{"type": "defeat", "ids": ["zhangren"], "text": "승리! 장임이 사로잡히고 낙성이 함락되었다"}],
              "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 쓰러졌다"},
                       {"type": "dead", "ids": ["pangtong"], "text": "패배 — 방통이 낙봉파에서 쓰러졌다…"}]},
    "events": [{"id": "ambush", "trigger": [4, 9, 11, 26], "spawn": amb, "look": [8, 16], "zoom": 22,
                "message": "낙봉파 — 숲 언덕에서 장임의 복병이 일어난다! 방통을 지켜라"}],
    "camera": {"focus": [20, 22], "zoom": 30}})
