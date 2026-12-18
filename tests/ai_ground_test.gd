extends SceneTree
## 적군 AI 지형 전술 (AIGround, docs/적AI.md 13장): 도하 유인·합공과 성문 출격.
## 실행: godot --headless --path . --script tests/ai_ground_test.gd

const MAP := "user://ai_ground_test_map.json"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _battle(rows: Array, structures: Array, rules := {}) -> Node:
	var d := {"name": "지형 전술 시험", "cols": String(rows[0]).length(), "rows": rows.size(),
		"field": {"legend": {"g": ["grass", 0.0], "r": ["river", -0.3], "M": ["mountain", 0.9]}, "rows": rows}, "structures": structures, "units": []}
	var f := FileAccess.open(MAP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var b: Node = load("res://scripts/battle.gd").new()
	b.grid = BattleGrid.load_map(MAP)
	b.grid.rules = rules
	return b


func _u(b: Node, id: String, side: String, troop: String, cell: Vector2i, extra := {}) -> BattleUnit:
	var d := {"id": id, "name": id, "side": side, "troop": troop, "tile": [cell.x, cell.y], "hp": 100, "atk": 30}
	d.merge(extra, true)
	var u := BattleUnit.new()
	u.id = id
	u.display_name = id
	u.side = side
	u.cell = cell
	u.troop = troop
	u.is_boss = bool(extra.get("boss", false))
	u.max_hp = int(d["hp"])
	u.atk = int(d["atk"])
	TroopRules.apply_unit(u, d)
	u.hp = u.max_hp
	b.units.append(u)
	b.grid.units.append(d)
	return u


func _init() -> void:
	_lure()
	_gate()
	_maps()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


## 차례대로 움직여 본다 (장면 없이 자리만).
func _play(ai: EnemyAI, us: Array) -> Dictionary:
	var go := {}
	for u in us:
		var d: Dictionary = ai.decide(u)
		u.cell = d["stop"]
		go[u.id] = d
	return go


func _lure() -> void:
	var rows := []
	for y in 13:
		rows.append("g".repeat(10) + "r" + "g".repeat(11))
	var b := _battle(rows, [{"kind": "bridge", "cell": [10, 6]}])
	var es: Array = []
	for i in 4:
		es.append(_u(b, "e%d" % i, "enemy", "spear", Vector2i(12 + i % 2, 5 + i)))
	var p1 := _u(b, "p1", "player", "spear", Vector2i(4, 6))
	_u(b, "p2", "player", "spear", Vector2i(4, 7))
	_u(b, "p3", "player", "spear", Vector2i(3, 6))
	b.grid.rules = {"ai": {"groups": [{"id": "bank", "units": ["e0", "e1", "e2", "e3"], "order": "guard", "target": [11, 4, 15, 9]}]}}
	var ai := EnemyAI.new(b)
	ai.P = AIRules.merged(ai.P, {"crossing": {"base": 5.0}})
	check(ai.ground.crossings.size() == 1, "건널목을 찾는다 (%d)" % ai.ground.crossings.size())
	_play(ai, es)
	var x: Dictionary = ai.ground.crossings[0]
	check(String(x["state"]) == "lure", "건너기 전: 유인")
	check(es.all(func(u): return u.cell.x >= 13), "물가를 비운다 %s" % str(es.map(func(u): return u.cell)))
	p1.cell = Vector2i(12, 6)
	b.turn += 1
	var go := _play(ai, es)
	check(String(x["state"]) == "pocket", "건너오면 합공으로 바뀐다")
	var hit := es.filter(func(u): return BattleGrid.manhattan(u.cell, p1.cell) == 1)
	check(hit.size() >= 3, "건너온 부대를 %d부대가 에워싼다 %s" % [hit.size(), str(es.map(func(u): return u.cell))])
	check(es.any(func(u): return u.cell == Vector2i(11, 6)), "하나는 물가를 막아 뒤를 끊는다")
	check(es.all(func(u): return u.cell.x >= 11), "건너편까지 쫓아가지 않는다")
	check(es.any(func(u): return u.id in go and ai.best_attack(u, u.cell)[1] == p1), "건너온 부대를 친다")
	p1.hp = 0
	b.turn += 1
	_play(ai, es)
	check(String(x["state"]) in ["lure", ""], "쓰러뜨리면 다시 물러난다 (%s)" % x["state"])
	# 아무도 안 건너오면 유인을 거둔다
	for i in 5:
		b.turn += 1
		_play(ai, es)
	check(String(x["state"]) == "", "걸려들지 않으면 본래 임무로")
	# 달리는 장수를 막는 맵에서는 끌어들이지 않는다
	b.grid.rules = {"win": [{"type": "reach", "rect": [18, 0, 21, 12], "ids": ["p2"]}], "ai": b.grid.rules["ai"]}
	var ai2 := EnemyAI.new(b)
	ai2.P = AIRules.merged(ai2.P, {"crossing": {"base": 5.0}})
	ai2.objective["block"] = {"ids": ["p2"], "rect": [18, 0, 21, 12]}
	ai2.plan_phase()
	check(ai2.ground.crossings.all(func(c): return String(c["state"]) == ""), "건너면 지는 맵에서는 유인하지 않는다")


func _gate() -> void:
	# 북쪽 성(산으로 막힌 벽) — 성문 (6,5) 하나
	var rows := []
	for y in 14:
		rows.append("MMMMMMgMMMMMM" if y == 5 else "ggggggggggggg")
	var gate := [{"kind": "gate_closed", "cell": [6, 5]}]
	var mk := func(foe_hp: int, n_foes: int) -> Array:
		var b := _battle(rows, gate)
		var es: Array = [_u(b, "g0", "enemy", "spear", Vector2i(6, 4)), _u(b, "g1", "enemy", "spear", Vector2i(5, 3)), _u(b, "g2", "enemy", "heavy", Vector2i(7, 3))]
		_u(b, "lord", "enemy", "spear", Vector2i(6, 1), {"boss": true})
		var ps: Array = []
		for i in n_foes:
			ps.append(_u(b, "p%d" % i, "player", "spear", Vector2i(6 - (i % 3), 6 + i / 3), {"hp": foe_hp}))
		b.grid.rules = {"ai": {"groups": [{"id": "in", "units": ["g0", "g1", "g2"], "order": "guard", "target": [3, 1, 9, 4]}, {"id": "hq", "units": ["lord"], "order": "guard"}]}}
		return [b, es, ps]
	var a: Array = mk.call(60, 1)
	var ai := EnemyAI.new(a[0])
	ai.P = AIRules.merged(ai.P, {"sally_stall": 99})
	a[0].grid.gates[Vector2i(6, 5)]["hp"] = 150
	ai.plan_phase()
	_play(ai, a[1])
	var out: Array = a[1].filter(func(u): return u.cell.y > 5)
	check(out.is_empty(), "성문 앞을 적이 막고 서면 나갈 길이 없다")
	a[2][0].cell = Vector2i(6, 7)
	a[0].turn += 1
	_play(ai, a[1])
	out = a[1].filter(func(u): return u.cell.y > 5)
	check(out.size() >= 1 and out.size() <= 2, "외따로 붙은 적: 성문을 열고 %d부대가 나선다" % out.size())
	check(a[1].any(func(u): return u.cell.y < 5), "성안에도 남긴다")
	check(a[1].all(func(u): return u.cell != Vector2i(6, 5)), "문간에 서지 않는다")
	check(a[0].grid.gates.has(Vector2i(6, 5)) and not a[0].grid.passable(Vector2i(6, 5)), "아군에게 성문은 여전히 닫혀 있다")
	a[2][0].cell = Vector2i(0, 13)
	a[0].turn += 1
	_play(ai, a[1])
	a[0].turn += 1
	_play(ai, a[1])
	check(a[1].all(func(u): return u.cell.y < 5), "적이 없으면 성안으로 돌아간다 %s" % str(a[1].map(func(u): return u.cell)))
	check(ai.ground.parties.is_empty(), "돌아오면 출격대를 푼다")
	var c: Array = mk.call(150, 9)
	for i in 9:
		c[2][i].cell = Vector2i(2 + i, 7)
	var ai2 := EnemyAI.new(c[0])
	ai2.plan_phase()
	_play(ai2, c[1])
	check(c[1].all(func(u): return u.cell.y < 5), "적이 훨씬 많으면 성문을 열지 않는다")
	var h: Array = mk.call(100, 5)
	for i in 5:
		h[2][i].cell = Vector2i(4 + i, 8)
	h[2][2].cell = Vector2i(6, 7)
	h[2][2].hp = 12
	var ai4 := EnemyAI.new(h[0])
	ai4.plan_phase()
	_play(ai4, h[1])
	check(h[1].any(func(u): return u.cell.y > 5), "성문 앞의 다친 적은 나가서 끝낸다")
	var e: Array = mk.call(60, 1)
	e[2][0].cell = Vector2i(6, 7)
	e[0].set_meta("ai_level", 0)
	var ai3 := EnemyAI.new(e[0])
	ai3.plan_phase()
	_play(ai3, e[1])
	check(e[1].all(func(u): return u.cell.y < 5), "입문 난이도에서는 출격하지 않는다")


## 실제 맵: 건널목이 엉뚱하게 잡히지 않는지, 성문마다 안팎이 갈리는지.
func _maps() -> void:
	for m in ["zhuo_yt", "hulao_liubei", "changban", "luocheng", "ye_final", "xuchang_siege", "dingjun_mountain", "fancheng_flood", "jianye_final", "chibi", "xiapi_defense", "changsha"]:
		var b: Node = load("res://scripts/battle.gd").new()
		b.grid = BattleGrid.load_map("res://data/maps/%s.json" % m)
		for d in b.grid.units:
			if not d.get("hidden", false):
				_u2(b, d)
		var ai := EnemyAI.new(b)
		ai.plan_phase()
		var open: Dictionary = ai.ground._walk(ai._foes.map(func(f): return f.cell))
		var gs := {}
		for c in b.grid.gates:
			gs[int(b.grid.gates[c]["index"])] = [c, ai.ground._gate_sides(b.grid.gates[c]["cells"], open).size() == 2]
		print("MAP %s 건널목 %s 성문 %s" % [m, str(ai.ground.crossings.map(func(x): return x["cells"].keys())), str(gs.values())])
		if m in ["hulao_liubei", "luocheng", "ye_final", "jianye_final"]:
			check(gs.values().any(func(v): return v[1]), "%s: 성문의 안팎을 안다" % m)
		if m in ["zhuo_yt", "hulao_liubei", "luocheng", "ye_final"]:
			check(not ai.ground.crossings.is_empty(), "%s: 다리를 건널목으로 안다" % m)


func _u2(b: Node, d: Dictionary) -> void:
	var u := BattleUnit.new()
	u.id = String(d["id"])
	u.display_name = String(d["name"])
	u.side = String(d["side"])
	u.cell = Vector2i(int(d["tile"][0]), int(d["tile"][1]))
	u.troop = TroopBlock.troop_for(d)
	u.max_hp = int(d.get("hp", 100))
	u.atk = int(d.get("atk", 30))
	u.is_boss = bool(d.get("boss", false))
	TroopRules.apply_unit(u, d)
	u.hp = u.max_hp
	b.units.append(u)
