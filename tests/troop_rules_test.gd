extends SceneTree
## 병종 상성·능력·장수 능력치 규칙 (TroopRules). 가짜 전투(MockBattle) 위에서 피해 배율을 잰다.

class MockBattle extends Node:
	var grid: BattleGrid
	var units: Array = []
	var _nature = null
	var turn := 1


func _unit(b: MockBattle, name: String, troop: String, side: String, cell: Vector2i, extra := {}) -> BattleUnit:
	var u := BattleUnit.new()
	u.display_name = name
	u.troop = troop
	u.side = side
	u.cell = cell
	var d := {"name": name, "troop": troop}
	d.merge(extra, true)
	if d.has("hp"):          # what BattleUnit.setup does with map values
		u.max_hp = int(d["hp"])
		u.atk = int(d["atk"])
	TroopRules.apply_unit(u, d)
	b.units.append(u)
	return u


func _open_row(g: BattleGrid, n: int) -> Vector2i:
	for y in g.rows:
		for x in g.cols - n:
			var ok := true
			for k in n:
				var c := Vector2i(x + k, y)
				if not g.passable(c) or g.defense(c) > 0.0 or String(g.tile(c).get("type", "")) in ["forest", "marsh", "paddy", "hill_high", "scree", "reed_bank", "dune", "snow_forest", "tidal_flat"]:
					ok = false
			if ok:
				return Vector2i(x, y)
	return Vector2i(1, 1)


func _init() -> void:
	var b := MockBattle.new()
	b.grid = BattleGrid.load_map("res://data/maps/field_samples.json")
	var fails := 0
	var checks := []
	var o := _open_row(b.grid, 4)        # four plain cells in a row: no cover, charge allowed
	var sp := _unit(b, "보병대", "spear", "player", o)
	var cav := _unit(b, "기병대", "cavalry", "enemy", o + Vector2i(1, 0))
	var bow := _unit(b, "궁병대", "bow", "enemy", o + Vector2i(3, 0))
	var hv := _unit(b, "중보병대", "heavy", "enemy", Vector2i(1, 2))
	checks.append(["창 > 기병 (×1.25)", is_equal_approx(TroopRules.combat(sp, cav, b)["mult"], 1.25)])
	checks.append(["기병 > 궁 (×1.3 이상)", TroopRules.combat(cav, bow, b)["mult"] >= 1.29])
	checks.append(["궁 > 보병", TroopRules.combat(bow, sp, b)["mult"] > 1.0])
	checks.append(["중보병은 화살에 강함", TroopRules.combat(bow, hv, b)["mult"] < 0.8])
	cav.set_meta("moved", 3)
	checks.append(["기병 돌격 (3칸 이동 뒤)", TroopRules.combat(cav, sp, b)["mult"] > TroopRules.combat(cav, sp, b, true)["mult"]])
	var nu := _unit(b, "노병대", "crossbow", "player", Vector2i(5, 5))
	checks.append(["노병은 붙은 적 못 쏨", not TroopRules.can_attack(nu, 1) and TroopRules.can_attack(nu, 2)])
	var xd := _unit(b, "선등사", "xiandeng", "player", Vector2i(6, 6))
	checks.append(["선등사 대기병 선제", TroopRules.first_strike(xd, cav)])
	var rt := _unit(b, "등갑병", "rattan", "player", Vector2i(7, 7))
	checks.append(["등갑병 불 2배", TroopRules.fire_mult(rt) >= 2.0])
	var hb := _unit(b, "대극사", "daji", "player", Vector2i(8, 8))
	checks.append(["장병 거마: 기병 반격 배율 ↑", TroopRules.counter_mult(hb, cav) > 0.5])
	var emp := _unit(b, "헌제", "emperor", "player", Vector2i(10, 10))
	var guard := _unit(b, "어림군", "spear", "player", Vector2i(10, 11))
	checks.append(["어가는 공격 불가", not TroopRules.can_attack(emp, 1)])
	checks.append(["천자 곁 아군 공격 ↑", TroopRules.aura(guard, b.units, "aura_atk") > 1.0])
	var zy := _unit(b, "조운", "cavalry", "player", Vector2i(12, 12))
	var anon := _unit(b, "기병대", "cavalry", "player", Vector2i(12, 13))
	checks.append(["조운: 능력치로 HP·공격 ↑ (%d/%d vs %d/%d)" % [zy.max_hp, zy.atk, anon.max_hp, anon.atk], zy.max_hp > anon.max_hp and zy.atk > anon.atk])
	var kept := _unit(b, "조운", "cavalry", "player", Vector2i(13, 12), {"hp": 160, "atk": 44, "items": []})
	checks.append(["맵에 적힌 hp/atk 우선", kept.max_hp == 160 and kept.atk == 44])
	var wd := _unit(b, "무당비군", "wudang", "player", Vector2i(4, 4))
	var c_hill := -1
	for y in b.grid.rows:
		for x in b.grid.cols:
			if String(b.grid.tile(Vector2i(x, y)).get("type", "")) in ["forest", "hill"] and b.grid.passable(Vector2i(x, y)):
				c_hill = x + y * 1000
	if c_hill >= 0:
		var hc := Vector2i(c_hill % 1000, c_hill / 1000)
		checks.append(["무당비군 숲·언덕 비용 1", TroopRules.move_cost(wd, b.grid, hc) == 1])
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
