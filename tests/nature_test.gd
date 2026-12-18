extends SceneTree
## 자연 환경 규칙: 때·날씨에 따른 사거리·이동·계책·불 번짐·공격 보정.
func _init() -> void:
	var n := Nature.new()
	var inf := BattleUnit.new()
	inf.move = 4
	var cav := BattleUnit.new()
	cav.move = 6
	var checks := []
	n.phase = "day"; n.weather = "clear"
	checks.append(["맑은 낮: 보정 없음", n.range_penalty() == 0 and n.move_of(inf) == 4 and n.tactic_mult("fire") == 1.0])
	n.phase = "night"
	checks.append(["밤: 사거리 -1, 기병 이동 -1", n.range_penalty() == 1 and n.move_of(cav) == 5 and n.move_of(inf) == 4])
	n.phase = "day"; n.weather = "snow"
	checks.append(["눈: 보병 -1, 기병 -2", n.move_of(inf) == 3 and n.move_of(cav) == 4])
	n.weather = "rain"
	checks.append(["비: 화계 0.5, 낙뢰 1.3, 불 번짐 0.3", n.tactic_mult("fire") == 0.5 and n.tactic_mult("thunder") == 1.3 and is_equal_approx(n.burn_mult(), 0.3)])
	n.weather = "typhoon"
	checks.append(["태풍: 불 안 번짐, 화계 0.3, 수계 1.5, 이동 -1, 사거리 -1", n.burn_mult() == 0.0 and n.tactic_mult("fire") == 0.3 and n.tactic_mult("water") == 1.5 and n.move_of(inf) == 3 and n.range_penalty() == 1])
	n.weather = "heat"
	checks.append(["폭염: 불 번짐 1.8, 화계 1.4, 보병 공격 0.9", is_equal_approx(n.burn_mult(), 1.8) and n.tactic_mult("fire") == 1.4 and is_equal_approx(n.atk_mult(inf), 0.9)])
	n.weather = "sandstorm"
	checks.append(["황사: 사거리 -1, 이동 -1, 낙석 1.2", n.range_penalty() == 1 and n.move_of(inf) == 3 and n.tactic_mult("rock") == 1.2])
	n.weather = "clear"
	inf.set_meta("locust", true)
	checks.append(["메뚜기떼: 공격 0.7", is_equal_approx(n.atk_mult(inf), 0.7)])
	checks.append(["이동 최소 2", (func(): var u := BattleUnit.new(); u.move = 2; n.weather = "snow"; return n.move_of(u) == 2).call()])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
