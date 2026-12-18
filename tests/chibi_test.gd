extends SceneTree
## 적벽: chained fleet walkable from the bank via lanes, fleet flammable, allied lanes not, fire ships present.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/chibi.json")
	var checks := []
	checks.append(["river impassable", not g.passable(Vector2i(2, 20))])
	checks.append(["flagship deck walkable", g.passable(Vector2i(24, 12)) and g.passable(Vector2i(25, 13))])
	checks.append(["plank walkable", g.passable(Vector2i(10, 10))])
	checks.append(["fleet flammable", g.tile(Vector2i(8, 10)).has("flammable") and g.tile(Vector2i(10, 11)).has("flammable")])
	checks.append(["allied lane not flammable", g.passable(Vector2i(26, 22)) and not g.tile(Vector2i(26, 22)).has("flammable")])
	# from the south bank to the flagship over the lanes and the chained fleet
	var start := Vector2i(26, 32)
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if g.in_bounds(n) and g.passable(n) and not seen.has(n) and g.can_step(c, n):
				seen[n] = true
				q.append(n)
	checks.append(["bank -> flagship", seen.has(Vector2i(24, 12))])
	checks.append(["bank -> 오림 camp", seen.has(Vector2i(24, 3))])
	var fs := 0
	for s in g.structures:
		if s["kind"] == "fire_ship": fs += 1
	checks.append(["fire ships %d" % fs, fs >= 6])
	checks.append(["wind turn", int(g.rules.get("wind_turn", 0)) == 4])
	# 수군은 물에서 배로 오르고 배에서 물로 내린다. 물에 못 들어가는 병과는 그대로다.
	var naval := func(c: Vector2i) -> int: return 2 if String(g.tile(c)["type"]) == "river" and (g.tile(c)["structures"] as Array).is_empty() else (g.cost(c) if g.passable(c) else -1)
	var water := Vector2i(8, 11)                       # 몽충(8,10) 바로 아래 물
	checks.append(["물 → 몽충", g.reachable(water, 1, {}, naval).has(Vector2i(8, 10))])
	checks.append(["몽충 → 물", g.reachable(Vector2i(8, 10), 2, {}, naval).has(water)])
	checks.append(["물 → 누선", g.can_step(Vector2i(24, 11), Vector2i(24, 12))])
	checks.append(["물 → 투함", g.can_step(Vector2i(11, 11), Vector2i(11, 10))])
	checks.append(["보병은 물에 못 들어간다", not g.reachable(Vector2i(8, 10), 9).has(water)])
	var on_ship := 0
	for u in g.units:
		if u["side"] == "enemy" and int(u["tile"][1]) in range(10, 17):
			on_ship += 1
			if not g.tile(Vector2i(int(u["tile"][0]), int(u["tile"][1]))).has("deck"):
				checks.append(["배 위에 있다: %s" % str(u["tile"]), false])
	checks.append(["연환선 위의 적 %d부대" % on_ship, on_ship >= 30])
	checks.append(["주유가 쓰러지면 패배", EnemyAI.infer_objective(g.rules)["kill"] == ["zhouyu"]])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
