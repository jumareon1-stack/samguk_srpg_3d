extends SceneTree
## 유비전 11장 허창 대공성: common sanity; the city is sealed by the moat and the closed gates except over the
## siege works — the 토산 ramp walks onto the outer wall, the ladder climbs it, 정란 stands on its mound with
## +range; the inner wall still keeps 조인 until its gate breaks; 충차대 batters gates ×3; 감녕's 수군 swim.
const LB := preload("res://tests/lb_map_checks.gd")
const PATH := "res://data/maps/xuchang_siege.json"


func _init() -> void:
	var checks := LB.common(PATH, "caoren")
	var g := BattleGrid.load_map(PATH)
	var t := LB.tiles(g)
	var start: Vector2i = t["guanyu"]
	var boss: Vector2i = t["caoren"]
	checks.append(["moat impassable", not g.passable(Vector2i(8, 25)) and not g.passable(Vector2i(5, 15))])
	checks.append(["south / west / inner gates closed", g.gates.has(Vector2i(21, 24)) and g.gates.has(Vector2i(6, 12)) and g.gates.has(Vector2i(21, 17))])
	var r0 := LB.reach(g, start)
	checks.append(["토산 ramp onto the outer wall", r0.has(Vector2i(11, 24)) and g.can_step(Vector2i(11, 25), Vector2i(11, 24))])
	checks.append(["ladder onto the outer wall", r0.has(Vector2i(31, 24))])
	checks.append(["wall walk -> stairs -> outer city", r0.has(Vector2i(20, 21))])
	checks.append(["inner city sealed while the inner gates stand", not r0.has(boss)])
	checks.append(["정란 on its mound: reachable, range +1", r0.has(Vector2i(14, 26)) and g.range_bonus(Vector2i(14, 26)) >= 1])
	var gi := BattleGrid.load_map(PATH)
	gi.open_gate(Vector2i(21, 17))
	checks.append(["inner gate opens the way to 조인", LB.reach(gi, start).has(boss)])
	var ram: Dictionary = {}
	for u in g.units:
		if u["id"] == "ram": ram = u
	checks.append(["충차대 siege ×3", float(ram.get("siege", 1.0)) >= 3.0])
	var wu := LB.reach(g, t["ganning"], true)
	checks.append(["감녕's 수군 swim the 영수 and the moat", wu.has(Vector2i(44, 20)) and wu.has(Vector2i(39, 20))])
	checks.append(["장료 sally force outside the walls reaches the siege camp", LB.reach(g, t["zhangliao"]).has(Vector2i(21, 30))])
	quit(LB.report(checks))
