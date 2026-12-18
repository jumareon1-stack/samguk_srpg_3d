extends SceneTree
## 장판파: the main river cuts the map north→south and 장판교 is its only crossing; 조운 can ride from the
## western entrance to the east bank (the win rect); the 북쪽 벼랑 is a cliff except for its west ramp.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/changban.json")
	var checks := []
	var zy := Vector2i(-1, -1)
	for u in g.units:
		if String(u["id"]) == "zhaoyun":
			zy = Vector2i(int(u["tile"][0]), int(u["tile"][1]))
	var rect: Array = g.rules["win"][0]["rect"]
	checks.append(["win rule is reach for 조운", String(g.rules["win"][0]["type"]) == "reach" and g.rules["win"][0]["ids"] == ["zhaoyun"]])
	checks.append(["turn limit 14", int(g.rules.get("turn_limit", 0)) == 14])
	# bridge cells: passable, crossable step by step
	var bridge := []
	for s in g.structures:
		if String(s["kind"]) == "bridge" and String(s.get("label", "")) == "장판교":
			bridge.append(Vector2i(int(s["cell"][0]), int(s["cell"][1])))
	checks.append(["장판교 spans 3 river cells", bridge.size() == 3])
	var bridge_ok := true
	for b in bridge:
		bridge_ok = bridge_ok and g.passable(b) and String(g.tile(b)["type"]) == "river"
	var row: int = bridge[0].y if bridge.size() > 0 else 0
	var w: int = bridge[0].x if bridge.size() > 0 else 0
	var e: int = bridge[bridge.size() - 1].x if bridge.size() > 0 else 0
	for x in range(w - 1, e + 1):
		bridge_ok = bridge_ok and g.can_step(Vector2i(x, row), Vector2i(x + 1, row))
	checks.append(["장판교 passable west→east", bridge_ok])
	# the river blocks everywhere else
	var river_blocks := true
	for r in g.rows:
		for c in g.cols:
			var p := Vector2i(c, r)
			if String(g.tile(p)["type"]) == "river" and not bridge.has(p) and g.passable(p) and c >= w - 1:
				river_blocks = false
	checks.append(["river impassable off the bridge", river_blocks])
	var from_zy := g.reachable(zy, 99)
	var won := false
	for k in from_zy:
		if k.x >= int(rect[0]) and k.y >= int(rect[1]) and k.x <= int(rect[2]) and k.y <= int(rect[3]):
			won = true
	checks.append(["조운 can reach the east bank", won])
	checks.append(["조운 path goes over 장판교", from_zy.has(bridge[1]) if bridge.size() > 1 else false])
	# the ledge: cliff on its south face, ramp up on the west
	checks.append(["북쪽 벼랑 south face is a cliff", not g.can_step(Vector2i(14, 7), Vector2i(14, 6))])
	checks.append(["북쪽 벼랑 west ramp climbs", g.can_step(Vector2i(8, 5), Vector2i(9, 5)) and g.can_step(Vector2i(9, 5), Vector2i(10, 5)) and g.can_step(Vector2i(10, 5), Vector2i(11, 5)) and g.can_step(Vector2i(11, 5), Vector2i(12, 5))])
	checks.append(["벼랑 is a lookout (range +1)", g.range_bonus(Vector2i(14, 5)) >= 1])
	var all_ok := true
	for u in g.units:
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if not g.passable(t) or not from_zy.has(t):
			all_ok = false
			print("  bad unit: ", u["name"], " ", t)
	checks.append(["every unit stands on ground linked to 조운", all_ok])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
