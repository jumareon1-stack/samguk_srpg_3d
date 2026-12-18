extends SceneTree
## 호뢰관: half wall climbable from outside, breach passable, wall walk via inner stairs only, 2-tile gate.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/hulao_pass.json")
	var checks := []
	checks.append(["outer gate 2 cells shared", g.gates.has(Vector2i(14, 24)) and g.gates[Vector2i(14, 24)] == g.gates[Vector2i(15, 24)]])
	checks.append(["half wall climb from south", g.can_step(Vector2i(10, 25), Vector2i(10, 24))])
	checks.append(["half wall -> wall walk", g.can_step(Vector2i(10, 24), Vector2i(11, 24))])
	checks.append(["ground->wall blocked", not g.can_step(Vector2i(13, 25), Vector2i(13, 24))])
	checks.append(["inner stairs up", g.can_step(Vector2i(11, 23), Vector2i(11, 24))])
	checks.append(["breach passable", g.passable(Vector2i(19, 14))])
	checks.append(["ladder onto wall", g.can_step(Vector2i(16, 26), Vector2i(16, 25)) and g.can_step(Vector2i(16, 25), Vector2i(16, 24))])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
