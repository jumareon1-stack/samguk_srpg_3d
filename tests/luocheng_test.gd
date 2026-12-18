extends SceneTree
## 유비전 8장 낙성 공략: common sanity (units, ids, objective reachable), both gates closed, both roads (큰길 over the
## bridge / ford, 낙봉파 over the pass) lead to 장임 once either gate breaks, the 낙봉파 ambush is hidden and fires
## on the lane, 방통's fall loses.
const LB := preload("res://tests/lb_map_checks.gd")
const PATH := "res://data/maps/luocheng.json"


func _init() -> void:
	var checks := LB.common(PATH, "zhangren")
	var g := BattleGrid.load_map(PATH)
	var t := LB.tiles(g)
	var start: Vector2i = t["liubei"]
	var boss: Vector2i = t["zhangren"]
	checks.append(["방통 loss rule", g.rules["lose"].any(func(c): return c.get("ids", []).has("pangtong"))])
	checks.append(["both gates closed", g.gates.has(Vector2i(22, 7)) and g.gates.has(Vector2i(29, 13)) and not g.passable(Vector2i(29, 13))])
	var r0 := LB.reach(g, start)
	checks.append(["낙봉파 lane and the pass reachable", r0.has(Vector2i(8, 15)) and r0.has(Vector2i(14, 6)) and r0.has(Vector2i(21, 7))])
	checks.append(["bridge and ford reachable", r0.has(Vector2i(29, 14)) and r0.has(Vector2i(36, 15))])
	var ev: Array = g.events[0]["trigger"]
	checks.append(["낙봉파 ambush trigger covers the lane", 8 >= int(ev[0]) and 8 <= int(ev[2]) and 15 >= int(ev[1]) and 15 <= int(ev[3])])
	checks.append(["ambush of %d hidden units" % g.events[0]["spawn"].size(), g.events[0]["spawn"].size() >= 5])
	var gw := BattleGrid.load_map(PATH)
	gw.open_gate(Vector2i(22, 7))
	checks.append(["west gate opens the way to 장임", LB.reach(gw, start).has(boss)])
	var gs := BattleGrid.load_map(PATH)
	gs.open_gate(Vector2i(29, 13))
	checks.append(["south gate opens the way to 장임", LB.reach(gs, start).has(boss)])
	checks.append(["half wall climbable from outside", g.can_step(Vector2i(35, 14), Vector2i(35, 13))])
	checks.append(["towers give range", g.range_bonus(Vector2i(27, 13)) >= 1])
	quit(LB.report(checks))
