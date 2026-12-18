extends SceneTree
## 수동 확인: 규칙·AI 설정 에디터 화면.  godot --path . --script tests/manual/rules_editor_shot.gd -- --out=<폴더>
func _init() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	await process_frame
	var ed: Node = (load("res://scenes/editor/rules_editor.tscn") as PackedScene).instantiate()
	root.add_child(ed)
	for id in ["ai", "personality", "morale", "growth"]:
		ed.show_file(id)
		if id == "morale":
			ed.nudge(["hurt", "big"], -1)
		for i in 12:
			await process_frame
		root.get_texture().get_image().save_png(out.path_join("rules_%s.png" % id))
	quit()
