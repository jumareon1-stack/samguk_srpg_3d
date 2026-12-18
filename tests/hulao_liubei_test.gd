extends SceneTree
## 호뢰관 삼영전 (유비전 2장): same pass as hulao_pass (gates, half wall, ladder, breach), Liu Bei's roster in
## the southern camp; 화웅 bars the field, 여포 (hidden until 화웅 falls) is the win target.
const K = preload("res://tests/liubei_map_check.gd")


func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/hulao_liubei.json")
	var base := BattleGrid.load_map("res://data/maps/hulao_pass.json")
	var lb := K.cell_of(g, "lvbu")
	var checks := K.basic(g, [lb])
	checks.append(["same field as hulao_pass", g.cols == base.cols and g.rows == base.rows and g.structures.size() == base.structures.size() + 1])
	checks.append(["outer gate already open (외관 taken)", not g.gates.has(Vector2i(14, 24)) and g.passable(Vector2i(14, 24)) and g.passable(Vector2i(15, 24))])
	checks.append(["main gate closed (2 cells shared)", g.gates.has(Vector2i(14, 14)) and g.gates[Vector2i(14, 14)] == g.gates[Vector2i(15, 14)]])
	checks.append(["half wall climb from south", g.can_step(Vector2i(10, 25), Vector2i(10, 24))])
	checks.append(["main pass breach passable", g.passable(Vector2i(19, 14))])
	var names := {}
	for u in g.units:
		names[String(u["name"])] = String(u["side"])
	checks.append(["유비·관우·장비·공손찬 on the player side", names.get("유비") == "player" and names.get("관우") == "player" and names.get("장비") == "player" and names.get("공손찬") == "player"])
	checks.append(["화웅·여포 on the enemy side", names.get("화웅") == "enemy" and names.get("여포") == "enemy"])
	checks.append(["win = 여포 falls", g.rules["win"][0]["ids"] == ["lvbu"]])
	checks.append(["여포 inside the main pass", lb.y < 14])
	var hidden := g.units.filter(func(u): return u.get("hidden", false)).map(func(u): return String(u["id"]))
	checks.append(["여포·이각·곽사 hidden at first", hidden == ["lvbu", "lijue", "guosi"]])
	var ev: Dictionary = g.events[0]
	checks.append(["화웅이 쓰러지면 그들이 나온다", ev["unit_dead"] == "huaxiong" and ev["spawn"] == hidden and g.gates.has(Vector2i(14, 14))])
	checks.append(["일기토·등장 만화가 있다", ev["comics"].all(func(f): return ComicBookViewer.exists(f))])
	# without breaking a gate the main pass is still open (half wall + ladder, breach)
	var d := {}
	var start := K.cell_of(g, "liubei")
	d[start] = true
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for dd in BattleGrid.DIRS:
			var n: Vector2i = c + dd
			if not d.has(n) and g.passable(n) and g.can_step(c, n):
				d[n] = true
				q.append(n)
	checks.append(["여포 reachable without breaking a gate", d.has(lb + Vector2i(0, 1)) or d.has(lb + Vector2i(1, 0))])
	K.report(checks)
	quit()
