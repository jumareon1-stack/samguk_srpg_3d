extends SceneTree
## 전투 맵 편집기 화면을 띄워 도구를 직접 불러 본다 (저장은 하지 않는다).
## 실행: godot --headless --path . --script tests/editor_map_ui_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	# 스크립트 오류로 멈추면 끝나지 않으므로 안전 시간 제한
	create_timer(60.0).timeout.connect(func():
		print("FAIL 시간 초과 (스크립트 오류?)")
		print("fails=%d" % (fails + 1))
		quit(1))
	_run()


func _run() -> void:
	var ed: Node = load("res://scenes/editor/map_editor.tscn").instantiate()
	root.add_child(ed)
	for i in 4:
		await process_frame
	var m: MapModel = ed.model
	check(m != null and ed.map_name == "hulao_pass", "기본 맵 hulao_pass 열림")
	check(not ed.is_dirty() and not ed.history.can_undo(), "처음엔 깨끗함")
	var orig: Dictionary = m.data.duplicate(true)
	# 지형 붓: 한 획(누르기·끌기·떼기) = 실행취소 한 단계
	ed.set_tool("paint")
	ed.paint_type = "marsh"
	ed.paint_h = 0.0
	ed.tool_press(Vector2i(10, 20), false, false)
	ed.tool_drag(Vector2i(11, 20))
	ed.tool_drag(Vector2i(14, 20))
	ed.tool_release(Vector2i(14, 20))
	check(m.cell_terrain(Vector2i(12, 20))[0] == "marsh" and m.cell_terrain(Vector2i(14, 20))[0] == "marsh", "붓 획이 빈틈없이 칠함")
	check(ed.is_dirty() and ed.history._past.size() == 1, "획 하나 = 단계 하나, 변경 표시")
	ed.undo()
	check(ed.model.data == orig and not ed.is_dirty(), "되돌리면 원본·깨끗함")
	ed.redo()
	check(ed.model.cell_terrain(Vector2i(12, 20))[0] == "marsh", "다시 하기")
	ed.undo()
	m = ed.model
	# 스포이트
	ed.tool_press(Vector2i(0, 0), true, false)
	ed.tool_release(Vector2i(0, 0))
	check(ed.paint_type == "mountain", "스포이트 = 산")
	# 사각 채우기
	ed.set_tool("rect")
	ed.paint_type = "sand"
	ed.tool_press(Vector2i(10, 26), false, false)
	ed.tool_drag(Vector2i(12, 28))
	ed.tool_release(Vector2i(12, 28))
	check(m.cell_terrain(Vector2i(11, 27))[0] == "sand" and m.cell_terrain(Vector2i(12, 28))[0] == "sand", "사각 채우기")
	# 높이: 같은 획에서 한 칸은 한 번만 오른다
	ed.set_tool("height")
	ed.tool_press(Vector2i(13, 25), false, false)
	ed.tool_drag(Vector2i(13, 25))
	ed.tool_release(Vector2i(13, 25))
	check(is_equal_approx(float(m.cell_terrain(Vector2i(13, 25))[1]), 0.1), "높이 +0.1")
	# 유닛 놓기 → 끌어 옮기기 → 지우기
	ed.set_tool("unit")
	ed.unit_side = "player"
	var n := m.units().size()
	ed.tool_press(Vector2i(12, 30), false, false)
	ed.tool_drag(Vector2i(12, 29))
	ed.tool_release(Vector2i(12, 29))
	check(m.units().size() == n + 1 and m.unit_at(Vector2i(12, 29)) == n and ed.sel.get("type") == "unit", "유닛 놓고 끌기 (한 단계)")
	var steps: int = ed.history._past.size()
	ed._unit_commit("hp", "222")
	check(int(m.units()[n]["hp"]) == 222 and ed.history._past.size() == steps + 1, "폼에서 hp 바꾸기")
	ed._unit_commit("id", "caocao")
	check(String(m.units()[n]["id"]) != "caocao", "겹치는 id 거부")
	ed._unit_commit("troop", "bow")
	ed._unit_commit("level", 2)
	check(m.units()[n]["troop"] == "bow" and int(m.units()[n]["level"]) == 2, "병종·등급")
	ed.delete_selected()
	check(m.units().size() == n, "선택 유닛 지우기")
	# 구조물: 놓기, 회전, 선택 도구로 옮기기
	ed.set_tool("struct")
	ed.struct_kind = "palace"
	var sn := m.structures().size()
	ed.tool_press(Vector2i(2, 2), false, false)     # 산 위라도 놓을 수는 있다
	ed.tool_release(Vector2i(2, 2))
	check(m.structures().size() == sn + 1, "궁전 놓기")
	ed.rotate_selected()
	check(int(m.structures()[sn]["rot"]) == 90, "회전")
	ed.set_tool("select")
	ed.tool_press(Vector2i(3, 3), false, false)
	ed.tool_drag(Vector2i(5, 4))
	ed.tool_release(Vector2i(5, 4))
	check(MapModel.cell_of(m.structures()[sn]["cell"]) == Vector2i(4, 3), "구조물 끌어 옮기기 (잡은 곳 유지)")
	ed.set_tool("struct")
	ed.tool_press(Vector2i(5, 4), true, false)
	ed.tool_release(Vector2i(5, 4))
	check(m.structures().size() == sn, "오른쪽 = 구조물 지우기")
	# 규칙: 조건 추가 → 영역 그리기 → 선택 도구로 끌어 옮기기
	ed.edit(func():
		var c := {}
		m.set_condition_type(c, "reach")
		m.conditions("win").append(c))
	var wi := m.conditions("win").size() - 1
	ed.start_area("win", wi)
	ed.tool_press(Vector2i(10, 30), false, false)
	ed.tool_drag(Vector2i(16, 33))
	ed.tool_release(Vector2i(16, 33))
	check(m.rules()["win"][wi]["rect"] == [10, 30, 16, 33] and ed.tool == "select", "영역 그리기")
	var grab := Vector2i(-1, -1)
	for y in range(30, 34):
		for x in range(10, 17):
			if grab.x < 0 and m.unit_at(Vector2i(x, y)) < 0 and m.structure_at(Vector2i(x, y)) < 0:
				grab = Vector2i(x, y)
	ed.tool_press(grab, false, false)
	ed.tool_drag(grab + Vector2i(1, 0))
	ed.tool_release(grab + Vector2i(1, 0))
	var r: Array = m.rules()["win"][wi]["rect"]
	check(ed.sel.get("type") == "rule" and r == [11, 30, 17, 33], "영역 끌어 옮기기 (%s)" % [r])
	# 모서리 끌기 (화면 좌표로 모서리를 잡는다)
	ed.canvas.size = Vector2(800, 600)
	ed.canvas.zoom = 20.0
	ed.canvas.offset = Vector2.ZERO
	ed.press_px = Vector2(18 * 20, 34 * 20) + Vector2(2, -1)      # 오른쪽 아래 모서리 (17,33)의 끝
	ed.tool_press(Vector2i(18, 33), false, false)
	ed.tool_drag(Vector2i(19, 35))
	ed.tool_release(Vector2i(19, 35))
	r = m.rules()["win"][wi]["rect"]
	check(r == [11, 30, 19, 35], "모서리 끌어 크기 바꾸기 (%s)" % [r])
	ed.delete_selected()
	check((m.rules().get("win", []) as Array).size() == wi, "선택한 조건 지우기")
	# 적군 AI 탭: 고른 적으로 그룹 만들기 → 표적 영역 그리기 → 유닛 칸에서 역할·그룹 바꾸기
	var ei := -1
	for j in m.units().size():
		if ei < 0 and m.units()[j].get("side") == "enemy":
			ei = j
	var eid := String(m.units()[ei]["id"])
	ed.select({"type": "unit", "index": ei})
	ed.ai_panel.add_group()
	await process_frame
	var agi := m.group_of_unit(eid)
	check(agi >= 0 and ed.ai_panel.get_child_count() > 3, "AI 탭: 고른 적으로 새 그룹 (%d)" % agi)
	ed.start_ai_area(agi, "target")
	ed.tool_press(Vector2i(4, 4), false, false)
	ed.tool_drag(Vector2i(7, 6))
	ed.tool_release(Vector2i(7, 6))
	check(m.ai_groups()[agi].get("target") == [4, 4, 7, 6] and ed.tool == "select", "AI 표적 영역 그리기")
	ed.start_ai_area(agi, "waypoint")
	ed.tool_press(Vector2i(9, 9), false, false)
	ed.tool_release(Vector2i(9, 9))
	check(m.ai_groups()[agi].get("waypoint") == [9, 9], "한 칸이면 경유지 칸")
	ed.select({"type": "unit", "index": ei})
	ed._unit_commit("ai_role", "bodyguard")
	ed._unit_commit("ai_retreat_hp", "0.3")
	check(m.units()[ei].get("ai", {}).get("role") == "bodyguard" and is_equal_approx(float(m.units()[ei]["ai"]["retreat_hp"]), 0.3), "유닛 칸: AI 역할·후퇴 HP")
	ed._unit_commit("ai_group", -1)
	check(m.group_of_unit(eid) == -1, "유닛 칸: 그룹에서 빼기")
	await process_frame
	# 되돌리기를 끝까지 하면 원본
	while ed.history.can_undo():
		ed.undo()
	check(ed.model.data == orig and not ed.is_dirty(), "끝까지 되돌리면 원본 (%d 단계 제한 %d)" % [ed.history._future.size(), ed.history.limit])
	for i in 2:
		await process_frame
	print("fails=%d" % fails)
	ed.queue_free()
	quit(1 if fails > 0 else 0)
