extends SceneTree
## 항복·포획·등용 (scripts/capture.gd): 대상(이름 있는 적장만), 확률(매력 대 통솔·특성·와해·두목), 15% 문턱,
## 포획 처리(전장 이탈·기록·끝 줄), 캠페인 등용/보너스/석방 (Campaign.resolve_captures, chapter "recruit").
## 실행: godot --headless --path . --script tests/capture_test.gd

const MAP := "user://capture_test_map.json"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _battle(cols: int, rows: int, rules := {}) -> Node:
	var r := PackedStringArray()
	for y in rows:
		r.append("g".repeat(cols))
	var d := {"name": "포획 시험", "cols": cols, "rows": rows, "field": {"legend": {"g": ["grass", 0.0]}, "rows": r},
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
	TroopRules.apply_unit(u, d)
	u.hp = u.max_hp
	BattleExt.unit_built(b, u)
	b.units.append(u)
	return u


func _init() -> void:
	Difficulty.override = "normal"
	_eligibility()
	_chance()
	_take()
	_campaign()
	Difficulty.override = ""
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _eligibility() -> void:
	var b := _battle(10, 6)
	var hz := _u(b, "huangzhong", "enemy", "archer", Vector2i(5, 3), {"name": "황충", "general": true})
	var soldier := _u(b, "s1", "enemy", "spear", Vector2i(6, 3), {"name": "장사병"})
	var ally := _u(b, "guanyu", "player", "cavalry", Vector2i(4, 3), {"name": "관우", "general": true})
	check(Capture.eligible(hz), "이름 있는 적장(황충) = 포획 대상")
	check(not Capture.eligible(soldier), "무명 병사 부대는 대상 아님")
	check(not Capture.eligible(ally), "아군은 대상 아님")
	hz.hp = int(hz.max_hp * 0.5)
	check(not Capture.check(b, ally, hz, 1), "15%보다 많이 남으면 판정 없음")
	check(not Capture.check(b, hz, ally, 9999), "적이 아군을 잡지는 않는다")


func _chance() -> void:
	var b := _battle(12, 6, {"lose": [{"type": "dead", "ids": ["liubei"]}]})
	var weak := _u(b, "r418", "enemy", "spear", Vector2i(6, 3), {"name": "한현", "general": true})
	var tough := _u(b, "huangzhong", "enemy", "archer", Vector2i(8, 3), {"name": "황충", "general": true})
	var gy := _u(b, "guanyu", "player", "cavalry", Vector2i(5, 3), {"name": "관우", "general": true})
	var foot := _u(b, "s1", "player", "spear", Vector2i(7, 3), {"name": "의용군"})
	var c_weak := Capture.chance(b, gy, weak)
	var c_tough := Capture.chance(b, gy, tough)
	check(c_weak > c_tough, "통솔 낮은 한현이 황충보다 잡기 쉽다 (%.2f > %.2f)" % [c_weak, c_tough])
	var c_foot := Capture.chance(b, foot, tough)
	_u(b, "liubei", "player", "cavalry", Vector2i(1, 1), {"name": "유비", "general": true})
	var c_cmd := Capture.chance(b, foot, tough)
	check(c_cmd > c_foot, "총대장 유비(매력 99)가 살아 있으면 오른다 (%.2f > %.2f)" % [c_cmd, c_foot])
	tough.set_meta("routed", true)
	check(Capture.chance(b, foot, tough) > c_cmd, "와해한 적장은 더 쉽다")
	tough.set_meta("routed", false)
	tough.is_boss = true
	check(Capture.chance(b, foot, tough) < c_cmd, "두목은 어렵다")
	for x in [weak, tough]:
		var c := Capture.chance(b, gy, x)
		check(c >= 0.05 and c <= 0.7, "확률 0.05..0.7 (%.2f)" % c)
	# 굴림: 치명타에서 성공 비율 ≈ 확률
	b.rng.seed = 42
	var n := 0
	weak.hp = weak.max_hp
	c_weak = Capture.chance(b, gy, weak)
	for i in 400:
		if Capture.check(b, gy, weak, 99999):
			n += 1
	check(absf(n / 400.0 - c_weak) < 0.08, "치명타 포획 비율 %.2f ≈ 확률 %.2f" % [n / 400.0, c_weak])
	check(Capture.low_prob(weak, 1, 2, 0.0) == 0.0 and Capture.low_prob(weak, 99999, 99999, 0.0) == 1.0, "15% 문턱 확률 (예측용)")


func _take() -> void:
	var b := _battle(10, 6)
	var hz := _u(b, "weiyan", "enemy", "spear", Vector2i(5, 3), {"name": "위연", "general": true})
	var gy := _u(b, "guanyu", "player", "cavalry", Vector2i(4, 3), {"name": "관우", "general": true})
	var e2 := _u(b, "e2", "enemy", "spear", Vector2i(6, 3))
	var m0 := Morale.get_m(e2)
	var x0 := int(gy.get_meta("exp", 0))
	Capture.take(b, gy, hz)
	check(hz.hp == 0 and hz.has_meta("captured"), "포획: 전장에서 빠진다 (격파로 친다)")
	check(Morale.get_m(e2) < m0, "곁의 적 사기 하락")
	check(int(gy.get_meta("exp", 0)) > x0, "잡은 장수 경험치")
	var cap: Array = b.get_meta("ext_captured", [])
	check(cap.size() == 1 and String(cap[0]["gid"]) == "weiyan", "포획 명단에 gid 기록")
	var lines := Capture.end_lines(b)
	check(lines.size() == 1 and String(lines[0]).contains("위연"), "끝 줄: " + ", ".join(lines))
	check(not Capture.eligible(hz), "이미 잡힌 장수는 다시 판정 안 함")
	var t := BattleExt.game_over(b, "승리!", true)
	check(t.begins_with("승리!") and t.contains("포획: 위연"), "끝 메시지에 덧붙는다: " + t)


func _campaign() -> void:
	var cpn: Node = load("res://scripts/campaign.gd").new()
	cpn.data = {"chapters": [{"id": "x", "recruit": ["huangzhong", "weiyan"], "rewards": {"join": ["huangzhong"], "gold": 100}}]}
	cpn.roster = {"liubei": Growth.new_entry("liubei", 5)}
	cpn.pending_captures = [{"gid": "huangzhong", "name": "황충"}, {"gid": "weiyan", "name": "위연"}, {"gid": "r418", "name": "한현"}]
	var ls: Array = cpn.apply_rewards(cpn.current())          # advance() 와 같은 순서 (저장은 빼고)
	ls.append_array(cpn.resolve_captures(cpn.current()))
	cpn.gold += 0
	check(cpn.roster.has("huangzhong") and cpn.roster.has("weiyan"), "등용: 위연 합류 (황충은 보상으로)")
	check(not cpn.roster.has("r418"), "recruit 에 없는 한현은 석방")
	check(ls.any(func(l): return String(l).contains("황충") and String(l).contains("이미 합류")), "보상과 겹치면 보너스 줄")
	check(ls.any(func(l): return String(l).contains("위연") and String(l).contains("등용")), "위연 등용 줄")
	check(ls.any(func(l): return String(l).contains("한현") and String(l).contains("석방")), "한현 석방 줄")
	check(cpn.gold == 100 + 200 + 100, "금: 장 보상 100 + 보너스 200 + 석방 100 = %d" % cpn.gold)
	check(cpn.pending_captures.is_empty(), "처리 후 비움")
	print("  보상 줄: ", " / ".join(ls))
	# real data: 장사 장 recruit
	var d: Dictionary = BattleGrid.read_json("res://data/campaign/liubei.json")
	var ch7: Dictionary = d["chapters"].filter(func(c): return String(c.get("battle", "")) == "changsha")[0]
	check(ch7.get("recruit", []).has("huangzhong") and ch7.get("recruit", []).has("weiyan"), "liubei.json 장사: recruit 황충·위연")
	cpn.free()
