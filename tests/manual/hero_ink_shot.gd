extends SceneTree
## 수동 확인(시험): 장수 수묵 재질 비교. 전투를 열고 장수 하나를 가까이 찍는다.
##   godot --path . --resolution 1600x900 --script tests/manual/hero_ink_shot.gd -- --map=hulao_liubei --unit=zhangfei --focus=16,27 --zoom=7 --out=<png> [--hero_style=ink]
var args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	OS.set_meta("tour", true)
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/battle.tscn")
	while not (current_scene and current_scene.is_node_ready()):
		await process_frame
	var b := current_scene
	while b.state != b.State.PLAYER_SELECT:
		await process_frame
	await create_timer(4.5, true, false, true).timeout     # 시작 제목이 걷히고 카메라가 군을 비춘 뒤
	for ov in b.find_children("*", "Control", true, false):     # 시작 제목 걷기 (눌러서 닫는 것과 같게)
		if ov.has_signal("gui_input") and ov.mouse_filter == Control.MOUSE_FILTER_STOP and ov.get_child_count() > 0 and ov.get_children().any(func(c): return c is Label and c.text == String(b.grid.map_name)):
			ov.queue_free()
	var u = b._unit_by_id(String(args.get("unit", "guanyu")))
	if u:
		b._pivot.position = u.global_position * Vector3(1, 0, 1)
	b._zoom = float(args.get("zoom", "8"))
	await create_timer(1.5, true, false, true).timeout
	if u:      # 카메라가 보는 땅 위 점을 장수에게 맞춘다 (회전축과 화면 가운데는 다르다)
		var mid: Vector2 = root.get_visible_rect().size * Vector2(0.5, 0.55)
		var o: Vector3 = b._cam.project_ray_origin(mid)
		var dir: Vector3 = b._cam.project_ray_normal(mid)
		var hit: Vector3 = o + dir * ((u.global_position.y - o.y) / dir.y)
		b._pivot.position += (u.global_position - hit) * Vector3(1, 0, 1)
	await create_timer(1.0, true, false, true).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(String(args.get("out", "user://hero_ink.png")))
	quit()


func get_viewport_cam() -> Variant:
	return root.get_camera_3d()
