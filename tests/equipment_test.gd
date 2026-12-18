extends SceneTree
## 장비 (data/items.json, docs/성장_특성_스킬_장비.md 4장): 칸·품질·범용 장비 목록, 이름 있는 명품의 고유 특성,
## 부적합 병종 절반, 등갑(불 약점·화살 면역), 적 자동 장비, 시뮬 장비 묶음.
## 실행: godot --headless --path . --script tests/equipment_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _u(d: Dictionary, troop := "cavalry", side := "player") -> BattleUnit:
	var u := BattleUnit.new()
	u.troop = troop
	u.side = side
	u.display_name = String(d.get("name", ""))
	if d.has("hp"):
		u.max_hp = int(d["hp"])
		u.atk = int(d["atk"])
	TroopRules.apply_unit(u, d)
	return u


func _init() -> void:
	TroopRules.load_data()
	var named := 0
	var generic := 0
	var bad: Array = []
	var fams := {}
	for id in TroopRules.items:
		var e: Dictionary = TroopRules.items[id]
		if not String(e.get("slot", "")) in Growth.SLOTS:
			bad.append(id)
		if Growth.is_named(id):
			named += 1
		else:
			generic += 1
			fams[String(e.get("family", "")) + ":" + String(e["slot"])] = int(fams.get(String(e.get("family", "")) + ":" + String(e["slot"]), 0)) + 1
			if int(e.get("price", 0)) <= 0 or not String(e.get("grade", "")) in ["일반", "양품", "명품"]:
				bad.append(id)
		for t in e.get("traits", []):
			if not TroopRules.traits.has(String(t)):
				bad.append(id + ":" + String(t))
	check(bad.is_empty(), "모든 장비: 칸, 범용은 품질·값, 특성 참조 %s" % [bad])
	check(named >= 40 and generic >= 30, "명품 %d · 범용 %d" % [named, generic])
	var three := fams.values().all(func(n): return n == 3)
	check(three, "범용 장비: 계열마다 일반·양품·명품 3단 %s" % [fams])
	# 품질이 오를수록 세다
	var w1 := _u({"name": "병", "hp": 200, "atk": 40, "items": ["w_spear_1"]}, "spear")
	var w3 := _u({"name": "병", "hp": 200, "atk": 40, "items": ["w_spear_3"]}, "spear")
	var w0 := _u({"name": "병", "hp": 200, "atk": 40, "items": []}, "spear")
	check(w0.atk < w1.atk and w1.atk < w3.atk, "범용 창 공격 %d < 일반 %d < 명품 %d" % [w0.atk, w1.atk, w3.atk])
	# 부적합: 궁병이 창을 들면 절반
	var b0 := _u({"name": "궁", "hp": 200, "atk": 40, "items": []}, "bow")
	var bf := _u({"name": "궁", "hp": 200, "atk": 40, "items": ["w_spear_3"]}, "bow")
	check(not TroopRules.item_fits("w_spear_3", "archer") and bf.atk - b0.atk > 0 and (bf.atk - b0.atk) * 2 <= (w3.atk - w0.atk) + 1,
		"부적합 장비는 절반 (+%d vs +%d)" % [bf.atk - b0.atk, w3.atk - w0.atk])
	# 명품 고유 특성: 청룡언월도
	var g := _u({"general_id": "guanyu", "name": "관우", "items": ["qinglong_yanyue"]})
	check("qinglong_yanyue" in g.get_meta("items") and not (g.get_meta("item_traits") as Array).is_empty(), "청룡언월도: 장비 특성 %s" % [g.get_meta("item_traits")])
	# 등갑: 화살 면역·불 약점
	var rt := _u({"name": "등갑", "hp": 200, "atk": 30, "items": ["tengjia"]}, "spear")
	var plain := _u({"name": "보", "hp": 200, "atk": 30, "items": []}, "spear")
	check(TroopRules.fire_mult(rt) >= 2.0 * TroopRules.fire_mult(plain) - 0.01, "등갑: 불 피해 ×%.2f" % TroopRules.fire_mult(rt))
	var arch := _u({"name": "궁", "hp": 200, "atk": 40, "items": []}, "bow", "enemy")
	arch.cell = Vector2i(0, 0)
	rt.cell = Vector2i(0, 2)
	var r := PackedStringArray()
	for y in 6:
		r.append("gggggg")
	var f := FileAccess.open("user://equipment_test_map.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"name": "장비 시험", "cols": 6, "rows": 6, "field": {"legend": {"g": ["grass", 0.0]}, "rows": r}, "structures": [], "units": []}))
	f.close()
	var b: Node = load("res://scripts/battle.gd").new()
	b.grid = BattleGrid.load_map("user://equipment_test_map.json")
	b.grid.rules = {}
	b.units.append(arch)
	b.units.append(rt)
	TroopRules.battle = b
	var cb := TroopRules.combat(arch, rt, b)
	TroopRules.battle = null
	check(float(cb["mult"]) == 0.0, "등갑: 화살 무효 (배율 %.2f)" % float(cb["mult"]))
	# 칸 고르기: 같은 칸 둘이면 좋은 것 하나, 나머지는 넘친다
	var pick := Growth.pick_slots(["qinggang_jian", "w_sword_1", "dilu"])
	check(pick[0]["weapon"] == "qinggang_jian" and pick[0]["accessory"] == "dilu" and pick[1] == ["w_sword_1"], "칸마다 하나 (앞의 것), 나머지는 넘친다 %s" % [pick])
	# 적 자동 장비: 난이도별 품질, 이름 없는 부대는 없음
	Difficulty.override = "hard"
	var eh := _u({"general_id": "xiahoudun", "name": "하후돈"}, "cavalry", "enemy")
	Difficulty.override = "easy"
	var ee := _u({"general_id": "xiahoudun", "name": "하후돈"}, "cavalry", "enemy")
	var an := _u({"name": "적병"}, "spear", "enemy")
	Difficulty.override = ""
	check((eh.get_meta("items") as Array).size() > (ee.get_meta("items") as Array).size() or eh.atk > ee.atk, "적 장수 자동 장비: 명장 %s > 입문 %s" % [eh.get_meta("items"), ee.get_meta("items")])
	check((an.get_meta("items") as Array).is_empty(), "이름 없는 적 부대는 장비 없음")
	var eg := _u({"general_id": "xiahoudun", "name": "하후돈", "gear": 0}, "cavalry", "enemy")
	check((eg.get_meta("items") as Array).all(func(i): return Growth.is_named(String(i))), "맵 gear:0 → 범용 장비 없이")
	# 맵이 정한 기준 등급 (rules.enemy_gear)·그 싸움의 보물 (treasures)
	Loadout.map_gear = 2
	Difficulty.override = "normal"
	var mk := func(d: Dictionary) -> Array: return Loadout.enemy_items(d, String(d.get("general_id", "")), "infantry", [])
	var grades := func(l: Array) -> Array: return l.map(func(i): return String(TroopRules.items[i].get("grade", "보물")))
	check(grades.call(mk.call({"general_id": "xuchu"})) == ["양품", "양품", "양품"], "맵 기준 2: 장수는 양품 셋")
	check(grades.call(mk.call({"general_id": "xuchu", "boss": true})) == ["명품", "명품", "명품"], "두목은 한 등급 위")
	check(grades.call(mk.call({"name": "병"})) == ["일반", "일반"], "이름 없는 부대는 한 등급 낮은 무기·방어구")
	check("guding_dao" in mk.call({"general_id": "sunquan", "treasures": ["guding_dao"]}), "맵이 준 보물을 지닌다")
	Difficulty.override = "easy"
	check(grades.call(mk.call({"general_id": "xuchu"})) == ["일반", "일반", "일반"] and mk.call({"name": "병"}).is_empty(), "입문은 한 등급 낮다")
	Difficulty.override = ""
	Loadout.map_gear = -1
	# 유비전: 한 보물이 아군과 적에게 함께 있지 않다 (얻은 장 다음부터 적이 들고 나오지 않는다), 한 싸움에 둘이 없다
	var cp: Dictionary = BattleGrid.read_json("res://data/campaign/liubei.json")
	var dup: Array = []
	for i in (cp["chapters"] as Array).size():
		var held := {}
		for d in BattleGrid.read_json("res://data/maps/%s.json" % cp["chapters"][i]["battle"])["units"]:
			if String(d.get("side", "")) != "enemy":
				continue
			var gid := TroopRules.general_id(d)
			for id in Growth.pick_slots((d.get("treasures", []) as Array) + (Growth.owner_items(gid) if gid != "" else []))[0].values():
				if id == "":
					continue
				var src := Treasures.source(cp, id)
				if held.has(id) or not TroopRules.items.has(id) or (src >= 0 and src < i):
					dup.append("%d장 %s %s" % [i + 1, d.get("name", ""), InkUI.item_name(id)])
				held[id] = true
	check(dup.is_empty(), "보물은 하나뿐: 아군이 얻은 것을 적이 들지 않는다 %s" % [dup])
	# 시뮬 묶음 (--loadout)
	for mode in ["none", "generic", "named"]:
		Loadout.mode = mode
		var e := Loadout.sim_entry("guanyu", 10, 2, "cavalry")
		var its := Growth.items_of(e)
		match mode:
			"none":
				check(its.is_empty(), "--loadout=none 장비 없음")
			"generic":
				check(its.size() == 3 and its.all(func(i): return not Growth.is_named(String(i))), "--loadout=generic Lv10 → 범용 3칸 %s" % [its])
			"named":
				check(its.any(func(i): return Growth.is_named(String(i))), "--loadout=named 명품 %s" % [its])
	Loadout.mode = "auto"
	for x in [w0, w1, w3, b0, bf, g, rt, plain, arch, eh, ee, an, eg]:
		x.free()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
