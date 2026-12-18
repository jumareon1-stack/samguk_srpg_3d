extends SceneTree
## 다리 방향: 건너는 쪽(양 끝이 땅인 축)과 모델이 놓인 쪽이 같아야 한다. 모델이 회전 0 에서 향하는 축은 structure_kinds 의 span.
## 실행: Godot --headless --path . --script tests/bridges_test.gd
var fails := 0


## 그 축으로 같은 종류의 다리를 따라가 양 끝이 모두 걸어 나갈 수 있는 칸인가.
func spans(g: BattleGrid, cell: Vector2i, kind: String, d: Vector2i) -> bool:
	for dir in [d, -d]:
		var a := cell
		var b: Vector2i = a + dir
		while is_kind(g, b, kind):
			a = b
			b += dir
		if not g.in_bounds(b) or not g.passable(b) or not g.can_step(a, b):
			return false
	return true


func open_to(g: BattleGrid, c: Vector2i) -> bool:
	return g.in_bounds(c) and (g.passable(c) or g.gates.has(c))


func water(g: BattleGrid, c: Vector2i) -> bool:
	return g.in_bounds(c) and String(g.tile(c)["type"]) in ["river", "moat", "sea"] and (g.tile(c)["structures"] as Array).is_empty()


func is_kind(g: BattleGrid, c: Vector2i, kind: String) -> bool:
	if not g.in_bounds(c):
		return false
	for i in g.tile(c)["structures"]:
		if g.structures[i]["kind"] == kind:
			return true
	return false


func _initialize() -> void:
	var n := 0
	for f in DirAccess.get_files_at("res://data/maps"):
		if not f.ends_with(".json"):
			continue
		var data: Variant = BattleGrid.read_json("res://data/maps/" + f)
		if not (data is Dictionary and data.has("field")):
			continue
		var g := BattleGrid.load_map("res://data/maps/" + f)
		for s in g.structures:
			var k: Dictionary = g.structure_kinds[s["kind"]]
			if not k.has("span"):
				continue
			n += 1
			var cell := Vector2i(int(s["cell"][0]), int(s["cell"][1]))
			var ew := spans(g, cell, s["kind"], Vector2i(1, 0))
			var ns := spans(g, cell, s["kind"], Vector2i(0, 1))
			if ew == ns:                      # 갈림·높이 차: 바로 이웃한 두 칸으로 가린다
				ew = open_to(g, cell + Vector2i(1, 0)) and open_to(g, cell - Vector2i(1, 0))
				ns = open_to(g, cell + Vector2i(0, 1)) and open_to(g, cell - Vector2i(0, 1))
			if ew == ns:                      # 그래도 모르면: 양옆이 물인 쪽의 반대 축으로 건넌다
				ew = water(g, cell + Vector2i(0, 1)) and water(g, cell - Vector2i(0, 1))
				ns = water(g, cell + Vector2i(1, 0)) and water(g, cell - Vector2i(1, 0))
			var turned := int(s.get("rot", 0)) % 180 != 0
			var lies_ew: bool = (k["span"] == "EW") != turned
			if ew == ns:
				if OS.get_environment("LIST") != "":
					print("BOTH " if ew else "NONE ", f, " ", s["kind"], " ", cell, " lies ", "EW" if lies_ew else "NS", "  W/E/N/S ", [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)].map(func(d): return "%s%.2f" % ["o" if open_to(g, cell + d) else "x", g.height(cell + d)] if g.in_bounds(cell + d) else "-"))
			elif ew != lies_ew:
				fails += 1
				print("FAIL %s %s %s 는 %s으로 건너는데 %s으로 놓였다" % [f, s["kind"], cell, "동서" if ew else "남북", "동서" if lies_ew else "남북"])
	print("다리 %d개" % n)
	print("fails=%d" % fails)
	quit(mini(fails, 1))
