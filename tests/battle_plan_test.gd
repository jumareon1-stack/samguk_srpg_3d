extends SceneTree
## 계책이 전투의 시작을 실제로 바꾸는가 (적벽): 자리·바람·불·증원·저장.


func _init() -> void:
	_run()


func _battle(plan: String) -> Node:
	var b = load("res://scenes/battle.tscn").instantiate()
	b.set("_args", {"map": "chibi", "plan": plan})
	root.add_child(b)
	for i in 20:
		await process_frame
	return b


func _run() -> void:
	var checks := []
	var burnt := {}
	for plan in ["wait,three,ambush", "feint,west,raid", "chain,east,join"]:
		var b = await _battle(plan)
		Engine.time_scale = 20.0
		match plan:
			"wait,three,ambush":
				checks.append(["정석: 맵 그대로", b._unit_by_id("huanggai").cell == Vector2i(25, 30) and b._reserve.has("zhaoyun")])
			"feint,west,raid":
				checks.append(["고육계: 황개가 앞에", b._unit_by_id("huanggai").cell == Vector2i(26, 22)])
				checks.append(["서쪽: 주유", b._unit_by_id("zhouyu").cell == Vector2i(12, 31)])
				b.turn = 5
				await b._turn_events()
				checks.append(["5턴: 조운이 나온다", b._unit_by_id("zhaoyun") != null])
			"chain,east,join":
				checks.append(["합류: 조운이 처음부터", b._unit_by_id("zhaoyun") != null and not b._reserve.has("zhaoyun")])
				checks.append(["연환계: 5턴 동남풍", int(b.grid.rules["wind_turn"]) == 5 and String(b.grid.objective).begins_with("5턴")])
		for t in range(1, 8):
			b.turn = t
			await b.land.fire_phase()
		burnt[plan] = (b.land.fire.keys() + b.land.burnt.keys()).filter(func(c): return b.grid.tile(c).has("flammable")).size()
		b.queue_free()
		await process_frame
	Engine.time_scale = 1.0
	checks.append(["7턴까지 탄 배: 정석 < 고육계, 정석 < 연환계 %s" % str(burnt.values()), burnt["wait,three,ambush"] < burnt["feint,west,raid"] and burnt["wait,three,ambush"] < burnt["chain,east,join"]])
	var c = root.get_node("Campaign")
	c.start("liubei")
	c.plans["chibi"] = ["feint", "west", "raid"]
	c.save("plan_test")
	c.start("liubei")
	checks.append(["새로 시작하면 비운다", c.plans.is_empty()])
	c.load_save("liubei", "plan_test")
	checks.append(["저장에 남는다", c.plans.get("chibi", []) == ["feint", "west", "raid"]])
	var fails := 0
	for k in checks:
		print(("OK   " if k[1] else "FAIL ") + k[0])
		if not k[1]: fails += 1
	print("fails=%d" % fails)
	quit()
