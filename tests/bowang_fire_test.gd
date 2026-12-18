extends SceneTree
## 박망파 화공 (유비전 4장): the valley pinches in the middle and the floor there is burnable reed bank on both
## sides of the road; 제갈량 is a strategist (화계) on a knoll; win needs both 하후돈 and 우금.
const K = preload("res://tests/liubei_map_check.gd")


func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/bowang_fire.json")
	var checks := K.basic(g, [K.cell_of(g, "xiahoudun"), K.cell_of(g, "yujin")])
	checks.append(["win = 하후돈 and 우금 fall", g.rules["win"][0]["ids"] == ["xiahoudun", "yujin"]])
	checks.append(["lose = 유비 falls", g.rules["lose"][0]["ids"] == ["liubei"]])
	# the reed bed: most of the valley floor in rows 10-22 burns well
	var reed := 0
	var floor_cells := 0
	for r in range(10, 23):
		for c in g.cols:
			var t := String(g.tile(Vector2i(c, r))["type"])
			if t in ["dry_reeds", "road"]:
				floor_cells += 1
				if t == "dry_reeds":
					reed += 1
	checks.append(["reed bed fills the pinch (>= 60% of the floor)", floor_cells > 0 and reed * 100 / floor_cells >= 60])
	var dry: Dictionary = g.terrain_types["dry_reeds"]
	var grass: Dictionary = g.terrain_types["grass"]
	checks.append(["dry reeds walk like grass", dry["cost"] == grass["cost"] and dry["defense"] == grass["defense"] and dry["pass"]])
	checks.append(["dry reeds are tinder", bool(dry.get("tinder", false)) and float(dry["burn"]) >= 1.0])
	# the valley floor (between the wooded slopes) is narrower in the pinch than at the south end
	var floor16 := 0
	var floor30 := 0
	for c in g.cols:
		if String(g.tile(Vector2i(c, 16))["type"]) in ["dry_reeds", "road"]:
			floor16 += 1
		if float(g.tile(Vector2i(c, 30))["h"]) < 0.25 and g.passable(Vector2i(c, 30)) or String(g.tile(Vector2i(c, 30))["type"]).begins_with("knoll"):
			floor30 += 1
	checks.append(["valley pinched in the middle (%d floor cells vs %d at the south end)" % [floor16, floor30], floor16 <= 9 and floor16 < floor30])
	var zg: Dictionary = {}
	for u in g.units:
		if String(u["id"]) == "zhugeliang":
			zg = u
	checks.append(["제갈량 is a strategist (화계)", String(zg.get("troop", "")) == "strategist"])
	checks.append(["제갈량 on the knoll top (range +1)", g.range_bonus(K.cell_of(g, "zhugeliang")) >= 1])
	# a road cell in the reed bed is within 화계 reach (2) of a burnable cell
	checks.append(["enemy column starts north of the reeds", K.cell_of(g, "yujin").y < 10])
	_blaze.call_deferred(checks)


## 화계 한 번에 갈대밭이 어떻게 타는가: 실제 전투에서 불을 놓고 두 차례를 돌린다.
func _blaze(checks: Array) -> void:
	var b: Node = load("res://scenes/battle.tscn").instantiate()
	b.set("_args", {"map": "bowang_fire", "seed": "3"})
	root.add_child(b)
	for i in 20:
		await process_frame
	var reeds := []
	for r in b.grid.rows:
		for c in b.grid.cols:
			if b.land.is_tinder(Vector2i(c, r)):
				reeds.append(Vector2i(c, r))
	var at := Vector2i(11, 20)
	var foe = b._unit_by_id("e1")
	foe.cell = Vector2i(14, 19)                          # 길 건너 갈대밭에 선 적
	var hp: int = foe.hp
	checks.append(["no risk before the fire", b.land.fire_risk(Vector2i(11, 16)) == 0.0])
	b.land.ignite(at)
	await b.land.flare([at], int(BattleLand.tinder_num("burst", 2)))
	var first := reeds.filter(func(c): return b.land.fire.has(c)).size()
	checks.append(["one spark lights the reeds around it (%d cells)" % first, first >= 8])
	checks.append(["the fire jumps the road and catches the troop at once", b.land.fire.has(foe.cell) and foe.hp <= hp - int(foe.max_hp * 0.2)])
	checks.append(["the road only smoulders", b.land.fire.has(Vector2i(12, 20)) and not b.land.is_big(Vector2i(12, 20))])
	checks.append(["reeds nearby are known to be deadly", b.land.fire_risk(Vector2i(11, 16)) == 1.0 or b.land.fire.has(Vector2i(11, 16))])
	for t in 3:
		b.turn += 1
		await b.land.fire_phase()
	var gone := reeds.filter(func(c): return b.land.fire.has(c) or b.land.burnt.has(c)).size()
	checks.append(["three rounds later the whole bed is ablaze (%d / %d)" % [gone, reeds.size()], gone >= reeds.size() * 0.85])
	# 비가 오면 화약처럼 타지는 않는다
	var wet: Node = load("res://scenes/battle.tscn").instantiate()
	wet.set("_args", {"map": "bowang_fire", "seed": "3"})
	b.queue_free()
	root.add_child(wet)
	for i in 20:
		await process_frame
	wet._nature.weather = "rain"
	wet.land.ignite(at)
	checks.append(["rain keeps the reeds from flaring", await wet.land.flare([at], 2) == 0])
	wet.queue_free()
	await process_frame
	K.report(checks)
	quit()
