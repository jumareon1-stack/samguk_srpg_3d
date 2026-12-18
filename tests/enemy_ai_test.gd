extends SceneTree
## 적군 AI (EnemyAI, docs/적AI.md): 풀밭뿐인 작은 가짜 맵 위에 battle.gd 를 장면 없이 만들어
## 그룹 행동(낙오 기다리기·수비 영역·매복·지원·후퇴·집중 공격·호위)과 실제 맵 기본값을 잰다.
## 실행: godot --headless --path . --script tests/enemy_ai_test.gd

const MAP := "user://enemy_ai_test_map.json"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _write_map(cols: int, rows: int, field := []) -> void:
	var r := PackedStringArray()
	for y in rows:
		r.append(String(field[y]) if y < field.size() else "g".repeat(cols))
	var d := {"name": "AI 시험", "cols": cols, "rows": rows, "field": {"legend": {"g": ["grass", 0.0], "r": ["river", 0.0]}, "rows": r},
		"structures": [], "units": []}
	var f := FileAccess.open(MAP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func _battle(cols: int, rows: int, rules := {}, field := []) -> Node:
	_write_map(cols, rows, field)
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
	u.hold = bool(extra.get("hold", false))
	u.is_boss = bool(extra.get("boss", false))
	if d.has("hp"):
		u.max_hp = int(d["hp"])
		u.atk = int(d["atk"])
	TroopRules.apply_unit(u, d)
	u.hp = u.max_hp
	b.units.append(u)
	b.grid.units.append(d)
	return u


func _init() -> void:
	_stragglers()
	_guard()
	_ambush()
	_reinforce()
	_retreat()
	_focus()
	_bodyguard()
	_army_when()
	_objective()
	_score()
	_adapt()
	_deny()
	_bold()
	_personality()
	_intents()
	_routed()
	_rules_files()
	_player_side()
	_mirror()
	_real_maps()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


## A fast rider with a slow foot soldier behind keeps pace instead of running ahead alone.
func _stragglers() -> void:
	var b := _battle(40, 9)
	var cav := _u(b, "cav", "enemy", "cavalry", Vector2i(10, 4), {"hp": 100, "atk": 30})
	var inf := _u(b, "inf", "enemy", "heavy", Vector2i(3, 4), {"hp": 100, "atk": 30})
	var solo := _u(b, "solo", "enemy", "cavalry", Vector2i(10, 8), {"hp": 100, "atk": 30})
	_u(b, "p1", "player", "spear", Vector2i(37, 4), {"hp": 100, "atk": 30})
	b.grid.rules = {"ai": {"groups": [{"id": "body", "units": ["cav", "inf"]}, {"id": "lone", "units": ["solo"]}]}}
	var ai := EnemyAI.new(b)
	var dc: Dictionary = ai.decide(cav)
	var ds: Dictionary = ai.decide(solo)
	var adv_c: int = dc["stop"].x - cav.cell.x
	var adv_s: int = ds["stop"].x - solo.cell.x
	check(adv_s >= 4 and adv_c < adv_s, "낙오 기다리기: 함께 가는 기병 %d칸 < 홀로 가는 기병 %d칸" % [adv_c, adv_s])
	check(ai.group("body")["limit"] >= 0.0 and not ai.group("body")["committed"], "접적 전 그룹은 대열 제한을 둔다")


## A guard group stays within its rect even with a foe in sight.
func _guard() -> void:
	var b := _battle(20, 12)
	var g := _u(b, "g1", "enemy", "spear", Vector2i(3, 3), {"hp": 100, "atk": 30})
	_u(b, "p1", "player", "bow", Vector2i(10, 3), {"hp": 80, "atk": 20})
	b.grid.rules = {"ai": {"groups": [{"id": "gate", "units": ["g1"], "order": "guard", "target": [2, 2, 4, 4]}]}}
	var ai := EnemyAI.new(b)
	var s: Vector2i = ai.decide(g)["stop"]
	check(s.x <= 5 and s.y <= 5 and s.x >= 1 and s.y >= 1, "수비: 영역(2,2)-(4,4)+1 안에 머문다 %s" % s)


## Ambushers keep still until a player steps into the trigger rect, then strike.
func _ambush() -> void:
	var b := _battle(24, 12)
	var a := _u(b, "a1", "enemy", "cavalry", Vector2i(12, 2), {"hp": 100, "atk": 30})
	var p := _u(b, "p1", "player", "spear", Vector2i(2, 9), {"hp": 100, "atk": 30})
	b.grid.rules = {"ai": {"groups": [{"id": "amb", "units": ["a1"], "order": "ambush", "trigger": {"player_in_rect": [8, 6, 16, 11]}}]}}
	var ai := EnemyAI.new(b)
	check(ai.decide(a)["stop"] == a.cell, "매복: 신호 전에는 움직이지 않는다")
	p.cell = Vector2i(9, 9)
	b.turn += 1
	var s: Vector2i = ai.decide(a)["stop"]
	check(s != a.cell and String(ai.group("amb")["cur"]["order"]) == "advance", "매복: 영역에 들어오면 덮친다 %s" % s)


## A reserve group waits at home until the group it backs is hit, then marches to it.
func _reinforce() -> void:
	var b := _battle(30, 12)
	var front := _u(b, "f1", "enemy", "spear", Vector2i(20, 5), {"hp": 100, "atk": 30})
	var rs := _u(b, "r1", "enemy", "spear", Vector2i(4, 5), {"hp": 100, "atk": 30})
	_u(b, "p1", "player", "spear", Vector2i(27, 5), {"hp": 100, "atk": 30})
	b.grid.rules = {"ai": {"groups": [{"id": "front", "units": ["f1"], "order": "guard"}, {"id": "res", "units": ["r1"], "order": "reinforce", "target": "front"}]}}
	var ai := EnemyAI.new(b)
	var s0: Vector2i = ai.decide(rs)["stop"]
	check(BattleGrid.manhattan(s0, rs.cell) <= 1, "지원: 평소엔 제자리 %s" % s0)
	front.hp -= 40
	b.turn += 1
	var s1: Vector2i = ai.decide(rs)["stop"]
	check(s1.x >= rs.cell.x + 3, "지원: 앞 그룹이 맞으면 달려간다 %s" % s1)


## A group whose strength falls below half pulls back to its rally rect.
func _retreat() -> void:
	var b := _battle(30, 12)
	var u1 := _u(b, "w1", "enemy", "spear", Vector2i(15, 5), {"hp": 100, "atk": 30})
	var u2 := _u(b, "w2", "enemy", "spear", Vector2i(15, 7), {"hp": 100, "atk": 30})
	_u(b, "p1", "player", "spear", Vector2i(10, 6), {"hp": 100, "atk": 30})
	b.grid.rules = {"ai": {"groups": [{"id": "wing", "units": ["w1", "w2"], "trigger": {"group_hp_below": 0.5}, "then": {"order": "retreat", "target": [26, 4, 29, 8]}}]}}
	var ai := EnemyAI.new(b)
	var s0: Vector2i = ai.decide(u1)["stop"]
	check(s0.x < u1.cell.x, "후퇴 전: 적에게 다가간다 %s" % s0)
	u1.hp = 30
	u2.hp = 40
	b.turn += 1
	var s1: Vector2i = ai.decide(u1)["stop"]
	check(s1.x > u1.cell.x and String(ai.group("wing")["cur"]["order"]) == "retreat", "약해지면 집결지로 물러난다 %s" % s1)


## Two units of a group strike the same foe (the one they can kill together).
func _focus() -> void:
	var b := _battle(20, 12)
	var e1 := _u(b, "e1", "enemy", "spear", Vector2i(5, 4), {"hp": 100, "atk": 30})
	var e2 := _u(b, "e2", "enemy", "spear", Vector2i(5, 8), {"hp": 100, "atk": 30})
	_u(b, "tough", "player", "heavy", Vector2i(8, 4), {"hp": 160, "atk": 25})
	var weak := _u(b, "weak", "player", "bow", Vector2i(8, 6), {"hp": 80, "atk": 25})
	weak.hp = 45
	b.grid.rules = {"ai": {"groups": [{"id": "pair", "units": ["e1", "e2"]}]}}
	var ai := EnemyAI.new(b)
	var s1: Vector2i = ai.decide(e1)["stop"]
	var t1 = ai.best_attack(e1, s1)[1]
	var s2: Vector2i = ai.decide(e2)["stop"]
	var t2 = ai.best_attack(e2, s2)[1]
	check(t1 != null and t1 == t2 and t1 == weak, "집중 공격: 둘 다 같은 표적 %s / %s" % [t1.display_name if t1 else "-", t2.display_name if t2 else "-"])


## A bodyguard stays next to the general it guards.
func _bodyguard() -> void:
	var b := _battle(20, 12)
	var boss := _u(b, "boss", "enemy", "heavy", Vector2i(4, 5), {"hp": 200, "atk": 30, "boss": true})
	var bg := _u(b, "bg", "enemy", "spear", Vector2i(9, 5), {"hp": 100, "atk": 30, "ai": {"role": "bodyguard", "of": "boss"}})
	_u(b, "p1", "player", "spear", Vector2i(15, 5), {"hp": 100, "atk": 30})
	b.grid.rules = {"ai": {"groups": [{"id": "g", "units": ["boss", "bg"], "order": "advance"}]}}
	var ai := EnemyAI.new(b)
	var s: Vector2i = ai.decide(bg)["stop"]
	check(BattleGrid.manhattan(s, boss.cell) <= 1, "호위: 두목 곁에 붙는다 %s" % s)


## Army rule: when the vanguard leader falls the army turns to defence; the garrison sallies.
func _army_when() -> void:
	var b := _battle(24, 12)
	var hx := _u(b, "hx", "enemy", "spear", Vector2i(12, 5), {"hp": 100, "atk": 30})
	var gar := _u(b, "gar", "enemy", "spear", Vector2i(3, 5), {"hp": 100, "atk": 30})
	_u(b, "p1", "player", "spear", Vector2i(20, 5), {"hp": 100, "atk": 30})
	b.grid.rules = {"ai": {"army": {"stance": "attack", "when": [{"if": {"unit_dead": "hx"}, "then": {"stance": "defend", "groups": {"garrison": "advance"}}}]},
		"groups": [{"id": "van", "units": ["hx"]}, {"id": "garrison", "units": ["gar"], "order": "hold"}]}}
	var ai := EnemyAI.new(b)
	ai.plan_phase()
	check(ai.army["stance"] == "attack" and ai.group("garrison")["cur"]["order"] == "hold", "처음: 군단 공격, 수비대 고수")
	hx.hp = 0
	b.turn += 1
	ai.plan_phase()
	check(ai.army["stance"] == "defend" and ai.group("garrison")["cur"]["order"] == "advance", "화웅이 쓰러지면: 군단 방어, 수비대 출격")
	check(ai.decide(gar)["stop"].x > gar.cell.x, "출격한 수비대가 나선다")


## Battle score: damage, kill, assist (hit the victim this round), objective points for hurting the
## scenario's target, tactic points; the [SCORE] summary.
func _score() -> void:
	var b := _battle(20, 12, {"lose": [{"type": "dead", "ids": ["lb"]}]})
	var lb := _u(b, "lb", "player", "spear", Vector2i(5, 5), {"hp": 100, "atk": 30})
	var gy := _u(b, "gy", "player", "halberd", Vector2i(5, 6), {"hp": 100, "atk": 30})
	var e1 := _u(b, "e1", "enemy", "spear", Vector2i(6, 5), {"hp": 100, "atk": 30})
	var e2 := _u(b, "e2", "enemy", "spear", Vector2i(4, 5), {"hp": 100, "atk": 30})
	var sc: BattleScore = b._score()
	b.dmg_src = {"by": e1, "kind": "attack"}
	_hit(b, lb, 40)
	b.dmg_src = {"by": e2, "kind": "attack"}
	_hit(b, lb, 80)
	b.dmg_src = {"by": gy, "kind": "tactic", "tactic": "fire"}
	sc.cast_begin(gy, "fire")
	_hit(b, e1, 30)
	sc.cast_end(gy, "fire")
	b.dmg_src = {}
	var r1 := sc.rec(e1)
	var r2 := sc.rec(e2)
	var rl := sc.rec(lb)
	check(int(r2["k"]) == 1 and int(r1["a"]) == 1 and int(rl["d"]) == 1, "점수: 킬 e2, 어시 e1, 데스 유비")
	check(float(r2["dealt"]) == 60.0 and float(r2["obj"]) > 40.0, "점수: 실제 깎인 피해만, 고정목표(유비) 피해·격파는 목표 점수 (%s)" % r2["obj"])
	check(float(sc.rec(gy)["tac"]) > 15.0, "점수: 계책 피해·걸린 적 수 → 계책 점수")
	var sm := sc.summary()
	check(sm["mvp"] == "e2" and sm["enemy"] > sm["player"], "점수: MVP·양군 합계 (%s)" % JSON.stringify(sm))


## Score-driven adaptation: a unit that only bleeds turns cautious, the player unit doing most of the
## harm is hunted, heavy tactic losses make the army spread out.
func _adapt() -> void:
	var b := _battle(24, 12)
	var e1 := _u(b, "e1", "enemy", "spear", Vector2i(10, 5), {"hp": 100, "atk": 30})
	var e2 := _u(b, "e2", "enemy", "spear", Vector2i(10, 7), {"hp": 100, "atk": 30})
	var zg := _u(b, "zg", "player", "strategist", Vector2i(20, 5), {"hp": 100, "atk": 30})
	_u(b, "p2", "player", "spear", Vector2i(20, 8), {"hp": 100, "atk": 30})
	b.grid.rules = {}
	var ai := EnemyAI.new(b)
	ai.plan_phase()
	b.dmg_src = {"by": zg, "kind": "tactic", "tactic": "fire"}
	_hit(b, e1, 45)
	_hit(b, e2, 20)
	b.dmg_src = {}
	b.turn += 1
	ai.plan_phase()
	check(ai.adapt.get("e1", "") == "cautious", "적응: 맞기만 한 부대는 신중 (%s)" % ai.adapt)
	check(ai._hunt == zg and ai._spread, "적응: 손실을 낸 제갈량을 몰아치고, 계책에 맞아 흩어진다")
	check(ai.prio(e2, zg) > ai.prio(e2, b.units[3]) * 1.3, "적응: 몰아칠 표적의 중요도 ↑")


## Objective denial: a badly hurt general on the only bridge would fall back to his lord — unless that
## lets 조운 through to his goal, then he holds the bridge (and says so in the [AI] log).
func _deny() -> void:
	var field := []
	for y in 7:
		field.append("g".repeat(9) + ("ggg" if y == 3 else "rrr") + "g".repeat(8))
	for with_goal in [false, true]:
		var R := {"win": [{"type": "defeat", "ids": ["boss"]}], "lose": [{"type": "dead", "ids": ["zy"]}]}
		if with_goal:
			R["win"] = [{"type": "reach", "rect": [17, 0, 19, 6], "ids": ["zy"]}]
		var b := _battle(20, 7, R, field)
		_u(b, "zy", "player", "cavalry", Vector2i(3, 3), {"hp": 120, "atk": 35})
		var xc := _u(b, "xc", "enemy", "spear", Vector2i(10, 3), {"hp": 100, "atk": 30, "general": true, "name": "허저"})
		_u(b, "boss", "enemy", "heavy", Vector2i(16, 0), {"hp": 150, "atk": 30, "general": true, "name": "조조"})
		xc.hp = 8                                   # 허저(사수형)의 후퇴선 12% 아래
		b.grid.rules["ai"] = {"objective": {"protect": ["boss"]}}
		var ai := EnemyAI.new(b)
		var s: Vector2i = ai.decide(xc)["stop"]
		var on_bridge := s.y == 3 and s.x >= 8 and s.x <= 12      # 다리와 그 양 끝 — 어디든 길을 막는다
		if with_goal:
			check(on_bridge and Array(ai.notes).any(func(n): return n.contains("사수")), "저지: 부상이지만 물러나면 조운이 다리를 건넌다 → 다리 사수 %s %s" % [s, ai.notes])
		else:
			check(not on_bridge, "저지 대조: 막을 목표가 없으면 다친 장수는 다리를 떠나 물러난다 %s" % s)


## Calculated risk: a fierce general (무력 95) leaves his guard post to finish the wounded player
## commander; the lord himself (무력 40, 주장) does not leave his post for a mere chance at him.
func _bold() -> void:
	var b := _battle(20, 10, {"win": [{"type": "boss"}], "lose": [{"type": "dead", "ids": ["lb"]}]})
	var lb := _u(b, "lb", "player", "spear", Vector2i(8, 3), {"hp": 100, "atk": 30, "name": "유비"})
	_u(b, "p2", "player", "archer", Vector2i(10, 2), {"hp": 100, "atk": 35})
	_u(b, "p3", "player", "archer", Vector2i(10, 4), {"hp": 100, "atk": 35})
	var wy := _u(b, "wy", "enemy", "cavalry", Vector2i(3, 3), {"hp": 100, "atk": 40, "general": true, "name": "문빙"})
	var boss := _u(b, "boss", "enemy", "cavalry", Vector2i(3, 5), {"hp": 100, "atk": 40, "general": true, "boss": true, "name": "조조"})
	wy.set_meta("stats", {"war": 95})
	boss.set_meta("stats", {"war": 40})
	lb.hp = 5
	b.grid.rules["ai"] = {"groups": [{"id": "g", "units": ["wy"], "order": "guard", "target": [2, 2, 4, 4], "radius": 1},
		{"id": "bg", "units": ["boss"], "order": "guard", "target": [2, 2, 4, 6], "radius": 1}]}
	var ai := EnemyAI.new(b)
	var d: Dictionary = ai.decide(wy)
	check(d["go"] == lb and BattleGrid.manhattan(d["stop"], lb.cell) == 1, "무리: 문빙이 수비 영역을 벗어나 유비 막타 %s" % d["stop"])
	check(ai.notes.size() > 0 and ai.notes[ai.notes.size() - 1].contains("무리한 돌격"), "무리: [AI] 결단 로그 %s" % ai.notes)
	lb.hp = 25
	b.turn += 1
	var db: Dictionary = ai.decide(boss)
	check(db["go"] == null and db["stop"].x <= 5, "무리: 주장은 몸을 사린다 %s (위험 성향 %.2f / %.2f)" % [db["stop"], ai.risk_of(wy), ai.risk_of(boss)])


## Commander personality: data file, map override, defaults from traits; a reckless garrison sallies at a
## foe 3 cells away while a stalwart one keeps its post.
func _personality() -> void:
	check(EnemyAI.default_styles(["musang"], {}) == ["reckless"] and EnemyAI.default_styles(["hwagong"], {"war": 60}) == ["fire"]
		and EnemyAI.default_styles([], {"war": 70, "int": 70}) == ["balanced"], "성향 추정: 무쌍 → 맹진, 화공 → 화공, 그 밖 → 균형")
	for st in ["reckless", "stalwart"]:
		var b := _battle(20, 10)
		var e := _u(b, "e", "enemy", "spear", Vector2i(5, 5), {"hp": 100, "atk": 30, "general": true, "ai": {"style": st}})
		var sm := _u(b, "sm", "enemy", "spear", Vector2i(3, 3), {"hp": 100, "atk": 30})
		sm.set_meta("gid", "simayi")
		_u(b, "p1", "player", "spear", Vector2i(8, 5), {"hp": 100, "atk": 30})
		b.grid.rules = {"ai": {"groups": [{"id": "gar", "units": ["e"], "order": "guard", "target": [4, 4, 6, 6], "radius": 0}, {"id": "sg", "units": ["sm"], "order": "hold"}]}}
		var ai := EnemyAI.new(b)
		ai.plan_phase()
		var o := String(ai.group("gar")["cur"]["order"])
		if st == "reckless":
			check(o == "advance" and ai.personality(e)["src"] == "map", "성향: 맹진형 수비대는 적이 3칸 안에 오면 출격 (%s)" % o)
			check(ai.personality(sm)["styles"] == ["cautious", "ambush"] and ai.personality(sm)["src"] == "data" and ai.risk_of(sm) < 0.0,
				"성향: 사마의 = 신중·매복 (data/ai_personality.json), 위험 감수 %.2f" % ai.risk_of(sm))
		else:
			check(o == "guard", "성향: 사수형 수비대는 자리를 지킨다 (%s)" % o)


## Intent preview: what each enemy will do, without moving anything or touching the battle rng.
func _intents() -> void:
	var b := _battle(20, 10)
	var e := _u(b, "e", "enemy", "cavalry", Vector2i(5, 5), {"hp": 100, "atk": 30})
	var w := _u(b, "w", "enemy", "spear", Vector2i(2, 2), {"hp": 100, "atk": 30})
	var p := _u(b, "p1", "player", "archer", Vector2i(9, 5), {"hp": 60, "atk": 20})
	b.grid.rules = {"ai": {"groups": [{"id": "a", "units": ["e"]}, {"id": "h", "units": ["w"], "order": "hold"}]}}
	var ai := EnemyAI.new(b)
	var st: int = b.rng.state
	var it: Array = ai.intents()
	var by := {}
	for x in it:
		by[x["unit_id"]] = x
	check(by.has("e") and by["e"]["action"] == "attack" and by["e"]["target_unit_id"] == "p1" and BattleGrid.manhattan(by["e"]["dest_cell"], p.cell) == 1,
		"의도: 기병은 궁병을 치러 간다 %s" % by.get("e"))
	check(by.has("w") and by["w"]["action"] == "hold" and by["w"]["dest_cell"] == w.cell, "의도: 고수 부대는 제자리 %s" % by.get("w"))
	check(e.cell == Vector2i(5, 5) and b.rng.state == st and ai.turn_planned == -1 and ai.group("a")["cur"].is_empty(), "의도: 아무것도 움직이거나 바꾸지 않는다")


## A routed unit (morale system's meta "routed") runs for the map edge and does not attack.
func _routed() -> void:
	var b := _battle(20, 10)
	var e := _u(b, "e", "enemy", "spear", Vector2i(10, 5), {"hp": 100, "atk": 30})
	_u(b, "p1", "player", "spear", Vector2i(12, 5), {"hp": 100, "atk": 30})
	e.set_meta("routed", true)
	var ai := EnemyAI.new(b)
	var d: Dictionary = ai.decide(e)
	var s: Vector2i = d["stop"]
	var edge := mini(mini(s.x, s.y), mini(19 - s.x, 9 - s.y))
	check(d["routed"] and d["go"] == null and edge < 4, "궤주: 가장자리로 달아난다 %s" % s)


## Tunables live in data files (data/rules/ai.json, score.json, ai_personality.json): every default key is
## there, difficulty levels override, and the battle's ai_level picks them.
func _rules_files() -> void:
	var miss := PackedStringArray()
	var fa: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AIRules.AI_PATH))
	for k in AIRules.AI_DEFAULTS:
		if not fa.has(k) or not fa["_doc"].has(k):
			miss.append("ai." + k)
	var fs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AIRules.SCORE_PATH))
	for k in AIRules.SCORE_DEFAULTS:
		if not fs.has(k) or not fs["_doc"].has(k):
			miss.append("score." + k)
	check(miss.is_empty(), "규칙 파일: 모든 키와 그 설명(_doc)이 있다 %s" % miss)
	check(not bool(AIRules.ai(0)["denial"]["enabled"]) and bool(AIRules.ai(1)["denial"]["enabled"]) and float(AIRules.ai(2)["risk"]["bold_threshold"]) < 1.0
		and float(AIRules.ai(0)["risk"]["war_div"]) == 100.0, "규칙 파일: 난이도별 덮어쓰기 (입문 저지 끔, 명장 무리 문턱↓), 나머지는 그대로")
	var b := _battle(10, 10)
	b.set_meta("ai_level", 0)
	check(not bool(EnemyAI.new(b).P["denial"]["enabled"]), "규칙 파일: 전투의 ai_level 을 따른다")
	check(EnemyAI.style_name("reckless") == "맹진" and BattleScore.total({"dealt": 100, "obj": 0, "tac": 0, "k": 1, "a": 0, "d": 0}) == 50.0, "규칙 파일: 성향 이름·점수 가중치를 파일에서 읽는다")


## The planner on the player's side: objective read the other way round (조운 must reach the bridge,
## 유비 must not fall), the runner breaks through, the others go for the foes.
func _player_side() -> void:
	var o := EnemyAI.infer_player_objective({"win": [{"type": "reach", "rect": [17, 0, 19, 6], "ids": ["zy"]}], "lose": [{"type": "dead", "ids": ["zy", "lb"]}], "turn_limit": 12})
	check(o["reach"]["rect"] == [17, 0, 19, 6] and o["protect"] == ["zy", "lb"] and o["deadline"] == 12, "아군 목표: 도달·보호·제한 턴 (%s)" % o)
	var o2 := EnemyAI.infer_player_objective({"win": [{"type": "survive", "turns": 7}, {"type": "defeat", "ids": ["lvbu"]}]})
	check(o2["survive"] == 7 and o2["kill"] == ["lvbu"] and o2["deadline"] == 0, "아군 목표: 버티기·격파")
	var b := _battle(20, 7, {"win": [{"type": "reach", "rect": [17, 0, 19, 6], "ids": ["zy"]}], "lose": [{"type": "dead", "ids": ["zy"]}]})
	var zy := _u(b, "zy", "player", "cavalry", Vector2i(3, 3), {"hp": 120, "atk": 35})
	var gy := _u(b, "gy", "player", "spear", Vector2i(3, 5), {"hp": 100, "atk": 30})
	_u(b, "e1", "enemy", "spear", Vector2i(12, 1), {"hp": 100, "atk": 30})
	var ai := EnemyAI.new(b, "player")
	var d: Dictionary = ai.decide(zy)
	check(d["order"] == "reach" and d["stop"].x > zy.cell.x + 2, "아군 플래너: 조운은 목적지로 달린다 %s" % d["stop"])
	check(String(ai.decide(gy)["order"]) != "reach" and ai.side == "player" and ai.foe == "enemy", "아군 플래너: 나머지는 적을 맡는다")


## Mirror: the same planner on both sides of a symmetric field. Each seed is played twice, once with
## each side moving first; a side-agnostic planner wins half of them. Combat is the planner's own expected
## damage ±10% (no scene).
func _mirror() -> void:
	var wins := {"player": 0, "enemy": 0, "draw": 0}
	var t0 := Time.get_ticks_msec()
	for gi in 12:
		var sd := gi / 2
		var b := _battle(15, 7)
		b.rng.seed = 1000 + sd
		for i in 3:
			var tr: String = ["spear", "archer", "cavalry"][i]
			_u(b, "mp%d" % i, "player", tr, Vector2i(1 + (i % 2), 2 + i), {"hp": 100, "atk": 30})
			_u(b, "me%d" % i, "enemy", tr, Vector2i(13 - (i % 2), 2 + i), {"hp": 100, "atk": 30})
		var ais := {"player": EnemyAI.new(b, "player"), "enemy": EnemyAI.new(b, "enemy")}
		var order := ["player", "enemy"] if gi % 2 == 0 else ["enemy", "player"]
		var res := "draw"
		for t in range(1, 25):
			b.turn = t
			for side in order:
				for u in b.units.duplicate():
					if u.side != side or u.hp <= 0:
						continue
					var ai: EnemyAI = ais[side]
					var d: Dictionary = ai.decide(u)
					u.cell = d["stop"]
					var opt: Array = ai.best_attack(u, u.cell)
					if opt[1] != null:
						var tg = opt[1]
						tg.hp -= maxi(1, int(ai.exp_dmg(u, tg, u.cell, tg.cell) * b.rng.randf_range(0.9, 1.1)))
						var dist := BattleGrid.manhattan(u.cell, tg.cell)
						if tg.hp > 0 and dist <= b._range_of(tg, tg.cell) and TroopRules.can_attack(tg, dist):
							u.hp -= maxi(1, int(ai.exp_dmg(tg, u, tg.cell, u.cell, true) * TroopRules.counter_mult(tg, u) * b.rng.randf_range(0.9, 1.1)))
			var pa: int = b.units.filter(func(x): return x.side == "player" and x.hp > 0).size()
			var ea: int = b.units.filter(func(x): return x.side == "enemy" and x.hp > 0).size()
			if pa == 0 or ea == 0:
				res = "enemy" if pa == 0 and ea > 0 else ("player" if ea == 0 and pa > 0 else "draw")
				break
		wins[res] += 1
	var pw: int = wins["player"]
	var ew: int = wins["enemy"]
	check(absi(pw - ew) <= 4 and pw + ew >= 6, "거울 대전: 같은 플래너끼리 대칭 전장 12판 → 아군 %d : 적 %d (무승부 %d), %d ms" % [pw, ew, wins["draw"], Time.get_ticks_msec() - t0])


## What BattleUnit.take_damage does for the score, without the unit's 3D overlay.
func _hit(b: Node, t: BattleUnit, n: int) -> void:
	var real := mini(n, t.hp)
	t.hp -= real
	b._on_unit_hurt(t, real)


func _objective() -> void:
	var o := EnemyAI.infer_objective({"win": [{"type": "reach", "rect": [33, 0, 39, 27], "ids": ["zhaoyun"]}], "lose": [{"type": "dead", "ids": ["zhaoyun"]}]})
	check(o["block"]["ids"] == ["zhaoyun"] and o["kill"] == ["zhaoyun"], "고정목표: 도달 저지 + 격살")
	var o2 := EnemyAI.infer_objective({"win": [{"type": "survive", "turns": 7}, {"type": "defeat", "ids": ["hx"]}]})
	check(o2["deadline"] == 7 and o2["protect"] == ["hx"] and o2["kill"] == ["caocao"], "고정목표: 기한 + 보호 + 기본 commander")


## Every map: the AI groups every enemy, plans a turn and picks a legal stop for each unit, quickly.
func _real_maps() -> void:
	for n in MapModel.list_maps():
		var b: Node = load("res://scripts/battle.gd").new()
		b.grid = BattleGrid.load_map(MapModel.map_path(n))
		if b.grid == null:
			continue
		for d in b.grid.units:
			if d.get("hidden", false):
				b._reserve[String(d["id"])] = d
				continue
			var u := BattleUnit.new()
			u.id = String(d["id"])
			u.display_name = String(d.get("name", u.id))
			u.side = String(d.get("side", "enemy"))
			u.cell = Vector2i(int(d["tile"][0]), int(d["tile"][1]))
			u.troop = TroopBlock.troop_for(d)
			u.general = TroopBlock.is_general(d)
			u.hold = bool(d.get("hold", false))
			u.is_boss = bool(d.get("boss", false))
			u.attack_range = int(d.get("range", 1))
			if d.has("hp"):
				u.max_hp = int(d["hp"])
				u.atk = int(d["atk"])
			u.move = int(d.get("move", 4))
			TroopRules.apply_unit(u, d)
			b.units.append(u)
		var t0 := Time.get_ticks_msec()
		var ai := EnemyAI.new(b)
		ai.plan_phase()
		var ok := true
		var n_en := 0
		for u in b.units:
			if u.side != "enemy":
				continue
			n_en += 1
			if not ai.by_unit.has(u.id):
				ok = false
			var d: Dictionary = ai.decide(u)
			if not d["reach"].has(d["stop"]):
				ok = false
		var ms := Time.get_ticks_msec() - t0
		var orders := PackedStringArray()
		for g in ai.groups:
			if not g["cur"].is_empty():
				orders.append(String(g["cur"]["order"]))
		check(ok and (n_en == 0 or not ai.groups.is_empty()), "%s: 적 %d부대, 그룹 %d (%s), %d ms" % [n, n_en, ai.groups.size(), ",".join(orders), ms])
		if n == "changban":
			check(orders.has("block"), "장판파: 조운 봉쇄 임무가 생긴다")
