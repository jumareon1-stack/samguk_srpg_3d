extends SceneTree
## Headless: city wall walk on guangzong_castle — walls are walkable, reachable only by the stairs.

func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/guangzong_castle.json")
	var fails := 0
	var checks := [
		["wall walkable", g.passable(Vector2i(8, 13)) and is_equal_approx(g.height(Vector2i(8, 13)), 0.96)],
		["ground -> wall blocked", not g.can_step(Vector2i(8, 12), Vector2i(8, 13))],
		["stairs -> wall ok", g.can_step(Vector2i(10, 12), Vector2i(10, 13))],
		["ground -> stairs ok", g.can_step(Vector2i(9, 12), Vector2i(10, 12))],
		["corner blocked", not g.passable(Vector2i(6, 13))],
		["gate passable", g.passable(Vector2i(15, 13))],
	]
	# a unit inside next to the wall reaches the wall walk only through the stairs
	var reach := g.reachable(Vector2i(9, 12), 4)
	checks.append(["reach wall via stairs", reach.has(Vector2i(10, 13)) and reach[Vector2i(10, 13)]["prev"] == Vector2i(10, 12)])
	checks.append(["no direct climb", not reach.has(Vector2i(8, 13)) or reach[Vector2i(8, 13)]["prev"] != Vector2i(8, 12)])
	# from outside (south of the moat) the wall is unreachable without crossing the gate
	var out := g.reachable(Vector2i(10, 15), 3)
	checks.append(["outside cannot climb", not out.has(Vector2i(10, 13))])
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]:
			fails += 1
	print("fails=%d" % fails)
	quit(fails)
