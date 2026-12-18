extends SceneTree
## 숲길 기습: only the forest road is in play at first; the clearing trigger is reachable; each reveal
## opens the next stretch; thickets wall the road; ambushers start hidden.
func _flood(g: BattleGrid, start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if g.passable(n) and not seen.has(n) and g.can_step(c, n):
				seen[n] = true
				q.append(n)
	return seen


func _hits(seen: Dictionary, t: Array) -> bool:
	for c in seen:
		if c.x >= int(t[0]) and c.y >= int(t[1]) and c.x <= int(t[2]) and c.y <= int(t[3]):
			return true
	return false


func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/forest_ambush.json")
	var checks := []
	var start := Vector2i(int(g.units[0]["tile"][0]), int(g.units[0]["tile"][1]))
	var s0 := _flood(g, start)
	checks.append(["streaming on", int(g.streaming.get("chunk", 0)) == 16])
	checks.append(["corridor is narrow (%d cells)" % s0.size(), s0.size() < 160])
	checks.append(["clearing trigger reachable", _hits(s0, g.events[0]["trigger"])])
	checks.append(["steppe not reachable yet", not _hits(s0, g.events[1]["trigger"])])
	var r1: Array = g.events[0]["reveal"]
	g.active = Rect2i(int(r1[0]), int(r1[1]), int(r1[2]) - int(r1[0]) + 1, int(r1[3]) - int(r1[1]) + 1)
	var s1 := _flood(g, start)
	checks.append(["field widened (%d cells)" % s1.size(), s1.size() > s0.size() * 4])
	checks.append(["forest exit trigger reachable", _hits(s1, g.events[1]["trigger"])])
	g.active = Rect2i(0, 0, g.cols, g.rows)
	var s2 := _flood(g, start)
	checks.append(["steppe camp reachable", s2.has(Vector2i(64, 33)) or s2.has(Vector2i(64, 32))])
	var hidden := 0
	for u in g.units:
		if u.get("hidden", false): hidden += 1
	checks.append(["hidden troops %d" % hidden, hidden >= 20])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
