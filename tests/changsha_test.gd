extends SceneTree
## 장사 공략 (유비전 7장): 한현 in the 관아 is the win target; the city can be entered by breaking the 남문 / 동문
## or over the walls (east half-wall, west ladder → wall walk → inner stairs); 황충 holds the south-west tower.
const K = preload("res://tests/liubei_map_check.gd")


func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/changsha.json")
	var hx := K.cell_of(g, "hanxuan")
	var checks := K.basic(g, [hx])
	checks.append(["win = 한현 falls", g.rules["win"][0]["ids"] == ["hanxuan"]])
	checks.append(["lose = 관우 falls", g.rules["lose"][0]["ids"] == ["guanyu"]])
	checks.append(["남문 is a closed 2-cell gate", g.gates.has(Vector2i(16, 15)) and g.gates[Vector2i(16, 15)] == g.gates[Vector2i(17, 15)]])
	checks.append(["동문 closed", g.gates.has(Vector2i(26, 9))])
	var hz := K.cell_of(g, "huangzhong")
	checks.append(["황충 on an archer tower", g.range_bonus(hz) >= 1])
	# without breaking any gate, 한현 can still be reached over the walls
	var seen := {}
	var start := K.cell_of(g, "guanyu")
	seen[start] = true
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if not seen.has(n) and g.passable(n) and g.can_step(c, n):
				seen[n] = true
				q.append(n)
	var near := false
	for d in BattleGrid.DIRS:
		near = near or seen.has(hx + d)
	checks.append(["한현 reachable over the walls without breaking a gate", near])
	checks.append(["east half wall climbable from outside", g.can_step(Vector2i(27, 12), Vector2i(26, 12))])
	checks.append(["west ladder onto the wall", g.can_step(Vector2i(6, 11), Vector2i(7, 11)) and g.can_step(Vector2i(7, 11), Vector2i(8, 11))])
	K.report(checks)
	quit()
