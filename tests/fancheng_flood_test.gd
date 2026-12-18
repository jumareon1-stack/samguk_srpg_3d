extends SceneTree
## 번성 수몰: flood water blocks, the currents cut 관우's hills off from the camp so only ships / dyke
## breaches connect them, 관우 can reach 우금 and 방덕, rain + defeat(우금·방덕) rules are set.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/fancheng_flood.json")
	var checks := []
	var tiles := {}
	for u in g.units:
		tiles[String(u["id"])] = Vector2i(int(u["tile"][0]), int(u["tile"][1]))
	var ships := {}
	var wet := 0
	var water := 0
	var slow := 0
	for r in g.rows:
		for c in g.cols:
			var p := Vector2i(c, r)
			var t := String(g.tile(p)["type"])
			if t == "river":
				water += 1
			if t in ["river", "marsh", "paddy", "tidal_flat", "reed_bank"]:
				wet += 1
			if t in ["marsh", "paddy", "tidal_flat"] and g.cost(p) >= 2:
				slow += 1
			for i in g.tile(p)["structures"]:
				if String(g.structures[i]["kind"]) in ["doujian", "mengchong", "bridge"]:
					ships[p] = true
	checks.append(["flood water impassable", not g.passable(Vector2i(20, 4)) and not g.passable(Vector2i(28, 22))])
	checks.append(["water dominant (%d river, %d wet of %d)" % [water, wet, g.rows * g.cols], water * 100 >= g.rows * g.cols * 40 and wet * 100 >= g.rows * g.cols * 60])
	checks.append(["marsh/paddy slow (%d cells)" % slow, slow >= 20])
	checks.append(["ship decks on water walkable (%d)" % ships.size(), ships.size() >= 10 and g.passable(Vector2i(31, 15)) and String(g.tile(Vector2i(31, 15))["type"]) == "river"])
	checks.append(["번성 gate closed", g.gates.size() >= 2])
	checks.append(["방덕 on high ground", g.range_bonus(tiles["pangde"]) >= 1])
	var R: Dictionary = g.rules
	checks.append(["rain, 14 turns", String(R.get("weather", "")) == "rain" and int(R.get("turn_limit", 0)) == 14])
	var w: Array = R.get("win", [])
	checks.append(["win: defeat 우금+방덕", w.size() == 1 and String(w[0]["type"]) == "defeat" and Array(w[0]["ids"]) == ["yujin", "pangde"]])
	var l: Array = R.get("lose", [])
	checks.append(["lose: 관우 dead", l.size() == 1 and Array(l[0]["ids"]) == ["guanyu"]])
	var start: Vector2i = tiles["guanyu"]
	var all := _flood(g, start, {})
	checks.append(["관우 -> 우금", all.has(tiles["yujin"])])
	checks.append(["관우 -> 방덕", all.has(tiles["pangde"])])
	var dry := _flood(g, start, ships)
	checks.append(["without boats/breach planks the camp is cut off", not dry.has(tiles["yujin"]) and not dry.has(tiles["pangde"])])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()


func _flood(g: BattleGrid, start: Vector2i, blocked: Dictionary) -> Dictionary:
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if g.in_bounds(n) and g.passable(n) and not blocked.has(n) and not seen.has(n) and g.can_step(c, n):
				seen[n] = true
				q.append(n)
	return seen
