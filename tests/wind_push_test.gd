extends SceneTree
## 바람(불의 방향)과 언덕 밀치기(추락 피해). docs/전투맵.md "바람"·"밀치기와 추락".
## 실행: godot --headless --path . --script tests/wind_push_test.gd

const MAP := "user://wind_push_test_map.json"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _battle(rows: Array, structures := [], rules := {}) -> Node:
	var d := {"name": "바람 시험", "cols": String(rows[0]).length(), "rows": rows.size(), "structures": structures, "units": [],
		"field": {"legend": {"g": ["grass", 0.0], "h": ["hill", 0.3], "H": ["hill_high", 0.6], "r": ["river", -0.3], "W": ["plateau", 1.6], "M": ["mountain", 0.9]}, "rows": rows}}
	var f := FileAccess.open(MAP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var b: Node = load("res://scripts/battle.gd").new()
	b.grid = BattleGrid.load_map(MAP)
	b.grid.rules = rules
	return b


func _u(b: Node, id: String, side: String, cell: Vector2i, troop := "spear") -> BattleUnit:
	var d := {"id": id, "name": id, "side": side, "troop": troop, "tile": [cell.x, cell.y], "hp": 100, "atk": 30}
	var u := BattleUnit.new()
	u.id = id
	u.display_name = id
	u.side = side
	u.cell = cell
	u.troop = troop
	u.max_hp = 100
	u.atk = 30
	TroopRules.apply_unit(u, d)
	u.max_hp = 100
	u.hp = 100
	b.units.append(u)
	b.grid.units.append(d)
	return u


func _init() -> void:
	_wind()
	_fire()
	_push()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _wind() -> void:
	var w := Wind.new()
	check(w.mult(Vector2i(1, 0)) == 1.0, "바람이 없으면 사방이 같다")
	w.set_now("SE", 2)
	check(w.to() == Vector2i(-1, -1) and w.label() == "동남풍 · 강함", "동남풍은 북서쪽으로 분다")
	check(w.mult(Vector2i(0, -1)) > 1.5 and w.mult(Vector2i(-1, 0)) > 1.5 and w.mult(Vector2i(0, 1)) < 0.4, "북·서로 잘 번지고 남으로는 거의 안 번진다")
	check(w.ember_step() == Vector2i(-1, -1), "비낀 강풍의 불씨는 대각선")
	w.set_now("W", 1)
	check(w.mult(Vector2i(1, 0)) > 1.0 and w.mult(Vector2i(-1, 0)) < 0.5 and w.ember_step() == Vector2i.ZERO, "약한 서풍: 동으로, 불씨는 없다")
	for yaw in [0.0, PI / 2]:
		var a := WindView.screen_angle(Vector2i(1, 0), yaw)
		check(absf(angle_difference(a, 0.0 if yaw == 0.0 else PI / 2)) < 0.01, "화살표가 시점을 따라 돈다 (%.0f° → %.0f°)" % [rad_to_deg(yaw), rad_to_deg(a)])
	var b := _battle(["ggg", "ggg"])
	b.rng.seed = 7
	b.land.wind.setup(b)
	var seen := {}
	var warned := true
	for t in range(2, 40):
		var was: String = b.land.wind.label()
		var n: String = b.land.wind.notice()
		b.land.wind.round_end(t)
		if b.land.wind.label() != was:
			warned = warned and n != ""
			seen[b.land.wind.label()] = true
	check(seen.size() >= 4 and warned, "바람은 바뀌고, 늘 한 턴 앞에 알린다 (%d가지)" % seen.size())
	b.grid.rules = {"wind": {"from": "NE", "strength": 1, "fixed": true}}
	b.land.wind = Wind.new()
	b.land.wind.setup(b)
	for t in range(2, 20):
		b.land.wind.round_end(t)
	check(b.land.wind.label() == "북동풍 · 약함", "맵이 정한 바람은 그대로다")


func _fire() -> void:
	var rows := []
	for y in 9:
		rows.append("g".repeat(9))
	var b := _battle(rows)
	var l = b.land
	var c := Vector2i(4, 4)
	l.fire[c] = 0
	l.wind.set_now("W", 2)
	var east: float = l.catch_chance(c, Vector2i(1, 0))
	var west: float = l.catch_chance(c, Vector2i(-1, 0))
	check(east > 0.3 and west < 0.02, "강한 서풍: 동으로 %.2f, 서로 %.2f" % [east, west])
	check(l.fire_risk(Vector2i(5, 4)) == east and l.fire_risk(Vector2i(7, 4)) == 0.0, "불이 번져 올 칸을 안다")
	_limit()
	_fuel()
	# 화계는 바람 부는 쪽에 적이 있는 칸을 고른다
	var mage := _u(b, "m", "enemy", Vector2i(4, 7), "strategist")
	mage.tactics = ["fire"] as Array[String] if mage.tactics is Array[String] else ["fire"]
	_u(b, "p", "player", Vector2i(4, 5))
	l.fire.clear()
	var ai := EnemyAI.new(b)
	var best := ai.tactic_best(mage)
	check(String(best[1]) == "fire", "적 책사가 화계를 고른다 %s" % str(best))
	# 배: 바람을 거스르면 확실하지 않다
	var ch := BattleGrid.load_map("res://data/maps/chibi.json")
	var bc: Node = load("res://scripts/battle.gd").new()
	bc.grid = ch
	var pair := []
	for r in ch.rows:
		for q in ch.cols:
			var a := Vector2i(q, r)
			if pair.is_empty() and ch.tile(a).has("flammable") and r > 0 and ch.tile(a + Vector2i(0, -1)).has("flammable"):
				pair = [a, a + Vector2i(0, -1)]
	bc.land.wind.set_now("SE", 2)
	check(bc.land.catch_chance(pair[0], Vector2i(0, -1)) == 1.0 and bc.land.catch_chance(pair[1], Vector2i(0, 1)) == 0.5, "동남풍: 배에서 배로 북쪽은 반드시, 남쪽은 반")
	bc.land.wind.setup(bc)
	check(bc.land.wind.label() == "북서풍 · 약함" and bc.land.wind.fixed, "적벽은 북서풍으로 시작한다")


## 일반 지형은 작은 불이 곧 꺼지고, 땔감이 많은 곳만 큰불이 된다.
func _fuel() -> void:
	var g := BattleGrid.load_map("res://data/maps/bowang_fire.json")
	var b: Node = load("res://scripts/battle.gd").new()
	b.grid = g
	var seen := {}
	for y in g.rows:
		for x in g.cols:
			seen[String(g.tile(Vector2i(x, y))["type"])] = Vector2i(x, y)
	var l = b.land
	for t in ["grass", "meadow", "hill"]:
		l.fire[seen[t]] = l.first_age(seen[t])
		check(not l.is_big(seen[t]) and BattleLand.FIRE_LIFE - int(l.fire[seen[t]]) == 1, "%s: 작은 불, 1턴" % t)
	for t in ["forest", "reed_bank"]:
		l.fire[seen[t]] = l.first_age(seen[t])
		check(l.is_big(seen[t]) and int(l.fire[seen[t]]) == 0, "%s: 큰불" % t)


## 끝없는 풀밭에서 강풍에 불을 놓아도 한도까지만 번지고 꺼진다.
func _limit() -> void:
	var rows := []
	for y in 25:
		rows.append("g".repeat(40))
	var far := 0
	var all := 0
	for sd in 12:
		var b := _battle(rows)
		var l = b.land
		l.wind.set_now("W", 2)
		b.rng.seed = sd
		var o := Vector2i(8, 12)
		l.fire[o] = 0
		l.gen[o] = 0
		for t in 30:                                    # fire_phase 의 번짐만 (장면 없이)
			var add := {}
			for c in l.fire.keys():
				if l.is_big(c):
					for d in BattleGrid.DIRS:
						var n: Vector2i = c + d
						if b.grid.in_bounds(n) and not l.fire.has(n) and not l.burnt.has(n) and b.rng.randf() < l.catch_chance(c, d) * 3.0:
							add[n] = int(l.gen[c]) + 1
				l.fire[c] += 1
				if l.fire[c] >= BattleLand.FIRE_LIFE:
					l.fire.erase(c)
					l.burnt[c] = true
			for n in add:
				l.fire[n] = 0
				l.gen[n] = add[n]
		check(l.fire.is_empty(), "불이 꺼졌다 (씨앗 %d, %d칸)" % [sd, l.burnt.size()]) if sd == 0 else null
		for c in l.burnt:
			far = maxi(far, BattleGrid.manhattan(c, o))
		all = maxi(all, l.burnt.size())
	check(far == 5, "강풍에도 처음 붙은 자리에서 5걸음까지만 (가장 멀리 %d, 가장 많이 %d칸)" % [far, all])


func _push() -> void:
	# 서쪽에서 동쪽으로 민다
	var b := _battle(["gHgggg", "gggHgg", "gWgggg", "ggWggg", "ghgggg"])
	var u := _u(b, "u", "player", Vector2i(0, 0))
	var t := _u(b, "t", "enemy", Vector2i(1, 0))
	var e := Vector2i(1, 0)
	var p := SkillFX.push_path(b, t, e, 1)
	check(p["cells"].size() == 2 and is_equal_approx(p["drop"], 0.6), "높은 언덕에서 밀면 한 칸 더 구른다 %s" % str(p))
	check(SkillFX.fall_damage(t, 0.3) == 8 and SkillFX.fall_damage(t, 0.95) == 20 and SkillFX.fall_damage(t, 3.0) == 25 and SkillFX.fall_damage(t, 0.1) == 0, "추락 피해: 언덕 8, 성벽 20, 상한 25 (HP 100)")
	t.cell = Vector2i(2, 1)
	u.cell = Vector2i(1, 1)
	check(SkillFX.push_path(b, t, e, 1)["cells"].is_empty() and not SkillFX.push_path(b, t, e, 1)["blocked"], "오르막으로는 한 칸 힘으로 못 민다")
	check(SkillFX.push_path(b, t, e, 2)["cells"] == [Vector2i(3, 1)], "두 칸 힘이면 한 칸 올라간다")
	t.cell = Vector2i(1, 3)
	var wall := SkillFX.push_path(b, t, e, 2)
	check(wall["cells"].is_empty() and wall["blocked"], "성벽 같은 턱은 벽이다 (밀려 올라가지 않는다)")
	t.cell = Vector2i(1, 2)
	u.cell = Vector2i(0, 2)
	var pv := SkillFX.push_preview(b, u, t, {"type": "knockback", "cells": 1, "collide": 0.15})
	check(int(pv["fall"]) == 25 and pv["cells"].size() == 2, "높은 곳에서 떨어진다 %s" % str(pv))
	# AI: 같은 적이라도 언덕 위에 있으면 밀치기의 값이 크다
	t.cell = Vector2i(1, 4)
	u.cell = Vector2i(0, 4)
	var hill := SkillAI._push_value(b, u, [t], {"type": "knockback", "cells": 1}, 30.0)
	t.cell = Vector2i(4, 4)
	u.cell = Vector2i(3, 4)
	check(hill > 0.2 and SkillAI._push_value(b, u, [t], {"type": "knockback", "cells": 1}, 30.0) == 0.0, "AI 는 언덕 위의 적을 미는 것을 높이 친다 (%.2f)" % hill)
	# 실제로 쓰면
	t.cell = Vector2i(1, 0)
	u.cell = Vector2i(0, 0)
	SkillFX._push(b, u, t, 1, false, 0.0, "dash")
	check(t.cell == Vector2i(3, 0) and t.hp == 87, "돌진: 자리와 피해가 예측과 같다 %s HP %d" % [t.cell, t.hp])
