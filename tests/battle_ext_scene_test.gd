extends SceneTree
## 실제 전투 장면(battle.tscn, 탁현 맵)에서: 무르기(이동 뒤 공격 전 되돌리기, 턴마다 한 번), 전투 예측 창,
## 적 의도 켜기/끄기, 부대 카드 사기 줄. 실행: godot --headless --path . --script tests/battle_ext_scene_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run()


func _run() -> void:
	var b: Node = load("res://scenes/battle.tscn").instantiate()
	b.map_path = "res://data/maps/zhuo_yt.json"
	root.add_child(b)
	for i in 5:
		await process_frame
	check(b.ext != null and b.ext.forecast != null and b.ext.intents != null, "BattleExt 붙음 (예측 창·적 의도)")
	var gy: Node = null
	for u in b.units:
		if u.display_name == "관우":
			gy = u
	check(gy != null and gy.has_meta("morale"), "관우 사기 %d" % int(gy.get_meta("morale", -1)))
	b._select(gy)
	check(b.state == BattleExt.ST_MOVE and not b.move_cells.is_empty(), "관우 선택")
	# 예측 창: 닿는 적 위에 마우스
	var tc = null
	for c in b.attack_cells:
		var t = b._unit_at(c)
		if t and t.side == "enemy":
			tc = c
	if tc != null:
		b.ext.hover(tc)
		check(b.ext.forecast.visible and b.ext.forecast._label.text.contains("피해"), "예측 창: " + b.ext.forecast._label.text.replace("\n", " | "))
		b.ext.hover(null)
		check(not b.ext.forecast.visible, "적에서 벗어나면 닫힘")
	# 무르기
	var start: Vector2i = gy.cell
	var yaw: float = gy.rotation.y
	var dest: Vector2i = b.move_cells[0]
	for c in b.move_cells:
		if BattleGrid.manhattan(c, start) > BattleGrid.manhattan(dest, start):
			dest = c
	await b._do_move(gy, dest, true)
	check(gy.cell == dest and b.state == BattleExt.ST_ACTION, "이동 → 행동 고르기 (%s)" % str(dest))
	check(BattleExt.can_undo(b), "무르기 가능")
	b._undo_move()
	check(gy.cell == start and is_equal_approx(gy.rotation.y, yaw) and b.state == BattleExt.ST_MOVE and b.selected == gy, "무르기: 제자리·방향·다시 선택")
	check(int(gy.get_meta("moved", 0)) == 0, "이동 칸 수도 되돌림 (돌격 판정)")
	await b._do_move(gy, dest, true)
	check(not BattleExt.can_undo(b), "같은 턴 두 번째 무르기는 안 됨")
	b._cancel()
	check(gy.cell == dest, "우클릭(취소)도 더는 되돌리지 않는다")
	# 적 의도
	b.ext.toggle_intents()
	check(b.ext.intents.on and not b.ext.intents.intents.is_empty(), "적 의도 켬: %d개 (%s)" % [b.ext.intents.intents.size(), b.ext.intents.source])
	b.ext.toggle_intents()
	check(not b.ext.intents.on, "적 의도 끔")
	b.card.show(gy)
	check(b.card.body.text.contains("사기"), "부대 카드에 사기 줄")
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)
