extends SceneTree
## 행동 로그 (scripts/battle_log.gd): 탁현 맵 자동 전투 한 판을 --log 로 돌려 JSONL 을 확인한다 —
## 모든 줄이 JSON, 머리(header)·끝(end) 있음, seq 연속, 이동·공격·피해·차례·AI 계획이 남는다.
## 실행: godot --headless --path . --script tests/battle_log_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run()


func _run() -> void:
	var path := OS.get_user_data_dir().path_join("battle_log_test.jsonl")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var b: Node = load("res://scenes/battle.tscn").instantiate()
	b.map_path = "res://data/maps/zhuo_yt.json"
	b._args = {"autoplay": "1", "speed": "12", "seed": "3", "log": path, "wshot": OS.get_user_data_dir().path_join("blt.png")}
	root.add_child(b)
	var t0 := Time.get_ticks_msec()
	while b.state != 4 and Time.get_ticks_msec() - t0 < 400000:     # State.GAME_OVER
		await process_frame
	check(b.state == 4, "전투가 끝남 (턴 %d)" % int(b.turn))
	check(b.blog != null and b.blog.closed, "로그 닫힘: %s" % path)
	var f := FileAccess.open(path, FileAccess.READ)
	check(f != null, "로그 파일 있음")
	if f == null:
		_done()
		return
	var evs: Array = []
	var bad := 0
	while not f.eof_reached():
		var line := f.get_line()
		if line.strip_edges() == "":
			continue
		var o = JSON.parse_string(line)
		if o is Dictionary:
			evs.append(o)
		else:
			bad += 1
	check(bad == 0 and evs.size() > 20, "모든 줄이 JSON (%d줄, 잘못 %d)" % [evs.size(), bad])
	var kinds := {}
	var seq_ok := true
	for i in evs.size():
		var e: Dictionary = evs[i]
		kinds[e["ev"]] = int(kinds.get(e["ev"], 0)) + 1
		if int(e.get("seq", -1)) != i + 1 or not e.has("t") or not e.has("ph"):
			seq_ok = false
	print("    ", kinds)
	check(seq_ok, "모든 줄에 t·ph·seq (seq 1부터 연속)")
	check(String(evs[0]["ev"]) == "header" and String(evs[0]["map"]) == "zhuo_yt" and (evs[0]["units"] as Array).size() >= 8, "머리: 맵·부대")
	check(String(evs[-1]["ev"]) == "end" and String(evs[-1]["result"]) in ["win", "lose"], "끝: %s" % String(evs[-1].get("result", "")))
	for k in ["turn_start", "move", "attack", "hurt", "ai_plan"]:
		check(int(kinds.get(k, 0)) > 0, "%s %d개" % [k, int(kinds.get(k, 0))])
	var mv: Dictionary = evs.filter(func(e): return e["ev"] == "move")[0]
	check(mv["path"] is Array and not (mv["path"] as Array).is_empty() and mv["to"] == mv["path"][-1], "이동: 길·도착")
	var at: Dictionary = evs.filter(func(e): return e["ev"] == "attack")[0]
	check(at.has("dmg") and at.has("crit") and at.has("counter") and at.has("mult") and at.has("hp_after"), "공격: 피해·필살·반격·배율")
	var hurt_sum := 0
	for e in evs:
		if e["ev"] == "hurt" and String(e.get("kind", "")) == "attack":
			hurt_sum += 1
	check(hurt_sum > 0, "피해에 출처(kind=attack, by)")
	var e_end: Dictionary = evs[-1]
	check(e_end.has("score") and e_end["score"].has("recs"), "끝에 전투 점수")
	var alive_p := int(e_end["alive"]["player"])
	check(alive_p == (e_end["units"] as Array).filter(func(u): return u["side"] == "player" and int(u["hp"]) > 0).size(), "생존 수 일치")
	_done()


func _done() -> void:
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
