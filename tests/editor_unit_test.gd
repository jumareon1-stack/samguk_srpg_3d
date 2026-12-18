extends SceneTree
## 유닛 에디터 모델(scripts/editor/unit_model.gd): 모든 데이터 읽기·검사, 미리보기 = TroopRules 공식,
## 임시 경로로 왕복 저장(모르는 키·키 순서·정수 보존), 편집 + 되돌리기. 실제 data/ 파일은 쓰지 않는다.
## 실행: Godot --headless --path . --script tests/editor_unit_test.gd [-- --out=<임시 폴더>]

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("OK   " if cond else "FAIL ") + what)
	if not cond:
		fails += 1


func _out_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			return a.substr(6)
	return OS.get_user_data_dir().path_join("editor_test")


func _initialize() -> void:
	var m := UnitModel.new()
	ok(m.load_all(), "모든 파일 읽기 " + m.load_error)
	ok(m.general_ids().size() >= 1000, "장수 %d명 (명단 + 맵 전용)" % m.general_ids().size())
	ok(m.troop_ids().size() >= 20, "병종 %d개" % m.troop_ids().size())
	ok(typeof(m.gens[0]["lead"]) == TYPE_INT, "정수는 int 로 읽음 (lead)")
	ok(typeof(m.troops["spear"]["stats"]["def"]) == TYPE_FLOAT, "실수는 float (def)")
	ok(typeof(m.troops["spear"]["levels"][0]["hp"]) == TYPE_FLOAT, "1.0 은 float 그대로")

	# --- 검사
	var v := m.validate_all()
	ok((v["errors"] as Array).is_empty(), "현재 데이터 오류 0 (%d)" % (v["errors"] as Array).size())
	for x in (v["errors"] as Array).slice(0, 20):
		print("   오류 ", x)
	print("   경고 %d건" % (v["warnings"] as Array).size())
	var kinds := {}
	for x in v["warnings"]:
		var key := "%s/%s" % [x[1], String(x[2]).get_slice(" ", 0)]
		kinds[key] = int(kinds.get(key, 0)) + 1
	for k in kinds:
		print("   경고 [%s] %d건" % [k, kinds[k]])
	for x in (v["warnings"] as Array).slice(0, 12):
		print("   예: ", x)

	# --- 조운: 세 파일 합치기
	var r := m.general("zhaoyun")
	ok(String(r["gen"].get("name", "")) == "조운", "조운 generals.json")
	ok(not (r["gt"] as Dictionary).is_empty() and (r["gt"]["aptitude"] as Dictionary).size() == 8, "조운 general_traits 적성 8개")
	ok(String(r["model"]) == "hero_horse_spear", "조운 모델 덮어쓰기 hero_horse_spear")
	var extra := m.general("tadun")
	ok((extra["gen"] as Dictionary).is_empty() and String(extra["gt"]["name"]) == "답돈", "맵 전용 장수(답돈)는 general_traits 에만")

	# --- 미리보기 = TroopRules.apply_unit (실제 런타임과 비교)
	var cmp := 0
	var bad := 0
	for gid in ["zhaoyun", "guanyu", "zhugeliang", "huangzhong", "caocao", "lvbu", "r029"]:
		var rec := m.general(gid)
		for tid in ["spear", "cavalry", "bow", "strategist", "tiger_cav", "crossbow", "elephant", "supply"]:
			for lv in [1, 2, 3]:
				var p := m.preview(rec, tid, lv)
				var u := BattleUnit.new()
				u.troop = tid
				u.display_name = String(rec["gen"]["name"])
				TroopRules.apply_unit(u, {"name": u.display_name, "id": gid, "troop": tid, "level": lv, "items": []})   # 미리보기는 보물 없이
				cmp += 1
				if u.max_hp != int(p["hp"]) or u.atk != int(p["atk"]) or u.move != int(p["move"]) or u.attack_range != int(p["range_max"]) \
						or not is_equal_approx(float(u.get_meta("tdef")), float(p["def"])):
					bad += 1
					if bad < 5:
						print("   차이 %s %s lv%d: 런타임 %d/%d/%d/%d 편집기 %s" % [gid, tid, lv, u.max_hp, u.atk, u.move, u.attack_range, p])
				u.free()
	ok(bad == 0, "미리보기 HP·공격·방어·이동·사거리 = TroopRules (%d조합)" % cmp)

	# --- 검사가 잡는가
	var bad_rec := m.general("zhaoyun")
	bad_rec["gen"]["war"] = 140
	bad_rec["gt"]["troop"] = "no_such"
	bad_rec["gt"]["traits"] = ["musang", "nope"]
	bad_rec["gt"]["aptitude"]["cavalry"] = "X"
	bad_rec["model"] = {"foot": "hero_foot_spear", "mounted": "missing"}
	var errs := m.validate_general(bad_rec)
	var fields := []
	for x in errs:
		fields.append(x[0])
	ok("무력" in fields and "선호 병종" in fields and "특성" in fields and "적성 기병" in fields and "모델(기마)" in fields,
		"잘못된 값 검출 %s" % str(fields))
	var bt := m.troop("cavalry")
	bt["stats"]["move"] = 40
	bt["abilities"]["zzz"] = {}
	bt["levels"][2]["exp"] = 10
	var te := m.validate_troop(bt)
	ok(te.size() >= 3, "병종 잘못된 값 검출 %d" % te.size())

	# --- 편집 + 되돌리기
	var before := EdJson.key(m.general("zhaoyun"))
	var ed := m.general("zhaoyun")
	ed["gen"]["war"] = 99
	ed["gt"]["traits"] = ["musang"]
	ed["model"] = {"foot": "hero_foot_spear", "mounted": "hero_horse_spear"}
	m.set_general("zhaoyun", ed)
	ok(int(m.gens[m._gi["zhaoyun"]]["war"]) == 99 and int(m.stats[m._si["zhaoyun"]]["war"]) == 99, "무력 수정이 generals + generals_stats 에 반영")
	ok(m.dirty.has("generals") and m.dirty.has("stats") and m.dirty.has("gtraits") and m.dirty.has("hero"), "네 파일 변경 표시")
	var u1 := m.undo()
	ok(String(u1.get("id", "")) == "zhaoyun" and EdJson.key(m.general("zhaoyun")) == before, "되돌리기 → 원래대로")
	var tr := m.troop("spear")
	tr["stats"]["hp"] = 111
	m.set_troop("spear", tr)
	var cm := m.counter_matrix()
	cm["infantry"]["cavalry"] = 1.5
	m.set_counter_matrix(cm)
	ok(int(m.troops["spear"]["stats"]["hp"]) == 111 and is_equal_approx(float(m.troops["_counter_matrix"]["infantry"]["cavalry"]), 1.5), "병종·상성 수정")
	m.undo()
	m.undo()
	ok(int(m.troops["spear"]["stats"]["hp"]) == 100 and is_equal_approx(float(m.troops["_counter_matrix"]["infantry"]["cavalry"]), 1.25), "병종·상성 되돌리기")
	m.set_troop("spear", tr)
	ok(int(m.revert_troop("spear")["stats"]["hp"]) == 100, "선택 되돌리기(불러온 값)")

	# --- 왕복 저장 (임시 폴더)
	var out := _out_dir()
	DirAccess.make_dir_recursive_absolute(out)
	var to := {}
	for k in ["generals", "stats", "gtraits", "hero", "troops"]:
		to[k] = out.path_join(String(m.paths[k]).get_file())
	var m2 := UnitModel.new()
	m2.load_all()
	var ed2 := m2.general("zhaoyun")
	ed2["gen"]["note"] = "편집기 시험"
	ed2["gen"]["zz_unknown"] = {"keep": [1, 2.5]}
	m2.set_general("zhaoyun", ed2)
	var err := m2.save_all_to(to)
	ok(err == "", "임시 경로에 저장 " + err)
	var same := true
	for k in to:
		var orig: Variant = EdJson.read(m.paths[k])
		var back: Variant = EdJson.read(to[k])
		if k in ["generals", "stats"]:      # 조운 note 만 다르다
			for i in (orig as Array).size():
				if String(orig[i]["id"]) == "zhaoyun":
					orig[i]["note"] = "편집기 시험"
					if k == "generals":
						orig[i]["zz_unknown"] = {"keep": [1, 2.5]}
		if not EdJson.same(orig, back):
			same = false
			print("   다름: ", k)
	ok(same, "왕복: 값·정수/실수·키 순서·모르는 키 보존")
	var keys: Array = (EdJson.read(to["generals"]) as Array)[m._gi["zhaoyun"]].keys()
	ok(keys[0] == "id" and keys[keys.size() - 1] == "zz_unknown", "키 순서 (id 먼저, 새 키는 끝)")
	# 들여쓰기 1칸 파일은 글자까지 같은가 (정보)
	for k in ["troops", "hero", "gtraits"]:
		var a := FileAccess.get_file_as_string(m.paths[k]).strip_edges()
		var b := FileAccess.get_file_as_string(to[k]).strip_edges()
		print("   %s 원본과 글자 그대로 같음: %s" % [String(m.paths[k]).get_file(), a == b])
	ok(FileAccess.file_exists(m.paths["generals"]) and not FileAccess.file_exists(String(m.paths["generals"]) + ".tmp"), "실제 파일은 그대로")

	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
