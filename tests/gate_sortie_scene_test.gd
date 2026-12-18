extends SceneTree
## 실제 전투 장면(장사 공략)에서 성문 출격: 문짝이 열려 보이고, 규칙으로는 닫힌 채이며, 적 차례가 끝나면 닫힌다.
## 실행: godot --headless --path . --script tests/gate_sortie_scene_test.gd [-- --shots=<폴더>]  (창 모드면 화면을 찍는다)

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run()


func _shot(b: Node, n: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			for i in 20:
				await process_frame
			b._save_shot(a.trim_prefix("--shots=") + "/" + n + ".png")


func _run() -> void:
	var b: Node = load("res://scenes/battle.tscn").instantiate()
	b.map_path = "res://data/maps/changsha.json"
	root.add_child(b)
	for i in 10:
		await process_frame
	var g := Vector2i(16, 15)
	var node := "%s_16_15" % b.grid.structures[int(b.grid.gates[g]["index"])]["kind"]
	var shut: Node3D = b._structs.get_node(node)
	var foe_u = null
	for u in b.units:
		if u.side == "player":
			if foe_u == null:
				foe_u = u
			else:
				u.hp = 0                                    # 성문 앞에 한 부대만 남긴다
				u.visible = false
	foe_u.cell = g + Vector2i(0, 2)
	foe_u.position = b.grid.world_pos(foe_u.cell)
	foe_u.hp = 60
	b._pivot.position = b.grid.world_pos(g)
	await _shot(b, "1_closed")
	b._ai = EnemyAI.new(b)
	b._ai.plan_phase()
	var out: Array = b.units.filter(func(u): return String(b._ai.ground.role(u).get("order", "")) == "sortie")
	check(not out.is_empty(), "출격대 %s" % str(out.map(func(u): return u.display_name)))
	for u in out:
		await b._enemy_act(u)
	check(out.any(func(u): return u.cell.y > g.y), "성문 밖으로 나갔다 %s" % str(out.map(func(u): return u.cell)))
	check(not shut.visible and b._swung.size() == 1, "문짝이 열려 보인다")
	check(b.grid.gates.has(g) and not b.grid.passable(g), "아군에게는 닫힌 성문이다")
	await _shot(b, "2_open")
	b.shut_gates()
	await process_frame
	check(shut.visible and b._swung.is_empty() and b._structs.get_node(node) == shut, "차례가 끝나면 닫힌다")
	await _shot(b, "3_shut")
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
