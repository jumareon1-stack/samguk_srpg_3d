extends SceneTree
## 월드 에디터 모델(scripts/editor/world_model.gd) 검사: 실제 데이터 검사 통과, 잘못된 입력 막기,
## 지명 삭제·id 변경 때 길 따라가기, 주 판정, 되돌리기, 임시 폴더로 저장→다시 읽기 왕복.
## 실제 data/world 파일은 쓰지 않는다 (user://editor_test/world 에 저장).

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func has_err(errs: Array, needle: String) -> bool:
	for e in errs:
		if String(e).contains(needle):
			return true
	return false


func _init() -> void:
	var m := WorldModel.new()
	check(m.load_all() == "", "data/world 불러오기")
	check(m.places.size() > 50 and m.routes.size() > 50, "지명 %d · 길 %d" % [m.places.size(), m.routes.size()])
	var errs := m.validate()
	check(errs.is_empty(), "실제 데이터 검사 통과 (%s)" % (errs[0] if not errs.is_empty() else "오류 없음"))
	check(not m.is_dirty(), "불러온 직후엔 바뀐 파일 없음")
	check(m.province_at(112.63, 34.72) == "sili", "낙양은 사례주 안")
	check(m.map_names.has("hulao_pass"), "전투맵 목록에 hulao_pass")

	# id rules
	check(WorldModel.valid_id("new_place_2") and not WorldModel.valid_id("New") and not WorldModel.valid_id("2a")
		and not WorldModel.valid_id("a-b") and not WorldModel.valid_id(""), "id 형식 (snake_case)")

	# routes
	check(m.add_route("luoyang", "luoyang") != "", "제자리 길 막음")
	check(m.add_route("luoyang", "hulao") != "", "중복 길 막음 (이미 있음)")
	check(m.add_route("hulao", "luoyang") != "", "중복 길 막음 (뒤집은 쌍)")
	check(m.add_route("luoyang", "nowhere") != "", "없는 지명 길 막음")
	check(m.add_route("luoyang", "hulao", "teleport") != "", "모르는 길 종류 막음")

	# undo snapshot
	var hist := EdCommon.History.new()
	hist.push(m.snapshot())
	var p := m.add_place(113.0, 34.0)
	check(m.place_index(String(p["id"])) >= 0 and String(p["province"]) != "", "지명 추가 (%s, 주 %s)" % [p["id"], p["province"]])
	check(m.dirty_files() == ["places"], "바뀐 파일 = places")
	check(m.add_route(String(p["id"]), "luoyang", "road") == "", "새 지명과 낙양 잇기")
	check(m.dirty_files() == ["places", "routes"], "바뀐 파일 = places, routes")
	m.restore(hist.undo(m.snapshot()))
	check(m.place_index(String(p["id"])) < 0 and not m.is_dirty(), "되돌리기로 원래대로")
	m.restore(hist.redo(m.snapshot()))
	check(m.place_index(String(p["id"])) >= 0, "다시 하기")
	m.restore(hist.undo(m.snapshot()))

	# rename / delete follow routes
	var n_routes := m.routes_of("hulao").size()
	check(m.rename_place("hulao", "Hulao") != "", "잘못된 id 로 변경 막음")
	check(m.rename_place("hulao", "luoyang") != "", "겹치는 id 로 변경 막음")
	check(m.rename_place("hulao", "hulao_gate") == "" and m.routes_of("hulao_gate").size() == n_routes and m.routes_of("hulao").is_empty(),
		"id 변경 때 길도 따라감 (%d개)" % n_routes)
	var dropped := m.delete_place("hulao_gate")
	check(dropped == n_routes and m.validate().is_empty(), "지명 삭제 때 길 %d개 함께 삭제, 검사 통과" % dropped)

	# validation catches bad data
	var bad := WorldModel.new()
	bad.load_all()
	bad.places.append((bad.places[0] as Dictionary).duplicate())
	bad.routes.append({"a": "luoyang", "b": "ghost", "kind": "road"})
	bad.routes.append((bad.routes[0] as Dictionary).duplicate())
	bad.places[1]["province"] = "atlantis"
	bad.places[2]["battle_maps"] = ["no_such_map"]
	bad.factions["Bad-Id"] = {"name": "x", "color": [300, 0, 0]}
	var be := bad.validate()
	check(has_err(be, "지명 id 중복"), "검사: 지명 id 중복")
	check(has_err(be, "없는 지명"), "검사: 길이 없는 지명을 가리킴")
	check(has_err(be, "길 중복"), "검사: 길 중복")
	check(has_err(be, "없는 주"), "검사: 없는 주")
	check(has_err(be, "없는 전투맵"), "검사: 없는 전투맵")
	check(has_err(be, "세력 id 형식"), "검사: 세력 id 형식")
	check(has_err(be, "세력 색 범위"), "검사: 세력 색 범위")
	check(bad.save("user://editor_test/never/").begins_with("검사 오류"), "검사 오류가 있으면 저장 안 함")
	check(not DirAccess.dir_exists_absolute("user://editor_test/never"), "  (파일도 안 생김)")

	# provinces
	var pi := 0
	var nv: int = (m.provinces()[pi]["pts"] as Array).size()
	m.insert_vertex(pi, 0, 120.0, 40.0)
	check((m.provinces()[pi]["pts"] as Array).size() == nv + 1, "주 꼭짓점 넣기")
	check(m.delete_vertex(pi, 1) == "" and (m.provinces()[pi]["pts"] as Array).size() == nv, "주 꼭짓점 지우기")
	m.set_label(pi, 117.123, 40.456)
	check(m.provinces()[pi]["label"] == [117.12, 40.46], "주 이름 위치 (소수 둘째 자리)")

	# factions
	var fid := m.add_faction()
	check(m.rename_faction(fid, "cao") != "", "세력 id 중복 막음")
	check(m.rename_faction(fid, "test_faction") == "" and m.factions.has("test_faction"), "세력 id 변경")
	m.factions["test_faction"]["color"] = [10.0, 20.0, 30.0]

	# round trip into a scratch folder
	m.move_place("luoyang", 112.6349, 34.7251)
	check(m.place("luoyang")["lon"] == 112.63 and m.place("luoyang")["lat"] == 34.73, "지명 이동은 소수 둘째 자리")
	var dir := "user://editor_test/world/"
	DirAccess.make_dir_recursive_absolute(dir)
	var se := m.save(dir)
	check(se == "", "임시 폴더에 저장 (%s)" % (se if se != "" else ProjectSettings.globalize_path(dir)))
	var m2 := WorldModel.new()
	check(m2.load_all(dir) == "", "저장한 파일 다시 읽기")
	var same := true
	for f in WorldModel.FILES:
		if JSON.stringify(WorldModel.normalize(m.data_of(f))) != JSON.stringify(WorldModel.normalize(m2.data_of(f))):
			same = false
			print("   다름: " + f)
	check(same, "왕복 뒤 내용 같음")
	var ftxt := FileAccess.get_file_as_string(dir + "factions.json")
	check(ftxt.contains("10,") and not ftxt.contains("10.0"), "세력 색은 정수로 저장")
	check(FileAccess.get_file_as_string(dir + "geo.json").contains("\"sx\": 40,"), "geo 투영 sx 정수 유지")
	check(m2.validate().is_empty() and m2.places.size() == m.places.size(), "다시 읽은 데이터 검사 통과")

	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
