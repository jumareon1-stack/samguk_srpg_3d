extends SceneTree
## 정군산: smooth slopes are walkable, the cliffs are not; the 잔도 links the summit to the valley,
## 대치 고지 is reached only by its north ramp, and every unit can walk to 하후연's camp.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/dingjun_mountain.json")
	var checks := []
	checks.append(["대치 고지 west cliff blocked", not g.can_step(Vector2i(8, 14), Vector2i(9, 14))])
	checks.append(["대치 고지 north ramp up", g.can_step(Vector2i(11, 9), Vector2i(11, 10)) and g.can_step(Vector2i(11, 10), Vector2i(11, 11)) and g.can_step(Vector2i(11, 11), Vector2i(11, 12))])
	checks.append(["정군산 west cliff blocked", not g.can_step(Vector2i(22, 12), Vector2i(23, 12))])
	checks.append(["대치 고지 table is a lookout", int(g.tile(Vector2i(11, 14)).get("range_bonus", g.terrain_types[g.tile(Vector2i(11, 14))["type"]].get("range_bonus", 0))) >= 1])
	var summit := g.reachable(Vector2i(25, 10), 99)
	checks.append(["잔도: summit -> valley", summit.has(Vector2i(20, 18))])
	var camp := g.reachable(Vector2i(9, 24), 99)
	var all_ok := true
	for u in g.units:
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if t != Vector2i(9, 24) and not camp.has(t):
			all_ok = false
			print("  unreachable: ", u["name"], " ", t)
	checks.append(["every unit can walk to 하후연", all_ok])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
