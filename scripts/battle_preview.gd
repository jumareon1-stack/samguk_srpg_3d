class_name BattlePreview
## 실행 인자로 전투의 한 장면을 만들어 보거나 찍는다 (화면 확인용). 인자 목록은 docs/전투맵.md 「실행 인자」.


static func run(battle: Battle) -> void:
	if battle._args.has("event"):
		for i in int(battle._args["event"]):
			battle._events_done[i] = true
			await battle._run_event(battle.grid.events[i])
		await battle.get_tree().create_timer(2.0).timeout
	if battle._args.has("sim"):
		for i in int(battle._args["sim"]):
			battle.turn += 1
			await battle._nature.round_start(battle.turn)
			await battle.land.fire_phase()
		battle._refresh_ui()
	if battle._args.has("disaster"):
		var dd := {"type": String(battle._args["disaster"])}
		if battle._args.has("at"):
			var aa := String(battle._args["at"]).split(",")
			dd["at"] = [int(aa[0]), int(aa[1])]
			dd["from"] = dd["at"]
			dd["cells"] = [dd["at"]]
		await battle._nature._disaster(dd)
		for i in int(battle._args.get("after", 0)):
			battle.turn += 1
			await battle._nature._ongoing()
			await battle.land.fire_phase()
		battle._refresh_ui()
		print("NATURE fire=%d rubble=%d deluge=%d eaten=%d weather=%s" % [battle.land.fire.size(), battle.land.rubble.size(), battle._nature.deluge.size(), battle._nature.eaten.size(), battle.weather])
	if battle._args.has("burn"):
		battle.turn = maxi(int(battle.grid.rules.get("wind_turn", 1)), 1)
		for i in int(battle._args["burn"]):
			await battle.land.fire_phase()
			battle.turn += 1
		battle.turn -= 1
		battle._refresh_ui()
	if battle._args.has("tactic"):
		for spec in String(battle._args["tactic"]).split(","):
			var f := spec.split(":")
			var tc := Vector2i(int(f[1]), int(f[2]))
			var by: BattleUnit = null
			var fcell := Vector2i(-1, -1)
			if f.size() > 4:   # 그 칸의 부대가 시전
				fcell = Vector2i(int(f[3]), int(f[4]))
				by = battle._unit_at(fcell)
			if battle._args.has("caster"):
				for u in battle.units:
					if u.display_name == String(battle._args["caster"]):
						by = u
						fcell = u.cell
			var from := by.position + Vector3(0, 0.7, 0) if by else \
				(battle.grid.world_pos(fcell) + Vector3(0, 0.7, 0) if fcell.x >= 0 else battle.grid.world_pos(tc) + Vector3(-1.5, 1.6, 1.5))
			if battle._args.has("tshot"):   # 연출 중간을 시간마다 찍는다
				await battle.get_tree().create_timer(1.0).timeout
				Engine.time_scale = float(battle._args.get("slow", "0.35"))
				var done := [false]
				var run := func():
					await battle.tactics.cast(f[0], tc, from, by, fcell)
					done[0] = true
				run.call()
				var el := 0.0
				var times := String(battle._args["tshot"]).split(";")
				var base := String(battle._args.get("shot", "user://t.png")).get_basename()
				for i in times.size():
					while el < float(times[i]):
						await battle.get_tree().process_frame
						el += battle.get_process_delta_time()
					battle._save_shot("%s_%s_%d.png" % [base, f[0], i])
				Engine.time_scale = 1.0
				while not done[0]:
					await battle.get_tree().process_frame
			else:
				await battle.tactics.cast(f[0], tc, from, by, fcell)
		for i in int(battle._args.get("turns", 0)):
			await battle.land.fire_phase()
			var walls := battle.land.walls({})
			var ash := 0
			for bc in battle.land.burnt:
				if String(battle.grid.tile(bc)["type"]) == "ash" and int(battle.grid.tile(bc)["cost"]) == 1 and float(battle.grid.tile(bc)["defense"]) == 0.0:
					ash += 1
			print("tactic turn %d: big=%d small=%d burnt=%d ash_flat=%d" % [i + 1, walls.size(), battle.land.fire.size() - walls.size(), battle.land.burnt.size(), ash])
	if battle._args.has("strike"):
		await _strike(battle, String(battle._args["strike"]), String(battle._args.get("shot", "")))
		battle.get_tree().quit()
		return
	if battle._args.has("replay"):   # 행동 로그 재생 (scripts/battle_replay.gd)
		BattleReplay.start(battle)
		return
	if battle._args.has("autoplay"):   # 양군 모두 AI — 전투 시뮬레이션
		battle.auto.run.call()
		return
	var cpn := battle.get_node_or_null("/root/Campaign")
	if cpn and cpn.active and (battle._args.has("autowin") or battle._args.has("autolose")):
		print("[CAMPAIGN] battle %s loaded: %d units" % [battle.grid.map_name, battle.units.size()])
		await battle.get_tree().create_timer(3.0).timeout
		battle._save_shot(String(battle._args.get("wshot", "user://cpn.png")).get_basename() + "_battle_%s.png" % cpn.battle_map)
		battle._game_over("시험: 자동 %s" % ("승리" if battle._args.has("autowin") else "패배"), battle._args.has("autowin"))
		return
	if battle._args.has("demo"):
		_demo(battle)
	elif battle._args.has("shot"):
		if battle._args.has("select"):
			for u in battle.units:
				if u.display_name == String(battle._args["select"]):
					battle._select(u)
		if battle._args.has("hover"):
			for u in battle.units:
				if u.display_name == String(battle._args["hover"]):
					battle.card.show(u)
		await battle.get_tree().create_timer(2.5).timeout
		battle._save_shot(battle._args["shot"])
		battle.get_tree().quit()


## 그 장수를 가장 가까운 적 곁에 세워 한 번 치게 하고, 들어갈 때·맞을 때·물러날 때를 <shot>_0/1/2.png 로 찍는다.
static func _strike(battle: Battle, who: String, shot: String) -> void:
	var a: BattleUnit = null
	for u in battle.units:
		if u.display_name == who:
			a = u
	if a == null:
		return
	var t: BattleUnit = null
	for u in battle.units:
		if u.side != a.side and u.hp > 0 and (t == null or BattleGrid.manhattan(u.cell, a.cell) < BattleGrid.manhattan(t.cell, a.cell)):
			t = u
	var ranged := a.attack_range >= 2
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var c: Vector2i = t.cell + d * (2 if ranged else 1)
		if battle.grid.passable(c) and battle._unit_at(c) == null:
			a.cell = c
			a.position = battle.grid.world_pos(c)
			if a.block:
				a.block.snap()
			break
	battle._pivot.position = (a.position + t.position) * 0.5 * Vector3(1, 0, 1)
	battle._zoom = float(battle._args.get("zoom", 5.0))
	a.face_cell(battle.grid, t.cell)
	t.face_cell(battle.grid, a.cell)
	await battle.get_tree().create_timer(1.5).timeout
	if shot == "":
		await battle._strike(a, t, battle._damage(a, t), 1.0, battle._args.has("crit"))
		return
	var base := shot.get_basename()
	var times := [0.55, 1.0, 2.2] if not ranged else [0.5, 1.2, 2.0]
	var tree := battle.get_tree()
	if not ranged:
		battle._slowmo = 0.15
		Engine.time_scale = battle._slowmo
	battle._strike(a, t, battle._damage(a, t), 1.0, battle._args.has("crit"))
	var t0 := Time.get_ticks_msec()
	for i in times.size():
		while (Time.get_ticks_msec() - t0) / 1000.0 < times[i]:
			await tree.process_frame
		battle._save_shot("%s_%d.png" % [base, i])
	await tree.create_timer(1.0, true, false, true).timeout


## 하후돈을 골라 가까운 적을 치고 차례를 넘긴다 (영천 대평원).
static func _demo(battle: Battle) -> void:
	await battle.get_tree().create_timer(1.5).timeout
	var xhd: BattleUnit = battle.units.filter(func(x): return x.id == "xiahoudun")[0]
	battle._select(xhd)
	await battle.get_tree().create_timer(1.2).timeout
	if battle._args.has("shot"):
		battle._save_shot(battle._args["shot"].get_basename() + "_range.png")
	if not battle.attack_cells.is_empty():
		await battle._attack_from_here_or_move(battle.attack_cells[0])
	await battle.get_tree().create_timer(0.5).timeout
	if battle._args.has("shot"):
		battle._save_shot(battle._args["shot"].get_basename() + "_attack.png")
	if battle.state == battle.State.PLAYER_SELECT:
		await battle._end_player_turn()
	await battle.get_tree().create_timer(1.0).timeout
	if battle._args.has("shot"):
		battle._save_shot(battle._args["shot"])
	if not battle._args.has("quit"):
		battle.get_tree().quit()
