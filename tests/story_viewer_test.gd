extends SceneTree
## 스토리 뷰어·도트 화풍 공용 도구 검사.
##   godot --headless --path . --script tests/story_viewer_test.gd

func _check(fails: int, ok: bool, label: String) -> int:
	print(("OK   " if ok else "FAIL ") + label)
	return fails + (0 if ok else 1)


func _init() -> void:
	var fails := 0

	# 1. StoryStyle.has_pages & list_pages (텍스처 로드 없이 폴더 탐색)
	var ch01 := StoryStyle.list_pages("res://assets/story/liubei/ch01_intro", true)
	fails = _check(fails, StoryStyle.has_pages("res://assets/story/liubei/ch01_intro"), "ch01_intro has_pages")
	fails = _check(fails, String(ch01["dir"]).ends_with("/book") and (ch01["names"] as Array).size() == 10, "ch01_intro book 10쪽 (%s)" % str(ch01))
	fails = _check(fails, not bool(ch01["has_cover"]) and not bool(ch01["has_end"]), "ch01_intro 표지·끝장 없음")

	var hulao_book := StoryStyle.list_pages("res://assets/story/hulao_duel", true)
	fails = _check(fails, String(hulao_book["dir"]).ends_with("/book") and (hulao_book["names"] as Array).size() == 8 and bool(hulao_book["has_cover"]) and bool(hulao_book["has_end"]), "hulao_duel prefer_book (cover+8+end)")

	var hulao_scroll := StoryStyle.list_pages("res://assets/story/hulao_duel", false)
	fails = _check(fails, String(hulao_scroll["dir"]) == "res://assets/story/hulao_duel" and (hulao_scroll["names"] as Array).size() == 6, "hulao_duel prefer_scroll (root 6쪽)")

	fails = _check(fails, StoryStyle.has_pages("res://assets/story/huaxiong_duel"), "huaxiong_duel has_pages")
	fails = _check(fails, not StoryStyle.has_pages("res://assets/story/does_not_exist"), "없는 폴더 has_pages == false")
	fails = _check(fails, ComicBookViewer.exists("res://assets/story/liubei/ch01_intro"), "ComicBookViewer.exists ch01_intro")
	fails = _check(fails, not ComicBookViewer.exists("res://assets/story/does_not_exist"), "ComicBookViewer.exists 없는 폴더")

	# 2. StoryStyle 셰이더 머티리얼 및 3단계 모드 순환 (기본: 원본)
	var mat := StoryStyle.make_material(true, 0.0)
	fails = _check(fails, mat != null and mat.shader != null, "story_pixel.gdshader 로드")
	fails = _check(fails, StoryStyle.mode == StoryStyle.Mode.ORIGINAL and is_equal_approx(float(mat.get_shader_parameter("enabled")), 0.0), "기본 화풍 모드: 원본")
	var m1 := StoryStyle.cycle_mode()
	StoryStyle.sync_material(mat, true)
	fails = _check(fails, m1 == StoryStyle.Mode.HD_DOT and is_equal_approx(StoryStyle.dot_px_for_mode(), 2.0) and is_equal_approx(float(mat.get_shader_parameter("enabled")), 1.0) and is_equal_approx(float(mat.get_shader_parameter("dot_px")), 2.0), "순환 1: 선명 도트 (2px)")
	var m2 := StoryStyle.cycle_mode()
	StoryStyle.sync_material(mat, true)
	fails = _check(fails, m2 == StoryStyle.Mode.CLASSIC_DOT and is_equal_approx(StoryStyle.dot_px_for_mode(), 3.0) and is_equal_approx(float(mat.get_shader_parameter("enabled")), 1.0) and is_equal_approx(float(mat.get_shader_parameter("dot_px")), 3.0), "순환 2: 클래식 도트 (3px)")
	var m3 := StoryStyle.cycle_mode()
	StoryStyle.sync_material(mat, true)
	fails = _check(fails, m3 == StoryStyle.Mode.ORIGINAL and is_equal_approx(float(mat.get_shader_parameter("enabled")), 0.0), "순환 3: 원본 복귀")
	StoryStyle.set_enabled(mat, false)
	fails = _check(fails, is_equal_approx(float(mat.get_shader_parameter("enabled")), 0.0), "set_enabled(false) 반영")
	fails = _check(fails, StoryStyle.is_text_only_page("end.png") and not StoryStyle.is_text_only_page("page_01.png"), "is_text_only_page 판별")

	# 3. ComicBookViewer._load 전체/부분 로드
	var cb := ComicBookViewer.new()
	var ok_full := cb._load("res://assets/story/hulao_duel")
	fails = _check(fails, ok_full and cb._pages.size() == 10 and cb._page_names.size() == 10 and cb._has_cover and cb._spread_count() == 6,
		"ComicBookViewer hulao_duel 전체 (10장, 표지 포함, 6면)")
	var cover_spread := cb._spread_indices(0)
	fails = _check(fails, cover_spread[0] == -1 and cover_spread[1] == 0 and cb._page_name(0) == "cover.png",
		"ComicBookViewer 표지 펼침 인덱스 [-1, 0]")
	var ok_slice := cb._load("res://assets/story/liubei/ch01_intro", [1, 8])
	fails = _check(fails, ok_slice and cb._pages.size() == 8 and not cb._has_cover and cb._spread_count() == 4,
		"ComicBookViewer ch01_intro [1, 8] (8장, 4면)")
	cb.free()

	# 4. WebtoonViewer._pages / _pages_slice (root 우선 + book/ 폴백 + 슬라이스)
	var wt_hulao := WebtoonViewer._pages("res://assets/story/hulao_duel")
	fails = _check(fails, wt_hulao.size() == 6, "WebtoonViewer hulao_duel 6쪽 (%d)" % wt_hulao.size())
	var wt_ch01 := WebtoonViewer._pages("res://assets/story/liubei/ch01_intro")
	fails = _check(fails, wt_ch01.size() == 10, "WebtoonViewer ch01_intro book/ 폴백 10쪽 (%d)" % wt_ch01.size())
	var wt_ch01_s := WebtoonViewer._pages_slice("res://assets/story/liubei/ch01_intro", [1, 4])
	fails = _check(fails, wt_ch01_s.size() == 4, "WebtoonViewer ch01_intro [1, 4] 슬라이스 4쪽 (%d)" % wt_ch01_s.size())

	print("fails=%d" % fails)
	quit()
