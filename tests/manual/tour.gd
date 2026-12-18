extends SceneTree
## 정주행: 타이틀 → 장 이야기 → 정비 → 전투(몇 동작) → 승리 → 결산·보상 → … → 엔딩까지 진행하며 화면을 찍는다.
## 저장은 user://tour_saves/ (진짜 저장은 건드리지 않는다).
## godot --path . --resolution 1600x900 --script tests/manual/tour.gd -- --out=<폴더> [--from=1 --to=13 --full=1,5]
##   full 장은 이야기 단계·전투 조작까지 자세히, 나머지는 정비·전투 첫 화면·결과만.
var out := "user://"
var from := 1
var to := 13
var full: Array = [1]
var each := 2                                 # full 장에서 종류마다 찍을 장면 수
var C: Node
var n := 0
var rec: AudioEffectRecord = null

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		match kv[0]:
			"out": out = kv[1]
			"from": from = int(kv[1])
			"to": to = int(kv[1])
			"each": each = int(kv[1])
			"full": full = Array(kv[1].split(",")).map(func(x): return int(x))
	OS.set_meta("tour", true)
	_run.call_deferred()

func shot(nm: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	n += 1
	root.get_texture().get_image().save_jpg(out.path_join("%03d_%s.jpg" % [n, nm]), 0.85)
	print("SHOT %03d %s" % [n, nm])

func wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout

func until(f: Callable, limit := 25.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		if f.call():
			return true
		await process_frame
	print("TIMEOUT waiting ", get_stack().slice(1, 3))
	return false

func click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.push_input(m)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = p
		e.global_position = p
		root.push_input(e)
		await process_frame

func hover(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.push_input(m)
	await process_frame

func scene_is(f: String) -> bool:
	return current_scene != null and current_scene.scene_file_path.ends_with(f) and current_scene.is_node_ready()

func find_button(text: String, at: Node = root) -> Button:
	for b in at.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and (b as Button).text.begins_with(text):
			return b
	return null

func press(text: String) -> bool:
	var b := find_button(text)
	if b == null:
		print("NO BUTTON ", text)
		return false
	await click(b.get_global_rect().get_center())
	return true

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if "--rec" in OS.get_cmdline_user_args():
		rec = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, rec)
		rec.set_recording_active(true)
	C = root.get_node("Campaign")
	C.SAVE_DIR = "user://tour_saves/"
	change_scene_to_file("res://scenes/title.tscn")
	await until(func(): return scene_is("title.tscn"))
	await wait(2.5)
	await shot("title")
	C.start("liubei")
	C.last_growth.clear()
	C.last_rewards.clear()
	for i in range(0, from - 1):                   # 앞 장의 보상만 받아 두고 시작
		C.apply_rewards(C.current())
		C.chapter += 1
	C.set_meta("booted", true)
	change_scene_to_file("res://scenes/world.tscn")
	await until(func(): return scene_is("world.tscn"))
	for ch in range(from, to + 1):
		await chapter(ch, ch in full)
	if to >= 13:
		await wait(6.0)
		await shot("ending")
		await wait(4.0)
		await shot("ending2")
	if rec:                                        # --rec: 게임이 낸 소리를 tour.wav 로
		rec.get_recording().save_to_wav(out.path_join("tour.wav"))
	print("HEARD ", JSON.stringify(Sfx.heard))
	print("TOUR DONE")
	quit()

func chapter(ch: int, detail: bool) -> void:
	var w := current_scene
	print("CHAPTER ", ch)
	if detail:
		var seen := {}
		var t0 := Time.get_ticks_msec()
		while not is_instance_valid(w._formation) and Time.get_ticks_msec() - t0 < 150000:
			var kind := ""
			if w.get_children().any(func(c): return c is ComicBookViewer): kind = "comic"
			elif w.get_children().any(func(c): return c is StoryScene): kind = "scene"
			elif w._talk.visible: kind = "talk"
			elif w._caption.modulate.a > 0.9: kind = "caption"
			elif w._year.modulate.a > 0.9: kind = "year"
			if kind != "" and int(seen.get(kind, 0)) < each:
				seen[kind] = int(seen.get(kind, 0)) + 1
				await wait(1.2 if kind != "year" else 0.1)
				await shot("ch%02d_%s" % [ch, kind])
			if kind == "comic":
				for c in w.get_children():
					if c is ComicBookViewer: c.skip()
			elif kind == "scene":
				for c in w.get_children():
					if c is StoryScene: c.skip()
				await wait(0.6)
			else:
				w._advance = true
			await wait(0.15)
	else:
		await until(func(): return w._busy or is_instance_valid(w._formation), 10.0)
		if ch >= 6 and not is_instance_valid(w._formation):
			await wait(2.2)
			await shot("ch%02d_story" % ch)
		w.skip_story()
	await until(func(): return is_instance_valid(w._formation), 40.0)
	await wait(0.7)
	await shot("ch%02d_prep" % ch)
	if detail:
		w._formation.show_tab("skill")
		await wait(0.2)
		await shot("ch%02d_prep_skill" % ch)
	(w._formation.find_child("Go", true, false) as Button).pressed.emit()
	await until(func(): return scene_is("battle.tscn") and current_scene._ui_layer != null, 60.0)
	var b := current_scene
	await until(func(): return not InkWipe.busy, 20.0)
	await wait(0.8)
	await shot("ch%02d_battle_enter" % ch)
	await wait(3.2)
	await until(func(): return b.state == b.State.PLAYER_SELECT, 20.0)
	await shot("ch%02d_battle" % ch)
	if detail:
		await fight(b, ch)
	if detail:
		b.card.show(b.units.filter(func(u): return u.side == "enemy" and u.hp > 0 and u.general)[0])
		await wait(0.3)
		await shot("ch%02d_card" % ch)
		b.card.show(null)
		b.hud.open_menu()
		await wait(0.3)
		await shot("ch%02d_menu" % ch)
		GameMenu.current.close()
		await wait(0.2)
		b._game_over("패배 — 시험 삼아 졌다")
		await wait(1.8)
		await shot("ch%02d_defeat" % ch)
		await press("다시 도전")
		await wait(0.3)
		await until(func(): return scene_is("battle.tscn") and not InkWipe.busy, 60.0)
		b = current_scene
		await wait(1.0)
		await shot("ch%02d_retry" % ch)
	b._game_over("승리! 시험 정주행", true)
	await wait(1.6)
	await shot("ch%02d_victory" % ch)
	if ch >= 13 or true:
		for k in 6:                                  # 결과 화면에 누를 것이 생기면 누른다
			var go := find_button("계속")
			if go:
				await click(go.get_global_rect().get_center())
				break
			await wait(0.5)
	await until(func(): return scene_is("world.tscn"), 40.0)
	w = current_scene
	await until(func(): return not InkWipe.busy, 20.0)
	await wait(1.4)
	await shot("ch%02d_growth" % ch)
	w._advance = true
	await wait(1.5)
	if detail:
		await shot("ch%02d_win_story" % ch)
	w.skip_story()
	await until(func(): return C.chapter >= ch, 40.0)
	await wait(1.0)
	await shot("ch%02d_reward" % ch)
	w._advance = true
	await wait(0.6)

func fight(b: Node, ch: int) -> void:
	var me = null
	for u in b.units:
		if u.side == "player" and u.hp > 0 and (me == null or (u.general and not me.general)):
			me = u
	b._select(me)
	await wait(0.5)
	await shot("ch%02d_select" % ch)
	var foe = null
	for u in b.units:
		if u.side == "enemy" and u.hp > 0 and (foe == null or BattleGrid.manhattan(u.cell, me.cell) < BattleGrid.manhattan(foe.cell, me.cell)):
			foe = u
	for d in BattleGrid.DIRS:                       # 적 곁에 붙여 공격 예측·타격을 본다
		var c: Vector2i = foe.cell + d
		if b.grid.passable(c) and b._unit_at(c) == null:
			b._cancel()
			me.cell = c
			me.position = b.grid.world_pos(c)
			break
	await wait(0.4)
	b._select(me)
	await wait(0.4)
	await hover(b._cam.unproject_position(foe.position))
	await wait(0.6)
	await shot("ch%02d_forecast" % ch)
	b._do_attack(me, foe, true)
	await wait(0.62)
	await shot("ch%02d_strike" % ch)
	await until(func(): return b.state == b.State.PLAYER_SELECT, 10.0)
	b._end_player_turn()
	await wait(0.5)
	await shot("ch%02d_enemy_turn" % ch)
	Engine.time_scale = 6.0
	await until(func(): return b._phase_player and b.state in [b.State.PLAYER_SELECT, b.State.GAME_OVER], 60.0)
	Engine.time_scale = 1.0
	await wait(0.4)
	await shot("ch%02d_turn2" % ch)
