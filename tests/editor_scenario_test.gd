extends SceneTree
## 시나리오 에디터 모델(scripts/editor/scenario_model.gd) 검사: 실제 캠페인 검사 통과, 잘못된 참조 잡기,
## 단계 종류·기본값, 장·단계 편집, 길 BFS, 판도 누적, 임시 파일로 저장→다시 읽기 왕복.
## 실제 data/campaign 파일은 쓰지 않는다 (user://editor_test/campaign.json 에 저장).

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
	var m := ScenarioModel.new()
	check(m.load_refs() == "", "참조 데이터 불러오기 (지명 %d · 세력 %d · 전투맵 %d · 장수 %d)" % [m.places.size(), m.factions.size(), m.maps.size(), m.generals.size()])
	var camps := ScenarioModel.list_campaigns()
	check(camps.has("res://data/campaign/yeonui.json"), "캠페인 목록에 yeonui (%d개)" % camps.size())
	check(m.load_campaign("res://data/campaign/yeonui.json") == "", "yeonui 불러오기 (%d장)" % m.chapters().size())
	var errs := m.validate()
	check(errs.is_empty(), "실제 캠페인 검사 통과 (%s)" % (errs[0] if not errs.is_empty() else "오류 없음"))
	check(not m.is_dirty(), "불러온 직후엔 바뀐 것 없음")

	# step types / summaries
	var all_typed := true
	var all_summ := true
	for c in m.chapters():
		for part in ScenarioModel.PARTS:
			for st in c.get(part, []):
				if ScenarioModel.step_type(st) == "":
					all_typed = false
				if m.summary(st).begins_with("[?]"):
					all_summ = false
	check(all_typed and all_summ, "모든 단계의 종류·요약을 앎")
	check(ScenarioModel.step_type({"year": 196, "season": "autumn"}) == "year", "연표 단계 종류")
	check(ScenarioModel.step_type({"say": "x", "who": "조조"}) == "say", "대사 단계 종류")
	for t in ScenarioModel.STEP_TYPES:
		var st := m.default_step(t, 0)
		check(ScenarioModel.step_type(st) == t and m.validate_step(st).is_empty(), "기본 단계 '%s' 검사 통과" % ScenarioModel.STEP_NAMES[t])

	# bad references
	var bad := m.snapshot()
	m.chapters()[0]["battle"] = "no_such_map"
	m.chapters()[0]["intro"].append({"focus": "atlantis"})
	m.chapters()[0]["intro"].append({"march": {"faction": "martians", "path": ["luoyang", "ghost"]}})
	m.chapters()[0]["intro"].append({"control": {"luoyang": "nobody"}})
	m.chapters()[0]["intro"].append({"mark": {"place": "luoyang", "icon": "rocket"}})
	m.chapters()[0]["intro"].append({"say": "…", "who": ""})
	m.chapters()[1]["id"] = m.chapters()[0]["id"]
	var be := m.validate()
	check(has_err(be, "없는 전투맵"), "검사: 없는 전투맵")
	check(has_err(be, "없는 지명 atlantis"), "검사: 카메라가 없는 지명")
	check(has_err(be, "없는 세력 martians"), "검사: 행군 세력 없음")
	check(has_err(be, "없는 지명 ghost"), "검사: 행군 경로 지명 없음")
	check(has_err(be, "없는 세력 nobody"), "검사: 판도 세력 없음")
	check(has_err(be, "표식 모양"), "검사: 표식 모양")
	check(has_err(be, "말하는 이"), "검사: 말하는 이 비었음")
	check(has_err(be, "장 id 중복"), "검사: 장 id 중복")
	check(m.save("user://editor_test/never.json").begins_with("검사 오류") and not FileAccess.file_exists("user://editor_test/never.json"),
		"검사 오류가 있으면 저장 안 함")
	m.restore(bad)
	check(m.validate().is_empty() and not m.is_dirty(), "되돌리면 다시 깨끗함")

	# routes BFS / control replay
	var hop := m.path_ids("chenliu", "hulao")
	check(hop.size() >= 2 and hop[0] == "chenliu" and hop[hop.size() - 1] == "hulao", "길 BFS 진류→호뢰관: %s" % " → ".join(hop))
	check(m.path_ids("luoyang", "nowhere") == ["luoyang", "nowhere"], "길 없으면 곧은 선")
	var chain := m.march_chain(["ye", "baima", "guandu"])
	check(chain[0] == "ye" and chain[chain.size() - 1] == "guandu" and chain.has("baima"), "행군 전체 경로 %s" % " → ".join(chain))
	check(String(m.control_at(3, "intro", -1).get("luoyang", "")) == "han", "4장 시작 때 낙양 = 한")
	check(String(m.control_at(3, "intro", 2).get("luoyang", "")) == "dong", "4장 도입 3단계 뒤 낙양 = 동탁")
	check(String(m.control_at(3, "win", 2).get("luoyang", "")) == "han", "4장 승리 3단계 뒤 낙양 = 한")

	# chapter / step editing
	var n := m.chapters().size()
	var i := m.add_chapter(2)
	check(i == 2 and m.chapters().size() == n + 1 and m.validate().is_empty(), "장 추가 (id %s)" % m.chapters()[2]["id"])
	var j := m.duplicate_chapter(2)
	check(j == 3 and m.chapters()[3]["id"] != m.chapters()[2]["id"], "장 복제 (새 id)")
	check(m.move_chapter(3, -1) == 2 and m.move_chapter(0, -1) == 0, "장 순서 바꾸기")
	m.delete_chapter(3)
	m.delete_chapter(2)
	check(m.chapters().size() == n and not m.is_dirty(), "장 삭제 → 원래대로")
	var ns := m.steps(0, "lose").size()
	var k := m.add_step(0, "lose", 0, "march")
	check(k == 0 and m.steps(0, "lose").size() == ns + 1 and ScenarioModel.step_type(m.steps(0, "lose")[0]) == "march", "단계 추가")
	check(m.duplicate_step(0, "lose", 0) == 1 and m.move_step(0, "lose", 1, 1) == 2, "단계 복제·이동")
	m.delete_step(0, "lose", 2)
	m.delete_step(0, "lose", 0)
	check(m.steps(0, "lose").size() == ns and not m.is_dirty(), "단계 삭제 → 원래대로")

	# round trip
	m.chapters()[0]["title"] = "영천 전투 (시험)"
	m.chapters()[0]["battle_title"] = "영천 들판"
	m.chapters()[1]["intro"].insert(0, {"year": 184, "season": "summer"})
	check(m.is_dirty(), "고치면 바뀜 표시")
	DirAccess.make_dir_recursive_absolute("user://editor_test")
	var out := "user://editor_test/campaign.json"
	var se := m.save(out)
	check(se == "", "임시 파일에 저장 (%s)" % (se if se != "" else ProjectSettings.globalize_path(out)))
	var m2 := ScenarioModel.new()
	m2.load_refs()
	check(m2.load_campaign(out) == "", "저장한 파일 다시 읽기")
	check(JSON.stringify(WorldModel.normalize(m2.data)) == JSON.stringify(WorldModel.normalize(m.data)), "왕복 뒤 내용 같음")
	check(m2.chapters()[0]["battle_title"] == "영천 들판" and m2.validate().is_empty(), "고친 값 남음, 검사 통과")
	var txt := FileAccess.get_file_as_string(out)
	check(txt.contains("\"year\": 184,") and not txt.contains("\"year\": 184.0"), "연도는 정수로 저장")
	var orig := FileAccess.get_file_as_string("res://data/campaign/yeonui.json")
	check(not orig.contains("영천 전투 (시험)"), "실제 캠페인 파일은 그대로")

	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
