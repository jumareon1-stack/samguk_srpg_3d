extends SceneTree
## 코드가 부르는 소리·음악 파일이 모두 있는가. 헤드리스에서 불러도 조용히 지나가는가.
## 실행: Godot --headless --path . --script tests/sound_test.gd
var fails := 0


func ok(c: bool, what: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", what)


func _initialize() -> void:
	var D: String = Sfx.DIR
	var re := RegEx.create_from_string("Sfx\\.(play|music|sting|ambience)\\(([^\\n]*)")
	var word := RegEx.create_from_string("\"([a-z_]+)\"")
	var used := {}
	for f in DirAccess.get_files_at("res://scripts"):
		if not f.ends_with(".gd") or f == "sfx.gd":
			continue
		for m in re.search_all(FileAccess.get_file_as_string("res://scripts/" + f)):
			for w in word.search_all(m.get_string(2)):
				used[[m.get_string(1), w.get_string(1), f]] = true
	var n := 0
	for k in used:
		var id: String = k[1]
		if id in ["power", "typhoon", "rain", "sandstorm", "snow", "music", "strategist", "cavalry"] and k[0] != "ambience":
			continue
		match k[0]:
			"play":
				ok(ResourceLoader.exists(D + "sfx/%s.wav" % id) or ResourceLoader.exists(D + "sfx/%s_1.wav" % id), "효과음 %s (%s)" % [id, k[2]])
			"music", "sting":
				ok(ResourceLoader.exists(D + "music/%s.wav" % id), "음악 %s (%s)" % [id, k[2]])
		n += 1
	for a in Sfx.AMB:
		ok(ResourceLoader.exists(D + "sfx/amb_%s.wav" % a), "계속 도는 소리 " + a)
	for id in Sfx.TRIM:
		ok(ResourceLoader.exists(D + "sfx/%s.wav" % id) or ResourceLoader.exists(D + "sfx/%s_1.wav" % id), "크기 표의 " + id)
	for f in DirAccess.get_files_at("res://data/maps"):
		if f.ends_with(".json"):
			ok(ResourceLoader.exists(D + "music/%s.wav" % Sfx.song_of(f.get_basename())), "맵 음악 " + f)
	ok(n > 40, "부르는 곳 %d" % n)
	Sfx.play("hit")
	Sfx.music("battle")
	Sfx.sting("victory")
	Sfx.ambience("rain", true)
	ok(Sfx.heard.is_empty(), "headless 는 조용하다")
	print("used=%d fails=%d" % [n, fails])
	quit(fails)
