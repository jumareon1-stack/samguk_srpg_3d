# -*- coding: utf-8 -*-
"""Generates data/maps/hulao_liubei.json — 유비전 2장 호뢰관 삼영전 (190), 난이도 3.

The terrain and structures are gen_hulao.py's 호뢰관 (run here without writing its file): the outer pass wall
(half-collapsed section, assault ladder, archer towers, gate), the stream across the killing ground, the main
pass (gate between towers, broken section by the east cliff) and the fortress inside. Only the armies change:
the 반동탁 연합군 (袁 banners instead of 曹) has already taken the outer wall — its gate stands open — and
유비·관우·장비, 공손찬's 백마의종 and the coalition troops form up below it; 화웅 bars the killing ground. 관우 fells him in a duel (comic huaxiong_duel);
then the gate opens and 여포 comes out with 이각·곽사 (hidden until then, event unit_dead). Win: 여포 퇴각 (falls). Lose: 유비 falls / turn limit (broken gates add turns).
Run: python tools/gen_hulao_liubei.py
"""
import copy
import io
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from liubei_maps import unit, check, write, preview, GX, GC, GV, NORTH, SOUTH


def hulao_base():
    """Run gen_hulao.py in a scratch namespace (its json file is not rewritten) and return its map dict."""
    real_open = open

    def fake_open(path, mode="r", *a, **kw):
        if "w" in mode:
            return io.StringIO()
        return real_open(path, mode, *a, **kw)

    ns = {"__file__": os.path.join(HERE, "gen_hulao.py"), "__name__": "gen_hulao", "open": fake_open,
          "print": lambda *a, **k: None}
    src = real_open(os.path.join(HERE, "gen_hulao.py"), encoding="utf-8").read()
    exec(compile(src, "gen_hulao.py", "exec"), ns)
    return copy.deepcopy(ns["m"])


m = hulao_base()
# the camp in the south is the coalition's now: 袁 (맹주 원소) and 劉 banners, coalition tents
for s in m["structures"]:
    if s["kind"] == "banner_cao":
        s["kind"] = "banner_yuan"
m["structures"].append({"kind": "banner_liu", "cell": [17, 35]})
# 외관 has already fallen to the coalition (화웅's sortie was beaten back): its gate stands open
for s in m["structures"]:
    if s["kind"] == "gate2_closed" and s.get("label") == "외관문":
        s["kind"] = "gate2"
        s.pop("hp", None)

P = [unit("liubei", "유비", "player", 14, 30, "spear"),
     unit("guanyu", "관우", "player", 13, 27, "halberd"),
     unit("zhangfei", "장비", "player", 16, 27, "spear"),
     unit("gongsunzan", "공손찬", "player", 15, 26, "baima"),
     unit("coal_inf", "연합군 보병", "player", 12, 28, "spear"),
     unit("coal_bow", "연합군 궁병", "player", 17, 29, "bow"),
     unit("coal_guard", "연합군 방패병", "player", 13, 30, "heavy"),      # 유비 곁을 지킨다
     unit("ram", "충차대", "player", 15, 29, "heavy", siege=3.0)]
E = []


def e(i, name, c, r, troop, level=1, **kw):
    E.append(unit(i or "e%d" % len(E), name, "enemy", c, r, troop, level, **kw))


# the killing ground: 화웅 and the 동탁군
e("huaxiong", "화웅", 14, 21, "heavy", 2, hold=True, glb=GX,
  # 술이 식기 전에: 관우와 맞붙으면 한 합에 쓰러진다
  withdraw={"duel_with": ["guanyu"], "duel_min": 1, "duel_radius": 1, "fatal": True,
            "duel_text": "일기토! 관우가 화웅에게 달려든다", "text": "관우가 화웅을 베었다. 술은 아직 따뜻하다",
            "story": "res://assets/story/huaxiong_duel"})
for c, r in ((12, 18), (17, 22)):
    e(None, "동탁군", c, r, "spear")
e(None, "동탁군 궁수", 16, 16, "bow")
# main pass wall
e(None, "관루 궁수", 13, 14, "crossbow", hold=True)
# behind the gate: 여포 with 이각·곽사 — hidden until 화웅 falls — and the gate guard
e("lvbu", "여포", 14, 12, "xiliang_cav", 2, boss=True, glb=GC, hidden=True,
  # 삼영전: 유관장 둘 이상과 맞붙으면 일기토 끝에, 아니면 HP 50% 아래에서 관으로 물러난다 (전사·포획 없음)
  withdraw={"hp_below": 0.5, "duel_with": ["liubei", "guanyu", "zhangfei"], "duel_min": 2, "duel_radius": 2,
            "duel_text": "삼영전! 유비·관우·장비가 여포를 에워싸고 맞붙는다",
            "text": "여포가 방천화극을 거두고 호뢰관 안으로 물러났다",
            "story": "res://assets/story/hulao_duel"})
e("lijue", "이각", 13, 11, "cavalry", 1, glb=GC, hidden=True)
e("guosi", "곽사", 15, 11, "cavalry", 1, glb=GC, hidden=True)
for c, r in ((14, 11),):
    e(None, "동탁군 정병", c, r, "halberd", 2, hold=True)

m["units"] = P + E
m["_doc"] = ("유비전 2장 호뢰관 삼영전(190): hulao_pass 의 지형·관문 그대로(gen_hulao.py), 남쪽은 반동탁 연합군 진영. "
             "외관은 이미 연합군이 빼앗아 관문이 열려 있다. 유비·관우·장비와 공손찬의 백마의종, 연합군이 외관을 지나 개울이 흐르는 "
             "살상지대의 화웅을 벤다. 화웅이 쓰러지면 호뢰관의 문이 열리고 여포가 이각·곽사와 함께 나온다.")
m["name"] = "호뢰관 삼영전"
m["objective"] = "관 앞을 막은 화웅을 베어라 / 유비 퇴각·제한 턴 초과 시 패배"
m["rules"] = {"turn_limit": 18, "gate_bonus": 2,
              "win": [{"type": "defeat", "ids": ["lvbu"], "text": "승리! 삼형제의 협공에 여포가 호뢰관을 버리고 물러났다"}],
              "lose": [{"type": "dead", "ids": ["liubei"], "text": "패배 — 유비가 쓰러졌다"}],
              "timeout_text": "시간 초과 — 연합군의 군량이 떨어져 호뢰관 공략이 무산되었다"}
m["events"] = [{"unit_dead": "huaxiong", "comics": ["res://assets/story/huaxiong_duel", "res://assets/story/liubei/ch02_lvbu"],
                "open_gate": [14, 14], "spawn": ["lvbu", "lijue", "guosi"], "look": [14, 14], "zoom": 20,
                "objective": "관에서 나온 여포를 물리쳐라 / 유비 퇴각·제한 턴 초과 시 패배",
                "message": "호뢰관의 문이 열렸다 — 여포가 나온다!"}]
m["camera"] = {"focus": [14, 22], "zoom": 25}
check(m, objective_cells=[(14, 13), (14, 10)])
# 적군 AI (scripts/enemy_ai.gd, docs/적AI.md): 고정목표·그룹 명령·발동 조건 — 매 적 차례 플래너가 판세에 맞춰 덮어쓴다
ENEMY_AI = {
 "army": {
  "stance": "attack",
  "when": [
   {
    "if": {
     "unit_dead": "huaxiong"
    },
    "then": {
     "groups": {
      "inner": "advance"
     }
    }
   }
  ]
 },
 "groups": [
  {
   "id": "van",
   "name": "화웅 선봉",
   "units": [
    "huaxiong",
    "e1",
    "e2",
    "e3"
   ],
   "order": "guard",
   "target": [
    10,
    16,
    19,
    23
   ],
   "trigger": [
    {
     "attacked": True
    },
    {
     "player_in_rect": [
      8,
      15,
      21,
      25
     ]
    }
   ],
   "then": "advance"
  },
  {
   "id": "wall",
   "name": "관루 궁수",
   "units": [
    "e4"
   ],
   "order": "hold"
  },
  {
   "id": "inner",
   "name": "관문 수비",
   "units": [
    "e8"
   ],
   "order": "guard",
   "target": [
    12,
    9,
    17,
    13
   ]
  },
  {
   "id": "lvbu",
   "name": "여포 본대",
   "units": [
    "lvbu",
    "lijue",
    "guosi"
   ],
   "order": "guard",
   "target": [
    11,
    4,
    18,
    10
   ],
   "trigger": {
    "unit_dead": "huaxiong"
   },
   "then": "advance"
  }
 ]
}
UNIT_AI = {
 "lijue": {
  "role": "bodyguard",
  "of": "lvbu"
 },
 "guosi": {
  "role": "bodyguard",
  "of": "lvbu"
 },
 "lvbu": {
  "focus": "zhangfei"
 }
}
for _u in E:
    if _u["id"] in UNIT_AI:
        _u["ai"] = UNIT_AI[_u["id"]]
m["rules"]["ai"] = ENEMY_AI
write(m, "hulao_liubei")
print("hulao_liubei", m["cols"], "x", m["rows"], "structures", len(m["structures"]), "units", len(P), "+", len(E))
preview(m)
