extends SceneTree
## Headless: julu_fortress siege rules — closed gates, opening, one-way posterns, archer towers.

func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/julu_fortress.json")
	var checks := []
	var front := [Vector2i(19, 41), Vector2i(19, 38), Vector2i(19, 31), Vector2i(19, 27), Vector2i(19, 24)]
	var all_closed := true
	for c in front:
		all_closed = all_closed and g.gates.has(c) and not g.passable(c)
	checks.append(["5 front gates closed", all_closed])
	var uniq := {}
	for gc in g.gates: uniq[g.gates[gc]["index"]] = true
	checks.append(["gate count %d (cells %d)" % [uniq.size(), g.gates.size()], uniq.size() == 8 and g.gates.size() == 13])
	checks.append(["2-tile gate shares hp", g.gates[Vector2i(19, 41)] == g.gates[Vector2i(20, 41)]])
	# from the camp the city is sealed until the barbican gate breaks
	var r0 := g.reachable(Vector2i(19, 45), 99)
	checks.append(["sealed before breach", not r0.has(Vector2i(19, 39))])
	g.open_gate(Vector2i(19, 41))
	var r1 := g.reachable(Vector2i(19, 45), 99)
	checks.append(["barbican yard open after breach", r1.has(Vector2i(19, 39)) and not g.passable(Vector2i(19, 38))])
	# the half-collapsed outer wall (9,38) can be scrambled up from outside, onto the wall walk
	checks.append(["climb half wall", g.can_step(Vector2i(9, 39), Vector2i(9, 38)) and g.can_step(Vector2i(9, 38), Vector2i(10, 38))])
	checks.append(["ladder onto wall", g.can_step(Vector2i(12, 40), Vector2i(12, 39)) and g.can_step(Vector2i(12, 39), Vector2i(12, 38))])
	# postern (3,30) exits W: inside -> out ok, outside -> in never
	checks.append(["postern out ok", g.can_step(Vector2i(4, 30), Vector2i(3, 30)) and g.can_step(Vector2i(3, 30), Vector2i(2, 30))])
	checks.append(["postern in blocked", not g.can_step(Vector2i(2, 30), Vector2i(3, 30)) and not g.can_step(Vector2i(3, 30), Vector2i(4, 30))])
	# archer tower: reachable from the wall walk, not from the ground; +1 range
	checks.append(["tower from wall", g.can_step(Vector2i(16, 38), Vector2i(17, 38))])
	checks.append(["tower not from ground", not g.can_step(Vector2i(17, 37), Vector2i(17, 38))])
	checks.append(["tower range +1", g.range_bonus(Vector2i(17, 38)) == 1])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		fails += 0 if c[1] else 1
	print("fails=%d" % fails)
	quit(fails)
