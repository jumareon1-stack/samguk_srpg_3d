extends SceneTree
## 난이도 (scripts/difficulty.gd) + 전투 예측 순수 함수 (scripts/forecast.gd).
## 난이도: 이름 풀이, 배율, 적만 HP·공격 조정(병종 승급 후에도 유지), 경험치 배율, AI 수준·전투 meta, 캠페인 저장.
## 예측: 상태·난수를 건드리지 않음, 실제 피해가 예측 범위 안, 처치·반격·포획 확률.
## 실행: godot --headless --path . --script tests/difficulty_test.gd

const MAP := "user://difficulty_test_map.json"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _battle(cols: int, rows: int, args := {}) -> Node:
	var r := PackedStringArray()
	for y in rows:
		r.append("g".repeat(cols))
	var d := {"name": "난이도 시험", "cols": cols, "rows": rows, "field": {"legend": {"g": ["grass", 0.0]}, "rows": r},
		"structures": [], "units": []}
	var f := FileAccess.open(MAP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var b: Node = load("res://scripts/battle.gd").new()
	b.grid = BattleGrid.load_map(MAP)
	b.grid.rules = {}
	b._args = args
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
	TroopRules.apply_unit(u, d)
	u.hp = u.max_hp
	BattleExt.unit_built(b, u)
	b.units.append(u)
	return u


func _init() -> void:
	_names()
	_scaling()
	_exp()
	_forecast()
	_rules()
	Difficulty.override = ""
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _names() -> void:
	check(Difficulty.normalize("명장") == "hard" and Difficulty.normalize("EASY") == "easy" and Difficulty.normalize("1") == "normal", "이름 풀이 (명장/EASY/1)")
	check(Difficulty.normalize("x") == "", "모르는 이름은 빈 값")
	Difficulty.override = ""
	check(Difficulty.current() == "normal", "기본 = 보통")
	var want := {"easy": [0, 0.85, 1.25, false], "normal": [1, 1.0, 1.0, false], "hard": [2, 1.12, 0.9, true]}
	for k in want:
		Difficulty.override = k
		var w: Array = want[k]
		check(Difficulty.ai_level() == int(w[0]) and is_equal_approx(Difficulty.enemy_hp_mult(), float(w[1])) \
			and is_equal_approx(Difficulty.enemy_atk_mult(), float(w[1])) and is_equal_approx(Difficulty.exp_mult(), float(w[2])) \
			and Difficulty.player_rout() == bool(w[3]), "%s(%s): AI %d, 적 ×%.2f, 경험치 ×%.2f, 아군 와해 %s" % [k, Difficulty.label(), w[0], w[1], w[2], w[3]])
	# --difficulty 인자 → override + 전투 meta
	var b := _battle(6, 4, {"difficulty": "hard"})
	BattleExt.config(b)
	check(Difficulty.current() == "hard" and int(b.get_meta("ai_level", -1)) == 2 and String(b.get_meta("difficulty", "")) == "hard", "--difficulty=hard → meta ai_level 2")
	# 캠페인 저장 필드
	var cpn: Node = load("res://scripts/campaign.gd").new()
	check(String(cpn.difficulty) == "normal" and cpn.pending_captures is Array, "Campaign.difficulty 기본 보통, pending_captures")
	cpn.free()


func _scaling() -> void:
	var hp := {}
	var atk := {}
	var php := {}
	for k in ["easy", "normal", "hard"]:
		Difficulty.override = k
		var b := _battle(8, 4)
		var e := _u(b, "e", "enemy", "spear", Vector2i(5, 2))
		var p := _u(b, "p", "player", "spear", Vector2i(2, 2))
		hp[k] = e.max_hp
		atk[k] = e.atk
		php[k] = p.max_hp
		if k == "hard":
			TroopRules.set_level(e, 2)
			var b2 := _battle(8, 4)
			Difficulty.override = "normal"
			var e2 := _u(b2, "e", "enemy", "spear", Vector2i(5, 2))
			TroopRules.set_level(e2, 2)
			check(e.max_hp > e2.max_hp, "명장 배율은 병종 승급 뒤에도 남는다 (%d > %d)" % [e.max_hp, e2.max_hp])
	check(hp["easy"] < hp["normal"] and hp["normal"] < hp["hard"], "적 HP 입문<보통<명장 %s" % str(hp))
	check(atk["easy"] < atk["normal"] and atk["normal"] < atk["hard"], "적 공격 입문<보통<명장 %s" % str(atk))
	check(absf(float(hp["hard"]) / float(hp["normal"]) - 1.12) < 0.02, "명장 HP ×1.12")
	check(php["easy"] == php["normal"] and php["normal"] == php["hard"], "아군은 그대로")


func _exp() -> void:
	var got := {}
	for k in ["easy", "normal", "hard"]:
		Difficulty.override = k
		var b := _battle(8, 4)
		var p := _u(b, "p", "player", "spear", Vector2i(2, 2))
		var x0 := int(p.get_meta("exp", 0))
		TroopRules.gain_exp(p, 20)
		got[k] = int(p.get_meta("exp", 0)) - x0
	check(got["easy"] == 25 and got["normal"] == 20 and got["hard"] == 18, "아군 경험치 20 → 입문 25 · 보통 20 · 명장 18 %s" % str(got))
	Difficulty.override = "easy"
	var b := _battle(8, 4)
	var e := _u(b, "e", "enemy", "spear", Vector2i(5, 2))
	var x1 := int(e.get_meta("exp", 0))
	TroopRules.gain_exp(e, 20)
	check(int(e.get_meta("exp", 0)) - x1 == 20, "적 경험치는 배율 없음")
	Difficulty.override = "normal"


func _forecast() -> void:
	Difficulty.override = "normal"
	var b := _battle(10, 6)
	var a := _u(b, "guanyu", "player", "cavalry", Vector2i(2, 3), {"name": "관우", "general": true})
	var t := _u(b, "r418", "enemy", "spear", Vector2i(5, 3), {"name": "한현", "general": true})
	var st: int = b.rng.state
	var r := Forecast.preview(b, a, t, Vector2i(4, 3), 2)
	check(a.cell == Vector2i(2, 3) and not a.has_meta("moved") and b.rng.state == st, "예측은 순수: 칸·meta·난수 그대로")
	check(int(r["min"]) <= int(r["max"]) and float(r["expected"]) >= float(r["min"]) * 0.99, "피해 %d~%d 기대 %.1f" % [r["min"], r["max"], r["expected"]])
	check(r["can_counter"] and int(r["counter_max"]) > 0, "근접: 반격 %d~%d" % [r["counter_min"], r["counter_max"]])
	# 실제 피해가 예측 범위 안 (필살 제외)
	a.cell = Vector2i(4, 3)
	a.set_meta("moved", 2)
	var r2 := Forecast.preview(b, a, t)
	var inside := true
	for i in 60:
		var d: int = b._damage_ex(a, t, false)[0]
		inside = inside and d >= int(r2["min"]) - 1 and d <= int(r2["max"]) + 1
	check(inside, "battle._damage_ex 60번 모두 예측 %d~%d 안" % [r2["min"], r2["max"]])
	check(int(r2["min"]) == int(r["min"]) and int(r2["max"]) == int(r["max"]), "이동 전 예측(4,3 · 2칸) = 이동 뒤 예측")
	t.hp = 1
	var r3 := Forecast.preview(b, a, t)
	check(is_equal_approx(float(r3["kill"]), 1.0), "HP 1: 처치 확률 100%")
	check(float(r3["capture"]) > 0.0, "이름 있는 적장: 포획 확률 %.2f" % float(r3["capture"]))
	var ls := Forecast.lines(a, t, r3)
	check(ls.any(func(l): return String(l).begins_with("처치 가능")) and ls.any(func(l): return String(l).begins_with("포획 가능")), "창 줄: " + " | ".join(ls))
	t.hp = t.max_hp
	var r4 := Forecast.preview(b, a, t)
	check(float(r4["kill"]) == 0.0 and float(r4["capture"]) == 0.0, "만피: 처치·포획 0")
	var arch := _u(b, "arch", "player", "archer", Vector2i(5, 1))
	var r5 := Forecast.preview(b, arch, t)
	check(not r5["can_counter"], "2칸 사격: 창병은 반격 못 함")
	check(is_equal_approx(Forecast.kill_prob(10, 5.0, 15.0, 0.0), 0.5), "처치 확률 식 (5~15 대 HP 10 = 50%)")


## 편집 가능한 규칙 파일 (data/rules/*.json): 있고, _doc 가 모든 키를 설명하고, 값을 바꾸면 따라 바뀐다.
func _leaf_keys(d: Dictionary, pre := "") -> Array:
	var out: Array = []
	for k in d:
		if String(k).begins_with("_"):
			continue
		if d[k] is Dictionary:
			out.append_array(_leaf_keys(d[k], pre + String(k) + "."))
		else:
			out.append(pre + String(k))
	return out


func _rules() -> void:
	RulesData.reload()
	for f in ["morale", "capture", "battlefield", "difficulty"]:
		var d := RulesData.rules(f)
		check(not d.is_empty() and d.get("_doc") is Dictionary, "data/rules/%s.json + _doc" % f)
		if f == "difficulty":
			continue
		var doc: Dictionary = d.get("_doc", {})
		var miss := _leaf_keys(d).filter(func(k): return not doc.has(k))
		check(miss.is_empty(), "%s: _doc 이 모든 키 설명 (빠진 것 %s)" % [f, str(miss)])
	check(Morale.low() == 40.0 and Capture.hp_line() == 0.15 and Difficulty.ids() == ["easy", "normal", "hard"], "파일 값 = 기본 (40, 0.15, 입문/보통/명장)")
	# 값을 바꾸면 따른다 (편집기가 저장 → reload)
	RulesData.rules("morale")["low"] = 50
	RulesData.rules("capture")["max"] = 0.9
	(RulesData.rules("difficulty")["levels"]["hard"] as Dictionary)["enemy_hp"] = 1.5
	Difficulty.override = "hard"
	check(Morale.low() == 50.0 and is_equal_approx(Difficulty.enemy_hp_mult(), 1.5), "바꾼 값이 바로 쓰인다")
	RulesData.reload()
	check(Morale.low() == 40.0 and is_equal_approx(Difficulty.enemy_hp_mult(), 1.12), "reload() 로 파일 값 복귀")
	# 키가 없으면 기본값
	RulesData._cache["morale"] = {}
	check(Morale.low() == 40.0 and Morale.rout_line() == 20.0, "키가 없으면 기본값")
	RulesData.reload()
	Difficulty.override = "normal"
