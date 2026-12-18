extends SceneTree
## 모드: 받는 파일·거절하는 파일, 여러 모드 합치기, 묶음 만들기 (얹는 것은 빌드에서 tests/manual/mods_e2e.gd).
## 실행: Godot --headless --path . --script tests/mods_test.gd
var fails := 0


func ok(c: bool, what: String, more: Variant = "") -> void:
	print(("OK   " if c else "FAIL ") + what + ("" if c else "  " + str(more)))
	if not c:
		fails += 1


func _initialize() -> void:
	for p in ["data/maps/a.json", "assets/story/x/page_01.png", "assets/audio/music/a.ogg", "assets/structures/added/h.glb", "assets/story/x/narration.json"]:
		ok(ModStore.check_path(p) == "", "받는다: " + p)
	for p in ["scripts/title.gd", "assets/a.gd", "assets/a.tscn", "assets/a.tres", "assets/a.res", "assets/x.png.remap", "data/a.gd", "data/../scripts/a.json",
			"/data/a.json", "C:/data/a.json", "data\\a.json", "project.godot", ".godot/x.json", "data/./a.json"]:
		ok(ModStore.check_path(p) != "", "거절한다: " + p)
	for v in ["user://x.tres", "C:/x.png", "file:///x", "\\\\srv\\x", "res://../x", {"a": [{"b": "uid://abc"}]}, {"user://k": 1}]:
		ok(ModStore.outside_ref(v) != "", "게임 밖: " + str(v))
	ok(ModStore.outside_ref({"a": ["res://assets/x.png", "정사·연의 196~220", "http 아님", "턴: 3/5"]}) == "", "보통 글은 걸리지 않는다")
	for n in ["", " a", "a/b", "..", "a,b", "x.zip", "a:b"]:
		ok(ModStore.check_id(n) != "", "모드 이름 거절: '%s'" % n)
	ok(ModStore.check_id("내 유비전 2") == "", "모드 이름")
	ok(ModStore._zip_top(PackedStringArray(["내모드/", "내모드/mod.json", "내모드/data/a.json"])) == "내모드/", "폴더째 묶은 zip")
	ok(ModStore._zip_top(PackedStringArray(["mod.json", "data/a.json"])) == "", "바로 묶은 zip")
	ok(ModStore._zip_top(PackedStringArray(["data/a.json", "data/b.json"])) == "", "mod.json 없는 zip")

	var M := ModMerge
	var base := {"house": {"hp": 1, "name": "집"}, "tent": {"hp": 2}, "old": 1}
	var a := {"house": {"hp": 5, "name": "집"}, "tent": {"hp": 2}, "old": 1, "a_new": 1}
	var b := {"house": {"hp": 1, "name": "큰 집"}, "tent": {"hp": 2}, "b_new": 2}
	var m: Variant = M.merge(base, a, b)
	ok(m["house"]["hp"] == 5 and m["house"]["name"] == "큰 집", "사전: 서로 다른 값은 둘 다 남는다", m)
	ok(m.has("a_new") and m.has("b_new") and not m.has("old"), "더한 것은 둘 다, 지운 것은 지운다", m)
	ok(M.merge(base, b, a).get("old") == null, "앞 모드가 지운 것도 지운 채로")
	var lb := [{"id": "x", "v": 1}, {"id": "y", "v": 1}]
	var l: Variant = M.merge(lb, [{"id": "x", "v": 2}, {"id": "y", "v": 1}, {"id": "p"}], [{"id": "x", "v": 1}, {"id": "y", "v": 3}, {"id": "q"}])
	ok(l.map(func(e): return e["id"]) == ["x", "y", "p", "q"] and l[0]["v"] == 2 and l[1]["v"] == 3, "목록: id 마다", l)
	ok(M.merge(lb, [{"id": "x", "v": 9}, {"id": "y", "v": 1}], [{"id": "y", "v": 1}, {"id": "x", "v": 1}]).map(func(e): return e["id"]) == ["y", "x"], "순서를 바꾼 모드의 순서")
	ok(M.merge([1, 2], [1, 3], [4]) == [4], "그 밖의 목록은 뒤의 모드")
	ok(M.merge(null, {"a": 1}, {"b": 2}) == {"a": 1, "b": 2}, "둘 다 새로 더한 파일")
	var real: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/generals.json"))
	var g1: Array = real.duplicate(true)
	var g2: Array = real.duplicate(true)
	g1[0]["war"] = 1
	g2[1]["war"] = 2
	var t := Time.get_ticks_msec()
	var g: Variant = M.merge(real, g1, g2)
	ok(g.size() == real.size() and g[0]["war"] == 1 and g[1]["war"] == 2, "장수 1000명: 두 모드가 다른 장수를 고침 (%d ms)" % (Time.get_ticks_msec() - t))

	# 묶음 만들기: 나쁜 파일은 빼고 나머지는 넣는다
	DirAccess.make_dir_recursive_absolute(ModStore.CACHE + "res")
	ModStore.problems.clear()
	var png := Image.create(4, 4, false, Image.FORMAT_RGBA8).save_png_to_buffer()
	var zip := ModStore.CACHE + "test.zip"
	var n := ModStore.build({"data/a.json": func(): return "{\"a\": 1}".to_utf8_buffer(), "data/bad.json": func(): return "{".to_utf8_buffer(),
		"assets/a.png": func(): return png, "assets/b.png": func(): return png, "assets/bad.png": func(): return "x".to_utf8_buffer()}, zip)
	var z := ZIPReader.new()
	z.open(zip)
	var fs := Array(z.get_files())
	z.close()
	ok(n == 3 and ModStore.problems.size() == 2, "좋은 것 3개, 걸러진 것 2개", [n, ModStore.problems])
	ok("assets/a.png.remap" in fs and "assets/a.png" in fs and fs.filter(func(x): return x.begins_with("mods_res/") and not x.ends_with("/")).size() == 1, "같은 그림은 한 번만 담는다", fs)
	DirAccess.remove_absolute(zip)
	print("fails=%d" % fails)
	quit(1 if fails else 0)
