extends SceneTree
## 수동 확인: 삽화 나레이션 화면.  godot --path . --script tests/manual/scene_shot.gd -- --out=<png> [--img=res://…] [--lines_from=res://…/narration.json]
func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	await process_frame
	var host := Node.new()
	root.add_child(host)
	var lines: Array = ["술잔에 김이 채 가시기 전에, 관문이 열렸다.", "붉은 토끼말을 탄 장수가 나섰다."]
	if args.has("lines_from"):
		var lj: Variant = JSON.parse_string(FileAccess.get_file_as_string(String(args["lines_from"])))
		if lj is Array and not (lj as Array).is_empty():
			lines = lj
	StoryScene.play(host, String(args.get("img", "res://assets/story/hulao_duel/page_01.png")), lines, true)
	await create_timer(2.5).timeout
	await process_frame
	root.get_texture().get_image().save_png(String(args.get("out", "user://scene.png")))
	quit()
