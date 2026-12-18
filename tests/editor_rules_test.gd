extends SceneTree
## 규칙·AI 설정 에디터: 모델 읽기·검사·임시 폴더 왕복 저장, 화면에서 고치기·되돌리기. 실제 data/ 파일은 쓰지 않는다.
## 실행: Godot --headless --path . --script tests/editor_rules_test.gd

var fails := 0


func ok(c: bool, what: String) -> void:
	print(("OK   " if c else "FAIL ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	var dir := OS.get_user_data_dir().path_join("editor_rules_test")
	DirAccess.make_dir_recursive_absolute(dir)
	for f in RulesModel.FILES:
		var out := FileAccess.open(dir.path_join(String(f[2]).get_file()), FileAccess.WRITE)
		out.store_string(FileAccess.get_file_as_string(f[2]))
		out.close()
	var m := RulesModel.new()
	ok(m.load_all(dir), "일곱 파일 읽기 " + m.load_error)
	ok(not m.any_dirty(), "읽은 직후 변경 없음")
	ok(m.doc("difficulty", ["levels", "easy", "enemy_hp"]) != "", "<id> 설명 찾기")
	ok(m.set_text("morale", ["hurt", "big"], "-9") == "" and m.dirty("morale"), "수 고치기")
	ok(m.set_text("morale", ["hurt", "big"], "글") != "", "수 칸에 글은 거절")
	ok(m.set_text("personality", ["generals", "lvbu", "risk"], "3") != "", "위험 범위 검사")
	ok(m.set_text("personality", ["generals", "lvbu", "style"], "[\"nope\"]") != "", "없는 성향 거절")
	ok(m.set_text("personality", ["generals", "lvbu", "style"], "[\"raider\",\"reckless\"]") == "", "성향 목록 고치기")
	ok(m.add_entry("personality", ["generals"], "machao", {"machao": "마초"}) == "", "장수 추가")
	ok(m.add_entry("personality", ["generals"], "machao", {"machao": "마초"}) != "", "같은 장수는 거절")
	ok(m.save("personality") == "" and m.save("morale") == "" and not m.any_dirty(), "저장")
	var m2 := RulesModel.new()
	m2.load_all(dir)
	ok(m2.value("personality", ["generals", "machao", "risk"]) != null and int(m2.value("morale", ["hurt", "big"])) == -9, "다시 읽어도 그대로")
	ok(EdJson.same(m2.value("ai", ["_doc"]), EdJson.read("res://data/rules/ai.json")["_doc"]), "설명 보존")

	var ed: Node = (load("res://scenes/editor/rules_editor.tscn") as PackedScene).instantiate()
	root.add_child(ed)
	await process_frame
	for f in RulesModel.FILES:
		ed.show_file(f[0])
		ok(ed._form.get_child_count() > 4, "화면 %s: %d줄" % [f[1], ed._form.get_child_count()])
	ok(ed.names.size() > 100, "장수 이름 %d" % ed.names.size())
	ed.show_file("score")
	var k0: float = ed.model.value("score", ["kill"])
	ed.nudge(["kill"], 1)
	ok(float(ed.model.value("score", ["kill"])) > k0, "＋ 단추")
	ed.undo()
	ok(float(ed.model.value("score", ["kill"])) == k0 and not ed.model.any_dirty(), "되돌리기")
	ed.redo()
	ok(float(ed.model.value("score", ["kill"])) > k0, "다시")
	await process_frame
	await process_frame
	ed.queue_free()
	await process_frame
	print("fails=%d" % fails)
	quit(1 if fails else 0)
