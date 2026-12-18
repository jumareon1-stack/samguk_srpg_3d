extends SceneTree
## 전환을 실제 속도로 돌리며 화면을 찍고, 화면이 멈춘 가장 긴 시간을 잰다.
##   godot --path . --resolution 1600x900 --script tests/manual/flow_shot.gd -- --out=<폴더> [--maps=zhuo_yt,chibi]
var out := "user://"
var maps: Array = ["zhuo_yt", "chibi"]
var worst := 0


func _initialize() -> void:
	OS.set_meta("tour", true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--maps="): maps = Array(a.trim_prefix("--maps=").split(","))
	_run.call_deferred()


func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(n + ".jpg"), 0.9)


func go(scene: String, title: String, n: String) -> void:
	var t0 := Time.get_ticks_msec()
	InkWipe.go(self, scene, title)
	var last := t0
	var next := 0
	worst = 0
	while InkWipe.busy:
		await process_frame
		var now := Time.get_ticks_msec()
		worst = maxi(worst, now - last)
		last = now
		if next < 4 and now - t0 > [450, 1000, 2000, 3200][next]:
			next += 1
			await shot("%s_%d" % [n, next])
			last = Time.get_ticks_msec()
	print("FLOW %s total=%d ms longest_freeze=%d ms" % [n, Time.get_ticks_msec() - t0, worst])
	await create_timer(1.0).timeout
	await shot(n + "_after")


func _run() -> void:
	change_scene_to_file("res://scenes/title.tscn")
	await create_timer(2.5).timeout
	await shot("00_title")
	var C := root.get_node("Campaign")
	C.start("liubei")
	await go("res://scenes/world.tscn", "", "01_world")
	for m in maps:
		C.battle_map = m
		await go("res://scenes/battle.tscn", String(BattleGrid.load_map("res://data/maps/%s.json" % m).map_name), "02_" + m)
	await go("res://scenes/title.tscn", "", "03_title")
	quit()
