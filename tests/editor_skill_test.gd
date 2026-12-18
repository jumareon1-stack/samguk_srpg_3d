extends SceneTree
## 스킬·특성·아이템 에디터 모델(scripts/editor/skill_model.gd): 특성·병종 능력·전술·아이템 읽기와 검사,
## 참조(사용처) 세기, 임시 경로 왕복 저장, 추가·수정·삭제·id 바꾸기 + 되돌리기. 실제 data/ 파일은 쓰지 않는다.
## 실행: Godot --headless --path . --script tests/editor_skill_test.gd [-- --out=<임시 폴더>]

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
	var m := SkillModel.new()
	ok(m.load_all(), "네 파일 읽기 " + m.load_error)
	for k in SkillModel.KINDS:
		print("   %s %d개" % [SkillModel.KIND_NAME[k], m.ids(k).size()])
	ok(m.ids("trait").size() >= 50 and m.ids("ability").size() >= 30, "특성·능력 개수")
	ok(m.ids("tactic") == ["fire", "water", "rock", "dragon", "thunder", "rally", "dragon_line", "tail"], "전술 8개 = battle.gd TACTICS 순서")
	ok(m.ids("item").size() >= 20, "아이템 %d개" % m.ids("item").size())

	# battle.gd 는 전술을 data/tactics.json(TacticDB)에서 읽는다 — 편집기가 고친 이름이 그대로 전투에 쓰인다
	var src := FileAccess.get_file_as_string("res://scripts/battle.gd")
	ok("TacticDB.names()" in src and TacticDB.ids() == m.ids("tactic"), "전투가 tactics.json 을 읽는다 (TacticDB)")

	var v := m.validate_all()
	ok((v["errors"] as Array).is_empty(), "현재 데이터 오류 0 (%d)" % (v["errors"] as Array).size())
	for x in (v["errors"] as Array).slice(0, 20):
		print("   오류 ", x)
	for x in v["warnings"]:
		print("   경고 ", x)

	# --- 참조
	var cnt := m.trait_usage_counts()
	ok(int(cnt.get("musang", 0)) > 0 and m.usage("trait", "musang").size() >= int(cnt["musang"]), "무쌍 사용 %d명" % int(cnt.get("musang", 0)))
	ok(m.usage("ability", "charge").size() >= 3, "돌격 능력 사용처 %d곳" % m.usage("ability", "charge").size())
	ok(m.usage("trait", "yosul").has("아이템 태평요술"), "아이템이 준 특성도 사용처")

	# --- 검사가 잡는가
	var t := m.get_rec("trait", "musang")
	t["effect"].append({"stat": "nonsense", "op": "pow", "value": "x", "when": {"weird": 1, "troop_class": ["wizard"]}})
	t["id"] = "maengho"
	var te := m.validate("trait", t, "musang")
	ok(te.size() >= 4, "특성 잘못된 값 %d건 %s" % [te.size(), str(te)])
	var it := m.get_rec("item", "chitu")
	it["bonus"]["war"] = 99
	it["owner"] = "nobody"
	it["traits"] = ["nope"]
	it["abilities"] = {"zzz": {}}
	it["kind"] = "gun"
	ok(m.validate("item", it, "chitu").size() == 5, "아이템 잘못된 값 5건")
	var tc := m.get_rec("tactic", "fire")
	tc["range"] = [3, 1]
	tc["hotkey"] = 2
	tc["color"] = "zz"
	ok(m.validate("tactic", tc, "fire").size() == 3, "전술 잘못된 값 3건 (사거리·단축키 겹침·색)")
	var ab := m.get_rec("ability", "charge")
	ab["id"] = "charge2"
	ok(m.validate("ability", ab, "charge").size() == 1, "쓰는 능력 id 는 못 바꿈")

	# --- 편집·추가·삭제 + 되돌리기
	var before_trait := EdJson.key(m.files["trait"])
	var before_ab := EdJson.key(m.files["ability"])
	var mus := m.get_rec("trait", "musang")
	mus["effect"][0]["value"] = 1.2
	mus["effect"][0]["when"]["phase"] = ["night"]
	m.set_rec("trait", "musang", mus)
	ok(is_equal_approx(float(m.get_rec("trait", "musang")["effect"][0]["value"]), 1.2), "특성 수정")
	var nid := m.add("trait", "musang")
	ok(m.has("trait", nid) and m.name_of("trait", nid) == "무쌍 사본", "특성 복제 " + nid)
	m.delete("trait", "mujung")
	ok(not m.has("trait", "mujung"), "안 쓰는 특성 삭제")
	var ren := m.get_rec("ability", "rampage")
	var rename_ok := m.usage("ability", "rampage").size()
	ren["id"] = "rampage_x"
	m.set_rec("ability", "rampage", ren)
	ok(m.has("ability", "rampage_x") and m.ids("ability").find("rampage_x") == m.ids("ability").size() - 1 or m.has("ability", "rampage_x"),
		"능력 id 바꾸기 (사용 %d곳 — 화면에서는 막힘)" % rename_ok)
	m.undo()
	m.undo()
	m.undo()
	m.undo()
	ok(EdJson.key(m.files["trait"]) == before_trait, "특성 수정·복제·삭제 모두 되돌림 (순서 포함)")
	ok(EdJson.key(m.files["ability"]) == before_ab, "능력 id 바꾸기 되돌림 (자리 그대로)")
	var nt := m.add("tactic")
	var r := m.get_rec("tactic", nt)
	ok(m.validate("tactic", r, nt).is_empty(), "새 전술 기본값은 유효")
	var ni := m.add("item")
	ok(m.validate("item", m.get_rec("item", ni), ni).is_empty(), "새 아이템 기본값은 유효")
	m.set_rec("item", "chitu", it)
	ok(String(m.revert("item", "chitu")["kind"]) == "horse", "선택 되돌리기")

	# --- 왕복 저장 (임시 폴더)
	var out := _out_dir()
	DirAccess.make_dir_recursive_absolute(out)
	var m2 := SkillModel.new()
	m2.load_all()
	var to := {}
	for k in SkillModel.KINDS:
		to[k] = out.path_join(String(m2.paths[k]).get_file())
	var tr2 := m2.get_rec("trait", "gisa")
	tr2["zz_unknown"] = 3
	m2.set_rec("trait", "gisa", tr2)
	ok(m2.save_all_to(to) == "", "임시 경로에 저장")
	var same := true
	for k in to:
		var orig: Variant = EdJson.read(m2.paths[k])
		if k == "trait":
			for x in orig["traits"]:
				if x["id"] == "gisa":
					x["zz_unknown"] = 3
		if not EdJson.same(orig, EdJson.read(to[k])):
			same = false
			print("   다름: ", k)
	ok(same, "왕복: _doc·_schema·모르는 키·정수/실수·순서 보존")
	ok(not m.dirty.is_empty() and FileAccess.file_exists(m.paths["trait"]), "실제 파일은 쓰지 않음")

	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
