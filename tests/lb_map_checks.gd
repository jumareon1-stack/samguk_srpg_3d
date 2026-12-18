extends RefCounted
## Shared sanity checks for the 유비전 battle maps (luocheng, xuchang_siege, ye_final, jianye_final tests).

## Flood fill over passable cells from `from` (height rule + posterns). swim: naval units also cross
## river / sea / moat cells without structures.
static func reach(g: BattleGrid, from: Vector2i, swim := false) -> Dictionary:
	var seen := {from: true}
	var q: Array[Vector2i] = [from]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in BattleGrid.DIRS:
			var n: Vector2i = c + d
			if seen.has(n) or not g.in_bounds(n) or not g.can_step(c, n):
				continue
			var ok := g.passable(n)
			if not ok and swim and String(g.tile(n)["type"]) in ["river", "sea", "moat"] and g.tile(n)["structures"].is_empty():
				ok = true
			if ok:
				seen[n] = true
				q.append(n)
	return seen


static func open_all_gates(g: BattleGrid) -> void:
	for c in g.gates.keys():
		if g.gates.has(c):
			g.open_gate(c)


static func tiles(g: BattleGrid) -> Dictionary:
	var t := {}
	for u in g.units:
		t[String(u["id"])] = Vector2i(int(u["tile"][0]), int(u["tile"][1]))
	return t


## Common checks: units on passable (or, for naval units, swimmable) cells, no two on one cell, rule and
## event ids exist (spawned ones hidden), names known to generals.json for named generals, and with every
## gate broken each player unit can walk to `goal_id`.
static func common(path: String, goal_id: String) -> Array:
	var g := BattleGrid.load_map(path)
	var checks := []
	var ids := {}
	var on_ok := true
	var seen := {}
	for u in g.units:
		ids[String(u["id"])] = u
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		var naval := String(u.get("troop", "")) == "naval"
		var ok := g.passable(t) or (naval and String(g.tile(t)["type"]) in ["river", "sea", "moat"])
		if not ok or seen.has(t):
			on_ok = false
			print("  bad cell: ", u["name"], " ", t)
		seen[t] = true
		for k in ["hp", "atk", "move"]:
			if not u.has(k):
				on_ok = false
				print("  missing ", k, ": ", u["name"])
	checks.append(["%d units on free passable cells, hp/atk/move set" % g.units.size(), on_ok])
	var rid_ok := true
	for k in ["win", "lose"]:
		for c in g.rules.get(k, []):
			for id in c.get("ids", []):
				if not ids.has(String(id)):
					rid_ok = false
					print("  missing rule id ", id)
	for ev in g.events:
		for id in ev.get("spawn", []):
			if not (ids.has(String(id)) and bool(ids[String(id)].get("hidden", false))):
				rid_ok = false
				print("  bad spawn id ", id)
	checks.append(["rule / event ids exist", rid_ok and ids.has(goal_id)])
	TroopRules.load_data()
	var names_ok := true
	for u in g.units:
		if TroopBlock.is_general(u) and not TroopRules.by_name.has(String(u["name"])):
			names_ok = false
			print("  unknown general ", u["name"])
	checks.append(["named generals are in generals.json", names_ok])
	open_all_gates(g)
	var goal: Vector2i = tiles(g)[goal_id]
	var all_ok := true
	for u in g.units:
		if String(u["side"]) != "player":
			continue
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if not reach(g, t, String(u.get("troop", "")) == "naval").has(goal):
			all_ok = false
			print("  cannot reach the objective: ", u["name"])
	checks.append(["every player unit can reach %s (gates broken)" % goal_id, all_ok])
	return checks


static func report(checks: Array) -> int:
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	return fails
