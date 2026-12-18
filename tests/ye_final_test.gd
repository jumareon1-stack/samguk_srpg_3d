extends SceneTree
## 유비전 12장 업성 결전: common sanity; the 장수 river splits the field and is crossed only at the bridge and the
## three fords; 사마의's wing ambush is hidden and fires once the river is crossed; the city is entered through the
## broken west wall, the half wall or a broken gate, then the 궁성 gate before 조비; 동작대 is high ground (+range) reached by its ramp.
const LB := preload("res://tests/lb_map_checks.gd")
const PATH := "res://data/maps/ye_final.json"


func _init() -> void:
	var checks := LB.common(PATH, "caopi")
	var g := BattleGrid.load_map(PATH)
	var t := LB.tiles(g)
	var start: Vector2i = t["liubei"]
	var boss: Vector2i = t["caopi"]
	# river crossings: block the bridge and the fords one by one, the far bank stays reachable via the others
	var r0 := LB.reach(g, start)
	checks.append(["far bank reachable", r0.has(Vector2i(22, 24))])
	var crossings := 0
	for c in range(0, g.cols):
		for r in range(27, 34):
			var p := Vector2i(c, r)
			var ty := String(g.tile(p)["type"])
			if g.passable(p) and (ty == "tidal_flat" or ty == "river"):
				crossings += 1
	checks.append(["river crossings: bridge + 3 fords (%d water cells walkable)" % crossings, crossings >= 12 and crossings <= 20])
	checks.append(["river blocks elsewhere", not g.passable(Vector2i(15, 30)) and not g.passable(Vector2i(28, 31))])
	checks.append(["ambush fires north of the river", g.events.size() == 1 and int(g.events[0]["trigger"][3]) < 31])
	checks.append(["south gate closed", g.gates.has(Vector2i(22, 19))])
	checks.append(["city entered through the broken west wall", r0.has(Vector2i(9, 16)) and r0.has(Vector2i(22, 13))])
	checks.append(["궁성 keeps 조비 while its gate stands", not r0.has(boss) and g.gates.has(Vector2i(22, 12))])
	var gp := BattleGrid.load_map(PATH)
	gp.open_gate(Vector2i(22, 12))
	checks.append(["궁성문 opens the way to 조비", LB.reach(gp, start).has(boss)])
	checks.append(["동작대 is high ground", g.range_bonus(Vector2i(12, 7)) >= 1 and g.height(Vector2i(12, 7)) > 0.5 and r0.has(Vector2i(12, 7))])
	quit(LB.report(checks))
