extends SceneTree
## Headless check of the 3-layer map data merge. Run:
## Godot_console --headless --path . --script res://tests/map_layers_test.gd
func _init():
	var g := BattleGrid.load_map("res://data/maps/yingchuan.json")
	var fails := 0
	var checks := [
		[Vector2i(7, 4), true, 1, 0.05, "bridge over river is walkable, stand on deck"],
		[Vector2i(7, 3), false, 0, -0.3, "river blocks"],
		[Vector2i(10, 1), false, 1, 0.0, "burning house blocks"],
		[Vector2i(2, 1), false, 1, 0.0, "tent blocks"],
		[Vector2i(8, 8), false, 1, 0.0, "rock cluster blocks"],
		[Vector2i(1, 1), true, 1, 0.0, "campfire does not block"],
		[Vector2i(12, 6), true, 3, 0.6, "high hill cost 3"],
	]
	for ck in checks:
		var t := g.tile(ck[0])
		var ok: bool = t["pass"] == ck[1] and (not ck[1] or int(t["cost"]) == ck[2]) and is_equal_approx(float(t["h"]), ck[3])
		print("OK  " if ok else "FAIL", " ", ck[4], " ", t)
		if not ok: fails += 1
	for u in g.units:
		var c := Vector2i(u["tile"][0], u["tile"][1])
		if not g.passable(c):
			print("FAIL unit on blocked tile ", u["id"]); fails += 1
	print("structures=", g.structures.size(), " backdrop=", g.backdrop, " fails=", fails)
	quit(fails)
