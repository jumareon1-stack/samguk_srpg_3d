# -*- coding: utf-8 -*-
"""성장·특성·스킬·장비 개편 데이터 생성 (docs/성장_특성_스킬_장비.md).

한 번 돌리면 data/traits.json(고유·장비 특성 추가, kind/grades), data/general_traits.json(unique·grades),
data/rules/growth.json(새 형식), data/skills.json, data/items.json(slot·fits·범용 장비·명품 추가)을 쓴다.
여러 번 돌려도 같은 결과(생성한 레코드는 지우고 다시 만든다). 손으로 고친 값을 지키려면 이 파일의 표를 고친다.
실행: python tools/gen_rework.py
"""
import json, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
D = ROOT / "data"


def rd(p):
    return json.loads((D / p).read_text(encoding="utf-8"))


def wr(p, obj):
    (D / p).write_text(json.dumps(obj, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


MELEE = ["infantry", "heavy", "polearm", "cavalry", "naval", "beast", "militia"]
RANGED = ["archer", "crossbow", "horse_archer"]
CAV = ["cavalry", "horse_archer"]
STRUCT = ["camp", "village", "plaza", "gate", "wall"]
ROUGH = ["forest", "hill", "hill_high", "scree", "knoll", "knoll_top", "ramp", "snow_forest", "rocky_shore", "mountain", "thicket"]
FIRE_K = ["fire", "dragon", "dragon_line"]
STATS = ["lead", "war", "int", "pol", "cha"]


def E(stat, op, value, when=None, **params):
    e = {"stat": stat, "op": op, "value": value}
    if when:
        e["when"] = when
    if params:
        e["params"] = params
    return e


# ---------------------------------------------------------------- 고유 특성 (손으로 쓴 것)
# id, 이름, 한자, 설명, effect, awaken(Lv15 추가 효과), 각성 설명
HAND = {
 "zhaoyun": ("ilsin", "일신시담", "一身是膽", "장판의 단기. 원거리 피해 50% 감소, 적의 스킬·계책 25% 확률로 무효. 곁에 아군이 없으면 공격 +10%·방어 +0.1, 적을 쓰러뜨리면 HP 15% 회복. 장판파에서 홀로 서면 모든 원거리 공격과 적의 스킬·계책을 무효로 한다.",
    [E("ranged_immune", "flag", True, {"no_adjacent_allies": True, "map": ["changban"]}), E("skill_immune", "flag", True, {"no_adjacent_allies": True, "map": ["changban"]}),
     E("atk", "mul", 1.1, {"no_adjacent_allies": True}), E("def", "add", 0.1, {"no_adjacent_allies": True}), E("kill_heal", "add", 0.15),
     E("dmg_taken", "mul", 0.5, {"target_class": ["archer", "crossbow", "horse_archer"]}), E("skill_resist", "chance", 0.25)],   # 평상시: 원거리 반감·책략 25% 무효   # 시뮬 조정: 판당 점수 4배 → 낮춤
    [E("evade", "chance", 0.2), E("double_strike", "chance", 0.25, mult=0.6)], "회피 20%, 연격 25%"),
 "lvbu": ("u_lvbu", "천하무쌍", "天下無雙", "사람 가운데 여포. 무력·통솔 ×1.4(HP·공격 다시 계산), 필살 +15%p. 2칸 안의 적은 라운드마다 50% 확률로 공포에 질리고, 곁의 적은 공격 −15%.",
    [E("stat_mult", "mul", 1.4, stats=["war", "lead"]), E("crit", "add", 0.15), E("aura_status", "chance", 0.5, {"radius": 2}, status="fear", turns=1),
     E("enemy_aura_atk", "mul", 0.85, {"radius": 1})],
    [E("double_strike", "chance", 0.3, mult=0.7), E("kill_fear", "chance", 1.0, radius=2, turns=2)], "연격 30%, 격파 시 2칸 공포"),
 "liubei": ("u_liubei", "인덕", "仁德", "백성이 따르는 덕. 아군 차례마다 3칸 안의 아군 HP 8% 회복·사기 +5, 3칸 안 아군은 공포·와해에 들지 않는다.",
    [E("aura_pulse", "set", 1, radius=3, heal=0.08, morale=5, period=1), E("aura_immune", "set", ["rout", "fear"], {"radius": 3})],
    [E("aura_pulse", "set", 1, radius=3, heal=0.04, morale=5, period=1), E("aura_def", "add", 0.05, {"radius": 3})], "회복 +4%·사기 +5, 3칸 방어 +0.05"),
 "guanyu": ("u_guanyu", "무성", "武聖", "안량을 벤 무위. 근접 공격 +20%, 필살 +10%p. 적을 쓰러뜨리면 2칸 안의 적이 공포(2라운드)·사기 −20.",
    [E("atk", "mul", 1.2, {"attacking": True, "troop_class": MELEE}), E("crit", "add", 0.1), E("kill_fear", "chance", 1.0, radius=2, turns=2),
     E("kill_morale", "add", 20, radius=2)],
    [E("stat_mult", "mul", 1.1, stats=["war"]), E("enemy_aura_atk", "mul", 0.9, {"radius": 1})], "무력 ×1.1, 곁의 적 공격 −10%"),
 "zhangfei": ("u_zhangfei", "장판호통", "長坂咆哮", "장판교의 일갈. 2칸 안의 적이 라운드마다 35% 공포. 좁은 길(곁에 지날 칸 2개 이하)에 서면 받는 피해 −50%·방어 +0.15.",
    [E("aura_status", "chance", 0.35, {"radius": 2}, status="fear", turns=1), E("dmg_taken", "mul", 0.5, {"narrow": True}),
     E("def", "add", 0.15, {"narrow": True}), E("atk", "mul", 1.1, {"troop_class": MELEE})],
    [E("aura_status", "chance", 0.25, {"radius": 2}, status="stun", turns=1)], "2칸 적 기절 25%"),
 "zhugeliang": ("u_zhugeliang", "와룡", "臥龍", "천하삼분의 계. 계책·스킬이 반드시 맞고 위력 +30%, 스킬 재사용 −1라운드, 3라운드 날씨 예지, 날씨를 가리지 않는다.",
    [E("tactic_sure", "flag", True), E("tactic_power", "mul", 1.3), E("skill_power", "mul", 1.15), E("cooldown", "add", -1),
     E("weather_forecast", "set", 3), E("tactic_any_weather", "flag", True)],
    [E("skill_resist", "chance", 0.3, aura=3), E("skill_power", "mul", 1.15)], "3칸 아군 적 스킬 30% 무효, 스킬 위력 +15%"),
 "caocao": ("u_caocao", "간웅", "奸雄", "치세의 능신, 난세의 간웅. 3칸 안 아군은 아군 전사에 사기를 잃지 않고, 2칸 아군 공격 +8%. 포획·투항 권유 +30%.",
    [E("morale_guard", "flag", True, aura=3), E("aura_atk", "mul", 1.08, {"radius": 2}), E("persuade", "add", 0.3)],
    [E("lifesteal", "add", 0.15), E("stat_mult", "mul", 1.1, stats=["lead"])], "흡혈 15%, 통솔 ×1.1"),
 "simayi": ("u_simayi", "응시낭고", "鷹視狼顧", "매처럼 보고 이리처럼 돌아본다. 숨은 적을 4칸에서 간파, 2칸 안 아군이 받는 적 스킬 50% 반계(무효), 계책 저항 +0.5.",
    [E("reveal_hidden", "set", 4), E("skill_resist", "chance", 0.5, aura=2), E("tactic_resist", "add", 0.5), E("def", "add", 0.1, {"not_moved": True})],
    [E("tactic_power", "mul", 1.25), E("cooldown", "add", -1)], "계책 +25%, 재사용 −1"),
 "sunquan": ("u_sunquan", "수성지주", "守成之主", "강동을 지킨 군주. 2라운드마다 2칸 아군 HP 8% 회복·사기 +6, 2칸 아군 방어 +0.08.",
    [E("aura_pulse", "set", 1, radius=2, heal=0.08, morale=6, period=2), E("aura_def", "add", 0.08, {"radius": 2})],
    [E("aura_atk", "mul", 1.06, {"radius": 2})], "2칸 아군 공격 +6%"),
 "zhouyu": ("u_zhouyu", "적벽화공", "赤壁火攻", "적벽의 불. 화계류 위력 +60%·불 번짐 +35%·불 1라운드 더, 비의 화계 감소 80% 무시, 아군 불 피해 −70%.",
    [E("tactic_power", "mul", 1.6, {"tactic": FIRE_K}), E("burn_spread", "add", 0.35), E("burn_turns", "add", 1),
     E("weather_fire_penalty", "mul", 0.2), E("own_fire_dmg", "mul", 0.3)],
    [E("tactic_sure", "flag", True, {"tactic": FIRE_K}), E("skill_power", "mul", 1.2)], "화계 필중, 스킬 +20%"),
 "luxun": ("u_luxun", "연영화공", "火燒連營", "이릉의 불. 화계류 위력 +50%·번짐 +30%, 계책 명중 +20%p.",
    [E("tactic_power", "mul", 1.5, {"tactic": FIRE_K}), E("burn_spread", "add", 0.3), E("tactic_hit", "add", 0.2)],
    [E("cooldown", "add", -1), E("tactic_power", "mul", 1.15)], "재사용 −1, 계책 +15%"),
 "huangzhong": ("u_huangzhong", "노익장", "老益壯", "정군산의 노장. 원거리 공격 +15%, HP 절반 미만이면 +35% 더, 활 사거리 +1, 필살 +10%p.",
    [E("atk", "mul", 1.15, {"troop_class": RANGED}), E("atk", "mul", 1.35, {"hp_below": 0.5}), E("range", "add", 1, {"troop_class": ["archer", "horse_archer"]}),
     E("crit", "add", 0.1)],
    [E("pierce", "add", 0.3)], "관통 +0.3"),
 "machao": ("u_machao", "금마초", "錦馬超", "서량의 금빛 기병. 2칸 이상 달려 들이치면 공격 +20%, 뒤의 적까지 꿰뚫는다(60%). 기병 이동 +1.",
    [E("atk", "mul", 1.2, {"troop_class": CAV, "moved_min": 2}), E("pierce_through", "chance", 1.0, {"moved_min": 2}, mult=0.6),
     E("move", "add", 1, {"troop_class": CAV})],
    [E("stat_mult", "mul", 1.1, stats=["war"]), E("inflict", "chance", 0.3, {"status": "fear", "attacking": True}, turns=1)], "무력 ×1.1, 공포 30%"),
 "xuchu": ("u_xuchu", "호치", "虎痴", "알몸으로 마초와 겨룬 호걸. 근접 공격을 받으면 반드시 반격(배율 1.0), 근접 피해 −20%.",
    [E("counter_always", "flag", True), E("counter_mult", "set", 1.0), E("dmg_taken", "mul", 0.8, {"target_class": MELEE})],
    [E("reflect", "add", 0.2)], "근접 피해 20% 반사"),
 "dianwei": ("u_dianwei", "악래", "惡來", "완성의 문을 홀로 막은 장사. 받은 근접 피해 25% 반사, 전투당 한 번 HP 1로 버팀, 방어 +0.1.",
    [E("reflect", "add", 0.25), E("last_stand", "flag", 1), E("def", "add", 0.1)],
    [E("counter_mult", "set", 1.0), E("dmg_taken", "mul", 0.85)], "반격 1.0, 피해 −15%"),
 "zhangliao": ("u_zhangliao", "위진소요진", "威震逍遙津", "8백으로 10만을 친 기습. 3칸 안 적이 아군보다 많으면 공격 +35%, 첫 공격 +30%, 공격 시 공포 30%.",
    [E("atk", "mul", 1.35, {"outnumbered": True}), E("atk", "mul", 1.3, {"first_attack": True}),
     E("inflict", "chance", 0.3, {"status": "fear", "attacking": True}, turns=2)],
    [E("double_strike", "chance", 0.2, mult=0.6)], "연격 20%"),
 "sunce": ("u_sunce", "소패왕", "小霸王", "강동을 휩쓴 패왕. 2칸 이상 달려 치면 +20%, 연격 20%, 적을 쓰러뜨리면 공격 상승(2라운드).",
    [E("atk", "mul", 1.2, {"moved_min": 2}), E("double_strike", "chance", 0.2, mult=0.6), E("kill_status", "set", "atk_up", turns=2)],
    [E("stat_mult", "mul", 1.1, stats=["war"])], "무력 ×1.1"),
 "sunjian": ("u_sunjian", "강동맹호", "江東猛虎", "동탁군을 먼저 깬 범. 첫 공격 +25%, 2칸 아군 공격 +6%, 상태 이상 저항 30%.",
    [E("atk", "mul", 1.25, {"first_attack": True}), E("aura_atk", "mul", 1.06, {"radius": 2}), E("status_resist", "add", 0.3)],
    [E("double_strike", "chance", 0.15, mult=0.6)], "연격 15%"),
 "xiahoudun": ("u_xiahoudun", "발시담정", "拔矢啖睛", "화살 박힌 눈알을 삼킨 투혼. 전투당 한 번 HP 1로 버팀, HP 30% 미만이면 공격 +30%, 상태 이상 저항 50%.",
    [E("last_stand", "flag", 1), E("atk", "mul", 1.3, {"hp_below": 0.3}), E("status_resist", "add", 0.5)],
    [E("heal_round", "add", 0.05)], "라운드마다 HP 5%"),
 "xiahouyuan": ("u_xiahouyuan", "신속", "神速", "사흘에 5백 리, 엿새에 천 리. 이동 +1, 3칸 이상 달려 치면 +20%, 회피 10%.",
    [E("move", "add", 1), E("atk", "mul", 1.2, {"moved_min": 3}), E("evade", "chance", 0.1)],
    [E("double_strike", "chance", 0.15, mult=0.6)], "연격 15%"),
 "guojia": ("u_guojia", "귀재", "鬼才", "십승십패의 책사. 계책 필중, 계책에 맞은 적 40% 혼란, 스킬 재사용 −1.",
    [E("tactic_sure", "flag", True), E("inflict", "chance", 0.4, {"status": "confuse", "tactic": ["fire", "water", "rock", "thunder", "dragon", "dragon_line", "tail"]}, turns=1),
     E("cooldown", "add", -1)],
    [E("tactic_power", "mul", 1.2)], "계책 +20%"),
 "zhangjiao": ("u_zhangjiao", "천공장군", "天公將軍", "태평도의 교주. 낙뢰 위력 +50%·날씨 무관, 2칸 안 적 라운드마다 20% 혼란.",
    [E("tactic_power", "mul", 1.5, {"tactic": ["thunder"]}), E("tactic_any_weather", "flag", ["thunder"]),
     E("aura_status", "chance", 0.2, {"radius": 2}, status="confuse", turns=1)],
    [E("aura_pulse", "set", 1, radius=2, heal=0.06, morale=5, period=1)], "2칸 아군 회복 6%·사기 +5"),
 "diaochan": ("u_diaochan", "경국지색", "傾國之色", "연환계의 미인. 곁의 적 라운드마다 30% 혼란, 회피 15%.",
    [E("aura_status", "chance", 0.3, {"radius": 1}, status="confuse", turns=1), E("evade", "chance", 0.15)],
    [E("aura_status", "chance", 0.2, {"radius": 2}, status="atk_down", turns=2)], "2칸 적 공격 하락 20%"),
 "yuanshao": ("u_yuanshao", "사세삼공", "四世三公", "4대에 걸쳐 삼공을 낸 명문. 3칸 아군 사기 라운드마다 +8, 방어 +0.06.",
    [E("aura_pulse", "set", 1, radius=3, heal=0.0, morale=8, period=1), E("aura_def", "add", 0.06, {"radius": 3})],
    [E("stat_mult", "mul", 1.1, stats=["lead"])], "통솔 ×1.1"),
 "dongzhuo": ("u_dongzhuo", "폭정", "暴政", "낙양을 불태운 권신. 통솔 ×1.15, 2칸 적 공격 −10%, 받는 피해 −10%.",
    [E("stat_mult", "mul", 1.15, stats=["lead"]), E("enemy_aura_atk", "mul", 0.9, {"radius": 2}), E("dmg_taken", "mul", 0.9)],
    [E("lifesteal", "add", 0.1)], "흡혈 10%"),
 "ganning": ("u_ganning", "백기겁영", "百騎劫營", "1백 기로 조조 진영을 친 밤. 밤·황혼 공격 +30%·연격 20%, 물 위 이동 +1.",
    [E("atk", "mul", 1.3, {"phase": ["night", "dusk"]}), E("double_strike", "chance", 0.2, {"phase": ["night", "dusk"]}, mult=0.6),
     E("move", "add", 1, {"on_water": True}), E("ignore_dark", "flag", True)],
    [E("kill_status", "set", "atk_up", turns=2)], "격파 시 공격 상승"),
 "taishici": ("u_taishici", "신정일기", "神亭一騎", "신정에서 손책과 맞붙은 용사. 홀로 있을 때 공격 +25%, 활 사거리 +1.",
    [E("atk", "mul", 1.25, {"no_adjacent_allies": True}), E("range", "add", 1, {"troop_class": ["archer", "horse_archer"]})],
    [E("crit", "add", 0.12)], "필살 +12%p"),
 "huanggai": ("u_huanggai", "고육지계", "苦肉之計", "몸을 상해 적을 속인 노장. HP 절반 미만 공격 +30%, 화계 +30%, 한 번 버팀.",
    [E("atk", "mul", 1.3, {"hp_below": 0.5}), E("tactic_power", "mul", 1.3, {"tactic": FIRE_K}), E("last_stand", "flag", 1)],
    [E("burn_spread", "add", 0.2)], "불 번짐 +20%"),
 "zhoutai": ("u_zhoutai", "불사신", "不死身", "손권을 지키다 열두 군데 상처. 두 번 HP 1로 버팀, 라운드마다 HP 6%, HP 절반 미만 피해 −15%.",
    [E("last_stand", "flag", 2), E("heal_round", "add", 0.06), E("dmg_taken", "mul", 0.85, {"hp_below": 0.5})],
    [E("reflect", "add", 0.15)], "반사 15%"),
 "lvmeng": ("u_lvmeng", "백의도강", "白衣渡江", "흰 옷으로 강을 건넌 기습. 첫 공격 +40%, 물 위 방어 +0.15.",
    [E("atk", "mul", 1.4, {"first_attack": True}), E("def", "add", 0.15, {"on_water": True})],
    [E("tactic_power", "mul", 1.2)], "계책 +20%"),
 "lusu": ("u_lusu", "합종연횡", "合從連橫", "손유 동맹의 설계자. 2라운드마다 2칸 아군 회복 6%·사기 +5, 투항 권유 +20%.",
    [E("aura_pulse", "set", 1, radius=2, heal=0.06, morale=5, period=2), E("persuade", "add", 0.2)],
    [E("skill_resist", "chance", 0.25, aura=2)], "2칸 아군 적 스킬 25% 무효"),
 "xuhuang": ("u_xuhuang", "주아부풍", "周亞夫之風", "번성 포위를 푼 장수. 움직이지 않으면 방어 +0.12, 반격 1.0, 공격 시 30% 방어 하락.",
    [E("def", "add", 0.12, {"not_moved": True}), E("counter_mult", "set", 1.0), E("inflict", "chance", 0.3, {"status": "def_down", "attacking": True}, turns=2)],
    [E("pierce", "add", 0.2)], "관통 +0.2"),
 "zhanghe": ("u_zhanghe", "교변", "巧變", "제갈량도 꺼린 임기응변. 험지 이동 1, 험지 공격 +15%, 회피 15%.",
    [E("terrain_cost", "set", 1, {"terrain": ROUGH}), E("atk", "mul", 1.15, {"terrain": ROUGH}), E("evade", "chance", 0.15)],
    [E("double_strike", "chance", 0.15, mult=0.6)], "연격 15%"),
 "caoren": ("u_caoren", "철벽수성", "鐵壁守城", "강릉·번성을 지킨 수장. 진지·성에서 방어 +0.2·받는 피해 −20%·반격 1.0, 곁 아군 방어 +0.05.",
    [E("def", "add", 0.2, {"terrain": STRUCT}), E("dmg_taken", "mul", 0.8, {"terrain": STRUCT}), E("counter_mult", "set", 1.0, {"terrain": STRUCT}),
     E("aura_def", "add", 0.05, {"radius": 1})],
    [E("last_stand", "flag", 1)], "한 번 버팀"),
 "xunyu": ("u_xunyu", "왕좌지재", "王佐之才", "왕을 보좌할 재목. 3칸 아군 사기 라운드마다 +10, 2칸 아군 적 스킬 20% 무효.",
    [E("aura_pulse", "set", 1, radius=3, heal=0.0, morale=10, period=1), E("skill_resist", "chance", 0.2, aura=2)],
    [E("aura_pulse", "set", 1, radius=3, heal=0.05, morale=0, period=1)], "3칸 아군 회복 5%"),
 "pangtong": ("u_pangtong", "봉추", "鳳雛", "연환계의 설계자. 계책 위력 +35%, 계책에 맞은 적 30% 속박.",
    [E("tactic_power", "mul", 1.35), E("inflict", "chance", 0.3, {"status": "bind", "tactic": ["fire", "water", "rock", "thunder", "dragon", "dragon_line", "tail"]}, turns=1)],
    [E("burn_spread", "add", 0.2), E("cooldown", "add", -1)], "번짐 +20%, 재사용 −1"),
 "jiangwei": ("u_jiangwei", "담대여란", "膽大如卵", "쓸개가 달걀만 했다는 후계자. 공격 +12%, 계책 +20%, 연격 15%.",
    [E("atk", "mul", 1.12), E("tactic_power", "mul", 1.2), E("double_strike", "chance", 0.15, mult=0.6)],
    [E("tactic_hit", "add", 0.15)], "계책 명중 +15%p"),
 "weiyan": ("u_weiyan", "자오곡계", "子午谷計", "자오곡으로 장안을 치자던 맹장. 3라운드까지 공격 +30%, 이동 +1.",
    [E("atk", "mul", 1.3, {"turn_max": 3}), E("move", "add", 1)],
    [E("crit", "add", 0.1)], "필살 +10%p"),
 "gongsunzan": ("u_gongsunzan", "백마장군", "白馬將軍", "백마의종을 거느린 북방의 장수. 기병 이동 +1·공격 +15%, 2칸 아군 공격 +5%.",
    [E("move", "add", 1, {"troop_class": CAV}), E("atk", "mul", 1.15, {"troop_class": CAV}), E("aura_atk", "mul", 1.05, {"radius": 2})],
    [E("evade", "chance", 0.1)], "회피 10%"),
 "huaxiong": ("u_huaxiong", "효웅", "驍雄", "사수관의 맹장. 근접 공격을 받으면 반드시 반격(1.0), 첫 공격 +25%.",
    [E("counter_always", "flag", True), E("counter_mult", "set", 1.0), E("atk", "mul", 1.25, {"first_attack": True})],
    [E("reflect", "add", 0.1)], "반사 10%"),
 "yanliang": ("u_yanliang", "하북상장", "河北上將", "원소의 으뜸 장수. 첫 공격 +45%, 필살 +8%p.",
    [E("atk", "mul", 1.45, {"first_attack": True}), E("crit", "add", 0.08)], [E("double_strike", "chance", 0.15, mult=0.6)], "연격 15%"),
 "wenchou": ("u_wenchou", "하북쌍웅", "河北雙雄", "안량과 짝을 이룬 맹장. 연격 25%, 공격 +10%.",
    [E("double_strike", "chance", 0.25, mult=0.6), E("atk", "mul", 1.1)], [E("crit", "add", 0.08)], "필살 +8%p"),
 "r029": ("u_r029", "독사", "毒士", "독한 계책의 가후. 공격·계책에 맞은 적 40% 중독(3라운드), 계책 명중 +15%p, 적 스킬 30% 무효.",
    [E("inflict", "chance", 0.4, {"status": "poison"}, turns=3), E("tactic_hit", "add", 0.15), E("skill_resist", "chance", 0.3)],
    [E("cooldown", "add", -1)], "재사용 −1"),
 "r124": ("u_r124", "격검군사", "擊劍軍師", "검을 쓰던 군사 서서. 공격 +10%, 계책 +20%, 명중 +10%p.",
    [E("atk", "mul", 1.1), E("tactic_power", "mul", 1.2), E("tactic_hit", "add", 0.1)], [E("skill_power", "mul", 1.15)], "스킬 +15%"),
 "r047": ("u_r047", "음평도강", "陰平渡江", "음평 7백 리 험로를 넘은 기습. 험지 이동 1, 첫 공격 +40%.",
    [E("terrain_cost", "set", 1, {"terrain": ROUGH}), E("atk", "mul", 1.4, {"first_attack": True})], [E("move", "add", 1)], "이동 +1"),
 "r059": ("u_r059", "대츤결사", "擡櫬決死", "관을 메고 나선 방덕. HP 절반 미만 공격 +25%, 상태 이상 저항 50%, 한 번 버팀.",
    [E("atk", "mul", 1.25, {"hp_below": 0.5}), E("status_resist", "add", 0.5), E("last_stand", "flag", 1)], [E("crit", "add", 0.1)], "필살 +10%p"),
}
EXTRA_TOP = ["yuanshao", "dongzhuo"]

TEMPLATE = {
 "war": ("무위", "武威", "{n}의 무위. 근접 공격 +18%, 공격 시 20% 공포(1라운드).",
         [E("atk", "mul", 1.18, {"attacking": True, "troop_class": MELEE}), E("inflict", "chance", 0.2, {"status": "fear", "attacking": True}, turns=1)],
         [E("double_strike", "chance", 0.15, mult=0.6)], "연격 15%"),
 "lead": ("통어", "統御", "{n}의 지휘. 2칸 아군 공격 +6%·방어 +0.05.",
          [E("aura_atk", "mul", 1.06, {"radius": 2}), E("aura_def", "add", 0.05, {"radius": 2})],
          [E("aura_pulse", "set", 1, radius=2, heal=0.0, morale=6, period=1)], "2칸 아군 사기 +6/라운드"),
 "int": ("책략", "策略", "{n}의 책략. 계책 위력 +25%, 명중 +15%p.",
         [E("tactic_power", "mul", 1.25), E("tactic_hit", "add", 0.15)], [E("cooldown", "add", -1)], "재사용 −1"),
 "pol": ("경륜", "經綸", "{n}의 경륜. 2라운드마다 2칸 아군 HP 6% 회복·사기 +4.",
         [E("aura_pulse", "set", 1, radius=2, heal=0.06, morale=4, period=2)], [E("aura_def", "add", 0.05, {"radius": 2})], "2칸 아군 방어 +0.05"),
 "cha": ("인망", "人望", "{n}의 인망. 2칸 아군 공포·와해 면역, 라운드마다 사기 +6.",
         [E("aura_immune", "set", ["rout", "fear"], {"radius": 2}), E("aura_pulse", "set", 1, radius=2, heal=0.0, morale=6, period=1)],
         [E("aura_atk", "mul", 1.05, {"radius": 2})], "2칸 아군 공격 +5%"),
}

GRADES = {"하": 0.5, "중": 0.75, "상": 1.0, "극": 1.25}
CAT_STAT = {"무용": "war", "통솔": "lead", "지략": "int", "정치": "pol", "매력": "cha"}


def trait_grade(stat):
    return "극" if stat >= 95 else "상" if stat >= 85 else "중" if stat >= 70 else "하"


# ---------------------------------------------------------------- 장비 특성 (kind item)
ITEM_TRAITS = [
 ("it_chamjang", "참장", "斬將", "장수를 베면 2칸 적 공포(2라운드)·사기 −15.", [E("kill_fear", "chance", 1.0, radius=2, turns=2), E("kill_morale", "add", 15, radius=2)]),
 ("it_jangpan", "장판", "長坂", "공격 시 20% 공포.", [E("inflict", "chance", 0.2, {"status": "fear", "attacking": True}, turns=1)]),
 ("it_musang", "화극무쌍", "畫戟無雙", "연격 20%.", [E("double_strike", "chance", 0.2, mult=0.6)]),
 ("it_cheonggang", "삭철여니", "削鐵如泥", "방어 20% 무시.", [E("pierce", "add", 0.2)]),
 ("it_yicheon", "의천", "倚天", "필살 +8%p, 2칸 아군 공격 +4%.", [E("crit", "add", 0.08), E("aura_atk", "mul", 1.04, {"radius": 2})]),
 ("it_tengjia", "등갑", "藤甲", "화살 면역(피해 1), 불 피해 ×2.", [E("dmg_taken", "mul", 0.0, {"target_class": RANGED}), E("fire_taken", "mul", 2.0)]),
 ("it_mingguang", "광명", "光明", "상태 이상 저항 30%.", [E("status_resist", "add", 0.3)]),
 ("it_yeonhwan", "연환", "連環", "밀려나지 않는다(넉백·유인 면역).", [E("unmovable", "flag", True)]),
 ("it_baekeun", "백은", "白銀", "회피 10%.", [E("evade", "chance", 0.1)]),
 ("it_heukgwang", "흑광", "黑光", "근접 피해 15% 반사.", [E("reflect", "add", 0.15)]),
 ("it_ssangcheol", "쌍철극", "雙鐵戟", "연격 25%(60%).", [E("double_strike", "chance", 0.25, mult=0.6)]),
 ("it_baekbo", "백보", "百步", "원거리 필살 +10%p.", [E("crit", "add", 0.1, {"troop_class": RANGED})]),
 ("it_yuseong", "유성", "流星", "공격 시 15% 기절.", [E("inflict", "chance", 0.15, {"status": "stun", "attacking": True}, turns=1)]),
 ("it_paewang", "패왕", "霸王", "2칸 이상 달려 치면 +15%.", [E("atk", "mul", 1.15, {"moved_min": 2})]),
 ("it_okse", "수명어천", "受命於天", "3칸 아군 사기 라운드마다 +6, 포획·투항 +15%.", [E("aura_pulse", "set", 1, radius=3, heal=0.0, morale=6, period=1), E("persuade", "add", 0.15)]),
 ("it_yukdo", "육도", "六韜", "스킬 재사용 −1.", [E("cooldown", "add", -1)]),
 ("it_okryong", "옥룡", "玉龍", "적 스킬 25% 무효.", [E("skill_resist", "chance", 0.25)]),
 ("it_jeokto", "적토", "赤兎", "험지 이동 비용 −1.", [E("terrain_cost", "add", -1, {"terrain": ROUGH})]),
 ("it_dilu", "단계도약", "檀溪跳躍", "HP 30% 미만이면 회피 30%.", [E("evade", "chance", 0.3, {"hp_below": 0.3})]),
 ("it_chongnang", "청낭", "靑囊", "치유 위력 +30%.", [E("heal_power", "mul", 1.3)]),
]

# ---------------------------------------------------------------- 성장 (growth.json)
GROW_OVR = {
 "zhaoyun": {"war": "S", "lead": "A"}, "lvbu": {"war": "S", "int": "D", "pol": "D"}, "zhugeliang": {"int": "S", "pol": "S", "lead": "A"},
 "liubei": {"cha": "S", "lead": "A"}, "guanyu": {"war": "S", "lead": "S"}, "zhangfei": {"war": "S"}, "jiangwei": {"int": "A", "war": "A", "lead": "A"},
 "huangzhong": {"war": "A", "lead": "B"}, "weiyan": {"war": "A", "lead": "A"}, "machao": {"war": "S"}, "luxun": {"int": "S", "lead": "A"},
 "lvmeng": {"int": "A", "lead": "A"}, "caocao": {"lead": "S", "int": "A", "pol": "S"}, "simayi": {"int": "S", "lead": "S"},
}
LEARN = {   # 장수별 새 범용 특성 (레벨, id) — 예전 각성 지정
 "liubei": [[5, "tongryeong"], [10, "howi"]], "guanyu": [[5, "wiap"], [10, "tongryeong"]], "zhangfei": [[5, "maengho"], [10, "dolgyeok"]],
 "zhaoyun": [[5, "musang"], [10, "bulgul"]], "zhugeliang": [[5, "gwimo"], [10, "hwagong"]], "pangtong": [[5, "hwagong"], [10, "sinsan"]],
 "huangzhong": [[5, "bulgul"], [10, "geupseup"]], "weiyan": [[5, "geupseup"], [10, "maengho"]], "machao": [[5, "sinsok"], [10, "maengho"]],
 "jiangwei": [[5, "dangi"], [10, "tongryeong"]],
}

# ---------------------------------------------------------------- 스킬 (skills.json)
def P(id, name, hanja, desc, effect, learn, classes=None):
    s = {"id": id, "name": name, "hanja": hanja, "type": "passive", "description": desc, "effect": effect, "learn": learn}
    if classes:
        s["classes"] = classes
    return s


def A(id, name, hanja, desc, target, shape, rng, effects, learn, cooldown=3, uses=0, radius=0, length=0, classes=None, ai=None, owner=None, **kw):
    s = {"id": id, "name": name, "hanja": hanja, "type": "active", "description": desc, "target": target, "shape": shape,
         "range": rng, "radius": radius, "cooldown": cooldown, "uses": uses, "effects": effects, "learn": learn}
    if length:
        s["length"] = length
    if classes:
        s["classes"] = classes
    if owner:
        s["owner"] = owner
    s.update(kw)
    return s


def dmg(p, **kw):
    d = {"type": "damage", "power": p}
    d.update(kw)
    return d


def st(sid, turns, chance=1.0, **kw):
    d = {"type": "status", "status": sid, "turns": turns, "chance": chance}
    d.update(kw)
    return d


PASSIVES = [
 P("p_yeongyeok", "연격", "連擊", "공격할 때 30% 확률로 한 번 더 친다(60%).", [E("double_strike", "chance", 0.3, mult=0.6)], {"lv": 5, "stat": {"war": 70}}),
 P("p_yeokseup", "역습", "逆襲", "반격 배율 0.8.", [E("counter_mult", "set", 0.8)], {"lv": 1, "stat": {"war": 65}}),
 P("p_seonje", "선제", "先制", "근접 공격을 받으면 먼저 받아친다.", [E("first_strike", "flag", True)], {"lv": 10, "stat": {"war": 80}}),
 P("p_heupgi", "흡기", "吸氣", "준 피해의 15%를 HP로 회복.", [E("lifesteal", "add", 0.15)], {"lv": 5, "stat": {"war": 75}}),
 P("p_hyeopgong", "협공", "挾攻", "아군 둘 이상이 둘러싼 적에게 필살 +20%p.", [E("crit", "add", 0.2, {"target_surrounded": 2})], {"lv": 1, "stat": {"lead": 60}}),
 P("p_singyeong", "신경", "身輕", "12% 확률로 공격을 피한다.", [E("evade", "chance", 0.12)], {"lv": 5, "stat": {"war": 70}}),
 P("p_gwantong", "관통", "貫通", "근접 공격이 40% 확률로 뒤의 적도 꿰뚫는다(50%).", [E("pierce_through", "chance", 0.4, mult=0.5)], {"lv": 5, "apt": {"polearm": "A"}}, ["infantry", "polearm", "cavalry", "heavy"]),
 P("p_dokin", "독인", "毒刃", "공격한 적을 25% 확률로 중독(3라운드).", [E("inflict", "chance", 0.25, {"status": "poison", "attacking": True}, turns=3)], {"lv": 5, "stat": {"int": 60}}),
 P("p_wita", "위타", "威打", "공격한 적을 20% 확률로 공포(1라운드).", [E("inflict", "chance", 0.2, {"status": "fear", "attacking": True}, turns=1)], {"lv": 1, "stat": {"war": 80}}),
 P("p_nangyeok", "난격", "亂擊", "공격한 적을 12% 확률로 혼란(1라운드).", [E("inflict", "chance", 0.12, {"status": "confuse", "attacking": True}, turns=1)], {"lv": 10, "stat": {"int": 70}}),
 P("p_junggyeok", "중격", "重擊", "근접 공격이 10% 확률로 기절(1라운드).", [E("inflict", "chance", 0.1, {"status": "stun", "attacking": True, "troop_class": MELEE}, turns=1)], {"lv": 10, "stat": {"war": 85}}),
 P("p_seungse", "승세", "乘勢", "적을 쓰러뜨리면 공격 상승(2라운드).", [E("kill_status", "set", "atk_up", turns=2)], {"lv": 1, "stat": {"war": 60}}),
 P("p_cheolgap", "철갑", "鐵甲", "방어 +0.08.", [E("def", "add", 0.08)], {"lv": 1, "stat": {"lead": 60}}),
 P("p_hyeongeuk", "형극", "荊棘", "받은 근접 피해의 15%를 되돌려 준다.", [E("reflect", "add", 0.15)], {"lv": 5, "stat": {"lead": 70}}),
 P("p_jaesaeng", "재생", "再生", "라운드마다 HP 5% 회복.", [E("heal_round", "add", 0.05)], {"lv": 5, "stat": {"pol": 60}}),
 P("p_ganggung", "강궁", "强弓", "원거리 공격 +12%.", [E("atk", "mul", 1.12, {"troop_class": RANGED})], {"lv": 1, "apt": {"archer": "B"}}, RANGED),
 P("p_dolpa", "돌파", "突破", "방어 15% 무시.", [E("pierce", "add", 0.15)], {"lv": 5, "stat": {"war": 75}}),
 P("p_jilpung", "질풍", "疾風", "기병 이동 +1.", [E("move", "add", 1, {"troop_class": CAV})], {"lv": 10, "apt": {"cavalry": "A"}}, CAV),
 P("p_myeonggyeong", "명경", "明鏡", "상태 이상 50% 저항.", [E("status_resist", "add", 0.5)], {"lv": 5, "stat": {"int": 70}}),
 P("p_chaeksa", "책사", "策士", "계책 +15%, 스킬 +10%.", [E("tactic_power", "mul", 1.15), E("skill_power", "mul", 1.1)], {"lv": 1, "stat": {"int": 75}}),
 P("p_bulgul", "불굴", "不屈", "전투당 한 번 HP 1로 버틴다.", [E("last_stand", "flag", 1)], {"lv": 10, "stat": {"lead": 70}}),
 P("p_jindu", "진두", "陣頭", "곁의 아군 공격 +5%.", [E("aura_atk", "mul", 1.05, {"radius": 1})], {"lv": 5, "stat": {"lead": 75}}),
 P("p_uisul", "의술", "醫術", "라운드마다 곁의 아군 HP 4% 회복, 치유 +20%.", [E("aura_pulse", "set", 1, radius=1, heal=0.04, morale=0, period=1), E("heal_power", "mul", 1.2)], {"lv": 5, "stat": {"int": 65}}),
 P("p_noryeon", "노련", "老鍊", "필살 +8%p.", [E("crit", "add", 0.08)], {"lv": 10}),
 P("p_sujeon", "수전", "水戰", "물 위 공격 +15%.", [E("atk", "mul", 1.15, {"on_water": True})], {"lv": 1, "apt": {"naval": "B"}}),
 P("p_yajeon", "야전", "夜戰", "밤·황혼 공격 +12%.", [E("atk", "mul", 1.12, {"phase": ["night", "dusk"]})], {"lv": 5}),
]

TACTIC_SK = [("fire", "화계", "火計", 1, 0), ("water", "수계", "水計", 5, 0), ("rock", "낙석", "落石", 1, 0), ("thunder", "낙뢰", "落雷", 10, 0),
             ("rally", "고무", "鼓舞", 1, 0), ("dragon", "화룡계", "火龍計", 15, 0), ("dragon_line", "화룡돌격", "火龍突擊", 15, 0), ("tail", "청룡미", "靑龍尾", 15, 0)]

ACTIVES = [
 A("a_gangta", "강타", "强打", "곁의 적 하나를 160%로 친다.", "enemy", "single", [1, 1], [dmg(1.6)], {"lv": 1, "stat": {"war": 60}}, cooldown=3, classes=MELEE),
 A("a_dolgyeok", "돌진", "突進", "2~4칸 앞 적 곁으로 달려가 140%로 치고 1칸 밀어낸다.", "enemy", "single", [2, 4], [dmg(1.4), {"type": "knockback", "cells": 1}], {"lv": 5, "apt": {"cavalry": "B"}}, cooldown=3, classes=CAV, dash=True),
 A("a_nanmu", "난무", "亂舞", "곁의 모든 적을 90%로 친다.", "self", "radius", [0, 0], [dmg(0.9)], {"lv": 5, "stat": {"war": 75}}, cooldown=3, radius=1, classes=MELEE),
 A("a_iljeom", "일점돌파", "一點突破", "앞으로 3칸 직선의 적을 110%로 꿰뚫는다.", "cell", "line", [1, 1], [dmg(1.1)], {"lv": 5, "apt": {"polearm": "B"}}, cooldown=3, length=3, classes=["polearm", "infantry", "heavy"]),
 A("a_hoengso", "횡소천군", "橫掃千軍", "앞쪽 부채꼴(3칸)의 적을 100%로 쓸어 친다.", "cell", "cone", [1, 1], [dmg(1.0)], {"lv": 10, "stat": {"war": 80}}, cooldown=3, length=2, classes=MELEE),
 A("a_hwasi", "화시", "火矢", "불화살: 적 하나를 100%로 쏘고 70% 화상(3라운드).", "enemy", "single", [2, 3], [dmg(1.0), st("burning", 3, 0.7)], {"lv": 1, "apt": {"archer": "B"}}, cooldown=2, classes=RANGED, use_attack_range=True),
 A("a_doksi", "독시", "毒矢", "독화살: 적 하나를 80%로 쏘고 80% 중독(3라운드).", "enemy", "single", [2, 3], [dmg(0.8), st("poison", 3, 0.8)], {"lv": 5, "apt": {"archer": "B"}}, cooldown=2, classes=RANGED, use_attack_range=True),
 A("a_nansa", "난사", "亂射", "2~4칸의 칸 둘레 1칸 적을 70%로 쏜다.", "cell", "radius", [2, 4], [dmg(0.7)], {"lv": 5, "apt": {"crossbow": "B"}}, cooldown=3, radius=1, classes=RANGED),
 A("a_jeogyeok", "저격", "狙擊", "2~5칸 적 하나를 150%·방어 30% 무시로 쏜다.", "enemy", "single", [2, 5], [dmg(1.5, pierce=0.3)], {"lv": 10, "apt": {"archer": "A"}}, cooldown=3, classes=RANGED),
 A("a_chugyeok", "추격", "推擊", "곁의 적을 100%로 치고 2칸 밀어낸다(막히면 충돌 피해 15%).", "enemy", "single", [1, 1], [dmg(1.0), {"type": "knockback", "cells": 2, "collide": 0.15}], {"lv": 1, "stat": {"war": 70}}, cooldown=2, classes=MELEE),
 A("a_yuin", "유인", "誘引", "2~4칸 적을 2칸 끌어오고 도발(1라운드).", "enemy", "single", [2, 4], [{"type": "pull", "cells": 2}, st("taunt", 1)], {"lv": 5, "stat": {"cha": 60}}, cooldown=3),
 A("a_dobal", "도발", "挑發", "2칸 안의 적을 도발(2라운드)하고 자기 방어 상승.", "self", "radius", [0, 0], [st("taunt", 2), {"type": "self_status", "status": "def_up", "turns": 2}], {"lv": 1, "stat": {"lead": 60}}, cooldown=4, radius=2),
 A("a_honran", "혼란", "混亂", "1~4칸 적 하나를 혼란(2라운드). 지력 차로 명중.", "enemy", "single", [1, 4], [st("confuse", 2, 0.85, int_based=True)], {"lv": 1, "stat": {"int": 70}}, cooldown=3),
 A("a_wihyeop", "위협", "威嚇", "2칸 안의 적을 60% 공포(2라운드).", "self", "radius", [0, 0], [st("fear", 2, 0.6)], {"lv": 5, "stat": {"war": 75}}, cooldown=4, radius=2),
 A("a_sokbak", "속박", "束縛", "1~3칸 적 하나를 속박(이동 불가 2라운드).", "enemy", "single", [1, 3], [st("bind", 2, 0.9, int_based=True)], {"lv": 5, "stat": {"int": 65}}, cooldown=3),
 A("a_gijeol", "기절타", "氣絶打", "곁의 적을 120%로 치고 50% 기절(1라운드).", "enemy", "single", [1, 1], [dmg(1.2), st("stun", 1, 0.5)], {"lv": 10, "stat": {"war": 80}}, cooldown=4, classes=MELEE),
 A("a_chiyu", "치유", "治癒", "0~3칸 아군 하나 HP 30% 회복.", "ally", "single", [0, 3], [{"type": "heal", "amount": 0.3}], {"lv": 1, "stat": {"int": 60}}, cooldown=2),
 A("a_guho", "구호", "救護", "2칸 안 아군 모두 HP 15% 회복.", "self", "radius", [0, 0], [{"type": "heal", "amount": 0.15}], {"lv": 5, "stat": {"pol": 65}}, cooldown=4, radius=2),
 A("a_jinjeong", "진정", "鎭靜", "2칸 안 아군의 상태 이상을 풀고 사기 +15.", "self", "radius", [0, 0], [{"type": "cleanse"}, {"type": "morale", "amount": 15}], {"lv": 1, "stat": {"cha": 65}}, cooldown=3, radius=2),
 A("a_gyeongnyeo", "격려", "激勵", "2칸 안 아군 공격 상승(2라운드).", "self", "radius", [0, 0], [st("atk_up", 2)], {"lv": 5, "stat": {"cha": 70}}, cooldown=4, radius=2),
 A("a_cheolbyeok", "철벽진", "鐵壁陣", "곁의 아군과 자신 방어 상승(2라운드).", "self", "radius", [0, 0], [st("def_up", 2)], {"lv": 5, "stat": {"lead": 70}}, cooldown=4, radius=1),
 A("a_geuphaeng", "급행", "急行", "2칸 안 아군 이동 +1(2라운드).", "self", "radius", [0, 0], [st("haste", 2)], {"lv": 10, "stat": {"lead": 75}}, cooldown=4, radius=2),
 A("a_yakhwa", "약화", "弱化", "1~4칸 칸 둘레 1칸 적 공격 하락(2라운드).", "cell", "radius", [1, 4], [st("atk_down", 2, 0.9, int_based=True)], {"lv": 5, "stat": {"int": 70}}, cooldown=3, radius=1),
 A("a_pagap", "파갑", "破甲", "곁의 적을 100%로 치고 방어 하락(3라운드).", "enemy", "single", [1, 1], [dmg(1.0), st("def_down", 3)], {"lv": 5, "stat": {"war": 70}}, cooldown=3, classes=MELEE),
 A("a_jiche", "지체", "遲滯", "1~4칸 칸 둘레 1칸 적 이동 −1(2라운드).", "cell", "radius", [1, 4], [st("slow", 2, 0.9)], {"lv": 1, "stat": {"int": 60}}, cooldown=3, radius=1),
 A("a_dokmu", "독무", "毒霧", "1~4칸 칸 둘레 1칸 적 60% 중독(3라운드).", "cell", "radius", [1, 4], [st("poison", 3, 0.6, int_based=True)], {"lv": 10, "stat": {"int": 75}}, cooldown=4, radius=1),
]
for kind, nm, hj, lv, _ in TACTIC_SK:
    ACTIVES.append({"id": "t_" + kind, "name": nm, "hanja": hj, "type": "active", "tactic": kind,
                    "description": "계책 %s (data/tactics.json — 사거리·위력·날씨는 그쪽). 책사 병종은 늘 가진다; 다른 장수는 장착해 쓴다." % nm,
                    "learn": {"lv": lv, "stat": {"int": 70 if lv < 10 else 80}}, "cooldown": 0, "uses": 0})

UNIQ_A = [
 A("u_qinglong", "청룡참", "靑龍斬", "곁의 적을 220%로 벤다. 쓰러뜨리면 2칸 적 공포.", "enemy", "single", [1, 1], [dmg(2.2, kill_fear=2)], {"unique": "guanyu"}, cooldown=4, uses=2, owner="guanyu"),
 A("u_changban", "장판일갈", "長坂一喝", "2칸 안의 모든 적 80% 공포(2라운드)·30% 기절.", "self", "radius", [0, 0], [st("fear", 2, 0.8), st("stun", 1, 0.3)], {"unique": "zhangfei"}, cooldown=0, uses=1, radius=2, owner="zhangfei"),
 A("u_qijin", "칠진칠출", "七進七出", "2~5칸 적 곁으로 뚫고 들어가 160%로 치고 HP 20% 회복.", "enemy", "single", [2, 5], [dmg(1.6), {"type": "self_heal", "amount": 0.2}], {"unique": "zhaoyun"}, cooldown=3, owner="zhaoyun", dash=True),
 A("u_baekbo", "백보천양", "百步穿楊", "2~6칸 적 하나를 200%·방어 40% 무시로 쏜다.", "enemy", "single", [2, 6], [dmg(2.0, pierce=0.4)], {"unique": "huangzhong"}, cooldown=3, owner="huangzhong"),
 A("u_bajin", "팔진도", "八陣圖", "1~4칸 칸 둘레 2칸 적 70% 혼란·속박(2라운드).", "cell", "radius", [1, 4], [st("confuse", 2, 0.7), st("bind", 2, 0.7)], {"unique": "zhugeliang"}, cooldown=0, uses=1, radius=2, owner="zhugeliang"),
 A("u_taoyuan", "도원결의", "桃園結義", "3칸 안 아군 HP 25% 회복·공격 상승(2라운드)·상태 이상 해제.", "self", "radius", [0, 0], [{"type": "heal", "amount": 0.25}, st("atk_up", 2), {"type": "cleanse"}], {"unique": "liubei"}, cooldown=0, uses=1, radius=3, owner="liubei"),
 A("u_xietianzi", "협천자", "挾天子", "3칸 안 아군 공격·방어 상승(3라운드), 사기 +15.", "self", "radius", [0, 0], [st("atk_up", 3), st("def_up", 3), {"type": "morale", "amount": 15}], {"unique": "caocao"}, cooldown=0, uses=1, radius=3, owner="caocao"),
 A("u_wushuang", "무쌍난무", "無雙亂舞", "곁의 모든 적을 150%로 치고 1칸 밀어낸다.", "self", "radius", [0, 0], [dmg(1.5), {"type": "knockback", "cells": 1, "collide": 0.15}], {"unique": "lvbu"}, cooldown=3, radius=1, owner="lvbu"),
 A("u_xiliang", "서량철기", "西涼鐵騎", "앞으로 4칸 직선의 적을 130%로 짓밟고 공포(1라운드).", "cell", "line", [1, 1], [dmg(1.3), st("fear", 1, 0.6)], {"unique": "machao"}, cooldown=4, length=4, owner="machao"),
 A("u_chibi", "적벽대화", "赤壁大火", "1~5칸 칸 둘레 1칸 적을 80%로 태우고 화상(3라운드).", "cell", "radius", [1, 5], [dmg(0.8, element="fire"), st("burning", 3)], {"unique": "zhouyu"}, cooldown=0, uses=1, radius=1, owner="zhouyu"),
 A("u_lianying", "화소연영", "火燒連營", "앞으로 5칸 직선의 적을 70%로 태우고 화상(3라운드).", "cell", "line", [1, 1], [dmg(0.7, element="fire"), st("burning", 3)], {"unique": "luxun"}, cooldown=0, uses=1, length=5, owner="luxun"),
 A("u_lianhuan", "연환계", "連環計", "1~4칸 칸 둘레 1칸 적 속박·방어 하락(2라운드).", "cell", "radius", [1, 4], [st("bind", 2), st("def_down", 2)], {"unique": "pangtong"}, cooldown=0, uses=1, radius=1, owner="pangtong"),
 A("u_jianshou", "견수불출", "堅守不出", "2칸 안 아군 방어 상승(3라운드)·상태 이상 해제.", "self", "radius", [0, 0], [st("def_up", 3), {"type": "cleanse"}], {"unique": "simayi"}, cooldown=5, radius=2, owner="simayi"),
 A("u_yice", "유책", "遺策", "1~5칸 적 하나를 혼란(3라운드). 반드시 맞는다.", "enemy", "single", [1, 5], [st("confuse", 3)], {"unique": "guojia"}, cooldown=4, owner="guojia"),
 A("u_xiaoyao", "소요진돌격", "逍遙津突擊", "2~5칸 적 곁으로 달려가 180%로 치고 2칸 적 공포.", "enemy", "single", [2, 5], [dmg(1.8), {"type": "area_status", "status": "fear", "turns": 1, "radius": 2, "chance": 0.7}], {"unique": "zhangliao"}, cooldown=4, owner="zhangliao", dash=True),
 A("u_bawang", "패왕돌격", "霸王突擊", "2~4칸 적 곁으로 달려가 170%로 치고 2칸 밀어낸다.", "enemy", "single", [2, 4], [dmg(1.7), {"type": "knockback", "cells": 2, "collide": 0.2}], {"unique": "sunce"}, cooldown=3, owner="sunce", dash=True),
 A("u_jieying", "백기겁영", "百騎劫營", "1~3칸 칸 둘레 1칸 적을 110%로 치고 40% 혼란.", "cell", "radius", [1, 3], [dmg(1.1), st("confuse", 1, 0.4)], {"unique": "ganning"}, cooldown=0, uses=1, radius=1, owner="ganning"),
 A("u_baiyi", "백의기습", "白衣奇襲", "1~2칸 적 하나를 180%로 치고 반격을 받지 않는다.", "enemy", "single", [1, 2], [dmg(1.8)], {"unique": "lvmeng"}, cooldown=4, owner="lvmeng"),
 A("u_lijian", "이간계", "離間計", "1~4칸 적 하나를 반드시 혼란(3라운드).", "enemy", "single", [1, 4], [st("confuse", 3)], {"unique": "diaochan"}, cooldown=0, uses=1, owner="diaochan"),
 A("u_kurou", "고육계", "苦肉計", "자기 HP 20%를 깎아 2칸 안 아군 공격 상승(3라운드)·사기 +20.", "self", "radius", [0, 0], [{"type": "self_damage", "amount": 0.2}, st("atk_up", 3), {"type": "morale", "amount": 20}], {"unique": "huanggai"}, cooldown=0, uses=1, radius=2, owner="huanggai"),
 A("u_bashi", "발시담정", "拔矢啖睛", "자기 HP 40% 회복·상태 해제·공격 상승(2라운드).", "self", "single", [0, 0], [{"type": "self_heal", "amount": 0.4}, {"type": "cleanse"}, {"type": "self_status", "status": "atk_up", "turns": 2}], {"unique": "xiahoudun"}, cooldown=0, uses=1, owner="xiahoudun"),
 A("u_huangtian", "황천당립", "黃天當立", "1~5칸 칸 둘레 2칸 적을 120% 벼락으로 치고 30% 기절.", "cell", "radius", [1, 5], [dmg(1.2, element="thunder"), st("stun", 1, 0.3)], {"unique": "zhangjiao"}, cooldown=0, uses=2, radius=2, owner="zhangjiao"),
 A("u_tianxia", "천하무쌍", "天下無雙", "1~3칸 적 곁으로 달려가 250%로 치고 2칸 적 공포.", "enemy", "single", [1, 3], [dmg(2.5), {"type": "area_status", "status": "fear", "turns": 2, "radius": 2, "chance": 0.8}], {"unique": "lvbu"}, cooldown=0, uses=1, owner="lvbu", dash=True),
]
# 백의기습: no counter
for s in UNIQ_A:
    if s["id"] == "u_baiyi":
        s["no_counter"] = True

# ---------------------------------------------------------------- 장비 (items.json)
GEN_W = [  # family, 이름[일반, 양품, 명품], fits, base bonus
 ("sword", ["철검", "강철검", "명검"], ["infantry", "heavy", "militia", "strategist", "naval"], {"atk": 0.04, "crit": 0.03}),
 ("spear", ["철창", "강창", "명창"], ["infantry", "polearm", "militia"], {"atk": 0.05, "pierce": 0.04}),
 ("halberd", ["철극", "강극", "명극"], ["polearm", "heavy"], {"atk": 0.06, "crit": 0.02}),
 ("lance", ["마창", "강마창", "명마창"], ["cavalry", "beast"], {"atk": 0.06}),
 ("flail", ["철편", "강철편", "명편"], ["cavalry", "heavy", "beast"], {"atk": 0.04, "crit": 0.04}),
 ("bow", ["단궁", "각궁", "명궁"], ["archer", "horse_archer"], {"atk": 0.05, "crit": 0.02}),
 ("xbow", ["목노", "강노", "명노"], ["crossbow"], {"atk": 0.05, "pierce": 0.05}),
 ("fan", ["우선", "학우선", "명선"], ["strategist"], {"int": 3, "skill_power": 0.04}),
 ("dao", ["환수도", "강환도", "명도"], ["naval", "infantry"], {"atk": 0.05}),
]
GEN_A = [
 ("light", ["경갑", "양품 경갑", "명품 경갑"], {"hp": 0.04, "def": 0.02}),
 ("lamellar", ["찰갑", "양품 찰갑", "명품 찰갑"], {"hp": 0.06, "def": 0.04}),
 ("heavy", ["중갑", "양품 중갑", "명품 중갑"], {"hp": 0.09, "def": 0.06, "move": -1}),
 ("shield", ["등패", "양품 등패", "명품 등패"], {"def": 0.05, "arrow_taken": -0.1}),
 ("leather", ["피갑", "양품 피갑", "명품 피갑"], {"hp": 0.045, "evade": 0.03}),
]
GEN_X = [
 ("horse", ["군마", "준마", "천리마"], {"hp": 0.03}, "horse"),
 ("manual", ["병법서", "양품 병서", "비전 병서"], {"lead": 2, "int": 2}, "book"),
 ("charm", ["호부", "양품 호부", "명품 호부"], {"status_resist": 0.1}, "treasure"),
]
GRADE_K = [("일반", 1.0, "common", 1), ("양품", 1.8, "rare", 2), ("명품", 2.6, "epic", 3)]
PRICE = {1: 120, 2: 320, 3: 800}


def scale(b, m):
    out = {}
    for k, v in b.items():
        if k == "move":
            out[k] = v           # 중갑 이동 −1 은 등급과 무관
        elif isinstance(v, int) and k in STATS:
            out[k] = int(round(v * m))
        else:
            out[k] = round(v * m, 3)
    return out


def generic_items():
    out = []
    for fam, names, fits, b in GEN_W:
        for gi, (g, m, rar, lv) in enumerate(GRADE_K):
            bb = scale(b, m)
            if fam == "bow" and lv == 3:
                bb["range"] = 1
            out.append({"id": "w_%s_%d" % (fam, lv), "name": names[gi], "kind": "weapon", "slot": "weapon", "family": fam, "grade": g, "rarity": rar,
                        "fits": fits, "owner": "", "basis": "fiction", "price": PRICE[lv], "bonus": bb, "traits": [], "abilities": {},
                        "description": "범용 무기(%s). 맞는 병종: %s. 맞지 않는 병종이 들면 효과 절반." % (g, "·".join(fits))})
    for fam, names, b in GEN_A:
        for gi, (g, m, rar, lv) in enumerate(GRADE_K):
            bb = scale(b, m)
            if fam == "heavy" and lv == 3:
                bb["move"] = 0
            out.append({"id": "a_%s_%d" % (fam, lv), "name": names[gi], "kind": "armor", "slot": "armor", "family": fam, "grade": g, "rarity": rar,
                        "owner": "", "basis": "fiction", "price": PRICE[lv], "bonus": bb, "traits": [], "abilities": {}, "description": "범용 방어구(%s)." % g})
    for fam, names, b, kind in GEN_X:
        for gi, (g, m, rar, lv) in enumerate(GRADE_K):
            bb = scale(b, m)
            if fam == "horse" and lv == 3:
                bb["move"] = 1
            out.append({"id": "x_%s_%d" % (fam, lv), "name": names[gi], "kind": kind, "slot": "accessory", "family": fam, "grade": g, "rarity": rar,
                        "owner": "", "basis": "fiction", "price": PRICE[lv], "bonus": bb, "traits": [], "abilities": {}, "description": "범용 보물(%s)." % g})
    return out


NAMED_TRAITS = {"qinglong_yanyue": ["it_chamjang"], "zhangba_shemao": ["it_jangpan"], "fangtian_huaji": ["it_musang"], "qinggang_jian": ["it_cheonggang"],
                "yitian_jian": ["it_yicheon"], "tengjia": ["it_tengjia"], "mingguang_kai": ["it_mingguang"], "chitu": ["it_jeokto"], "dilu": ["it_dilu"],
                "chuanguo_yuxi": ["it_okse"], "qingnang_shu": ["it_chongnang", "myeongui"]}
NAMED_FITS = {"qinglong_yanyue": ["polearm", "cavalry", "infantry"], "zhangba_shemao": ["polearm", "cavalry", "infantry"], "fangtian_huaji": ["polearm", "cavalry", "heavy"],
              "shuanggu_jian": ["infantry", "cavalry", "heavy", "militia"], "yitian_jian": ["infantry", "cavalry", "heavy", "strategist"], "qinggang_jian": ["infantry", "cavalry", "heavy"],
              "guding_dao": ["infantry", "cavalry", "naval"], "qixing_baodao": ["infantry", "strategist", "cavalry"], "zhuge_liannu": ["crossbow", "strategist", "archer"],
              "tieji_shemao": ["polearm", "cavalry", "infantry"]}
NAMED_BONUS_ADD = {"qinglong_yanyue": {"atk": 0.08}, "zhangba_shemao": {"atk": 0.07}, "fangtian_huaji": {"atk": 0.1}, "mingguang_kai": {"hp": 0.1, "def": 0.06},
                   "tengjia": {"hp": 0.05}, "qinggang_jian": {"atk": 0.05}, "yitian_jian": {"atk": 0.05}}

NEW_NAMED = [
 {"id": "shuangtie_ji", "name": "쌍철극", "hanja": "雙鐵戟", "kind": "weapon", "rarity": "epic", "owner": "dianwei", "basis": "history", "bonus": {"war": 3, "atk": 0.06},
  "traits": ["it_ssangcheol"], "fits": ["polearm", "heavy", "infantry"], "description": "전위가 쓰던 80근 쌍극."},
 {"id": "baodiao_gong", "name": "보조궁", "hanja": "寶雕弓", "kind": "weapon", "rarity": "epic", "owner": "huangzhong", "basis": "novel", "bonus": {"atk": 0.08, "range": 1},
  "traits": ["it_baekbo"], "fits": ["archer", "horse_archer"], "description": "황충의 강궁. 2석 활을 당겼다(연의)."},
 {"id": "kaishan_fu", "name": "개산대부", "hanja": "開山大斧", "kind": "weapon", "rarity": "rare", "owner": "xuhuang", "basis": "novel", "bonus": {"war": 2, "atk": 0.06, "pierce": 0.1},
  "traits": [], "fits": ["infantry", "heavy", "polearm", "cavalry"], "description": "서황의 큰 도끼(연의)."},
 {"id": "liuxing_chui", "name": "유성추", "hanja": "流星錘", "kind": "weapon", "rarity": "rare", "owner": "", "basis": "novel", "bonus": {"atk": 0.05},
  "traits": ["it_yuseong"], "fits": ["cavalry", "infantry", "heavy"], "description": "쇠사슬 끝의 철퇴. 왕쌍이 던졌다(연의)."},
 {"id": "bawang_qiang", "name": "패왕창", "hanja": "霸王槍", "kind": "weapon", "rarity": "epic", "owner": "sunce", "basis": "fiction", "bonus": {"war": 3, "atk": 0.06},
  "traits": ["it_paewang"], "fits": ["cavalry", "polearm", "infantry"], "description": "소패왕의 창."},
 {"id": "duan_ji", "name": "쌍단극", "hanja": "雙短戟", "kind": "weapon", "rarity": "rare", "owner": "taishici", "basis": "history", "bonus": {"war": 2, "atk": 0.05, "crit": 0.04},
  "traits": [], "fits": ["cavalry", "infantry"], "description": "태사자가 허리에 찬 짧은 극 둘."},
 {"id": "tiebian", "name": "철편", "hanja": "鐵鞭", "kind": "weapon", "rarity": "rare", "owner": "huanggai", "basis": "novel", "bonus": {"war": 2, "atk": 0.05},
  "traits": [], "fits": ["infantry", "naval", "cavalry"], "description": "황개의 쇠 채찍(연의)."},
 {"id": "lianhuan_jia", "name": "연환갑", "hanja": "連環甲", "kind": "armor", "rarity": "epic", "owner": "", "basis": "novel", "bonus": {"hp": 0.12, "def": 0.08, "move": -1},
  "traits": ["it_yeonhwan"], "description": "쇠고리를 엮은 무거운 갑옷. 밀리지 않는다."},
 {"id": "baiyin_kai", "name": "백은갑", "hanja": "白銀鎧", "kind": "armor", "rarity": "epic", "owner": "zhaoyun", "basis": "fiction", "bonus": {"hp": 0.08, "def": 0.04},
  "traits": ["it_baekeun"], "description": "조운의 흰 은빛 갑옷."},
 {"id": "heiguang_kai", "name": "흑광개", "hanja": "黑光鎧", "kind": "armor", "rarity": "epic", "owner": "", "basis": "history", "bonus": {"hp": 0.08, "def": 0.06},
  "traits": ["it_heukgwang"], "description": "검게 옻칠한 판갑(조식 표)."},
 {"id": "suanni_kai", "name": "산예개", "hanja": "狻猊鎧", "kind": "armor", "rarity": "rare", "owner": "lvbu", "basis": "novel", "bonus": {"hp": 0.1, "def": 0.05},
  "traits": [], "description": "사자 머리 장식의 갑옷. 여포가 입었다(연의)."},
 {"id": "zhaoye_shizi", "name": "조야옥사자", "hanja": "照夜玉獅子", "kind": "horse", "rarity": "epic", "owner": "", "basis": "novel", "bonus": {"move": 1, "evade": 0.05},
  "traits": [], "description": "밤을 비추는 흰 사자마(연의 조운)."},
 {"id": "huangbiao_ma", "name": "황표마", "hanja": "黃驃馬", "kind": "horse", "rarity": "rare", "owner": "", "basis": "fiction", "bonus": {"move": 1}, "traits": [],
  "description": "누런 바탕에 흰 점의 준마."},
 {"id": "liutao", "name": "육도삼략", "hanja": "六韜三略", "kind": "book", "rarity": "epic", "owner": "", "basis": "history", "bonus": {"lead": 3, "int": 3},
  "traits": ["it_yukdo"], "description": "태공망·황석공의 병법서."},
 {"id": "wuzi_bingfa", "name": "오자병법", "hanja": "吳子兵法", "kind": "book", "rarity": "rare", "owner": "", "basis": "history", "bonus": {"lead": 3, "war": 2}, "traits": [],
  "description": "오기의 병법서."},
 {"id": "yulong_pei", "name": "옥룡패", "hanja": "玉龍佩", "kind": "treasure", "rarity": "rare", "owner": "", "basis": "fiction", "bonus": {"cha": 2},
  "traits": ["it_okryong"], "description": "용을 새긴 옥 노리개."},
 {"id": "tongque_fu", "name": "동작부", "hanja": "銅雀賦", "kind": "treasure", "rarity": "rare", "owner": "", "basis": "history", "bonus": {"cha": 3, "pol": 2},
  "traits": [], "description": "조식이 동작대에서 지은 부."},
 {"id": "qibao_dao", "name": "칠보검", "hanja": "七寶劍", "kind": "weapon", "rarity": "rare", "owner": "", "basis": "fiction", "bonus": {"atk": 0.05, "crit": 0.05},
  "traits": [], "fits": ["infantry", "cavalry", "strategist"], "description": "일곱 보석을 박은 검."},
 {"id": "xiangya_jia", "name": "상아갑", "hanja": "象牙甲", "kind": "armor", "rarity": "rare", "owner": "", "basis": "fiction", "bonus": {"hp": 0.1, "def": 0.03, "fire_taken": 0.2},
  "traits": [], "description": "남만의 상아 비늘 갑옷. 불에 조금 약하다."},
 {"id": "yinyang_shan", "name": "음양선", "hanja": "陰陽扇", "kind": "weapon", "rarity": "rare", "owner": "", "basis": "fiction", "bonus": {"int": 4, "skill_power": 0.08},
  "traits": [], "fits": ["strategist"], "description": "음양을 그린 군사의 부채."},
]
SLOT = {"weapon": "weapon", "armor": "armor"}


def main():
    # ---------- traits
    T = rd("traits.json")
    gens = {g["id"]: g for g in rd("generals.json")}
    base = [t for t in T["traits"] if t.get("kind", "generic") == "generic" and t["id"] != "ilsin"]
    for t in base:
        t["kind"] = "generic"
    T["_grades"] = GRADES
    sch = T["_schema"]
    sch["kind"] = "generic 범용(등급 하·중·상·극 배율) / unique 고유(owner 장수 1명, awaken = Lv15 추가 효과) / item 장비 특성"
    sch["params"] = "효과별 추가 값: mult(연격·관통 배율) turns(상태 라운드) radius(반경) period(주기) heal/morale(회복·사기) stats(능력 배율 대상) status(상태 id) aura(이 칸 안 아군에게 같은 효과를 준다)"
    sch["stats"].update({
        "stat_mult": "기본 능력치 배율(mul; params.stats 의 능력 — HP·공격을 다시 계산)",
        "ranged_immune": "원거리 공격 무효(flag)", "skill_immune": "적 스킬·계책 무효(flag)", "skill_resist": "적 스킬·계책 무효 확률(chance)",
        "dmg_taken": "받는 피해 배율(mul; when.target_class = 공격자 병과)", "fire_taken": "불·화상 피해 배율(mul)",
        "double_strike": "연격 확률(chance; params.mult 두 번째 타격 배율)", "lifesteal": "준 피해 중 회복 비율(add)", "evade": "회피 확률(chance)",
        "reflect": "받은 근접 피해 반사 비율(add)", "pierce_through": "뒤의 적까지 꿰뚫을 확률(chance; params.mult)",
        "kill_status": "적을 쓰러뜨리면 자신에게 상태(set: 상태 id; params.turns)", "kill_fear": "적을 쓰러뜨리면 params.radius 안 적 공포 확률",
        "kill_morale": "적을 쓰러뜨리면 params.radius 안 적 사기 감소(add)", "status_resist": "상태 이상 저항 확률(add)",
        "aura_status": "라운드마다 when.radius 안 적에게 상태(chance; params.status·turns)", "aura_pulse": "주기 회복(set; params.radius·heal·morale·period)",
        "counter_always": "근접 공격을 받으면 사거리·상태와 무관하게 반격(flag)", "skill_power": "스킬 피해 배율(mul)", "heal_power": "치유 배율(mul)",
        "cooldown": "스킬 재사용 대기 가감(add)", "tactic_sure": "계책 필중(flag)", "morale_guard": "아군 전사에 사기가 떨어지지 않음(flag; params.aura 로 아군에게)",
        "unmovable": "넉백·유인 면역(flag)", "first_strike": "근접 공격을 먼저 받아침(flag)", "last_stand": "전투당 value 회 HP 1로 버팀(flag)"})
    sch["when"].update({"narrow": "자기 칸 곁에 지날 수 있는 칸이 2개 이하(좁은 길·다리)", "outnumbered": "3칸 안 적이 아군보다 많음", "map": "특정 전장(맵 id 또는 목록)에서만",
                        "target_surrounded": "상대 곁에 우리 편이 N 이상", "counter": "반격일 때"})
    sch["statuses"].update({"stun": "기절: 행동 불가", "bind": "속박: 이동 불가", "poison": "중독: 라운드마다 HP 8%", "burning": "화상: 라운드마다 HP 10%",
                            "atk_up": "공격 +20%", "atk_down": "공격 −20%", "def_up": "방어 +0.15", "def_down": "방어 −0.15", "haste": "이동 +1", "slow": "이동 −1"})
    out = list(base)
    il = next((t for t in T["traits"] if t["id"] == "ilsin"), None)
    S = ["lead", "war", "int", "pol", "cha"]
    top = []
    gt = rd("general_traits.json")
    gtm = {g["id"]: g for g in gt}
    # 캠페인 주역 (liubei 이야기의 맵 + 합류)
    camp = rd("campaign/liubei.json")
    byname = {g["name"]: g["id"] for g in gens.values()}
    bymap = {}
    for g in gt:
        for m in g.get("map_ids", []):
            bymap[m] = g["id"]
    named = set()
    for c in camp["chapters"]:
        if c.get("battle"):
            m = json.loads((D / "maps" / (c["battle"] + ".json")).read_text(encoding="utf-8"))
            for u in m["units"]:
                gid = None
                for k in [u.get("general_id", ""), u.get("id", "")]:
                    if k in gtm:
                        gid = k; break
                    if k in bymap:
                        gid = bymap[k]; break
                gid = gid or byname.get(u.get("name", ""))
                if gid:
                    named.add(gid)
        for j in c.get("rewards", {}).get("join", []):
            named.add(j)
    for gid, g in gens.items():
        if max(g[s] for s in S) >= 90 or sum(g[s] for s in S) >= 400 or gid in named or gid in EXTRA_TOP or gid in HAND:
            top.append(gid)
    uniq = {}
    for gid in top:
        g = gens[gid]
        if gid in HAND:
            tid, nm, hj, desc, eff, aw, awd = HAND[gid]
            rec = {"id": tid, "name": nm, "hanja": hj, "kind": "unique", "owner": gid, "category": "고유", "basis": "history",
                   "description": desc, "effect": eff, "awaken": aw, "awaken_desc": awd, "hand": True}
        else:
            k = max(S, key=lambda s: (g[s], -S.index(s)))
            nm, hj, desc, eff, aw, awd = TEMPLATE[k]
            rec = {"id": "u_" + gid, "name": nm, "hanja": hj, "kind": "unique", "owner": gid,
                   "category": "고유", "basis": "fiction", "description": desc.format(n=g["name"]) + (" " + g.get("note", "") if g.get("note") else ""),
                   "effect": json.loads(json.dumps(eff)) + [E("stat_mult", "mul", 1.08, stats=[k])],   # 시뮬 조정: 고유/범용 기여 ×1.24 → 능력치 ×1.08
                   "awaken": json.loads(json.dumps(aw)), "awaken_desc": awd, "template": k}
            rec["description"] += " %s ×1.08." % {"war": "무력", "lead": "통솔", "int": "지력", "pol": "정치", "cha": "매력"}[k]
        if il and gid == "zhaoyun":
            rec["examples"] = ["zhaoyun"]
        out.append(rec)
        uniq[gid] = rec["id"]
    for tid, nm, hj, desc, eff in ITEM_TRAITS:
        out.append({"id": tid, "name": nm, "hanja": hj, "kind": "item", "category": "장비", "basis": "fiction", "description": desc, "effect": eff})
    T["traits"] = out
    T["_doc"] = ("장수 특성. effect 는 수정자 목록 {stat, op(mul/add/set/flag/chance), value, when{조건}, params{}}. kind: generic(범용, 장수별 등급 "
                 "하·중·상·극 = _grades 배율: mul 은 1+(v−1)×배율, add·chance 는 v×배율), unique(고유: 상위 장수 1명, Lv15 에 awaken 효과가 더해진다), "
                 "item(장비 특성). 공식은 docs/병종_특성.md 4장·docs/성장_특성_스킬_장비.md.")
    wr("traits.json", T)
    # ---------- general_traits
    gtrait = {t["id"]: t for t in out}
    for g in gt:
        gid = g["id"]
        st_ = gens.get(gid, {})
        trs = [t for t in g.get("traits", []) if t in gtrait and gtrait[t]["kind"] == "generic"]
        if gid in uniq:
            g["unique"] = uniq[gid]
            trs = trs[:2]
        else:
            g.pop("unique", None)
            trs = trs[:3]
        g["traits"] = trs
        grades = {}
        for t in trs:
            cat = gtrait[t].get("category", "")
            v = st_.get(CAT_STAT[cat], 50) if cat in CAT_STAT else max(st_.get("war", 50), st_.get("int", 50), st_.get("lead", 50))
            gr = trait_grade(v)
            if gid in uniq and list(GRADES).index(gr) < 2:
                gr = "상"           # 상위 장수의 범용은 상급부터
            grades[t] = gr
        g["grades"] = grades
    wr("general_traits.json", gt)
    # ---------- growth.json
    old = rd("rules/growth.json")
    G = {
     "_doc": {
      "rate": "능력치 성장 등급별 레벨당 상승: S/A/B/C/D (소수 누적)",
      "grade_by_stat": "성장 등급 기본값: 능력치 문턱 → 등급 (높은 능력일수록 높은 등급)",
      "age_mod": "나이 보정 (generals.json age: Y 젊음 / M / O 노장): 무력·통솔 등급을 이만큼 올리고 내림 (O 는 지력·정치 +1)",
      "stat_cap": "성장 후 능력치 상한",
      "hp_lv": "자란 능력치로 다시 계산한 HP 위에 레벨당 더하는 배율 (부대 숙련)",
      "atk_lv": "자란 능력치로 다시 계산한 공격 위에 레벨당 더하는 배율",
      "trait_grades": "범용 특성 등급 배율 (하·중·상·극)",
      "trait_levels": "범용 특성이 한 등급 오르거나(가장 낮은 것부터) 빈 칸에 새 범용 특성을 얻는 레벨",
      "unique_awaken": "고유 특성이 각성(awaken 효과 추가)하는 레벨",
      "slots": "범용 특성 칸 수: top 상위 장수(고유 1 + 범용) / other 그 외",
      "derived": "새 범용 특성 후보: 능력 → [[문턱, 특성 id], …] (장수의 높은 능력치 순)",
      "mastery": "병종 숙련: 그 병종 계열로 싸운 전투 경험치 × per_exp 만큼 쌓여 steps 문턱마다 적성 +1단계 (상한: 기본 적성 +1, S 는 고유 특성 보유자만)",
      "skill_slots": "장착할 수 있는 스킬 수",
      "enemy_level": "적 자동 편성(스킬·장비)에 쓰는 장수 레벨 — 난이도별 (능력치에는 쓰지 않음)",
      "enemy_gear": "적 범용 장비 등급(0 없음 1 일반 2 양품 3 명품) — 난이도별, 두목 +1",
      "generals": "장수별 지정 {id: {grow: {lead: 'S', …}, learn: [[레벨, 범용 특성 id], …]}}"
     },
     "rate": {"S": 1.6, "A": 1.3, "B": 1.0, "C": 0.7, "D": 0.4},
     "grade_by_stat": [[90, "S"], [80, "A"], [65, "B"], [50, "C"], [0, "D"]],
     "age_mod": {"Y": 1, "M": 0, "O": -1},
     "stat_cap": 120,
     "hp_lv": 0.025,
     "atk_lv": 0.018,
     "trait_grades": GRADES,
     "trait_levels": [5, 10, 15],
     "unique_awaken": 15,
     "slots": {"top": 2, "other": 3},
     "derived": old.get("derived", {}),
     "mastery": {"per_exp": 1.0, "steps": [400, 1200]},
     "skill_slots": 3,
     "enemy_level": {"easy": 1, "normal": 4, "hard": 8},
     "enemy_gear": {"easy": 0, "normal": 1, "hard": 2},
     "generals": {},
    }
    for gid in set(GROW_OVR) | set(LEARN):
        e = {}
        if gid in GROW_OVR:
            e["grow"] = GROW_OVR[gid]
        if gid in LEARN:
            e["learn"] = LEARN[gid]
        G["generals"][gid] = e
    wr("rules/growth.json", G)
    # ---------- skills.json
    SK = {"_doc": "스킬 (docs/성장_특성_스킬_장비.md 3장). 장수는 배운 스킬(learn 조건) 중 3종을 장착한다. passive: effect 는 특성과 같은 수정자. "
                  "active: 전투 명령 — target(enemy 적 / ally 아군 / self 자신 / cell 칸) shape(single 하나 / radius 반경 / line 직선 / cone 부채꼴) "
                  "range [최소, 최대] radius length cooldown(라운드) uses(전투당, 0=무제한) effects[] classes(쓸 수 있는 병과) dash(대상 곁으로 달려감). "
                  "tactic 이 있으면 data/tactics.json 의 계책을 쓴다(책사 병종은 모든 계책을 늘 가진다).",
          "_schema": {"effects": {"damage": "피해: power(공격 배율) pierce(방어 무시) element(fire/thunder) kill_fear(쓰러뜨리면 반경 공포)",
                                  "status": "상태: status turns chance int_based(지력 차로 명중)", "knockback": "밀어내기: cells collide(막히면 충돌 피해 비율)",
                                  "pull": "끌어오기: cells", "heal": "회복: amount(최대 HP 비율)", "cleanse": "상태 이상 해제", "morale": "사기: amount",
                                  "self_status": "자신에게 상태", "self_heal": "자신 회복", "self_damage": "자신 HP 깎음", "area_status": "대상 둘레 radius 적 상태"},
                      "learn": {"lv": "장수 레벨", "stat": "능력치 하한 {war: 70}", "apt": "병종 적성 하한 {cavalry: 'A'}", "unique": "이 장수만"}},
          "skills": PASSIVES + ACTIVES + UNIQ_A}
    wr("skills.json", SK)
    # ---------- items.json
    I = rd("items.json")
    named = [i for i in I["items"] if not i.get("grade")]
    ids = {i["id"] for i in named}
    for n in NEW_NAMED:
        if n["id"] not in ids:
            n.setdefault("abilities", {})
            named.append(n)
    for i in named:
        i["slot"] = SLOT.get(i["kind"], "accessory")
        if i["id"] in NAMED_TRAITS:
            i["traits"] = NAMED_TRAITS[i["id"]]
        if i["id"] in NAMED_FITS:
            i["fits"] = NAMED_FITS[i["id"]]
        if i["id"] in NAMED_BONUS_ADD:
            for k, v in NAMED_BONUS_ADD[i["id"]].items():
                i["bonus"][k] = v
        if i["id"] == "tengjia":
            i["abilities"] = {}          # 화살 면역·불 약점은 특성 it_tengjia
        i.setdefault("price", {"legendary": 3000, "epic": 1500, "rare": 700}.get(i.get("rarity"), 500))
    I["items"] = named + generic_items()
    I["_doc"] = ("장비: slot weapon 무기 / armor 방어구 / accessory 보물(말·병서·인장·기타). 장수는 칸마다 하나. bonus: 능력치(lead…cha 가산), "
                 "hp·atk(배율 가산), def·move·range·crit·pierce·evade·status_resist·skill_power·fire_taken·arrow_taken(가산). traits: 장비 특성(traits.json kind item). "
                 "fits: 무기가 맞는 병과(맞지 않으면 효과 절반). grade: 범용 장비 등급 일반/양품/명품(없으면 고유 명품). price: 상점 금.")
    wr("items.json", I)
    print("traits", len(out), "unique", len(uniq), "hand", sum(1 for g in uniq if g in HAND), "skills", len(SK["skills"]),
          "passive", len(PASSIVES), "active", len(ACTIVES), "unique_active", len(UNIQ_A), "items", len(I["items"]), "named", len(named))


if __name__ == "__main__":
    main()
