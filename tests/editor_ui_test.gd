extends SceneTree
## 유닛·스킬 에디터 화면을 띄워 실제 콜백으로 편집해 본다(저장은 하지 않는다):
## 잘못된 값 → 레코드 이동 막힘 "입력값을 확인하세요 · <필드>", 고치면 이동·커밋, 실행 취소, 삭제 확인에 사용처 표시.
## 실행: Godot --headless --path . --script tests/editor_ui_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("OK   " if cond else "FAIL ") + what)
	if not cond:
		fails += 1


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# ---------------- 유닛 에디터
	var ue: Node = (load("res://scenes/editor/unit_editor.tscn") as PackedScene).instantiate()
	root.add_child(ue)
	await _frames()
	ok(ue.cur_id == "caocao" and ue.list.item_count >= 1000, "유닛: 첫 장수 열림, 목록 %d" % ue.list.item_count)
	ue.search.text = "조운"
	ue._refresh_list()
	ok(ue._ids.has("zhaoyun"), "검색 '조운'")
	ue._on_item(ue._ids.find("zhaoyun"))
	ok(ue.cur_id == "zhaoyun" and ue.form.get_child_count() > 5, "조운 열림 (칸 %d)" % ue.field_labels.size())
	ue.set_path(["gen", "war"], 140)
	ok(not ue._leave() and "입력값을 확인하세요 · 무력" in ue.status.text, "무력 140 → 이동 막힘: " + ue.status.text)
	ue.search.text = ""
	ue._refresh_list()
	ue._on_item(0)
	ok(ue.cur_id == "zhaoyun", "막힌 동안 다른 장수로 못 감")
	ue._on_undo()
	ok(int(ue.rec["gen"]["war"]) == 94 and ue._leave(), "실행 취소 → 94, 이동 가능")
	ue.set_path(["gt", "traits"], ["musang", "nope"])
	ok(not ue._leave() and "특성" in ue.status.text, "없는 특성 → 막힘")
	ue.set_path(["gt", "traits"], ["musang", "dangi"], true)
	ue.set_path(["model"], {"foot": "hero_foot_spear", "mounted": "hero_horse_spear"}, true)
	ok(ue._leave() and ue.m.dirty.has("gtraits") and ue.m.dirty.has("hero") and ue.dirty_lbl.text != "", "고치면 커밋, 변경 표시")
	ue._on_item(1)
	ue._on_undo()
	ok(EdJson.same(ue.m.general("zhaoyun")["gt"]["traits"], ["dangi", "howi"]) and ue.cur_id == "zhaoyun", "모델 단위 실행 취소 → 조운 원래 특성, 조운으로 돌아감")
	ue.cat_opt.select(1)
	ue._on_cat(1)
	ok(ue.cat == "troop" and ue.cur_id == "_counter_matrix", "병종 분류 → 상성표")
	ue._on_item(ue._ids.find("tiger_cav"))
	ue.set_path(["stats", "move"], 40)
	ok(not ue._leave() and "이동" in ue.status.text, "병종 이동 40 → 막힘")
	ue.set_path(["stats", "move"], 7)
	ok(ue._leave() and int(ue.m.troops["tiger_cav"]["stats"]["move"]) == 7, "병종 커밋")
	var before_files := FileAccess.get_modified_time("res://data/troop_types.json")
	ue.queue_free()
	await _frames()
	ok(FileAccess.get_modified_time("res://data/troop_types.json") == before_files, "저장 안 함 → 파일 그대로")

	# ---------------- 스킬 에디터
	var se: Node = (load("res://scenes/editor/skill_editor.tscn") as PackedScene).instantiate()
	root.add_child(se)
	await _frames()
	ok(se.cat == "trait" and se.cur_id == "musang", "스킬: 특성 무쌍 열림")
	se.set_path(["effect", 0, "stat"], "nonsense", true)
	ok(not se._leave() and "효과 1" in se.status.text, "알 수 없는 stat → 막힘: " + se.status.text)
	se._on_undo()
	ok(se._leave(), "실행 취소 후 이동 가능")
	se._on_delete()
	ok(se._dialog.visible and "사용 중 4곳" in se._dialog.dialog_text, "삭제 확인에 사용처 표시")
	se._dialog.hide()
	for i in SkillModel.KINDS.size():
		se.cat_opt.select(i)
		se._on_cat(i)
		await _frames(1)
		ok(se.cat == SkillModel.KINDS[i] and se.cur_id != "" and se._errors().is_empty(), "%s 첫 레코드 오류 없음 (%s)" % [SkillModel.KIND_NAME[SkillModel.KINDS[i]], se.cur_id])
	se.cat_opt.select(SkillModel.KINDS.find("item"))
	se._on_cat(SkillModel.KINDS.find("item"))
	await _frames(1)
	se._on_add(false)
	ok(se.cur_id.begins_with("new_item") and se.m.has("item", se.cur_id), "아이템 추가")
	se.set_path(["owner"], "nobody")
	ok(not se._leave() and "주인" in se.status.text, "없는 주인 → 막힘")
	se.set_path(["owner"], "zhaoyun")
	se.set_path(["id"], "test_sword")
	ok(se._leave() and se.cur_id == "test_sword" and se.m.has("item", "test_sword"), "id 바꾸고 커밋")
	se.queue_free()
	await _frames()

	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
