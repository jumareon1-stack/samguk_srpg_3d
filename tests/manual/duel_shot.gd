extends SceneTree
## 수동 확인: 호뢰관에서 관우가 화웅을 치면 일기토 만화 → 화웅 전사 → 관문 열림 → 여포 등장까지 찍는다.
##   godot --path . --resolution 1600x900 --script tests/manual/duel_shot.gd -- --out=<폴더>
var out := "user://"
var n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_meta("tour", true)
	_run.call_deferred()


func wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	n += 1
	root.get_texture().get_image().save_jpg(out.path_join("%02d_%s.jpg" % [n, nm]), 0.85)


func _run() -> void:
	var C := root.get_node("Campaign")
	C.SAVE_DIR = "user://tour_saves/"
	C.start("liubei")
	C.apply_rewards(C.current())
	C.chapter = 1
	C.enter_battle("hulao_liubei")
	while not (current_scene and current_scene.scene_file_path.ends_with("battle.tscn") and current_scene.is_node_ready()):
		await process_frame
	var b := current_scene
	while b.state != b.State.PLAYER_SELECT:
		await process_frame
	await wait(2.0)
	await shot("start")
	var g = b._unit_by_id("guanyu")
	var h = b._unit_by_id("huaxiong")
	g.cell = h.cell + Vector2i(0, 1)
	g.position = b.grid.world_pos(g.cell)
	b._pivot.position = h.position * Vector3(1, 0, 1)
	b._do_attack(g, h, true)
	var t := 0.0
	while t < 60.0 and (b._unit_by_id("lvbu") == null or b.state == b.State.BUSY):
		var v: Node = null
		for c in b.get_children():
			if c is ComicBookViewer:
				v = c
		if v and not v._busy and not v._done:
			await wait(1.0)
			await shot("comic")
			v._turn(1)
		await wait(0.8)
		t += 0.8
		if v == null:
			await shot("battle")
	await wait(1.0)
	await shot("after")
	print("화웅 HP %d, 여포 %s, 관문 닫힘 %s, 목표 %s" % [h.hp, b._unit_by_id("lvbu"), b.grid.gates.has(Vector2i(14, 14)), b.grid.objective])
	quit()
