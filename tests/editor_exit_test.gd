extends SceneTree
## 편집기 드나들기: 타이틀 → 편집기 모음 → 각 편집기 → 모음 → 타이틀. 돌아오면 창 닫기(X)가 다시 먹어야 한다.
## 실행: Godot --headless --path . --script tests/editor_exit_test.gd
var fails := 0


func ok(c: bool, what: String) -> void:
	print(("OK   " if c else "FAIL ") + what)
	if not c:
		fails += 1


func at(path: String) -> bool:
	for i in 300:
		await process_frame
		if current_scene and current_scene.scene_file_path == path and current_scene.is_node_ready():
			await process_frame
			return true
	return false


func press(text: String) -> bool:
	for b in current_scene.find_children("*", "Button", true, false):
		var t: String = (b as Button).text + "".join(b.find_children("*", "Label", true, false).map(func(l): return l.text))     # 카드 단추는 안에 제목이 있다
		if text in t and not (b as Button).disabled:
			(b as Button).pressed.emit()
			return true
	return false


func _initialize() -> void:
	var Hub = load("res://scripts/editor/editor_hub.gd")
	var hub := "res://scenes/editor/editor_hub.tscn"
	change_scene_to_file("res://scenes/title.tscn")
	ok(await at("res://scenes/title.tscn"), "타이틀")
	ok(press("편집기") and await at(hub), "타이틀 → 편집기 모음")
	for e in Hub.EDITORS:
		ok(press(e[0]) and await at(e[1]), "%s 열기" % e[0])
		ok(press("편집기 모음") and await at(hub), "%s → 편집기 모음" % e[0])
		ok(auto_accept_quit, "%s 뒤에 창 닫기가 먹는다" % e[0])
	ok(press("타이틀로") and await at("res://scenes/title.tscn"), "편집기 모음 → 타이틀")
	ok(auto_accept_quit, "타이틀에서 창 닫기가 먹는다")
	print("fails=%d" % fails)
	quit(fails)
