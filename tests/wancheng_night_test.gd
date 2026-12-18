extends SceneTree
## 완성 야습: 조조 can walk from the 관아 out of the city (south strip), walls block from the street, the wall walk
## is reached by stairs, the south gate is open, the east gate is closed (breakable) and the south-west breach is passable.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/wancheng_night.json")
	var checks := []
	var cao := Vector2i(-1, -1)
	for u in g.units:
		if String(u["id"]) == "caocao":
			cao = Vector2i(int(u["tile"][0]), int(u["tile"][1]))
	var win: Array = g.rules["win"][0]["rect"]
	checks.append(["night weather", String(g.rules.get("weather", "")) == "night"])
	checks.append(["win = reach by 조조", String(g.rules["win"][0]["type"]) == "reach" and g.rules["win"][0]["ids"] == ["caocao"]])
	var reach := g.reachable(cao, 99)
	var esc := false
	for c in reach.keys():
		if c.x >= int(win[0]) and c.y >= int(win[1]) and c.x <= int(win[2]) and c.y <= int(win[3]):
			esc = true
	checks.append(["escape route 관아 -> south outside", esc])
	checks.append(["street -> wall top blocked", not g.can_step(Vector2i(14, 28), Vector2i(14, 29))])
	checks.append(["wall corner blocks", not g.passable(Vector2i(1, 29))])
	checks.append(["stairs -> wall walk", g.can_step(Vector2i(11, 28), Vector2i(11, 29)) and g.can_step(Vector2i(22, 28), Vector2i(22, 29))])
	checks.append(["wall -> archer tower", g.can_step(Vector2i(22, 29), Vector2i(23, 29)) and g.range_bonus(Vector2i(23, 29)) >= 1])
	checks.append(["south gate open (ground level)", g.passable(Vector2i(25, 29)) and g.passable(Vector2i(26, 29)) and not g.gates.has(Vector2i(25, 29)) and g.can_step(Vector2i(25, 28), Vector2i(25, 29)) and g.can_step(Vector2i(25, 29), Vector2i(25, 30))])
	checks.append(["east gate closed + breakable", g.gates.has(Vector2i(34, 15)) and not g.passable(Vector2i(34, 15))])
	checks.append(["south-west breach passable", g.passable(Vector2i(8, 29)) and g.can_step(Vector2i(8, 28), Vector2i(8, 29)) and g.can_step(Vector2i(8, 29), Vector2i(8, 30))])
	checks.append(["north gate open", g.passable(Vector2i(17, 1)) and g.can_step(Vector2i(17, 0), Vector2i(17, 1))])
	var all_ok := true
	for u in g.units:
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if t != cao and not reach.has(t):
			all_ok = false
			print("  unreachable: ", u["name"], " ", t)
	checks.append(["every unit connected to 조조", all_ok])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
