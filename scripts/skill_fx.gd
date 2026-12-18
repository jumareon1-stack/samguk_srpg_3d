class_name SkillFX
extends RefCounted
## 액티브 스킬 실행 (data/skills.json, docs/성장_특성_스킬_장비.md 3장). 사람(BattleExt 스킬 막대)·적 AI·아군 자동
## 전투(EnemyAI → SkillAI)가 함께 쓴다. targets() 고를 수 있는 칸, area() 효과 칸, cast() 실행.
## 모양: single 하나 / radius 반경(마름모) / line 직선 / cone 부채꼴. 대상: enemy / ally / self / cell.
## 효과: damage(공격 배율·관통·불) status knockback pull heal cleanse morale self_status self_heal self_damage area_status.

static var stats: Dictionary = {}     # 시뮬 집계: skill id -> {uses, dmg, kills, hits, status, heal}


static func _s(id: String) -> Dictionary:
	return SkillDB.get_s(id)


static func range_of(b: Node, u: Node, id: String) -> Vector2i:
	var s := _s(id)
	var r: Array = s.get("range", [1, 1])
	var mx := int(r[1])
	if bool(s.get("use_attack_range", false)):
		mx = maxi(mx, int(b._range_of(u, u.cell)) if b.has_method("_range_of") else u.attack_range)
	return Vector2i(int(r[0]), mx)


## Does this effect hit foes (damage, negative status, push/pull) or friends (heal, buffs)?
static func hits_foes(e: Dictionary) -> bool:
	var t := String(e.get("type", ""))
	if t in ["damage", "knockback", "pull", "area_status"]:
		return true
	if t == "status":
		return bool(Status.DEF.get(String(e.get("status", "")), {}).get("neg", true))
	return false


static func _foe_skill(id: String) -> bool:
	for e in _s(id).get("effects", []):
		if hits_foes(e):
			return true
	return false


## Free cell next to `t` that u can walk to this action (dash), nearest first; (-1,-1) if none.
static func dash_cell(b: Node, u: Node, t_cell: Vector2i, reach: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bc := 1 << 30
	for d in BattleGrid.DIRS:
		var c := t_cell + d
		if c == u.cell:
			return c
		if reach.has(c) and b._unit_at(c) == null and int(reach[c]["cost"]) < bc:
			bc = int(reach[c]["cost"])
			best = c
	return best


static func _dash_reach(b: Node, u: Node, id: String) -> Dictionary:
	var rg := range_of(b, u, id)
	return b.grid.reachable(u.cell, rg.y, b.land.walls(b._cells_of("enemy" if u.side == "player" else "player")), b._cost_fn(u))


## Cells u may aim skill id at from where it stands.
static func targets(b: Node, u: Node, id: String) -> Array[Vector2i]:
	var s := _s(id)
	var out: Array[Vector2i] = []
	var rg := range_of(b, u, id)
	var tgt := String(s.get("target", "enemy"))
	match tgt:
		"self":
			out.append(u.cell)
		"enemy", "ally":
			var reach := _dash_reach(b, u, id) if bool(s.get("dash", false)) else {}
			for o in b.units:
				if o.hp <= 0 or (o.side == u.side) != (tgt == "ally"):
					continue
				if tgt == "ally" and o == u and rg.x > 0:
					continue
				var dd := BattleGrid.manhattan(o.cell, u.cell)
				if dd < rg.x or dd > rg.y:
					continue
				if bool(s.get("dash", false)) and dash_cell(b, u, o.cell, reach).x < 0:
					continue
				out.append(o.cell)
		"cell":
			var shape := String(s.get("shape", "radius"))
			if shape in ["line", "cone"]:
				for d in BattleGrid.DIRS:
					if b.grid.in_bounds(u.cell + d):
						out.append(u.cell + d)
			else:
				for dy in range(-rg.y, rg.y + 1):
					for dx in range(-rg.y, rg.y + 1):
						var c: Vector2i = u.cell + Vector2i(dx, dy)
						var dd := absi(dx) + absi(dy)
						if dd >= rg.x and dd <= rg.y and b.grid.in_bounds(c) and b.grid.active.has_point(c):
							out.append(c)
	return out


## Cells the skill affects when aimed at c.
static func area(b: Node, u: Node, id: String, c: Vector2i) -> Array[Vector2i]:
	var s := _s(id)
	var out: Array[Vector2i] = []
	var shape := String(s.get("shape", "single"))
	match shape:
		"single":
			out.append(c)
		"radius":
			var r := int(s.get("radius", 1))
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var cc := c + Vector2i(dx, dy)
					if absi(dx) + absi(dy) <= r and b.grid.in_bounds(cc):
						out.append(cc)
		"line", "cone":
			var d := Vector2i(signi(c.x - u.cell.x), signi(c.y - u.cell.y))
			if d == Vector2i.ZERO:
				d = Vector2i(0, 1)
			if d.x != 0 and d.y != 0:
				d.y = 0
			var side := Vector2i(-d.y, d.x)
			var n := int(s.get("length", 3))
			for k in range(1, n + 1):
				var base: Vector2i = u.cell + d * k
				var w := (k - 1) if shape == "cone" else 0
				for l in range(-w, w + 1):
					var cc := base + side * l
					if b.grid.in_bounds(cc):
						out.append(cc)
	return out


## Units the skill would touch at c: [foes, friends].
static func touched(b: Node, u: Node, id: String, c: Vector2i) -> Array:
	var cells := {}
	for x in area(b, u, id, c):
		cells[x] = true
	var foes: Array = []
	var friends: Array = []
	var s := _s(id)
	for o in b.units:
		if o.hp <= 0 or not cells.has(o.cell):
			continue
		if o.side == u.side:
			if o != u or String(s.get("target", "")) in ["self", "ally"]:
				friends.append(o)
		else:
			foes.append(o)
	if String(s.get("target", "")) == "self" and not u in friends:
		friends.append(u)
	return [foes, friends]


## Estimated damage of skill power p by u on t (the plain-attack formula × power × skill_power, pierce).
static func est_damage(b: Node, u: Node, t: Node, e: Dictionary) -> float:
	var cb := TroopRules.combat(u, t, b, false)
	var pierce := float(e.get("pierce", 0.0))
	var base: float = u.atk * float(cb["mult"]) * (1.0 - float(cb["def"]) * (1.0 - pierce))
	if String(e.get("element", "")) == "fire":
		base *= TroopRules.fire_mult(t)
	base *= Morale.atk_mult(u) * Morale.taken_mult(t)
	return base * float(e.get("power", 1.0)) * TroopRules.sum_mod(u, "skill_power", {}, "mul")


static func _status_chance(u: Node, t: Node, e: Dictionary) -> float:
	var ch := float(e.get("chance", 1.0))
	if bool(e.get("int_based", false)):
		var ia := float(u.get_meta("stats", {}).get("int", 60))
		var it := float(t.get_meta("stats", {}).get("int", 50))
		ch *= clampf(0.75 + (ia - it) / 100.0 + TroopRules.sum_mod(u, "tactic_hit", {}, "add") - TroopRules.sum_mod(t, "tactic_resist", {}, "add"), 0.25, 1.0)
	return ch


static func _note(id: String, k: String, v := 1.0) -> void:
	var st: Dictionary = stats.get(id, {})
	st[k] = float(st.get(k, 0.0)) + v
	stats[id] = st


## Use skill id aimed at c. Awaitable. The caller ends the unit's turn.
static func cast(b: Node, u: Node, id: String, c: Vector2i) -> void:
	var s := _s(id)
	if s.is_empty() or u.hp <= 0:
		return
	var turn := int(b.turn)
	var cd := SkillDB.cooldown_of(id, u)
	if cd > 0:
		var m: Dictionary = (u.get_meta("skill_cd", {}) as Dictionary).duplicate()
		m[id] = turn + cd
		u.set_meta("skill_cd", m)
	var used: Dictionary = (u.get_meta("skill_used", {}) as Dictionary).duplicate()
	used[id] = int(used.get(id, 0)) + 1
	u.set_meta("skill_used", used)
	_note(id, "uses")
	var name := String(s.get("name", id))
	Morale.msg(b, "%s — %s!" % [u.display_name, name])
	if u.is_inside_tree() and u.has_method("shout") and DisplayServer.get_name() != "headless":
		u.shout(name, Color(1.0, 0.8, 0.35))
		Sfx.play("cast")
	var blog = b.get("blog")
	if blog and blog.has_method("ev"):
		blog.ev("skill", {"id": id, "by": u.id, "side": u.side, "at": [c.x, c.y], "from": [u.cell.x, u.cell.y]})
	# 돌진: 대상 곁으로 달려간다
	if bool(s.get("dash", false)):
		var t0 = b._unit_at(c)
		if t0 != null:
			var reach := _dash_reach(b, u, id)
			var dc := dash_cell(b, u, c, reach)
			if dc.x >= 0 and dc != u.cell:
				var path: Array[Vector2i] = b.grid.path_to(reach, dc)
				if u.is_inside_tree():
					await u.walk(b.grid, path)
				else:
					u.cell = dc
				u.set_meta("moved", int(u.get_meta("moved", 0)) + path.size())
	if u.is_inside_tree():
		u.face_cell(b.grid, c)
		u.play("attack")
		if u.get("block") and u.block:
			u.block.thrust()
	var tw := touched(b, u, id, c)
	var foes: Array = tw[0]
	var friends: Array = tw[1]
	# 적: 스킬 무효·반계 먼저
	var live_foes: Array = []
	if _foe_skill(id):
		for t in foes:
			if not Status.negates_skill(b, t):
				live_foes.append(t)
	b.dmg_src = {"by": u, "kind": "skill", "tactic": id}
	for e in s.get("effects", []):
		var ty := String(e.get("type", ""))
		match ty:
			"damage":
				for t in live_foes:
					if t.hp <= 0:
						continue
					var r: float = b.rng.randf_range(0.9, 1.1) if b.get("rng") is RandomNumberGenerator else 1.0
					var dm := maxi(1, int(round(est_damage(b, u, t, e) * r)))
					dm = Status.pre_hit(b, u, t, dm) if String(s.get("shape", "")) == "single" else dm
					if dm <= 0:
						continue
					_fx_hit(b, u, t, e)
					var was: int = t.hp
					t.take_damage(dm)
					_note(id, "dmg", minf(dm, was))
					_note(id, "hits")
					TroopRules.gain_exp(u, TroopRules.exp_for(u, t, dm, t.hp <= 0))
					if t.hp <= 0:
						_note(id, "kills")
						var kf := int(e.get("kill_fear", 0))
						if kf > 0:
							for o in b.units:
								if o.side == t.side and o.hp > 0 and BattleGrid.manhattan(o.cell, t.cell) <= kf:
									Status.apply(b, o, "fear", 2, u)
			"status":
				var st := String(e.get("status", ""))
				var targets: Array = live_foes if hits_foes(e) else friends
				for t in targets:
					if t.hp > 0 and Status.apply(b, t, st, int(e.get("turns", 1)), u, _status_chance(u, t, e) if hits_foes(e) else float(e.get("chance", 1.0))):
						_note(id, "status")
			"area_status":
				var r := int(e.get("radius", 1))
				var hit_any := {}
				for t in live_foes:
					for o in b.units:
						if o.side != u.side and o.hp > 0 and BattleGrid.manhattan(o.cell, t.cell) <= r and not hit_any.has(o):
							hit_any[o] = true
							if not Status.skill_proof(o) and Status.apply(b, o, String(e.get("status", "fear")), int(e.get("turns", 1)), u, float(e.get("chance", 1.0))):
								_note(id, "status")
			"knockback", "pull":
				for t in live_foes:
					if t.hp > 0:
						await _push(b, u, t, int(e.get("cells", 1)), ty == "pull", float(e.get("collide", 0.0)), id)
			"heal":
				var hp_m := TroopRules.sum_mod(u, "heal_power", {}, "mul")
				for t in friends:
					if t.hp > 0 and t.hp < t.max_hp:
						var amt := mini(t.max_hp - t.hp, maxi(1, int(t.max_hp * float(e.get("amount", 0.2)) * hp_m)))
						t.hp += amt
						Status._bar(t)
						_note(id, "heal", amt)
						if t.is_inside_tree() and t.has_method("shout") and DisplayServer.get_name() != "headless":
							t.shout("+%d" % amt, Color(0.5, 0.95, 0.55))
							Sfx.play("heal")
			"cleanse":
				for t in friends:
					_note(id, "cleansed", Status.cleanse(t))
			"morale":
				for t in friends:
					Morale.add(b, t, float(e.get("amount", 10)))
			"self_status":
				Status.apply(b, u, String(e.get("status", "atk_up")), int(e.get("turns", 2)), u)
			"self_heal":
				var amt := mini(u.max_hp - u.hp, int(u.max_hp * float(e.get("amount", 0.2))))
				if amt > 0:
					u.hp += amt
					Status._bar(u)
					_note(id, "heal", amt)
			"self_damage":
				var amt := mini(u.hp - 1, int(u.max_hp * float(e.get("amount", 0.2))))
				if amt > 0:
					u.hp -= amt
					Status._bar(u)
	b.dmg_src = {}
	u.set_meta("attacked_once", true)
	if u.is_inside_tree():
		await b.get_tree().create_timer(0.45).timeout


static func _fx_hit(b: Node, u: Node, t: Node, e: Dictionary) -> void:
	if not t.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var dir: Vector3 = (t.position - u.position)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	if String(e.get("element", "")) == "fire":
		FxSkill.flames(b, t.position + Vector3(0, 0.3, 0), 18, 0.5, 1.2)
		Sfx.play("fire", -2.0)
	elif String(e.get("element", "")) == "thunder" and b.get("_cam") != null:
		FxSkill.lightning(b, t.position + Vector3(0, 6, 0), t.position, b.get("_cam"))
	else:
		Sfx.play("hit_heavy" if float(e.get("power", 1.0)) >= 1.6 else "hit")
		FxSkill.slash(b, t.position + Vector3(0, 0.45, 0), dir, b.get("_cam"), float(e.get("power", 1.0)) >= 1.6)
	t.knockback(dir, 0.12)


## Push t away from u (or pull toward) by n cells; blocked → collision damage (collide × max HP).
static func _push(b: Node, u: Node, t: Node, n: int, pull: bool, collide: float, id: String) -> void:
	if TroopRules.has_flag(t, "unmovable", {}):
		if t.is_inside_tree() and t.has_method("shout") and DisplayServer.get_name() != "headless":
			t.shout("버팀", Color(0.85, 0.85, 0.9))
		return
	var d: Vector2i = t.cell - u.cell
	var step := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	if pull:
		step = -step
	var pr := push_path(b, t, step, n, pull)
	if not pr["cells"].is_empty():
		t.cell = pr["cells"][-1]
		_note(id, "pushed")
		if t.is_inside_tree():
			var tw: Tween = t.create_tween()
			tw.tween_property(t, "position", b.grid.world_pos(t.cell), 0.25)
			await tw.finished
			if t.get("block") and t.block:
				t.block.snap()
		else:
			t.position = b.grid.world_pos(t.cell) if b.grid.has_method("world_pos") else t.position
	var fd := fall(t, float(pr["drop"]))
	if fd > 0:
		_note(id, "dmg", fd)
		_note(id, "fall")
	if pr["blocked"] and collide > 0.0 and not pull and t.hp > 0:
		var cd := maxi(1, int(t.max_hp * collide))
		t.take_damage(cd)
		_note(id, "dmg", cd)
		_note(id, "collide")


static func _pr(path: String, def: float) -> float:
	return RulesData.num("battlefield", "push." + path, def)


## t 를 step 쪽으로 n 칸 밀 때 (아무것도 바꾸지 않는 계산): {cells: 지나는 칸, drop: 떨어진 높이, blocked: 부딪혔나}.
## 내리막이면 더 구르고, 오르막은 힘이 더 들며, 오를 수 없는 턱은 벽이다. 성벽·절벽 아래로는 떨어진다.
static func push_path(b: Node, t: Node, step: Vector2i, n: int, pull := false) -> Dictionary:
	var out := {"cells": [], "drop": 0.0, "blocked": false}
	var cur: Vector2i = t.cell
	var left := n
	var rolled := pull
	while left > 0 and step != Vector2i.ZERO:
		var nx := cur + step
		var other = b._unit_at(nx)
		if pull and other != null:
			break
		var dh: float = b.grid.height(nx) - b.grid.height(cur)
		if not b.grid.passable(nx) or other != null or TroopRules.move_cost(t, b.grid, nx) <= 0 or dh > BattleGrid.CLIMB:
			out["blocked"] = true
			break
		left -= int(_pr("up_cost", 2)) if dh > 0.15 else 1
		if left < 0:
			break                                        # 비탈을 밀어 올릴 힘이 모자란다
		out["cells"].append(nx)
		cur = nx
		if dh < -0.15:
			out["drop"] += -dh
			if not rolled:
				rolled = true
				left += int(_pr("roll", 1))
	return out


## 높이 drop 만큼 떨어진 부대의 피해 (계산만).
static func fall_damage(t: Node, drop: float) -> int:
	if drop < _pr("fall_min", 0.2):
		return 0
	return maxi(1, int(t.max_hp * minf(_pr("fall_max", 0.25), _pr("fall_base", 0.03) + _pr("fall_per", 0.18) * drop)))


static func fall(t: Node, drop: float) -> int:
	var d := fall_damage(t, drop)
	if d <= 0 or t.hp <= 0:
		return 0
	if t.is_inside_tree() and t.has_method("shout") and DisplayServer.get_name() != "headless":
		t.shout("추락!" if drop >= BattleGrid.CLIMB else "굴러떨어짐", Color(0.95, 0.75, 0.4))
		Fx.dust(t.get_parent(), t.position, Vector3.UP, 14)
	t.take_damage(d)
	return d


## u 가 효과 e(knockback·pull)로 t 를 밀 때의 기대: {cells, drop, blocked, fall, collide, stands}.
static func push_preview(b: Node, u: Node, t: Node, e: Dictionary) -> Dictionary:
	if TroopRules.has_flag(t, "unmovable", {}):
		return {"cells": [], "drop": 0.0, "blocked": false, "fall": 0, "collide": 0, "stands": true}
	var d: Vector2i = t.cell - u.cell
	var step := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	var pull := String(e["type"]) == "pull"
	var pr := push_path(b, t, -step if pull else step, int(e.get("cells", 1)), pull)
	pr["fall"] = fall_damage(t, float(pr["drop"]))
	pr["collide"] = maxi(1, int(t.max_hp * float(e.get("collide", 0.0)))) if pr["blocked"] and float(e.get("collide", 0.0)) > 0.0 and not pull else 0
	pr["stands"] = false
	return pr
