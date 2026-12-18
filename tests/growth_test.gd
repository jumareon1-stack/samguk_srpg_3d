extends SceneTree
## 캠페인 육성 (Growth + Campaign, docs/성장_특성_스킬_장비.md): 명부가 전투에 얹히고, 능력치가 등급대로 자라고,
## HP·공격을 다시 계산하고, 특성 등급이 레벨로 오르고, 고유 특성이 각성하고, 숙련으로 적성이 오르고, 저장이 된다.

var fails := 0


func _ok(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func _unit(d: Dictionary) -> BattleUnit:
	var u := BattleUnit.new()
	u.display_name = String(d["name"])
	u.troop = String(d.get("troop", "cavalry"))
	u.side = String(d.get("side", "player"))
	TroopRules.apply_unit(u, d)
	return u


func _init() -> void:
	TroopRules.load_data()
	_ok(Growth.level_for(0) == 1 and Growth.level_for(60) == 2 and Growth.level_for(599) == 4 and Growth.level_for(600) == 5, "레벨 문턱")
	var roster := {"guanyu": {"tier": 2, "exp": 120, "total": 600, "glv": 5, "equip": {"weapon": "", "armor": "", "accessory": "chitu"},
		"mastery": {}, "skills_learned": [], "skills_equipped": []}}
	var d := {"id": "p2", "name": "관우", "side": "player", "troop": "cavalry", "level": 1}
	var gd := Growth.apply(d, roster)
	_ok(int(gd["level"]) == 2 and int(gd["glv"]) == 5 and gd["items"] == ["chitu"], "명부가 맵 부대에 얹힌다 %s" % [gd])
	var e := Growth.apply({"id": "e1", "name": "관우", "side": "enemy", "troop": "cavalry"}, roster)
	_ok(not e.has("glv"), "적 부대에는 얹지 않는다")
	var base := _unit(d.merged({"items": []}))
	var grown := _unit(gd)
	_ok(grown.max_hp > base.max_hp and grown.atk > base.atk, "Lv5 + 2단계: HP %d→%d, 공격 %d→%d" % [base.max_hp, grown.max_hp, base.atk, grown.atk])
	_ok(grown.move == base.move + 1, "적토마 이동 +1")
	TroopRules.gain_exp(grown, 100)
	grown.hp = grown.max_hp
	var log := Growth.record([grown], roster, true)
	_ok(int(roster["guanyu"]["total"]) == 600 + 100 + Growth.SURVIVE_BONUS + Growth.WIN_BONUS, "누계 경험치 %d" % int(roster["guanyu"]["total"]))
	_ok(int(roster["guanyu"]["tier"]) == 3, "병종 단계 이어짐 (3단계)")
	_ok(int(roster["guanyu"]["glv"]) == Growth.level_for(int(roster["guanyu"]["total"])), "레벨 갱신 %s" % [log])
	_ok(float(roster["guanyu"]["mastery"].get("cavalry", 0)) >= 100.0, "병종 숙련: 기병 계열에 싸운 경험치가 쌓인다 %s" % [roster["guanyu"]["mastery"]])
	_ok(log[0].size() >= 10 and log[0][7] is Dictionary, "결과 알림: 능력 상승·새 스킬·적성 줄 %s" % [log[0]])

	# 능력치 성장 등급 S..D
	_ok(Growth.grade_of("zhaoyun", "war") == "S" and Growth.grade_of("lvbu", "int") == "D", "성장 등급: 조운 무력 S, 여포 지력 D (지정)")
	_ok(Growth.grade_of("guanyu", "pol") in ["C", "B"], "능력치에서 추정: 관우 정치(63) %s" % Growth.grade_of("guanyu", "pol"))
	_ok(is_equal_approx(Growth.stat_gain("zhaoyun", "war", 10), 1.6 * 9), "S 등급 Lv10 무력 +14.4")
	_ok(is_equal_approx(Growth.stat_gain("zhaoyun", "war", 1), 0.0), "Lv1 성장 없음")
	var gs := Growth.grown_stats("lvbu", 30)
	_ok(float(gs["war"]) <= 120.0 + 0.001, "능력치 상한 120 (여포 Lv30 무력 %.1f)" % float(gs["war"]))
	_ok(Growth.hp_lv_mult(1) == 1.0 and Growth.atk_lv_mult(10) > 1.0, "레벨 배율")
	# HP·공격은 자란 능력치로 다시 계산
	var z1 := _unit({"id": "zhaoyun", "name": "조운", "troop": "cavalry", "tile": [0, 0], "glv": 1, "items": [], "skills": []})
	var z10 := _unit({"id": "zhaoyun", "name": "조운", "troop": "cavalry", "tile": [0, 0], "glv": 10, "items": [], "skills": []})
	_ok(z10.atk > z1.atk and z10.max_hp > z1.max_hp and float(z10.get_meta("stats")["war"]) > float(z1.get_meta("stats")["war"]) + 14.0,
		"조운 Lv1→10: 공격 %d→%d HP %d→%d 무력 %.1f→%.1f" % [z1.atk, z10.atk, z1.max_hp, z10.max_hp, float(z1.get_meta("stats")["war"]), float(z10.get_meta("stats")["war"])])
	# 맵이 hp/atk 를 고정한 부대: 같은 비율
	var f1 := _unit({"id": "zhaoyun", "name": "조운", "troop": "cavalry", "tile": [0, 0], "glv": 1, "hp": 200, "atk": 40, "items": [], "skills": []})
	var f10 := _unit({"id": "zhaoyun", "name": "조운", "troop": "cavalry", "tile": [0, 0], "glv": 10, "hp": 200, "atk": 40, "items": [], "skills": []})
	_ok(f1.max_hp == 200 and f10.max_hp > 200 and f10.atk > 40, "고정 HP·공격도 성장 비율로: %d/%d" % [f10.max_hp, f10.atk])

	# 특성: 고유 + 범용 등급, 레벨로 오름, Lv15 각성
	var ts1 := Growth.trait_state("guanyu", 1)
	_ok(String(ts1["unique"]) == "u_guanyu" and (ts1["order"] as Array).size() == 2, "관우: 고유 무성 + 범용 2 %s" % [ts1])
	var ts15 := Growth.trait_state("guanyu", 15)
	_ok(bool(ts15["awakened"]) and not bool(ts1["awakened"]), "관우 Lv15 각성")
	var full := ""
	for gid in TroopRules.gtraits:
		if (TroopRules.gtraits[gid].get("traits", []) as Array).size() == 3 and "하" in TroopRules.gtraits[gid].get("grades", {}).values():
			full = gid
			break
	var up := 0
	var f1s := Growth.trait_state(full, 1)
	var f15 := Growth.trait_state(full, 15)
	for t in f1s["generic"]:
		up += Growth.TGRADES.find(String(f15["generic"].get(t, "하"))) - Growth.TGRADES.find(String(f1s["generic"][t]))
	_ok(up == 3, "칸이 찬 범용 장수: Lv5·10·15 마다 가장 낮은 등급 한 단계 (%s %s→%s)" % [full, f1s["generic"], f15["generic"]])
	var other := ""
	for gid in TroopRules.gtraits:
		if String(TroopRules.gtraits[gid].get("unique", "")) == "" and (TroopRules.gtraits[gid].get("traits", []) as Array).size() == 1 \
				and Growth._derived_pick(TroopRules.gens.get(gid, {}), TroopRules.gtraits[gid]["traits"]) != "":
			other = gid
			break
	_ok(other != "" and (Growth.trait_state(other, 10)["order"] as Array).size() > 1, "범용 장수: 빈 칸에 새 범용 특성 (%s %s)" % [other, Growth.trait_state(other, 10)])
	_ok(not Growth.trait_changes("guanyu", 14, 15).is_empty(), "레벨업 알림 특성 줄 %s" % [Growth.trait_changes("guanyu", 14, 15)])
	_ok(String(TroopRules.gtraits["zhaoyun"].get("unique", "")) == "ilsin", "조운 고유 = 일신시담")
	var zu: Node = load("res://scripts/battle_unit.gd").new()
	TroopRules.apply_unit(zu, {"id": "zhaoyun", "name": "조운", "side": "player", "troop": "cavalry", "tile": [0, 0], "items": [], "skills": []})
	_ok("ilsin" in TroopRules.unit_traits(zu) and TroopRules.sum_mod(zu, "kill_heal", {}, "add") > 0.14, "일신시담 (격파 회복)")
	_ok(TroopRules.has_flag(zu, "ranged_immune", {"adj_allies": 0, "map": "changban"}) and not TroopRules.has_flag(zu, "ranged_immune", {"adj_allies": 2, "map": "changban"}) and not TroopRules.has_flag(zu, "ranged_immune", {"adj_allies": 0, "map": "zhuo_yt"}), "장판파에서 홀로면 원거리 무효, 곁에 아군 있거나 다른 맵이면 아님")
	var zu15: Node = load("res://scripts/battle_unit.gd").new()
	TroopRules.apply_unit(zu15, {"id": "zhaoyun", "name": "조운", "side": "player", "troop": "cavalry", "tile": [0, 0], "items": [], "skills": [], "glv": 15})
	_ok(TroopRules.sum_mod(zu15, "evade", {}, "chance") > 0.19 and TroopRules.sum_mod(zu, "evade", {}, "chance") == 0.0, "Lv15 각성: 회피 20%")
	var lb1 := _unit({"id": "lvbu", "name": "여포", "troop": "cavalry", "side": "enemy", "tile": [0, 0], "items": [], "skills": []})
	_ok(float(lb1.get_meta("stats")["war"]) > 120.0, "여포 천하무쌍: 무력 ×1.25 = %.1f" % float(lb1.get_meta("stats")["war"]))
	_ok(is_equal_approx(TroopRules.scaled({"op": "mul", "value": 1.2}, 0.5), 1.1) and is_equal_approx(TroopRules.scaled({"op": "add", "value": 0.1}, 1.25), 0.125), "등급 배율 (mul 1+(v−1)×m, add v×m)")

	# 병종 숙련: 상한 기본+1, S 는 고유 보유자만
	_ok(Growth.mastered_apt("B", 1, false) == "A" and Growth.mastered_apt("B", 2, false) == "A" and Growth.mastered_apt("A", 1, false) == "A"
		and Growth.mastered_apt("A", 1, true) == "S", "숙련 상한")
	var za := TroopRules.aptitude("zhangfei", "archer")
	_ok(za == "S" or TroopRules.aptitude_with("zhangfei", "archer", {"archer": 500}) != za, "숙련 400점: 적성 한 단계 (%s→%s)" % [za, TroopRules.aptitude_with("zhangfei", "archer", {"archer": 500})])
	zu.free(); zu15.free()

	# Campaign: 합류·보상·장비 칸·저장·예전 저장 변환
	var C: Node = load("res://scripts/campaign.gd").new()
	C.data = {"id": "growth_test", "roster_start": ["liubei", "guanyu", "zhangfei"],
		"chapters": [{"id": "a", "rewards": {"join": ["zhaoyun"], "items": [{"id": "qinggang_jian", "to": "zhaoyun"}, {"id": "dilu", "to": ""}, {"id": "w_sword_1", "to": ""}], "gold": 100}}, {"id": "b"}]}
	C.chapter = 0
	C.roster = {}
	for g in C.data["roster_start"]:
		C.join(g)
	_ok(C.roster.size() == 3 and String(C.roster["guanyu"]["equip"]["weapon"]) == "qinglong_yanyue", "시작 명부 3명, 관우 무기 청룡언월도")
	_ok(not ("dilu" in Growth.items_of(C.roster["liubei"])), "뒤 장 보상(적로)은 미리 들고 오지 않는다")
	_ok((C.roster["guanyu"]["skills_equipped"] as Array).size() > 0, "배운 스킬 자동 장착 %s" % [C.roster["guanyu"]["skills_equipped"]])
	C.roster["liubei"]["glv"] = 5
	C.roster["guanyu"]["glv"] = 5
	C.roster["zhangfei"]["glv"] = 5
	var lines: Array = C.apply_rewards(C.data["chapters"][0])
	_ok(C.roster.has("zhaoyun") and int(C.roster["zhaoyun"]["glv"]) == 5, "조운 합류, 따라잡기 Lv5 (명부 평균) %s" % [lines])
	_ok(String(C.roster["zhaoyun"]["equip"]["weapon"]) == "qinggang_jian" and "dilu" in C.storehouse and "w_sword_1" in C.storehouse and C.gold == 100, "보물 지급·창고·금")
	C.equip("dilu", "liubei")
	_ok(String(C.roster["liubei"]["equip"]["accessory"]) == "dilu" and not ("dilu" in C.storehouse), "창고 보물 장착 (보물 칸)")
	var old_acc := String(C.roster["guanyu"]["equip"]["accessory"])
	C.equip("dilu", "guanyu")
	_ok(String(C.roster["guanyu"]["equip"]["accessory"]) == "dilu" and String(C.roster["liubei"]["equip"]["accessory"]) == "" and (old_acc == "" or old_acc in C.storehouse), "칸 교체: 있던 것은 창고로")
	C.equip("w_sword_1", "liubei")
	_ok(String(C.roster["liubei"]["equip"]["weapon"]) == "w_sword_1", "범용 무기 장착")
	C.gold = 500
	_ok(C.buy("w_spear_1") and "w_spear_1" in C.storehouse and C.gold < 500 and not C.buy("qinglong_yanyue"), "상점: 범용 장비만 금으로")
	C.save("test")
	var s: Variant = BattleGrid.read_json(C.SAVE_DIR + "growth_test_test.json")
	_ok(s is Dictionary and int(s["roster"]["zhaoyun"]["glv"]) == 5 and String(s["roster"]["guanyu"]["equip"]["accessory"]) == "dilu", "저장 파일")
	# 예전 저장 (items 목록) → 칸
	var C2: Node = load("res://scripts/campaign.gd").new()
	C2.roster = {"caocao": {"tier": 1, "exp": 0, "total": 600, "glv": 5, "items": ["yitian_jian", "qixing_baodao", "jueying", "mengde_xinshu"]}}
	C2.storehouse = []
	for g in C2.roster:
		C2.storehouse.append_array(Growth.migrate(g, C2.roster[g]))
	_ok(C2.roster["caocao"]["equip"] is Dictionary and String(C2.roster["caocao"]["equip"]["weapon"]) == "yitian_jian"
		and "qixing_baodao" in C2.storehouse and "mengde_xinshu" in C2.storehouse and not C2.roster["caocao"].has("items"), "예전 저장 변환: 칸마다 하나, 나머지 창고 %s %s" % [C2.roster["caocao"], C2.storehouse])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(C.SAVE_DIR + "growth_test_test.json"))
	C.free()
	C2.free()
	print("fails=%d" % fails)
	quit()
