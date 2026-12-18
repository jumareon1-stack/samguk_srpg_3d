extends SceneTree
## 수동 확인: 웹툰 뷰어를 띄워 몇 초 뒤 화면을 저장한다.  godot --path . --script tests/manual/webtoon_shot.gd -- --out=<png> [--wait=3]
func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	await process_frame
	var host := Node.new()
	root.add_child(host)
	WebtoonViewer.play(host, "res://assets/story/hulao_duel", "shot_test")
	await create_timer(float(args.get("wait", "3"))).timeout
	await process_frame
	root.get_texture().get_image().save_png(String(args.get("out", "user://webtoon.png")))
	quit()
