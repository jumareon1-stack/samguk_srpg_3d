extends SceneTree
## 탁현 의용군 (유비전 1장): small map, 정원지 is the win target and reachable from the village; the stream
## blocks except at its two bridges and its dry east end; 유비 loses the battle if he falls.
const K = preload("res://tests/liubei_map_check.gd")


func _init() -> void:
	var g := BattleGrid.load_map("res://data/maps/zhuo_yt.json")
	var boss := K.cell_of(g, "chengyuanzhi")
	var checks := K.basic(g, [boss])
	checks.append(["small map", g.cols * g.rows <= 22 * 18])
	checks.append(["win = defeat 정원지", String(g.rules["win"][0]["type"]) == "defeat" and g.rules["win"][0]["ids"] == ["chengyuanzhi"]])
	checks.append(["lose = 유비 falls", g.rules["lose"][0]["ids"] == ["liubei"]])
	var crossings := 0
	for c in g.cols:
		if g.passable(Vector2i(c, 8)):
			crossings += 1
	checks.append(["stream crossable at bridges + dry east end only", crossings == 2 + (g.cols - 17)])
	var n_p := 0
	var n_e := 0
	for u in g.units:
		if u["side"] == "player": n_p += 1
		else: n_e += 1
	checks.append(["6 player units vs 4 enemies", n_p == 6 and n_e == 4])
	K.report(checks)
	quit()
