extends SceneTree
## 백랑산: the plateau's south and east faces and the 바위 고대 are cliffs; the switchback track and the west
## slope walk up to 답돈's camp; the ford crosses the river; every unit can walk to 답돈.
func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/bailang_snow.json")
	var checks := []
	checks.append(["snow weather, smooth ground, 15 turns", String(g.rules.get("weather", "")) == "snow" and bool(g.rules.get("smooth_ground", false)) and int(g.rules.get("turn_limit", 0)) == 15])
	checks.append(["고원 south cliff blocked", not g.can_step(Vector2i(26, 13), Vector2i(26, 12))])
	checks.append(["고원 east cliff blocked", not g.can_step(Vector2i(34, 9), Vector2i(33, 9))])
	checks.append(["바위 고대 west cliff blocked", not g.can_step(Vector2i(9, 15), Vector2i(10, 15))])
	var track := [Vector2i(30, 16), Vector2i(30, 15), Vector2i(29, 15), Vector2i(28, 15), Vector2i(28, 14), Vector2i(28, 13), Vector2i(29, 13), Vector2i(29, 12)]
	var up := true
	for i in track.size() - 1:
		up = up and g.passable(track[i + 1]) and g.can_step(track[i], track[i + 1])
	checks.append(["갈지자 길 climbs the south face", up])
	var west := [Vector2i(21, 14), Vector2i(21, 13), Vector2i(22, 13), Vector2i(22, 12), Vector2i(22, 11), Vector2i(22, 10), Vector2i(23, 10)]
	var slope := true
	for i in west.size() - 1:
		slope = slope and g.can_step(west[i], west[i + 1])
	checks.append(["west slope road walks onto the plateau", slope])
	checks.append(["바위 고대 east ramp", g.can_step(Vector2i(16, 14), Vector2i(15, 14)) and g.can_step(Vector2i(15, 14), Vector2i(14, 14)) and g.can_step(Vector2i(14, 14), Vector2i(13, 14))])
	checks.append(["고원 윗면·바위 고대 윗면 사거리 +1 (snow_plateau)", g.range_bonus(Vector2i(30, 12)) >= 1 and g.range_bonus(Vector2i(12, 15)) >= 1])
	checks.append(["행군로는 다져진 눈길 (cost 1)", String(g.tile(Vector2i(21, 14))["type"]) == "snow_road" and g.cost(Vector2i(21, 14)) == 1])
	var tadun := Vector2i.ZERO
	for u in g.units:
		if String(u["id"]) == "tadun":
			tadun = Vector2i(int(u["tile"][0]), int(u["tile"][1]))
	var camp := g.reachable(tadun, 999)
	checks.append(["plateau camp reachable from the south-west", camp.has(Vector2i(3, 31)) and camp.has(Vector2i(28, 10))])
	var all_ok := true
	for u in g.units:
		var t := Vector2i(int(u["tile"][0]), int(u["tile"][1]))
		if t != tadun and not camp.has(t):
			all_ok = false
			print("  unreachable: ", u["name"], " ", t)
	checks.append(["every unit can walk to 답돈", all_ok])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
