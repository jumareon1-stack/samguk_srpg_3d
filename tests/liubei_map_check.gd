extends RefCounted
## Shared sanity checks for the 유비전 maps (zhuo_yt, hulao_liubei, xiapi_defense, bowang_fire, changsha):
## every unit on a free passable cell, unique ids, win/lose rule ids exist, every unit linked by walking to
## the first player unit (closed gates count as breakable), and the objective cells reachable on foot.
## Usage from a test: var K = preload("res://tests/liubei_map_check.gd"); var checks := K.basic(g, [cells]).


static func cell_of(g: BattleGrid, id: String) -> Vector2i:
	for u in g.units:
		if String(u["id"]) == id:
			return Vector2i(int(u["tile"][0]), int(u["tile"][1]))
	return Vector2i(-1, -1)


## Walking distance from `start` (BFS over passable cells, height rule; closed gates count as open).
static func walk(g: BattleGrid, start: Vector2i) -> Dictionary:
	var dist := {start: 0}
	var q: Array[Vector2i] = [start]
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if dist.has(n) or not g.in_bounds(n):
				continue
			var ok := false
			if g.gates.has(n):
				ok = true
			elif g.passable(n):
				ok = g.gates.has(c) or g.can_step(c, n)
			if ok:
				dist[n] = int(dist[c]) + 1
				q.append(n)
	return dist


static func basic(g: BattleGrid, objective: Array) -> Array:
	var checks := []
	checks.append(["map loads", g != null and g.cols > 0])
	var ids := {}
	var cells := {}
	var dup := false
	var on_ground := true
	for u in g.units:
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if ids.has(String(u["id"])) or cells.has(t):
			dup = true
		ids[String(u["id"])] = true
		cells[t] = true
		if not g.passable(t):
			on_ground = false
			print("  blocked unit: ", u["name"], " ", t)
	checks.append(["unique ids and cells", not dup])
	checks.append(["every unit on a passable cell", on_ground])
	var rules_ok := true
	for c in g.rules.get("win", []) + g.rules.get("lose", []):
		for id in c.get("ids", []):
			if not ids.has(String(id)):
				rules_ok = false
				print("  rule id missing: ", id)
	checks.append(["win/lose ids exist", rules_ok])
	var p0 := Vector2i(int(g.units[0]["tile"][0]), int(g.units[0]["tile"][1]))
	var dist := walk(g, p0)
	var linked := true
	for u in g.units:
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if not dist.has(t):
			linked = false
			print("  unit cut off: ", u["name"], " ", t)
	checks.append(["every unit linked on foot to %s" % g.units[0]["name"], linked])
	var best := 1 << 30
	for c in objective:
		if dist.has(c):
			best = mini(best, int(dist[c]))
	print("  objective: %d steps" % best)
	checks.append(["objective reachable on foot", best < (1 << 30)])
	return checks


static func report(checks: Array) -> int:
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + String(c[0]))
		if not c[1]:
			fails += 1
	print("fails=%d" % fails)
	return fails
