extends SceneTree
## 스킬 (data/skills.json, SkillDB·SkillFX·SkillAI·Status — docs/성장_특성_스킬_장비.md 3장):
## 데이터 규모·배우는 조건·자동 장착, 장면 없는 전투에서 액티브 실행(피해·넉백·상태·치유·정화·쿨다운·횟수),
## 스킬 무효(일신시담), 상태 라운드, AI 평가, 계책 스킬 장착.
## 실행: godot --headless --path . --script tests/skills_test.gd

const MAP := "user://skills_test_map.json"
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("OK   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _battle(cols := 10, rows := 8) -> Node:
	var r := PackedStringArray()
	for y in rows:
		r.append("g".repeat(cols))
	var d := {"name": "스킬 시험", "cols": cols, "rows": rows, "field": {"legend": {"g": ["grass", 0.0]}, "rows": r}, "structures": [], "units": []}
	var f := FileAccess.open(MAP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var b: Node = load("res://scripts/battle.gd").new()
	b.grid = BattleGrid.load_map(MAP)
	b.grid.rules = {}
	b.rng.seed = 7
	TroopRules.battle = b
	TroopRules.aura_src = []
	return b


func _u(b: Node, id: String, side: String, troop: String, cell: Vector2i, extra := {}) -> BattleUnit:
	var d := {"id": id, "name": extra.get("name", id), "side": side, "troop": troop, "tile": [cell.x, cell.y], "items": []}
	d.merge(extra, true)
	d["id"] = "skt_" + id               # 맵 id(p1·e1…)가 명부 장수로 읽히지 않게
	var u := BattleUnit.new()
	u.id = id
	u.display_name = String(d["name"])
	u.side = side
	u.cell = cell
	u.troop = troop
	if d.has("hp"):
		u.max_hp = int(d["hp"])
		u.atk = int(d["atk"])
	TroopRules.apply_unit(u, d)
	u.hp = u.max_hp
	b.units.append(u)
	b.grid.units.append(d)
	Morale.init_unit(u)
	return u


func _init() -> void:
	SkillDB.load_data()
	TroopRules.load_data()
	_data()
	_learn()
	_cast()
	_status()
	_immune()
	_ai()
	_tactic_skill()
	print("fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _data() -> void:
	var p := 0
	var a := 0
	var ua := 0
	var bad: Array = []
	for id in SkillDB.ids():
		var s := SkillDB.get_s(id)
		if String(s.get("name", "")) == "" or String(s.get("description", "")) == "":
			bad.append(id)
		if SkillDB.is_passive(id):
			p += 1
			if (s.get("effect", []) as Array).is_empty():
				bad.append(id)
		elif String(s.get("owner", "")) != "":
			ua += 1
		else:
			a += 1
		if SkillDB.is_active(id) and SkillDB.tactic_of(id) == "":
			if not String(s.get("target", "")) in ["enemy", "ally", "self", "cell"] or not String(s.get("shape", "")) in ["single", "radius", "line", "cone"]:
				bad.append(id)
			for e in s.get("effects", []):
				if not String(e.get("type", "")) in ["damage", "status", "knockback", "pull", "heal", "cleanse", "morale", "self_status", "self_heal", "self_damage", "area_status"]:
					bad.append(id + ":" + String(e.get("type", "")))
				if String(e.get("type", "")) == "status" and not Status.DEF.has(String(e.get("status", ""))):
					bad.append(id + ":" + String(e.get("status", "")))
		if SkillDB.tactic_of(id) != "" and TacticDB.get_t(SkillDB.tactic_of(id)).is_empty():
			bad.append(id)
	check(p >= 24 and a >= 30 and ua >= 20, "스킬 규모: 패시브 %d, 범용 액티브 %d(계책 포함), 고유 액티브 %d" % [p, a, ua])
	check(bad.is_empty(), "모든 스킬: 한국어 이름·설명, 아는 대상·모양·효과·상태 %s" % [bad])


func _learn() -> void:
	var gl := SkillDB.learnable("guanyu", 1)
	check("u_qinglong" in gl and not ("u_changban" in gl), "관우 Lv1: 고유 청룡참 배움, 장비 것은 못 배움")
	var low := ""
	for gid in TroopRules.gens:
		var g: Dictionary = TroopRules.gens[gid]
		if int(g.get("war", 0)) < 50 and int(g.get("int", 0)) < 50 and int(g.get("lead", 0)) < 55 and int(g.get("cha", 0)) < 55 and int(g.get("pol", 0)) < 55:
			low = gid
			break
	check(low == "" or SkillDB.learnable(low, 1).size() < SkillDB.learnable(low, 15).size() or SkillDB.learnable(low, 15).size() <= 3, "약한 장수는 늦게·적게 배움 %s %d→%d" % [low, SkillDB.learnable(low, 1).size(), SkillDB.learnable(low, 15).size()])
	check(SkillDB.learnable("guanyu", 10).size() > gl.size(), "레벨이 오르면 더 배운다 %d→%d" % [gl.size(), SkillDB.learnable("guanyu", 10).size()])
	var pick := SkillDB.auto_pick("guanyu", SkillDB.learnable("guanyu", 10), 3, [], "cavalry")
	check(pick.size() == 3 and "u_qinglong" in pick, "자동 장착 3종, 고유 우선 %s" % [pick])
	var sp := SkillDB.auto_pick("zhugeliang", SkillDB.learnable("zhugeliang", 10), 3, [], "strategist")
	check(sp.size() == 3 and "u_bajin" in sp, "제갈량 자동 장착 %s" % [sp])


func _cast() -> void:
	var b := _battle()
	b.turn = 1
	var a := _u(b, "p1", "player", "cavalry", Vector2i(3, 3), {"general_id": "guanyu", "name": "관우", "skills": ["a_gangta", "a_chugyeok", "u_qinglong"]})
	var t := _u(b, "e1", "enemy", "spear", Vector2i(4, 3), {"name": "적병", "hp": 400, "atk": 10})
	check("p1" == a.id and SkillDB.actives_of(a).size() == 3, "장착한 액티브 3종 %s" % [a.get_meta("skills")])
	var tg := SkillFX.targets(b, a, "a_gangta")
	check(tg == [Vector2i(4, 3)], "강타 대상: 곁의 적 %s" % [tg])
	var hp0 := t.hp
	await SkillFX.cast(b, a, "a_gangta", Vector2i(4, 3))
	check(t.hp < hp0, "강타 피해 %d" % (hp0 - t.hp))
	check(not SkillDB.can_use(a, "a_gangta", 1) and SkillDB.ready_in(a, "a_gangta", 1) == 3 and SkillDB.can_use(a, "a_gangta", 4), "재사용 대기 3라운드")
	await SkillFX.cast(b, a, "a_chugyeok", Vector2i(4, 3))
	check(t.cell == Vector2i(6, 3), "추격: 2칸 밀어냄 %s" % [t.cell])
	# 막히면 충돌 피해
	var w := _u(b, "e2", "enemy", "spear", Vector2i(7, 3), {"name": "벽", "hp": 400, "atk": 10})
	t.cell = Vector2i(4, 3)
	t.hp = 300
	a.set_meta("skill_cd", {})
	w.cell = Vector2i(5, 3)
	await SkillFX.cast(b, a, "a_chugyeok", Vector2i(4, 3))
	check(t.cell == Vector2i(4, 3) and int(SkillFX.stats.get("a_chugyeok", {}).get("collide", 0)) >= 1, "막히면 충돌 피해")
	# 전투당 횟수
	var used_before := SkillDB.uses_left(a, "u_qinglong")
	await SkillFX.cast(b, a, "u_qinglong", Vector2i(4, 3))
	check(used_before == 2 and SkillDB.uses_left(a, "u_qinglong") == 1, "청룡참 전투당 2회 → 1회 남음")
	# 유인
	var y := _u(b, "p2", "player", "spear", Vector2i(1, 6), {"general_id": "liubei", "name": "유비", "skills": ["a_yuin"]})
	var far := _u(b, "e3", "enemy", "spear", Vector2i(1, 2), {"name": "먼적", "hp": 300, "atk": 10})
	await SkillFX.cast(b, y, "a_yuin", far.cell)
	check(far.cell == Vector2i(1, 4) and Status.has(far, "taunt"), "유인: 2칸 끌어오고 도발 %s %s" % [far.cell, Status.all(far)])
	# 치유·정화
	var h := _u(b, "p3", "player", "strategist", Vector2i(8, 7), {"general_id": "zhugeliang", "name": "제갈량", "skills": ["a_chiyu", "a_jinjeong", "a_honran"]})
	y.hp = int(y.max_hp * 0.4)
	y.cell = Vector2i(8, 6)
	var hp_y := y.hp
	await SkillFX.cast(b, h, "a_chiyu", y.cell)
	check(y.hp > hp_y, "치유 %d→%d" % [hp_y, y.hp])
	Status.apply(b, y, "poison", 3)
	Status.apply(b, y, "fear", 2)
	await SkillFX.cast(b, h, "a_jinjeong", h.cell)
	check(not Status.has(y, "poison") and not Status.has(y, "fear"), "진정: 아군 상태 이상 해제")


func _status() -> void:
	var b := _battle()
	b.turn = 1
	var p := _u(b, "p1", "player", "spear", Vector2i(2, 2), {"name": "병사", "hp": 200, "atk": 20})
	var e := _u(b, "e1", "enemy", "spear", Vector2i(3, 2), {"name": "적", "hp": 200, "atk": 20})
	check(Status.apply(b, e, "poison", 2, p), "중독 걸기")
	var hp0 := e.hp
	Status.phase_start(b, "enemy")
	check(e.hp < hp0 and e.hp >= hp0 - int(200 * 0.08) - 1, "적 차례 시작: 중독 피해 %d" % (hp0 - e.hp))
	Status.phase_start(b, "player")
	check(int(Status.all(e)["poison"]["turns"]) == 1, "아군 차례 시작에 적 상태 1라운드 줄어듦")
	Status.phase_start(b, "player")
	check(not Status.has(e, "poison"), "다 줄면 풀린다")
	Status.apply(b, e, "atk_up", 2)
	check(TroopRules.sum_mod(e, "atk", {}, "mul") > 1.19, "공격 상승은 수정자로")
	var mv := p.move
	var okb := Status.apply(b, p, "bind", 1)
	check(okb and p.move == 0, "속박: 이동 0 (%s %d %s)" % [okb, p.move, Status.all(p)])
	Status.remove(p, "bind")
	check(p.move == mv, "풀리면 이동 원래대로")
	Status.apply(b, e, "fear", 1)
	check(not Status.can_counter(b, p, e, true), "공포: 반격 불가")
	Status.apply(b, e, "stun", 1)
	check(await Status.status_act(b, e), "기절: 차례를 잃는다")


func _immune() -> void:
	var b := _battle()
	b.turn = 1
	var z := _u(b, "p1", "player", "cavalry", Vector2i(5, 5), {"general_id": "zhaoyun", "name": "조운"})
	var s := _u(b, "e1", "enemy", "strategist", Vector2i(5, 2), {"general_id": "simayi", "name": "사마의", "skills": ["a_honran"]})
	var arch := _u(b, "e2", "enemy", "bow", Vector2i(7, 5), {"name": "궁병", "hp": 200, "atk": 40})
	b.units = b.units           # 홀로 선 조운
	b.map_path = "res://data/maps/changban.json"     # 무효는 장판파에서만
	await SkillFX.cast(b, s, "a_honran", z.cell)
	check(not Status.has(z, "confuse"), "일신시담: 홀로면 적 스킬 무효")
	var cb := TroopRules.combat(arch, z, b)
	check(float(cb["mult"]) == 0.0, "일신시담: 홀로면 원거리 무효 (예측 피해 0)")
	check(SkillAI.value(b, s, "a_honran", z.cell) <= 0.0, "AI 는 무효인 대상에 스킬을 쓰지 않는다")
	b.map_path = "res://data/maps/hulao_liubei.json"
	var zm := float(TroopRules.combat(arch, z, b)["mult"])
	check(zm > 0.0, "장판파 밖에서는 원거리 무효 없음")
	var plain := _u(b, "p9", "player", "cavalry", Vector2i(9, 7), {"name": "기병"})
	var pm := float(TroopRules.combat(arch, plain, b)["mult"])
	check(zm < pm * 0.75, "일신시담 평상시: 원거리 피해 감소 (%.2f vs %.2f)" % [zm, pm])
	plain.hp = 0
	check(absf(TroopRules.sum_mod(z, "skill_resist", {}, "chance") - 0.25) < 0.01, "일신시담 평상시: 책략 25% 무효")
	b.map_path = "res://data/maps/changban.json"
	var ally := _u(b, "p2", "player", "spear", Vector2i(5, 6), {"name": "곁"})
	check(float(TroopRules.combat(arch, z, b)["mult"]) > 0.0, "곁에 아군이 있으면 무효가 풀린다")
	ally.hp = 0


func _ai() -> void:
	var b := _battle()
	b.turn = 1
	var l := _u(b, "e0", "enemy", "cavalry", Vector2i(4, 4), {"general_id": "lvbu", "name": "여포", "skills": ["u_wushuang"]})
	for c in [Vector2i(3, 4), Vector2i(5, 4), Vector2i(4, 3)]:
		_u(b, "p%d%d" % [c.x, c.y], "player", "spear", c, {"name": "병", "hp": 120, "atk": 15})
	var best := SkillAI.best(b, l)
	check(String(best[1]) == "u_wushuang" and SkillAI.worth_it(best), "AI: 셋에 둘러싸이면 무쌍난무 (값 %.2f)" % float(best[0]))
	# 여포 천하무쌍: 공포 오라
	b.rng.seed = 3
	var n := 0
	for i in 6:
		Status.phase_start(b, "enemy")
		for u in b.units:
			if u.side == "player" and Status.has(u, "fear"):
				n += 1
				Status.remove(u, "fear")
	check(n >= 3, "천하무쌍: 2칸 적이 라운드마다 공포 (%d회)" % n)
	# 유비 인덕: 주기 회복
	var b2 := _battle()
	b2.turn = 2
	var lb := _u(b2, "p0", "player", "spear", Vector2i(2, 2), {"general_id": "liubei", "name": "유비"})
	var w := _u(b2, "p1", "player", "spear", Vector2i(4, 3), {"name": "부상병", "hp": 200, "atk": 10})
	w.hp = 50
	Status.phase_start(b2, "player")
	check(w.hp > 50, "인덕: 3칸 안 아군 회복 %d" % w.hp)


func _tactic_skill() -> void:
	var b := _battle()
	var u := _u(b, "p1", "player", "cavalry", Vector2i(2, 2), {"general_id": "guanyu", "name": "관우", "skills": ["t_fire", "p_yeongyeok"]})
	check("fire" in u.tactics, "계책 스킬 장착 → 계책 (숫자키·AI) %s" % [u.tactics])
	check(TroopRules.sum_mod(u, "double_strike", {"attacking": true}, "chance") > 0.29, "패시브 연격 30%")
