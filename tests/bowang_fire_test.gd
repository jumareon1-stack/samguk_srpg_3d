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
			if t in ["reed_bank", "road"]:
				floor_cells += 1
				if t == "reed_bank":
					reed += 1
	checks.append(["reed bed fills the pinch (>= 60% of the floor)", floor_cells > 0 and reed * 100 / floor_cells >= 60])
	checks.append(["reed bank burns", float(g.terrain_types["reed_bank"].get("burn", 0.0)) >= 0.6])
	# the valley floor (between the wooded slopes) is narrower in the pinch than at the south end
	var floor16 := 0
	var floor30 := 0
	for c in g.cols:
		if String(g.tile(Vector2i(c, 16))["type"]) in ["reed_bank", "road"]:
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
	K.report(checks)
	quit()
