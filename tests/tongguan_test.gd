extends SceneTree
## 동관 전투: the loess plateau stands over the bank and the gullies behind cliffs, so 서량 cavalry must come
## down the gullies (mouths 3 cells wide) or the western bank strip; the ford and the boat bridge link the
## banks; 마초 and every rider can reach 조조, so the 8-turn survival is under real pressure.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/tongguan.json")
	var checks := []
	var tiles := {}
	for u in g.units:
		tiles[String(u["id"])] = Vector2i(int(u["tile"][0]), int(u["tile"][1]))
	var cao: Vector2i = tiles["caocao"]
	# cliffs
	checks.append(["남쪽 골짜기 west wall blocked", not g.can_step(Vector2i(21, 18), Vector2i(20, 18))])
	checks.append(["남쪽 골짜기 east wall blocked", not g.can_step(Vector2i(23, 18), Vector2i(24, 18))])
	checks.append(["plateau front over 나루터 blocked", not g.can_step(Vector2i(27, 10), Vector2i(27, 11))])
	checks.append(["river is water", not g.passable(Vector2i(10, 7)) and not g.passable(Vector2i(22, 5))])
	# ramps
	checks.append(["나루터 ramp up to the east table", g.can_step(Vector2i(29, 10), Vector2i(29, 11)) and g.can_step(Vector2i(29, 11), Vector2i(29, 12))
		and g.can_step(Vector2i(29, 12), Vector2i(29, 13)) and g.can_step(Vector2i(29, 13), Vector2i(29, 14))])
	checks.append(["central table is a lookout", g.range_bonus(Vector2i(19, 14)) >= 1])
	# crossings
	var north := g.reachable(Vector2i(16, 3), 99)
	checks.append(["ford (여울) links the banks", north.has(Vector2i(16, 8))])
	var boats := g.reachable(tiles["caohong"], 99)
	checks.append(["boat bridge links the banks", boats.has(Vector2i(27, 4)) and boats.has(cao)])
	checks.append(["정비 stands on a boat", g.tile(tiles["dingfei"])["type"] == "river" and g.passable(tiles["dingfei"])])
	# chokepoints: row 13 crosses both gully mouths — only 3 + 3 walkable low cells between the cliffs
	var low := 0
	for c in range(8, 27):
		var p := Vector2i(c, 13)
		if g.passable(p) and g.height(p) < 1.0:
			low += 1
	checks.append(["gully mouths are chokepoints (row 13: %d low cells)" % low, low <= 6 and low >= 4])
	var strip := 0
	for r in range(8, 14):
		var p := Vector2i(5, r)
		if g.passable(p) and g.height(p) < 1.0:
			strip += 1
	checks.append(["west bank strip is narrow (%d)" % strip, strip <= 3 and strip >= 1])
	# pressure: 마초 and every enemy reach 조조 (ignoring units)
	var from_cao := g.reachable(cao, 999)
	checks.append(["마초 can reach 조조", from_cao.has(tiles["machao"])])
	var all_ok := true
	for u in g.units:
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if not from_cao.has(t):
			all_ok = false
			print("  unreachable: ", u["name"], " ", t)
	checks.append(["every unit can reach 조조", all_ok])
	var path_cost := int(g.reachable(tiles["machao"], 999)[cao]["cost"])
	checks.append(["마초 arrives within the 8 turns (cost %d)" % path_cost, path_cost <= 6 * 6])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
