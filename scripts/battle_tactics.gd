class_name BattleTactics extends RefCounted
## 책사의 계책: 겨눌 수 있는 칸과 효과. 숫자는 data/tactics.json (TacticDB).

var battle: Battle


func _init(b: Battle) -> void:
	battle = b


## Tactic power after weather (Nature.tactic_mult): rain damps fire and feeds thunder and water.
func weather_mult(kind: String) -> float:
	var m: Variant = TacticDB.weather_mult(kind, String(battle._nature.weather) if battle._nature else "clear")
	if m != null:
		return float(m)
	return battle._nature.tactic_mult(kind) if battle._nature else 1.0


## Cells the unit at `at` can aim `kind` at (2 tiles, +1 on high ground).
func targets(u: BattleUnit, at: Vector2i, kind: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rg := TacticDB.range_of(kind)
	var r := rg.y + (battle.grid.range_bonus(at) if TacticDB.high_ground(kind) else 0)
	var rmin := maxi(1, rg.x)
	if kind == "rally":
		out.append(at)
		return out
	if kind == "dragon_line":             # straight lines, 2..5 tiles
		for d in BattleGrid.DIRS:
			for k in range(maxi(1, rg.x), rg.y + 1):
				var c: Vector2i = at + d * k
				if battle.grid.in_bounds(c) and battle.grid.active.has_point(c) and not battle.land.is_water(c):
					out.append(c)
		return out
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := at + Vector2i(dx, dy)
			if absi(dx) + absi(dy) > r or absi(dx) + absi(dy) < rmin or not battle.grid.in_bounds(c) or not battle.grid.active.has_point(c):
				continue
			match kind:
				"tail":
					if battle.grid.tile(c)["pass"] and not battle.land.is_water(c):
						out.append(c)
				"thunder":
					var tu := battle._unit_at(c)
					if tu and tu.side != u.side and tu.hp > 0:
						out.append(c)
				"dragon":
					if battle.grid.tile(c)["pass"] and not battle.land.is_water(c):
						out.append(c)
				"fire":
					if (battle.land.burn_chance(c) > 0.0 or battle.grid.tile(c).has("flammable")) and not battle.land.fire.has(c) and not battle.land.burnt.has(c) \
							and not battle.land.flood.has(c) and not battle.land.mud.has(c):
						out.append(c)
				"water":
					if battle.grid.tile(c)["pass"] and not battle.land.is_water(c) and battle.land.near_water(c).x >= 0:
						out.append(c)
				"rock":
					if battle.grid.tile(c)["pass"] and battle.grid.height(at) - battle.grid.height(c) >= 0.28:
						out.append(c)
	return out


## The effect itself (also used by the --tactic preview without a caster).
func cast(kind: String, c: Vector2i, src: Vector3, by: BattleUnit = null, from_cell := Vector2i(-1, -1)) -> void:
	if battle.blog: battle.blog.tactic(kind, c, by)
	var atk := int((by.atk if by else 30) * weather_mult(kind) * (TroopRules.tactic_power(by, kind) if by else 1.0))
	battle.dmg_src = {"by": by, "kind": "tactic", "tactic": kind}
	if by:
		battle._score().cast_begin(by, kind)
	var fc := by.cell if by else from_cell
	var ag := (by.position if by else src - Vector3(0, 0.7, 0))      # caster's feet, for the seal
	var b := battle.grid.world_pos(c)
	if by:
		await battle._cut_in(by, battle.TACTIC_NAME.get(kind, kind), battle.TACTIC_COL.get(kind, Color(1, 0.8, 0.5)))
	match kind:
		"fire":
			await FxSkill.fire(battle, ag, b)
			battle.land.ignite(c)
			for d in BattleGrid.DIRS:
				if battle.grid.in_bounds(c + d) and battle.rng.randf() < battle.land.burn_chance(c + d) * battle.land.wind.mult(d):
					battle.land.ignite(c + d)
			if await battle.land.flare([c] + BattleGrid.DIRS.map(func(d): return c + d).filter(func(n): return battle.land.fire.has(n)), int(BattleLand.tinder_num("burst", 2))) > 0:
				battle._set_msg("화계! 마른 갈대가 삽시간에 타오른다")
			else:
				battle._set_msg("화계! 불길이 일어난다")
		"dragon":
			battle._set_msg("화룡계! 불의 용을 부른다")
			await FxSkill.dragon(battle, ag, b, battle._cam)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var n := c + Vector2i(dx, dy)
					var dist := absi(dx) + absi(dy)
					if dist > 2 or not battle.grid.in_bounds(n):
						continue
					var t := battle._unit_at(n)
					if t and t.hp > 0 and (by == null or t.side != by.side):
						t.knockback(battle.grid.world_pos(n) - b + Vector3(0.01, 0, 0), 0.25)
						t.take_damage(maxi(TacticDB.min_damage(kind, 15), int(atk * TacticDB.power(kind, "center" if dist == 0 else "ring1" if dist == 1 else "ring2", 1.6 if dist == 0 else 1.1 if dist == 1 else 0.7))))
					if dist <= 1 or battle.rng.randf() < 0.7:
						battle.land.ignite(n, true)
			battle._set_msg("화룡계! 불의 용이 내리꽂혀 큰불이 번진다")
		"dragon_line":
			var step := Vector2i(signi(c.x - fc.x), signi(c.y - fc.y))
			var path: Array[Vector2i] = []
			var n := fc + step
			while true:
				path.append(n)
				if n == c:
					break
				n += step
			var pts: Array[Vector3] = []
			for pc in path:
				pts.append(battle.grid.world_pos(pc))
			battle._set_msg("화룡돌격! 불의 용이 땅을 가르며 달린다")
			var hit_cell := func(i: int):
				var pc: Vector2i = path[i]
				var t := battle._unit_at(pc)
				if t and t.hp > 0 and (by == null or t.side != by.side):
					t.knockback(Vector3(step.x, 0, step.y), 0.2)
					t.take_damage(maxi(TacticDB.min_damage(kind, 12), int(atk * TacticDB.power(kind, "line", 1.1))))
				if not battle.land.is_water(pc):
					battle.land.ignite(pc, true)
			await FxSkill.dragon_line(battle, ag, pts, battle._cam, hit_cell)
			battle._set_msg("화룡돌격! 지나간 자리마다 불길이 인다")
		"tail":
			var fwd := Vector2i(signi(c.x - fc.x), signi(c.y - fc.y))
			if absi(c.x - fc.x) >= absi(c.y - fc.y):
				fwd = Vector2i(signi(c.x - fc.x), 0)
			else:
				fwd = Vector2i(0, signi(c.y - fc.y))
			if fwd == Vector2i.ZERO:
				fwd = Vector2i(1, 0)
			var side := Vector2i(-fwd.y, fwd.x)
			var cells: Array[Vector2i] = [c - side, c, c + side]
			var pts: Array[Vector3] = []
			for hc in cells:
				pts.append(battle.grid.world_pos(hc))
			var pivot := battle.grid.world_pos(c - side * 2 + fwd)
			battle._set_msg("청룡미! 청룡이 꼬리로 후려친다")
			var hit := func(i: int):
				var hc: Vector2i = cells[i]
				if not battle.grid.in_bounds(hc):
					return
				var t := battle._unit_at(hc)
				if t and t.hp > 0 and (by == null or t.side != by.side):
					t.take_damage(maxi(TacticDB.min_damage(kind, 12), int(atk * TacticDB.power(kind, "row", 1.0))))
					var pr := SkillFX.push_path(battle, t, fwd, 1)
					if t.hp > 0 and not pr["cells"].is_empty():
						var dest: Vector2i = pr["cells"][-1]
						t.cell = dest                        # swept a tile back
						var tw := t.create_tween()
						tw.tween_property(t, "position", battle.grid.world_pos(dest), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
						SkillFX.fall(t, float(pr["drop"]))
						if battle.land.fire.has(dest):                  # 조합: 불길 속으로 내동댕이
							t.take_damage(maxi(8, int(t.max_hp * TacticDB.power(kind, "into_fire_big" if battle.land.is_big(dest) else "into_fire_small", 0.2 if battle.land.is_big(dest) else 0.08))))
							t.shout("불 속으로!", Color(1.0, 0.5, 0.15))
					else:
						t.knockback(Vector3(fwd.x, 0, fwd.y), 0.25)
			await FxSkill.tail_sweep(battle, ag, pivot, b, pts, battle._cam, hit)
			battle._set_msg("청룡미! 꼬리에 맞은 부대가 밀려난다")
		"thunder":
			await FxSkill.lightning(battle, ag, b, battle._cam)
			var wet := battle.land.is_wet(c)
			var t := battle._unit_at(c)
			if t and t.hp > 0:
				t.knockback(Vector3(0.01, 0, 0.01), 0.1)
				t.take_damage(maxi(TacticDB.min_damage(kind, 12), int(atk * TacticDB.power(kind, "center_wet" if wet else "center", 2.4 if wet else 1.5))))
				if wet:
					t.shout("감전!", Color(0.6, 0.8, 1.0))
			battle.land.scorch[c] = true
			if wet:
				# 조합: 물을 타고 번지는 벼락 — wet cells connected to the strike (within 3) carry the current
				var seen := {c: true}
				var q: Array[Vector2i] = [c]
				var chained := 0
				while not q.is_empty():
					var cur: Vector2i = q.pop_front()
					for d in BattleGrid.DIRS:
						var n: Vector2i = cur + d
						if seen.has(n) or not battle.grid.in_bounds(n) or BattleGrid.manhattan(n, c) > 3 or not battle.land.is_wet(n):
							continue
						seen[n] = true
						q.append(n)
						var u2 := battle._unit_at(n)
						if u2 and u2.hp > 0 and (by == null or u2.side != by.side):
							FxSkill.zap(battle, battle.grid.world_pos(cur) + Vector3(0, 0.3, 0), battle.grid.world_pos(n) + Vector3(0, 0.3, 0), battle._cam)
							u2.take_damage(maxi(8, int(atk * TacticDB.power(kind, "chain", 0.9))))
							u2.shout("감전!", Color(0.6, 0.8, 1.0))
							chained += 1
				for wc in seen:
					FxSkill.sparks(battle, battle.grid.world_pos(wc) + Vector3(0, 0.1, 0), 10, Color(0.6, 0.8, 1.0), 2.0, -4.0, 0.05)
				battle._set_msg("낙뢰계! 물을 타고 벼락이 번진다 (감전 %d)" % chained)
			else:
				if battle.rng.randf() < battle.land.burn_chance(c) + 0.2:
					battle.land.ignite(c)
				battle._set_msg("낙뢰계! 하늘에서 벼락이 떨어진다")
		"rally":
			var allies: Array[Vector3] = []
			var side := by.side if by else "player"
			for u in battle.units:
				if u.hp > 0 and u.side == side and BattleGrid.manhattan(u.cell, c) <= int(TacticDB.power("rally", "radius", 2)):
					allies.append(u.position)
					u.set_meta("rally", true)
					if not u.has_node("rally_aura"):
						var au := FxSkill.buff_aura(FxSkill.GOLD)
						au.name = "rally_aura"
						u.add_child(au)
			await FxSkill.rally(battle, ag, allies)
			battle._set_msg("고무! 주변 아군의 다음 공격이 강해진다 (+%d%%)" % int(round((TacticDB.power("rally", "next_attack", 1.25) - 1.0) * 100)))
		"water":
			var w := battle.land.near_water(c, 4)
			var cells: Array[Vector2i] = []
			var h0 := battle.grid.height(c)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var n := c + Vector2i(dx, dy)
					var dist := absi(dx) + absi(dy)
					if dist <= 2 and battle.grid.in_bounds(n) and battle.grid.tile(n)["pass"] and not battle.land.is_water(n) \
							and (dist <= 1 or battle.grid.height(n) <= h0 + 0.05):
						cells.append(n)
			var pts: Array[Vector3] = []
			for n in cells:
				pts.append(battle.grid.world_pos(n))
			await FxSkill.water(battle, ag, battle.grid.world_pos(w) if w.x >= 0 else src, b)
			await Fx.flood(battle, battle.grid.world_pos(w) if w.x >= 0 else src, pts)
			for n in cells:
				if not battle.land.flood.has(n):
					battle.grid.tile(n)["cost"] = int(battle.grid.tile(n)["cost"]) + 2      # wading
				battle.land.flood[n] = 0
				if battle.land.fire.has(n):                                              # 조합: 물이 불을 끄고 김이 솟는다
					battle.land.fire.erase(n)
					(battle.land.fire_nodes[n] as Node3D).queue_free()
					battle.land.fire_nodes.erase(n)
					FxSkill.steam(battle, battle.grid.world_pos(n))
				var t := battle._unit_at(n)
				if t and t.hp > 0:
					t.knockback(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), 0.15)
					t.take_damage(maxi(TacticDB.min_damage(kind, 8), int(t.max_hp * TacticDB.power(kind, "max_hp", 0.2) + atk * TacticDB.power(kind, "all", 0.3))))
			battle._set_msg("수계! 물이 밀려든다 — 물이 빠지면 진흙탕이 남는다")
		"rock":
			await FxSkill.rock_cast(battle, ag, b)
			await Fx.rockfall(battle, src + Vector3(0, 0.3, 0), battle.grid.world_pos(c), 6)
			FxSkill.rock_impact(battle, b)
			var hit := [c]
			var cand: Array[Vector2i] = []
			for d in BattleGrid.DIRS:
				var n: Vector2i = c + d
				if battle.grid.in_bounds(n) and battle.grid.tile(n)["pass"] and battle.grid.height(n) <= battle.grid.height(c) + 0.1:
					cand.append(n)
			cand.shuffle()
			for i in mini(2, cand.size()):
				hit.append(cand[i])
			for n in hit:
				var t := battle._unit_at(n)
				if t and t.hp > 0:
					t.knockback(battle.grid.world_pos(n) - src, 0.2)
					t.take_damage(maxi(TacticDB.min_damage(kind, 10), int(atk * TacticDB.power(kind, "center" if n == c else "side", 1.2 if n == c else 0.6))))
				battle.land.leave_rubble(n)
			battle._set_msg("낙석! 바위가 굴러떨어진다 — 돌무더기가 남는다")
	battle.land.update_map()


## 고무가 남아 있으면 지운다 (공격하고 나면).
func clear_rally(u: BattleUnit) -> void:
	if u.has_meta("rally"):
		u.remove_meta("rally")
		var au := u.get_node_or_null("rally_aura")
		if au:
			au.queue_free()
