extends SceneTree
## 수동 확인: 만화책 뷰어를 띄우고 넘기며 화면을 저장한다.
##   godot --path . --script tests/manual/book_shot.gd -- --out=<prefix> [--folder=res://assets/story/hulao_duel]
func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)

func _shot(path: String) -> void:
	await process_frame
	root.get_texture().get_image().save_png(path)

func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	await process_frame
	var host := Node.new()
	root.add_child(host)
	var out := String(args.get("out", "user://book"))
	ComicBookViewer.play(host, String(args.get("folder", "res://assets/story/hulao_duel")), "shot")
	await create_timer(1.0).timeout
	await _shot(out + "_1.png")
	_key(KEY_RIGHT)
	await create_timer(0.2).timeout
	await _shot(out + "_flip.png")
	await create_timer(0.8).timeout
	await _shot(out + "_2.png")
	_key(KEY_RIGHT)
	await create_timer(1.0).timeout
	await _shot(out + "_3.png")
	quit()
