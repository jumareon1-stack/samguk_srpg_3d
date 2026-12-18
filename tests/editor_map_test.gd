extends SceneTree
## 전투 맵 편집기 모델 테스트: 모든 맵 읽기·검증·왕복 저장(임시 폴더)·편집·실행취소.
## 실행: godot --headless --path . --script tests/editor_map_test.gd

const TMP := "user://editor_map_test/"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)
	_all_maps()
	_edits()
	_validation()
	_new_map()
	_ai_model()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _all_maps() -> void:
	var names := MapModel.list_maps()
	check(names.size() >= 10, "맵 목록 %d개" % names.size())
	for n in names:
		var m := MapModel.new()
		var err := m.load_file(MapModel.map_path(n))
		check(err == "", "%s 읽기" % n)
		if err != "":
			continue
		var issues := m.validate()
		var errs := MapModel.error_count(issues)
		for it in issues:
			if it["err"]:
				print("     %s: %s %s" % [n, it["msg"], it["cell"]])
		check(errs == 0, "%s 검증 오류 0 (경고 %d)" % [n, issues.size() - errs])
		# 왕복: 모르는 키를 더해 임시 폴더에 저장 → 다시 읽어 같아야 한다
		m.data["_zz_unknown"] = {"keep": [1, 2.5, "x"]}
		if not m.units().is_empty():
			m.units()[0]["_zz_u"] = true
		if not m.structures().is_empty():
			m.structures()[0]["_zz_s"] = "s"
		var before: Dictionary = m.data.duplicate(true)
		var p := TMP + n + ".json"
		check(m.save_file(p) == "", "%s 임시 저장" % n)
		var m2 := MapModel.new()
		m2.load_file(p)
		check(_same(m2.data, before), "%s 왕복 동일" % n)
		check(m2.data.keys() == before.keys(), "%s 키 순서 유지" % n)
		check(m2.data.has("_zz_unknown") and (m2.units().is_empty() or m2.units()[0].has("_zz_u")) \
			and (m2.structures().is_empty() or m2.structures()[0].has("_zz_s")), "%s 모르는 키 보존" % n)
		# 저장한 json을 실제 전투 그리드 로더가 읽을 수 있어야 한다
		var g := BattleGrid.load_map(p)
		check(g != null and g.cols == m.cols() and g.units.size() == m.units().size(), "%s BattleGrid로 다시 읽힘" % n)
	# 원본 파일 텍스트가 바뀌지 않았는지 (테스트가 실제 데이터를 쓰지 않음)
	check(not FileAccess.file_exists(MapModel.map_path("_zz_test")), "실제 맵 폴더에 쓰지 않음")


func _edits() -> void:
	var m := MapModel.new()
	m.load_file(MapModel.map_path("hulao_pass"))
	var h := EdCommon.History.new()
	h.limit = 48
	var orig: Dictionary = m.data.duplicate(true)
	# 한 획 = 한 단계
	h.push(m.data)
	var c := Vector2i(12, 20)
	var a := m.paint(c, "forest", 0.0, 3)
	a = m.paint(c + Vector2i(1, 0), "forest", 0.0, 3) or a
	check(a and m.cell_terrain(c)[0] == "forest" and m.cell_terrain(c + Vector2i(-1, -1))[0] == "forest", "3칸 붓 칠")
	var undone: Variant = h.undo(m.data)
	m.data = undone
	check(m.data == orig, "획 실행취소 → 원본")
	var redone: Variant = h.redo(m.data)
	m.data = redone
	check(m.cell_terrain(c)[0] == "forest", "다시 실행")
	m.data = orig.duplicate(true)
	# 높이 올리기 → 새 범례 글자
	var lg_before := m.legend().size()
	check(m.raise(Vector2i(12, 18), 0.1), "높이 올리기")
	var t := m.cell_terrain(Vector2i(12, 18))
	check(is_equal_approx(float(t[1]), 0.1) and m.legend().size() == lg_before + 1, "높이 0.1 새 범례 (%s)" % [t])
	check(m.raise(Vector2i(12, 18), -0.1) and m.cell_char(Vector2i(12, 18)) == "g", "높이 내리기 → 원래 글자")
	check(m.unused_legend().size() == 1, "안 쓰는 범례 1개")
	# 사각 채우기
	check(m.fill_rect(Vector2i(10, 20), Vector2i(12, 22), "marsh", 0.0) and m.cell_terrain(Vector2i(11, 21))[0] == "marsh", "사각 채우기")
	# 구조물
	var n0 := m.structures().size()
	var si := m.add_structure("palace", Vector2i(10, 25))
	check(si == n0 and m.structure_at(Vector2i(12, 26)) == si, "궁전 3x2 배치·발자국")
	m.rotate_structure(si)
	check(m.footprint(m.structures()[si]) == Vector2i(2, 3) and int(m.structures()[si]["rot"]) == 90, "회전 90 → 2x3")
	for i in 3:
		m.rotate_structure(si)
	check(not m.structures()[si].has("rot"), "360 회전 → rot 키 없음")
	var fi := m.add_structure("fence", Vector2i(3, 3), 0, "N")
	m.rotate_structure(fi)
	check(String(m.structures()[fi]["edge"]) == "E", "가장자리 구조물 N→E")
	check(m.move_structure(si, Vector2i(11, 25)) and m.structure_at(Vector2i(13, 26)) == si, "구조물 옮기기")
	m.delete_structure(fi)
	m.delete_structure(si)
	check(m.structures().size() == n0, "구조물 지우기")
	# 유닛 + id 바꾸기 → 규칙 참조도 바뀜
	m.rules()["win"] = [{"type": "defeat", "ids": ["e17"]}]
	m.rules()["lose"] = [{"type": "dead", "ids": ["caocao"]}]
	var ui := m.unit_index("e17")
	check(m.rename_unit(ui, "huaxiong") == "" and m.rules()["win"][0]["ids"][0] == "huaxiong", "id 바꾸면 승리 조건도 바뀜")
	check(m.rename_unit(ui, "caocao") != "", "겹치는 id 거부")
	var free: Array[Vector2i] = []
	for y in range(20, 30):
		for x in range(10, 20):
			if m.passable(Vector2i(x, y)) and m.unit_at(Vector2i(x, y)) < 0:
				free.append(Vector2i(x, y))
	var ni := m.add_unit(free[0], "enemy", "bow")
	check(ni >= 0 and m.unit_at(free[0]) == ni and String(m.units()[ni]["id"]).begins_with("e"), "유닛 배치")
	check(m.move_unit(ni, free[1]) and m.unit_at(free[1]) == ni, "유닛 옮기기")
	check(MapModel.error_count(m.validate()) == 0, "편집 뒤 검증 통과")
	m.delete_unit(ni)
	check(m.unit_index(String(m.units()[-1]["id"])) == m.units().size() - 1, "유닛 지우기")
	# 조건 종류 바꾸기
	var cond := {"type": "defeat", "ids": ["huaxiong"]}
	m.set_condition_type(cond, "reach")
	check(cond.has("rect") and cond.has("ids"), "reach로 바꾸면 rect 생김")
	m.set_condition_type(cond, "survive")
	check(not cond.has("rect") and not cond.has("ids") and int(cond["turns"]) == 8, "survive로 바꾸면 turns만")
	# 저장 대상 이름 검사·생성기 찾기
	check(MapModel.check_file_name("my_map2") == "" and MapModel.check_file_name("My Map") != "" and MapModel.check_file_name("") != "", "파일 이름 검사")
	check(MapModel.generator_for("hulao_pass") == "tools/gen_hulao.py", "생성기 찾기 hulao_pass")
	check(MapModel.generator_for("yingchuan") == "", "생성기 없음 yingchuan")


func _validation() -> void:
	var m := MapModel.create(10, 8)
	m.add_unit(Vector2i(1, 1), "player")
	m.add_unit(Vector2i(8, 6), "enemy")
	check(MapModel.error_count(m.validate()) == 0, "새 맵 + 유닛 2 검증 통과")
	var u := m.add_unit(Vector2i(1, 1), "enemy")
	check(_has(m.validate(), "같은 칸"), "한 칸에 두 유닛 → 오류")
	m.move_unit(u, Vector2i(20, 1))
	check(_has(m.validate(), "맵 밖"), "맵 밖 유닛 → 오류")
	m.move_unit(u, Vector2i(5, 5))
	m.add_structure("house", Vector2i(5, 5))
	check(_has(m.validate(), "지나갈 수 없는"), "막는 구조물 위 유닛 → 오류")
	m.delete_structure(0)
	m.paint(Vector2i(5, 5), "river", -0.3)
	check(_has(m.validate(), "지나갈 수 없는"), "강 위 유닛 → 오류")
	m.add_structure("bridge", Vector2i(5, 5))
	check(not _has(m.validate(), "지나갈 수 없는"), "다리를 놓으면 통과")
	m.units()[u]["id"] = "p1"
	check(_has(m.validate(), "겹친다"), "id 중복 → 오류")
	m.units()[u]["id"] = "e9"
	m.rules()["win"] = [{"type": "defeat", "ids": ["nobody"]}]
	check(_has(m.validate(), "없는 유닛 id"), "규칙의 없는 id → 오류")
	m.rules()["win"] = [{"type": "reach", "rect": [0, 0, 30, 2], "ids": []}]
	check(_has(m.validate(), "영역이 맵 밖"), "맵 밖 영역 → 오류")
	m.rules()["win"] = [{"type": "reach", "rect": [0, 0, 3, 2], "ids": []}]
	m.add_structure("palace", Vector2i(8, 7))
	check(_has(m.validate(), "맵 밖으로 나간다"), "맵 밖 구조물 → 오류")
	m.structures().clear()
	m.paint(Vector2i(5, 5), "grass", 0.0)
	m.units()[0]["troop"] = "nope"
	check(_has(m.validate(), "없는 병종"), "없는 병종 → 오류")
	m.units()[0].erase("troop")
	m.units()[0]["level"] = 5
	check(_has(m.validate(), "level"), "level 1~3")
	m.units()[0].erase("level")
	check(MapModel.error_count(m.validate()) == 0, "되돌리면 통과")


func _new_map() -> void:
	var m := MapModel.create(12, 9, "snow")
	check(m.grid_rows().size() == 9 and String(m.grid_rows()[0]).length() == 12 and m.cell_terrain(Vector2i(3, 3))[0] == "snow", "새 맵 12x9 설원")
	var p := TMP + "new_map.json"
	check(m.save_file(p) == "", "새 맵 임시 저장")
	var g := BattleGrid.load_map(p)
	check(g != null and g.rows == 9, "새 맵 BattleGrid로 읽힘")


## 깊은 비교 (float는 저장 때 15자리로 잘리므로 근사)
## 적군 AI (rules.ai): 그룹 만들기·유닛 넣기·id 바꾸기·유닛 지우기·검증·영역 목록
func _ai_model() -> void:
	var m := MapModel.new()
	m.load_file(MapModel.map_path("hulao_liubei"))
	check(m.rules().get("ai") is Dictionary and m.ai_groups().size() >= 3, "호뢰관 삼영전: 저작된 AI 그룹 읽힘")
	check(MapModel.error_count(m.validate()) == 0, "저작된 AI 검증 통과")
	var gi := m.add_ai_group("guard")
	m.set_unit_group("e1", gi)
	check(m.group_of_unit("e1") == gi and not m.ai_groups()[0]["units"].has("e1"), "유닛을 다른 그룹으로 옮김")
	m.ai_groups()[gi]["target"] = "huaxiong"
	m.ai_groups()[gi]["trigger"] = {"player_in_rect": [3, 3, 6, 6]}
	m.rename_unit(m.unit_index("e1"), "e1x")
	m.rename_unit(m.unit_index("huaxiong"), "hx")
	check(m.group_of_unit("e1x") == gi and m.ai_groups()[gi]["target"] == "hx", "id 바꾸면 AI 그룹·표적도 바뀜")
	var keys := m.ai_rects().map(func(a): return "%d:%s" % [a["gi"], a["key"]])
	check(keys.has("%d:trigger" % gi), "AI 영역 목록에 발동 영역")
	m.delete_unit(m.unit_index("e1x"))
	check(m.group_of_unit("e1x") == -1 and not m.ai_groups()[gi]["units"].has("e1x"), "유닛 지우면 그룹에서도 빠짐")
	m.ai_groups()[gi]["units"].append("nobody")
	m.ai_groups()[gi]["order"] = "dance"
	var issues := m.validate()
	check(_has(issues, "없는 유닛 id 'nobody'") and _has(issues, "모르는 명령"), "AI 검증: 없는 유닛·모르는 명령")
	m.delete_ai_group(gi)
	check(MapModel.error_count(m.validate()) == 0, "그룹 지우면 다시 깨끗")
	var g2 := MapModel.new()
	g2.load_file(MapModel.map_path("field_samples"))
	var n := g2.add_ai_group()
	g2.delete_ai_group(n)
	check(not g2.rules().has("ai"), "빈 AI는 rules에서 지워짐")


func _same(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _same(a[k], b[k]):
				return false
		return true
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	return a == b


func _has(issues: Array, s: String) -> bool:
	for it in issues:
		if it["err"] and String(it["msg"]).contains(s):
			return true
	return false
