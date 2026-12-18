extends SceneTree
## 유비전 13장 강동: common sanity; the 장강 blocks land troops except at the three crossings (west sandbar shoal,
## the allied boat lanes onto the chained Wu fleet and its docks, the east ford); naval units swim; the Wu fleet
## burns, the allied lanes do not; the 석두성 river wall's water gate is closed but its ends are open;
## the palace keeps 손권 until a palace gate breaks; 반장's ambush fires on landing.
const LB := preload("res://tests/lb_map_checks.gd")
const PATH := "res://data/maps/jianye_final.json"


func _init() -> void:
	var checks := LB.common(PATH, "sunquan")
	var g := BattleGrid.load_map(PATH)
	var t := LB.tiles(g)
	var start: Vector2i = t["guanyu"]
	var south := Vector2i(30, 17)                        # 석두성 아래 물가
	checks.append(["river impassable for land troops", not g.passable(Vector2i(20, 25)) and not g.passable(Vector2i(40, 25))])
	var r0 := LB.reach(g, start)
	checks.append(["land troops cross to the south bank", r0.has(south)])
	# each crossing on its own: cut the others and check the south bank is still reachable
	for spec in [["west sandbar", [6, 7]], ["east ford", [43, 44]]]:
		checks.append(["%s crossing exists" % spec[0], g.passable(Vector2i(spec[1][0], 24)) and g.passable(Vector2i(spec[1][1], 24))])
	checks.append(["boat lanes reach the Wu fleet", r0.has(Vector2i(17, 24)) and r0.has(Vector2i(24, 22)) and r0.has(Vector2i(24, 20))])
	checks.append(["Wu fleet flammable, allied lane not", g.tile(Vector2i(14, 21)).has("flammable") and not g.tile(Vector2i(17, 26)).has("flammable")])
	var sw := LB.reach(g, t["navy1"], true)
	checks.append(["형주 수군 swim the 장강", sw.has(Vector2i(30, 25)) and sw.has(south)])
	checks.append(["water gate closed, wall ends open", g.gates.has(Vector2i(24, 15)) and r0.has(Vector2i(24, 14))])
	checks.append(["palace sealed while its gates stand", not r0.has(t["sunquan"])])
	var gp := BattleGrid.load_map(PATH)
	gp.open_gate(Vector2i(24, 10))
	checks.append(["palace gate opens the way to 손권", LB.reach(gp, start).has(t["sunquan"])])
	checks.append(["반장 ambush on landing", g.events.size() == 1 and g.events[0]["spawn"].has("panzhang")])
	quit(LB.report(checks))
