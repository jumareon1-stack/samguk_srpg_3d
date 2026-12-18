extends SceneTree
## 전술(data/tactics.json → TacticDB)·보물(data/items.json → TroopRules) 이 전투 규칙에 연결됐는지.

var fails := 0


func _ok(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func _unit(name: String, troop: String, extra := {}) -> BattleUnit:
	var u := BattleUnit.new()
	u.display_name = name
	u.troop = troop
	var d := {"name": name, "troop": troop}
	d.merge(extra, true)
	TroopRules.apply_unit(u, d)
	return u


func _init() -> void:
	# --- 전술
	var ids := TacticDB.ids()
	_ok(ids == ["fire", "water", "rock", "dragon", "thunder", "rally", "dragon_line", "tail"], "전술 순서 = 숫자키 순서 %s" % [ids])
	_ok(TacticDB.names()["dragon"] == "화룡계", "이름은 데이터에서")
	_ok(TacticDB.once() == ["dragon", "dragon_line", "tail"], "1회 전술 %s" % [TacticDB.once()])
	_ok(TacticDB.range_of("thunder") == Vector2i(1, 3) and TacticDB.range_of("dragon") == Vector2i(2, 3), "사거리")
	_ok(is_equal_approx(TacticDB.power("rock", "center", 0.0), 1.2) and TacticDB.min_damage("rock", 0) == 10, "낙석 위력·최소 피해")
	_ok(is_equal_approx(float(TacticDB.weather_mult("fire", "rain")), 0.5) and is_equal_approx(float(TacticDB.weather_mult("thunder", "typhoon")), 1.5), "날씨 배율")
	_ok(TacticDB.weather_mult("nope", "rain") == null and is_equal_approx(TacticDB.power("nope", "x", 0.7), 0.7), "모르는 전술은 기본값")
	var sg := _unit("제갈량", "strategist")
	_ok(sg.tactics == ids, "책사 기본 전술 = 데이터 목록")

	# --- 보물
	TroopRules.load_data()
	_ok(TroopRules.items.size() >= 20, "보물 %d개 읽음" % TroopRules.items.size())
	var gy := _unit("관우", "cavalry")
	var eq: Array = gy.get_meta("items", [])
	_ok("qinglong_yanyue" in eq, "관우는 청룡언월도를 지닌다 %s" % [eq])
	var gy0 := _unit("관우", "cavalry", {"items": []})
	_ok((gy0.get_meta("items", []) as Array).is_empty(), "맵이 items: [] 면 보물 없음")
	_ok(gy.atk > gy0.atk, "청룡언월도 무력 +5 → 공격 %d > %d" % [gy.atk, gy0.atk])
	_ok(float(gy.get_meta("item_crit", 0.0)) > 0.0, "필살 가산")
	var zy := _unit("조운", "cavalry")
	_ok(TroopRules.has_ability(zy, "pierce"), "조운 청공검 → 관통 능력")
	var zy2 := _unit("조운", "cavalry", {"items": [], "level": 2})
	_ok(not TroopRules.has_ability(zy2, "pierce"), "보물 없으면 관통 없음")
	var lb := _unit("여포", "cavalry")
	var lb0 := _unit("여포", "cavalry", {"items": []})
	_ok(lb.move == lb0.move + 1, "적토마 이동 +1 (%d → %d)" % [lb0.move, lb.move])
	var zj := _unit("장각", "strategist")
	_ok("yosul" in TroopRules.unit_traits(zj), "태평요술서 → 특성 요술")
	var ext := _unit("관우", "cavalry", {"items": ["chitu"]})
	_ok(ext.get_meta("items", []) == ["chitu"], "맵이 정한 보물로 바꿔 줄 수 있다")
	var lv := _unit("여포", "cavalry", {"level": 3})
	TroopRules.set_level(lv, 2)
	_ok(lv.move >= lb0.move + 1 or TroopRules.level_info("cavalry", 2).get("move", 0) < 0, "단계가 바뀌어도 보물 이동 유지")
	print("fails=%d" % fails)
	quit()
