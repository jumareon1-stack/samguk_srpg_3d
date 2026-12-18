extends SceneTree
## 사기·와해 (scripts/morale.gd): 시작값, 약화 배율, 와해 문턱(적은 항상, 아군은 명장만), 지휘관 전사, 포위·협공,
## 큰 피해·화계, 고무, 가장자리로 달아나기·전장 이탈, 전황·오라, 피해 계산(Forecast.raw_damage)에 사기 반영.
## 실행: godot --headless --path . --script tests/morale_test.gd

const MAP := "user://morale_test_map.json"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _battle(cols: int, rows: int, rules := {}) -> Node:
	var r := PackedStringArray()
	for y in rows:
		r.append("g".repeat(cols))
	var d := {"name": "사기 시험", "cols": cols, "rows": rows, "field": {"legend": {"g": ["grass", 0.0]}, "rows": r},
		"structures": [], "units": []}
	var f := FileAccess.open(MAP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var b: Node = load("res://scripts/battle.gd").new()
	b.grid = BattleGrid.load_map(MAP)
	b.grid.rules = rules
	return b


func _u(b: Node, id: String, side: String, troop: String, cell: Vector2i, extra := {}) -> BattleUnit:
	var d := {"id": id, "name": extra.get("name", id), "side": side, "troop": troop, "tile": [cell.x, cell.y]}
	d.merge(extra, true)
	var u := BattleUnit.new()
	u.id = id
	u.display_name = String(d["name"])
	u.side = side
	u.cell = cell
	u.troop = troop
	u.general = bool(extra.get("general", false))
	u.is_boss = bool(extra.get("boss", false))
	u.hold = u.is_boss
	TroopRules.apply_unit(u, d)
	u.hp = u.max_hp
	BattleExt.unit_built(b, u)
	b.units.append(u)
	return u


func _init() -> void:
	Difficulty.override = "normal"
	_start_values()
	_rout_rules()
	_events()
	_flight()
	_damage()
	_intents()
	Difficulty.override = ""
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _start_values() -> void:
	var b := _battle(12, 8)
	var gy := _u(b, "guanyu", "player", "cavalry", Vector2i(2, 2), {"name": "관우", "general": true})
	var foot := _u(b, "s1", "player", "spear", Vector2i(2, 4))
	check(Morale.get_m(gy) > Morale.get_m(foot), "관우(통솔·매력 높음) 사기 %d > 무명 창병 %d" % [Morale.get_m(gy), Morale.get_m(foot)])
	check(Morale.get_m(foot) >= 30.0 and Morale.get_m(gy) <= 95.0, "시작 사기는 30..95")
	foot.set_meta("morale", 30.0)
	check(Morale.atk_mult(foot) < 1.0 and Morale.taken_mult(foot) > 1.0, "사기 40 미만: 공격↓ 받는 피해↑ (%.2f / %.2f)" % [Morale.atk_mult(foot), Morale.taken_mult(foot)])
	foot.set_meta("morale", 60.0)
	check(is_equal_approx(Morale.atk_mult(foot), 1.0) and is_equal_approx(Morale.taken_mult(foot), 1.0), "보통 사기: 배율 없음")
	check(Morale.card_line(foot).contains("사기"), "부대 카드 사기 줄")


func _rout_rules() -> void:
	var b := _battle(12, 8)
	var e := _u(b, "e1", "enemy", "spear", Vector2i(6, 4))
	var p := _u(b, "p1", "player", "spear", Vector2i(2, 4))
	var boss := _u(b, "boss", "enemy", "spear", Vector2i(9, 4), {"boss": true})
	Morale.add(b, e, -100.0)
	check(Morale.is_routed(e), "적: 사기 20 미만 → 와해")
	Morale.add(b, p, -100.0)
	check(not Morale.is_routed(p) and Morale.get_m(p) < 20.0, "아군(보통 난이도): 사기는 떨어져도 와해하지 않는다")
	Morale.add(b, boss, -100.0)
	check(not Morale.is_routed(boss), "두목은 와해하지 않는다")
	Difficulty.override = "hard"
	p.set_meta("morale", 50.0)
	Morale.add(b, p, -100.0)
	check(Morale.is_routed(p), "명장: 아군도 와해")
	Difficulty.override = "normal"
	Morale.add(b, e, 40.0)
	check(not Morale.is_routed(e), "사기 35 이상으로 오르면 재집결")


func _events() -> void:
	var b := _battle(14, 9, {"win": [{"type": "defeat", "ids": ["chief"]}]})
	var chief := _u(b, "chief", "enemy", "spear", Vector2i(8, 4))
	var near := _u(b, "e_near", "enemy", "spear", Vector2i(9, 4))
	var far := _u(b, "e_far", "enemy", "spear", Vector2i(12, 8))
	var p := _u(b, "p1", "player", "spear", Vector2i(7, 4))
	check(Morale.is_chief(b, chief) and not Morale.is_chief(b, near), "승리 조건의 적장 = 지휘관")
	var m_near := Morale.get_m(near)
	var m_far := Morale.get_m(far)
	var m_p := Morale.get_m(p)
	chief.hp = 0
	Morale.on_death(b, chief, p)
	check(Morale.get_m(far) <= m_far - 28.0 + 0.01, "지휘관 전사: 먼 아군도 크게 (-%d)" % int(m_far - Morale.get_m(far)))
	check(Morale.get_m(near) < Morale.get_m(far), "곁에 있던 부대는 더 떨어진다")
	check(Morale.get_m(p) > m_p, "벤 쪽은 오른다 (+%d)" % int(Morale.get_m(p) - m_p))
	# 포위·협공
	var b2 := _battle(10, 10)
	var t := _u(b2, "t", "enemy", "spear", Vector2i(5, 5))
	_u(b2, "a", "player", "spear", Vector2i(4, 5))
	_u(b2, "c", "player", "spear", Vector2i(6, 5))
	check(Morale.surrounded(b2, t), "앞뒤 협공 = 포위")
	var b3 := _battle(10, 10)
	var t3 := _u(b3, "t", "enemy", "spear", Vector2i(5, 5))
	_u(b3, "a", "player", "spear", Vector2i(4, 5))
	_u(b3, "c", "player", "spear", Vector2i(5, 4))
	check(not Morale.surrounded(b3, t3), "직각 둘은 포위 아님")
	_u(b3, "d", "player", "spear", Vector2i(5, 6))
	check(Morale.surrounded(b3, t3), "인접 셋 = 포위")
	# 큰 피해·화계
	var m0 := Morale.get_m(t)
	Morale.on_hurt(b2, t, int(t.max_hp * 0.4), {"kind": "attack"})
	check(Morale.get_m(t) <= m0 - 12.0, "한 번에 큰 피해 + 포위 → 크게 떨어짐 (-%d)" % int(m0 - Morale.get_m(t)))
	var m1 := Morale.get_m(far)
	Morale.on_hurt(b, far, 1, {"kind": "tactic", "tactic": "fire"})
	check(Morale.get_m(far) < m1, "화계에 휩쓸리면 떨어진다")
	# 고무
	var b4 := _battle(10, 10)
	var cs := _u(b4, "cs", "player", "strategist", Vector2i(3, 3))
	var al := _u(b4, "al", "player", "spear", Vector2i(4, 3))
	Difficulty.override = "hard"
	Morale.add(b4, al, -100.0)
	check(Morale.is_routed(al), "(명장) 아군 와해")
	Morale.add(b4, al, 25.0)
	Morale.on_tactic(b4, cs, "rally", Vector2i(3, 3))
	check(not Morale.is_routed(al) and Morale.get_m(al) >= 35.0, "고무: 사기 +15, 재집결")
	Difficulty.override = "normal"
	# 전황·오라
	var b5 := _battle(16, 10)
	var lead := _u(b5, "zhangfei", "player", "cavalry", Vector2i(3, 3), {"name": "장비", "general": true})
	var sold := _u(b5, "s", "player", "spear", Vector2i(4, 3))
	_u(b5, "e", "enemy", "spear", Vector2i(15, 9))
	var ms := Morale.get_m(sold)
	Morale.round_start(b5, "player")
	check(Morale.get_m(sold) > ms, "통솔 높은 장수 곁 + 이기는 전황 + 숨 돌리기 → 오른다 (+%d)" % int(Morale.get_m(sold) - ms))
	check(lead.hp > 0, "(장수 그대로)")


func _flight() -> void:
	var b := _battle(14, 10)
	var e := _u(b, "e", "enemy", "spear", Vector2i(6, 5))
	_u(b, "p", "player", "spear", Vector2i(5, 5))
	var fd := Morale.flee_dest(b, e)
	var d0 := Morale._edge_dist(b, e.cell)
	var d1 := Morale._edge_dist(b, fd[0])
	check(d1 < d0, "와해한 부대는 가장자리 쪽으로 (%d → %d)" % [d0, d1])
	check(BattleGrid.manhattan(fd[0], Vector2i(5, 5)) > 1, "적에게서 멀어진다")
	var e2 := _u(b, "e2", "enemy", "spear", Vector2i(0, 3))
	e2.set_meta("last_hit_by", "p")
	Morale.leave(b, e2)
	check(e2.hp == 0 and e2.has_meta("fled"), "가장자리에 닿은 적은 전장을 떠난다 (격파로 친다)")
	check((b.get_meta("ext_fled", []) as Array).size() == 1, "패주 기록")
	check(Capture.end_lines(b).any(func(l): return String(l).contains("패주")), "끝 줄: 와해·패주")


func _damage() -> void:
	var b := _battle(10, 6)
	var a := _u(b, "a", "player", "spear", Vector2i(3, 3))
	var t := _u(b, "t", "enemy", "spear", Vector2i(4, 3))
	var d_ok := float(Forecast.raw_damage(b, a, t, false)["base"])
	a.set_meta("morale", 10.0)
	var d_low := float(Forecast.raw_damage(b, a, t, false)["base"])
	check(d_low < d_ok, "사기 낮은 공격자: 피해 감소 (%.1f < %.1f)" % [d_low, d_ok])
	a.set_meta("morale", 60.0)
	t.set_meta("morale", 10.0)
	var d_soft := float(Forecast.raw_damage(b, a, t, false)["base"])
	check(d_soft > d_ok, "사기 낮은 방어자: 더 아프다 (%.1f > %.1f)" % [d_soft, d_ok])
	var dx: Array = b._damage_ex(a, t, false)
	check(int(dx[0]) >= int(floor(d_soft * 0.85)) and int(dx[0]) <= int(ceil(d_soft * 1.15)), "battle._damage_ex = raw × 0.85~1.15 (%d)" % int(dx[0]))


## 적 의도 미리보기의 어림(fallback): 닿는 아군을 노리고, 와해한 부대는 달아남, 멀리 있는 두목은 버팀.
func _intents() -> void:
	var b := _battle(14, 8)
	var p := _u(b, "p", "player", "spear", Vector2i(3, 4))
	_u(b, "e", "enemy", "spear", Vector2i(6, 4))
	var r := _u(b, "r", "enemy", "spear", Vector2i(9, 2))
	_u(b, "boss", "enemy", "spear", Vector2i(13, 7), {"boss": true})
	r.set_meta("routed", true)
	var it := IntentOverlay.fallback_intents(b)
	var by := {}
	for x in it:
		by[String(x["unit_id"])] = x
	check(String(by["e"]["target_unit_id"]) == "p" and String(by["e"]["action"]) == "attack", "어림: 닿는 아군을 친다 (%s)" % str(by["e"]))
	check(BattleGrid.manhattan(by["e"]["dest_cell"], p.cell) == 1, "어림: 붙어 칠 칸으로")
	check(String(by["r"]["action"]) == "flee" and String(by["boss"]["action"]) == "hold", "어림: 와해=달아남, 두목=버팀")
	check(by.size() == 3, "적 부대마다 하나")
