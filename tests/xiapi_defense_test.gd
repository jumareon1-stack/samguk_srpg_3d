extends SceneTree
## 하비성 수비 (유비전 3장): survive-7-turns map; 유비's fall loses; the city has three open ways in
## (남문, 서문, east breach) and the wall walks are reached by inner stairs / outer assault ladders only.
const K = preload("res://tests/liubei_map_check.gd")


func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/xiapi_defense.json")
	var lb := K.cell_of(g, "liubei")
	var checks := K.basic(g, [lb])
	var win: Array = g.rules["win"]
	checks.append(["win = survive 7 turns", String(win[0]["type"]) == "survive" and int(win[0]["turns"]) == 7])
	checks.append(["lose = 유비 falls", String(g.rules["lose"][0]["type"]) == "dead" and g.rules["lose"][0]["ids"] == ["liubei"]])
	checks.append(["no turn limit (survive decides)", int(g.rules.get("turn_limit", 0)) == 0])
	checks.append(["남문 open (2 cells)", g.passable(Vector2i(14, 15)) and g.passable(Vector2i(15, 15)) and g.gates.is_empty()])
	checks.append(["서문 open", g.passable(Vector2i(7, 9))])
	checks.append(["east breach passable", g.passable(Vector2i(23, 9)) and g.can_step(Vector2i(24, 9), Vector2i(23, 9))])
	checks.append(["ground -> wall blocked", not g.can_step(Vector2i(13, 16), Vector2i(13, 15))])
	checks.append(["assault ladder climbs onto the south wall", g.can_step(Vector2i(10, 17), Vector2i(10, 16)) and g.can_step(Vector2i(10, 16), Vector2i(10, 15))])
	checks.append(["inner stairs up to the wall walk", g.can_step(Vector2i(10, 14), Vector2i(10, 15))])
	# every enemy can walk to 유비 (no enemy stranded outside)
	var dist := K.walk(g, lb)
	var all_in := true
	for u in g.units:
		if u["side"] == "enemy" and not dist.has(Vector2i(int(u["tile"][0]), int(u["tile"][1]))):
			all_in = false
	checks.append(["every attacker has a way to 유비", all_in])
	K.report(checks)
	quit()
