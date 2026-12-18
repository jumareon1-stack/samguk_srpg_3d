extends SceneTree
## 1장부터 양군 AI 로 실제로 진행하며 녹화한다 (승패를 정해 두지 않는다. 지면 다시 도전한다).
## godot --path . --write-movie <파일.avi> --fixed-fps 30 --script tests/manual/play_video.gd -- --to=3 [--from=1 --speed=2]
## 녹화에서는 실제 시각이 아니라 프레임으로 시간을 잰다. 저장은 user://video_saves/.
const FPS := 30.0
var from := 1
var to := 3
var speed := 2.0
var C: Node
var last := {}                 # 부대 -> [자리, 병력]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		match kv[0]:
			"from": from = int(kv[1])
			"to": to = int(kv[1])
			"speed": speed = float(kv[1])
	OS.set_meta("tour", true)
	_run.call_deferred()


func wait(s: float) -> void:
	for i in int(s * FPS):
		await process_frame


func until(f: Callable, limit := 60.0) -> bool:
	for i in int(limit * FPS):
		if f.call():
			return true
		await process_frame
	print("TIMEOUT ", get_stack().slice(1, 3))
	return false


func scene_is(f: String) -> bool:
	return current_scene != null and current_scene.scene_file_path.ends_with(f) and current_scene.is_node_ready()


func button(text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and (b as Button).text.begins_with(text):
			return b
	return null


func mark(what: String) -> void:
	print("VIDEO %7.1f %s" % [Engine.get_process_frames() / FPS, what])


func _run() -> void:
	C = root.get_node("Campaign")
	C.SAVE_DIR = "user://video_saves/"
	change_scene_to_file("res://scenes/title.tscn")
	await until(func(): return scene_is("title.tscn"))
	await wait(4.0)
	C.start("liubei")
	for i in from - 1:
		C.apply_rewards(C.current())
		C.chapter += 1
	C.last_rewards.clear()
	C.set_meta("booted", true)
	InkWipe.go(self, "res://scenes/world.tscn", "유비전")
	await until(func(): return scene_is("world.tscn") and not InkWipe.busy)
	while C.chapter < to:
		await chapter()
	await story(6.0)                                 # 다음 장이 열리는 모습까지
	mark("끝")
	await wait(1.0)
	quit()


## 해설·대사·만화를 읽을 만큼 두고 넘긴다. 정비 화면이 열리면 끝.
func story(limit := 600.0) -> void:
	var t := 0.0
	while t < limit and not (scene_is("world.tscn") and is_instance_valid(current_scene._formation)):
		var w := current_scene
		var step := 0.2
		var view: Node = null
		for c in w.get_children():
			if c is ComicBookViewer or c is StoryScene:
				view = c
		if view is ComicBookViewer:
			step = 4.0
			await wait(step)
			if is_instance_valid(view) and not view._busy and not view._done:
				view._turn(1)
		elif view is StoryScene:
			step = 1.5 + view._text.text.length() * 0.06
			await wait(step)
			if is_instance_valid(view):
				view._next = true
		elif w._talk.visible and w._busy:
			step = 1.6 + w._talk_text.text.length() * 0.06
			await wait(step)
			w._advance = true
			await wait(0.1)
		elif w._caption.modulate.a > 0.95 and w._busy:
			step = 1.2 + w._caption.text.length() * 0.06
			await wait(step)
			w._advance = true
			await wait(0.6)
		elif w._busy and not StorySkip.active():     # 성장·전리품 알림
			step = 3.5
			await wait(step)
			if w._busy and not StorySkip.active():
				w._advance = true
			await wait(0.4)
		else:
			await wait(step)
		t += step


func chapter() -> void:
	var ch: int = C.chapter + 1
	mark("%d장 이야기" % ch)
	await story()
	mark("%d장 정비" % ch)
	var f = current_scene._formation
	await wait(2.5)
	for tab in ["equip", "skill"]:
		f.show_tab(tab)
		await wait(2.0)
	(f.find_child("Go", true, false) as Button).pressed.emit()
	var before := 0
	for attempt in 5:
		await until(func(): return scene_is("battle.tscn") and current_scene.get_instance_id() != before and current_scene._ui_layer != null)
		var b := current_scene
		before = b.get_instance_id()
		await until(func(): return not InkWipe.busy)
		mark("%d장 전투 %d번째" % [ch, attempt + 1])
		await wait(5.0)
		await until(func(): return b.state == b.State.PLAYER_SELECT)
		b._zoom = 12.0
		b._args["speed"] = str(speed)
		b.auto.run()
		last.clear()
		while b.state != b.State.GAME_OVER:
			for c in b.get_children():
				if c is ComicBookViewer:
					await comic(c)
			follow(b)
			await process_frame
		Engine.time_scale = 1.0
		await until(func(): return button("계속") != null or button("다시 도전") != null)
		var won := button("다시 도전") == null
		mark("%d장 %s (%d턴)" % [ch, "승리" if won else "패배", b.turn])
		await wait(6.0)
		button("계속" if won else "다시 도전").pressed.emit()
		await wait(0.5)
		if won:
			break
	await until(func(): return scene_is("world.tscn") and not InkWipe.busy)
	await until(func(): return C.chapter >= ch or current_scene._busy)
	while C.chapter < ch:
		await story(1.0)


## 전투 중 만화를 끝까지 넘긴다.
func comic(v: Node) -> void:
	var ts := Engine.time_scale
	Engine.time_scale = 1.0
	while is_instance_valid(v) and not v._done:
		await wait(4.0)
		if is_instance_valid(v) and not v._busy and not v._done:
			v._turn(1)
	await wait(0.6)
	Engine.time_scale = ts


## 움직이거나 맞은 부대를 부드럽게 따라간다.
func follow(b: Node) -> void:
	var who = null
	var most := 0.004
	for u in b.units:
		if not is_instance_valid(u):
			continue
		var was: Array = last.get(u.id, [u.position, u.hp])
		var d: float = was[0].distance_to(u.position) + (1.0 if was[1] > u.hp else 0.0)
		if d > most:
			most = d
			who = u
		last[u.id] = [u.position, u.hp]
	if who:
		b.set_meta("eye", who.position)
	if b.has_meta("eye"):
		var eye: Vector3 = b.get_meta("eye")
		b._pivot.position = b._pivot.position.lerp(Vector3(eye.x, b._pivot.position.y, eye.z), 0.07)
