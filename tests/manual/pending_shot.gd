extends SceneTree
## 수동 확인: 만화가 없는 장의 "준비중" 표기. -- --campaign=liubei --chapter=5 --out=<폴더>
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	change_scene_to_file("res://scenes/world.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 25000:
		await process_frame
		if current_scene and current_scene.get_children().any(func(c): return c is StoryScene):
			break
	await create_timer(2.5).timeout
	root.get_texture().get_image().save_png(out.path_join("pending_card.png"))
	current_scene.skip_story()
	while not is_instance_valid(current_scene._formation) and Time.get_ticks_msec() - t0 < 50000:
		await process_frame
	current_scene._formation.visible = false
	await create_timer(0.3).timeout
	root.get_texture().get_image().save_png(out.path_join("pending_title.png"))
	for i in 13:
		root.get_node("Campaign").chapter = i
		print(i + 1, " ready=", root.get_node("Campaign").story_ready())
	quit()
