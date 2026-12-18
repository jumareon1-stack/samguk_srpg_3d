extends SceneTree
## 수동 확인: 이야기 건너뛰기 → 정비 화면. 실제 창으로 띄워 단추를 마우스로 누른다.
## godot --path . --script tests/manual/prep_shot.gd -- --campaign=liubei --chapter=3 --fakegrowth=3 --out=<폴더>
var out := "user://"

func _shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func _click(c: Control) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = c.get_global_rect().get_center()
		e.global_position = e.position
		root.push_input(e)
		await process_frame

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://scenes/world.tscn")
	var t0 := Time.get_ticks_msec()
	var w: Node = null
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		w = current_scene
		if w and w.get_children().any(func(c): return c is StoryScene):
			break
	await create_timer(1.5).timeout
	await _shot("1_scene")
	for c in w.get_children():                     # 삽화만 넘기고 만화에서 건너뛴다
		if c is StoryScene:
			c.skip()
	while not w.get_children().any(func(c): return c is ComicBookViewer) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	await create_timer(1.0).timeout
	await _shot("2_comic")
	var t1 := Time.get_ticks_msec()
	await _click(StorySkip.current.button)
	while not is_instance_valid(w._formation) and Time.get_ticks_msec() - t1 < 15000:
		await process_frame
	print("건너뛰기 → 정비 %d ms, 열림 %s" % [Time.get_ticks_msec() - t1, is_instance_valid(w._formation)])
	if is_instance_valid(w._formation):
		await create_timer(0.5).timeout
		for t in ["gen", "equip", "skill", "shop", "battle"]:
			await _click(w._formation._tab_btns[t])
			await _shot("3_" + t)
	quit()
