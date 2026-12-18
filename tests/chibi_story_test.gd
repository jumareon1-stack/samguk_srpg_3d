extends SceneTree
## 적벽: 이야기의 고비마다 목표와 적의 명령이 바뀐다 (events 의 when · orders · objective).


func _init() -> void:
	_run()


func _run() -> void:
	var fails := 0
	for early in [false, true]:
		var b = load("res://scenes/battle.tscn").instantiate()
		b.set("_args", {"map": "chibi"})
		root.add_child(b)
		for i in 30:
			await process_frame
		var ai: EnemyAI = b._enemy_ai()
		var checks := []
		checks.append(["시작: 동남풍을 기다린다", String(b.grid.objective).contains("동남풍을 기다")])
		b.turn = 4
		await b._turn_events()
		checks.append(["4턴: 화공", String(b.grid.objective).contains("불을 놓아") and b._new_goal])
		checks.append(["조조 본영은 아직 수비", ai.group("hq")["target"] == [20, 2, 28, 4] or ai.group("hq")["target"][0] == 20])
		b.turn = 5
		await b._turn_events()
		checks.append(["5턴: 선단이 멀쩡하면 그대로", String(b.grid.objective).contains("불을 놓아")])
		if early:                                  # 기함 선단이 무너지면 9턴을 기다리지 않는다
			ai.group("center")["ratio"] = 0.3
			b.turn = 6
		else:
			b.turn = 9
		await b._turn_events()
		checks.append(["조조를 쫓아라", String(b.grid.objective).contains("달아나는 조조")])
		checks.append(["조운이 길을 막는다", b.units.any(func(u): return u.id == "zhaoyun" and u.side == "player" and u.cell.x <= 8)])
		checks.append(["조조는 화용도로", int(ai.group("hq")["target"][0]) == 6])
		checks.append(["장료·서황은 조조 호위", String(ai.group("strike")["target"]) == "e0"])
		for c in checks:
			print(("OK   " if c[1] else "FAIL ") + c[0])
			if not c[1]: fails += 1
		b.queue_free()
		await process_frame
	print("fails=%d" % fails)
	quit()
