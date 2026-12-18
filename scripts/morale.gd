class_name Morale
extends RefCounted
## 사기·와해 (士氣·瓦解). 부대마다 사기 0..100 (meta "morale").
## 시작: 장수 통솔·매력 + 병종 단계 (+두목·지휘관). 떨어지는 때: 지휘관/두목 전사(크게), 곁의 아군 전사,
## 포위(인접 적 3 이상 또는 앞뒤 협공), 한 번에 큰 피해, 화계·수계에 휩쓸림, 밀리는 전황.
## 오르는 때: 적 격파, 고무 계책·고무 특성, 통솔 높은 장수 곁(오라), 이기는 전황, 쉬는 차례.
## 효과: 40 미만 → 공격·방어 약화, 20 미만 → 와해 (meta "routed"): 맵 가장자리·본진으로 달아나고 공격하지 않는다.
## 와해한 적이 가장자리에 닿으면 전장을 떠난다 (패퇴 — 격파로 치지만 격파 경험치는 없다, 대신 마지막으로 친 아군이 조금).
## 아군은 사기 약화만 받고, 와해는 난이도 명장에서만 (Difficulty.player_rout) — 와해한 아군은 그 차례 통제 불능.
## 수치는 모두 data/rules/morale.json (키 설명은 그 파일의 "_doc"); 없는 키는 아래 기본값.


static var off := false            # --morale=off (비교 시뮬레이션): 사기 변화·배율·와해 없음


static func k(path: String, def: float) -> float:
	return RulesData.num("morale", path, def)


static func low() -> float:
	return k("low", 40)


static func rout_line() -> float:
	return k("rout", 20)


static func recover_line() -> float:
	return k("recover", 35)


static func get_m(u: Node) -> float:
	return float(u.get_meta("morale", 60.0))


static func is_routed(u: Node) -> bool:
	return bool(u.get_meta("routed", false)) and u.hp > 0


## Start value from the general's 통솔·매력, the troop level, boss/chief bonus.
static func initial(u: Node) -> float:
	var st: Dictionary = u.get_meta("stats", {})
	var named := String(u.get_meta("gid", "")) != ""
	var lead := float(st.get("lead", 50))
	var cha := float(st.get("cha", 50))
	var m := k("start.base", 55) + (lead - 50.0) * k("start.lead_weight", 0.3) + (cha - 50.0) * k("start.cha_weight", 0.15) \
		+ (TroopRules.level_of(u) - 1) * k("start.tier_bonus", 6)
	if named:
		m += k("start.named_bonus", 5)
	if u.is_boss:
		m += k("start.boss_bonus", 10)
	var tr := TroopRules.unit_traits(u)
	for t in RulesData.list("morale", "start.traits", ["gomu", "tongryeong"]):
		if t in tr:
			m += k("start.trait_bonus", 5)
			break
	return clampf(m, k("start.min", 30), k("start.max", 95))


static func init_unit(u: Node) -> void:
	if not u.has_meta("morale"):
		u.set_meta("morale", initial(u))
	u.set_meta("routed", false)


## Can this unit rout at all? Enemies always (but not a 두목 standing his ground), players only on 명장.
static func can_rout(u: Node) -> bool:
	if u.side == "player":
		return Difficulty.player_rout()
	return not u.is_boss


## Change morale; returns the new value. Crossing below rout_line() routs ("와해!"), rising to recover_line() rallies.
static func add(b: Node, u: Node, delta: float) -> float:
	if u.hp <= 0 or delta == 0.0 or off:
		return get_m(u)
	var m := clampf(get_m(u) + delta, 0.0, 100.0)
	u.set_meta("morale", m)
	if m < rout_line() and not is_routed(u) and can_rout(u):
		u.set_meta("routed", true)
		if b:
			b.set_meta("ext_routs", int(b.get_meta("ext_routs", 0)) + 1)
			Sfx.play("rout", 0.0, 1.0, 0.3)
		_shout(u, "와해!", Color(0.85, 0.75, 0.6))
		msg(b, "%s 와해! — 전열이 무너져 달아난다" % u.display_name)
	elif m >= recover_line() and is_routed(u):
		u.set_meta("routed", false)
		_shout(u, "재집결", Color(0.95, 0.85, 0.4))
	return m


## The battle's message line (skipped in scene-less test battles).
static func msg(b: Node, text: String) -> void:
	if b and b.has_method("_set_msg") and b.get("hud") != null:
		b._set_msg(text)


static func _shout(u: Node, text: String, col: Color) -> void:
	if u.is_inside_tree() and u.has_method("shout") and DisplayServer.get_name() != "headless":
		u.shout(text, col)


## Attack multiplier (on damage dealt) and damage-taken multiplier from morale.
static func atk_mult(u: Node) -> float:
	if off:
		return 1.0
	var m := get_m(u)
	var lo := low()
	if m < lo:
		return 1.0 - (lo - m) / lo * k("low_atk_penalty", 0.2)          # 0 → 0.8
	if m >= k("high", 85):
		return k("high_atk_mult", 1.05)
	return 1.0


static func taken_mult(u: Node) -> float:
	if off:
		return 1.0
	var m := get_m(u)
	var lo := low()
	if m < lo:
		return 1.0 + (lo - m) / lo * k("low_taken_penalty", 0.15)         # 0 → 1.15
	return 1.0


## Ids whose fall shakes their whole side: 두목, the enemy units the win rule wants dead, the player
## units the lose rule guards (commander).
static func is_chief(b: Node, u: Node) -> bool:
	if u.is_boss:
		return true
	var R: Dictionary = b.grid.rules if b.get("grid") else {}
	if u.side == "enemy":
		for c in R.get("win", []):
			if String(c.get("type", "")) == "defeat" and c.get("ids", []).has(u.id):
				return true
	else:
		for c in R.get("lose", [{"type": "dead", "ids": [String(R.get("commander", "caocao"))]}]):
			if String(c.get("type", "")) == "dead" and c.get("ids", []).has(u.id):
				return true
	return false


static func _alive(b: Node, side: String) -> Array:
	return b.units.filter(func(x): return x.hp > 0 and x.side == side)


static func surrounded(b: Node, u: Node) -> bool:
	var adj: Array[Vector2i] = []
	for o in b.units:
		if o.hp > 0 and o.side != u.side and BattleGrid.manhattan(o.cell, u.cell) == 1:
			adj.append(o.cell - u.cell)
	if adj.size() >= 3:
		return true
	return adj.size() == 2 and adj[0] + adj[1] == Vector2i.ZERO      # 앞뒤 협공


# ---------------------------------------------------------------- event hooks (battle.gd → BattleExt)

## u took `amount` (any source). src = battle.dmg_src {by, kind: attack|tactic|fire, tactic}.
static func on_hurt(b: Node, u: Node, amount: int, src: Dictionary) -> void:
	if u.hp <= 0:
		return
	var d := 0.0
	var frac := float(amount) / maxf(1.0, float(u.max_hp))
	if frac >= k("hurt.big_frac", 0.35):
		d += k("hurt.big", -12)
	elif frac >= k("hurt.mid_frac", 0.2):
		d += k("hurt.mid", -6)
	var kind := String(src.get("kind", ""))
	if kind == "fire" or (kind == "tactic" and String(src.get("tactic", "")) in RulesData.list("morale", "hurt.elemental_tactics", ["fire", "water", "dragon", "dragon_line", "thunder"])):
		d += k("hurt.elemental", -6)                 # 불길·물살에 휩쓸렸다
	if surrounded(b, u):
		d += k("hurt.surrounded", -5)
	var by = src.get("by")
	if by != null and is_instance_valid(by) and by.side != u.side:
		u.set_meta("last_hit_by", by.id)
	add(b, u, d)


## u has fallen (or been captured / fled). Its side loses heart, the other side gains it.
static func on_death(b: Node, u: Node, killer = null) -> void:
	var chief := is_chief(b, u)
	var near_r := int(k("death.near_radius", 3))
	for o in b.units:
		if o == u or o.hp <= 0:
			continue
		var dd := BattleGrid.manhattan(o.cell, u.cell)
		if o.side == u.side:
			var d := 0.0
			if chief:
				d += k("death.chief_enemy", -28) if u.side == "enemy" else k("death.chief_player", -15)
			if dd == 1:
				d += k("death.adjacent", -10)
			elif dd <= near_r:
				d += k("death.near", -5)
			if d < 0.0 and TroopRules.has_flag(o, "morale_guard", {}):
				d = 0.0                                  # 간웅: 곁의 아군은 전사에 흔들리지 않는다
			add(b, o, d)
		else:
			var g := 0.0
			if killer != null and is_instance_valid(killer) and o == killer:
				g += k("death.killer", 10)
			elif dd <= near_r:
				g += k("death.witness", 3)
			if chief:
				g += k("death.chief_foe", 8)
			add(b, o, g)


## A tactic was cast: 고무 lifts every ally in its radius (and rallies the routed).
static func on_tactic(b: Node, caster: Node, kind: String, c: Vector2i) -> void:
	if kind != "rally" or caster == null:
		return
	var r := int(TacticDB.power("rally", "radius", 2))
	for o in b.units:
		if o.hp > 0 and o.side == caster.side and BattleGrid.manhattan(o.cell, c) <= r:
			add(b, o, k("rally", 15))


## Start of `side`'s phase: leader aura, surrounded, how the battle is going (and heavy losses), rest.
static func round_start(b: Node, side: String) -> void:
	var mine := _alive(b, side)
	var theirs := _alive(b, "enemy" if side == "player" else "player")
	var ratio := func(us: Array) -> float:
		var h := 0.0
		var mx := 0.0
		for x in us:
			h += x.hp
			mx += x.max_hp
		return h / maxf(1.0, mx)
	var mine_n := float(mine.size())
	var theirs_n := float(theirs.size())
	# 전황: 남은 병력(수 × 체력)으로 견준다
	var edge: float = (mine_n * float(ratio.call(mine))) - (theirs_n * float(ratio.call(theirs)))
	var trend := 0.0
	var te := k("round.trend_edge", 1.0)
	if edge > te:
		trend = k("round.trend", 3)
	elif edge < -te:
		trend = -k("round.trend", 3)
	# 큰 손실: 처음 병력의 절반 넘게 잃으면 남은 부대가 흔들린다
	var total: int = b.units.filter(func(x): return x.side == side).size()
	var lost := 1.0 - mine_n / maxf(1.0, float(total))
	if lost > k("round.loss_heavy_frac", 0.7):
		trend += k("round.loss_heavy", -8)
	elif lost > k("round.loss_half_frac", 0.5):
		trend += k("round.loss_half", -4)
	var aura_r := int(k("round.aura_radius", 3))
	var aura_lead := k("round.aura_lead", 80)
	var rest_r := int(k("round.rest_radius", 2))
	for u in mine:
		var d := trend
		var aura := false
		for o in mine:
			if o == u:
				continue
			var lead := float(o.get_meta("stats", {}).get("lead", 0))
			if (lead >= aura_lead or o.is_boss or is_chief(b, o)) and BattleGrid.manhattan(o.cell, u.cell) <= aura_r:
				aura = true
				break
		if aura:
			d += k("round.aura", 4)
		if surrounded(b, u):
			d += k("round.surrounded", -8)
		var foe_near := false
		for f in theirs:
			if BattleGrid.manhattan(f.cell, u.cell) <= rest_r:
				foe_near = true
				break
		if not foe_near:
			d += k("round.rest", 3) if not is_routed(u) else k("round.rest_routed", 8)      # 숨 돌리기 (달아난 부대는 빨리 추스른다)
		add(b, u, d)


# ---------------------------------------------------------------- 와해: flight

static func _edge_dist(b: Node, c: Vector2i) -> int:
	var r: Rect2i = b.grid.active
	return mini(mini(c.x - r.position.x, r.end.x - 1 - c.x), mini(c.y - r.position.y, r.end.y - 1 - c.y))


## A routed unit's turn: run toward the nearest map edge (away from the foe). An enemy that ends on the
## edge leaves the battle. A routed enemy general boxed in by 2+ player units may be captured.
## Returns "fled" (left the battle), "captured", or "" (still here).
static func flee(b: Node, u: Node) -> String:
	var foe_side := "enemy" if u.side == "player" else "player"
	var foes := _alive(b, foe_side)
	if u.side == "enemy":
		var adj := foes.filter(func(f): return BattleGrid.manhattan(f.cell, u.cell) == 1)
		if adj.size() >= int(RulesData.num("capture", "surround_count", 2)) and Capture.eligible(u):
			var by = adj[0]
			for f in adj:
				if float(f.get_meta("stats", {}).get("cha", 0)) > float(by.get_meta("stats", {}).get("cha", 0)):
					by = f
			if b.rng.randf() < Capture.chance(b, by, u):
				Capture.take(b, by, u)
				return "captured"
	var fd := flee_dest(b, u)
	if fd[0] != u.cell:
		await u.walk(b.grid, b.grid.path_to(fd[1], fd[0]))
	if u.side == "enemy" and u.hp > 0 and _edge_dist(b, u.cell) == 0:
		leave(b, u)
		return "fled"
	return ""


## Where a routed unit runs this turn: [cell, reach] — nearest the map edge, away from the foe.
static func flee_dest(b: Node, u: Node) -> Array:
	var foe_side := "enemy" if u.side == "player" else "player"
	var foes := _alive(b, foe_side)
	var walls: Dictionary = b.land.walls(b._cells_of(foe_side))
	var reach: Dictionary = b.grid.reachable(u.cell, b._move_of(u), walls, b._cost_fn(u))
	var stops := BattleGrid.destinations(reach, u.cell, b._all_cells())
	if not stops.has(u.cell):
		stops.append(u.cell)
	var best: Vector2i = u.cell
	var best_s := 1 << 30
	for s in stops:
		var near := 99
		for f in foes:
			near = mini(near, BattleGrid.manhattan(s, f.cell))
		var sc: int = _edge_dist(b, s) * 10 - mini(near, 6) * 6 + int(reach.get(s, {"cost": 0})["cost"])
		if sc < best_s:
			best_s = sc
			best = s
	return [best, reach]


## The routed enemy slips off the field: gone (counts as defeated), no kill credit; the player unit that
## last hit it gets a little exp.
static func leave(b: Node, u: Node) -> void:
	u.set_meta("fled", true)
	_record(b, "fled", u)
	var by_id := String(u.get_meta("last_hit_by", ""))
	if by_id != "" and b.has_method("_unit_by_id"):
		var by = b._unit_by_id(by_id)
		if by and by.hp > 0:
			TroopRules.gain_exp(by, int(k("flee_exp", 15)))
	remove(b, u, "패주", Color(0.8, 0.7, 0.55))


## Take u off the field without a death blow (captured / fled): hp 0, fades out, morale of both sides moves.
static func remove(b: Node, u: Node, text: String, col: Color) -> void:
	_shout(u, text, col)
	u.hp = 0
	TroopRules._refresh_plate(u)
	if u.is_inside_tree():
		var tw: Tween = u.create_tween()
		tw.tween_interval(0.6)
		tw.tween_property(u, "scale", Vector3(1, 0.02, 1), 0.4)
		tw.tween_callback(func(): u.visible = false)
	else:
		u.visible = false
	on_death(b, u)
	if b.has_method("_refresh_ui") and b.get("hud") != null:
		b._refresh_ui()


static func _record(b: Node, key: String, u: Node) -> void:
	var l: Array = b.get_meta("ext_" + key, [])
	l.append({"id": u.id, "gid": String(u.get_meta("gid", "")), "name": u.display_name, "side": u.side})
	b.set_meta("ext_" + key, l)


## Hover card line: 사기 72 ▮▮▮▮▮▮▮▯▯▯ (와해).
static func card_line(u: Node) -> String:
	var m := get_m(u)
	var n := int(round(m / 10.0))
	var col := "#2a6a2a" if m >= 60.0 else ("#a06000" if m >= low() else "#b02000")
	var s := "[b]사기[/b] [color=%s]%d %s%s[/color]" % [col, int(m), "▮".repeat(n), "▯".repeat(10 - n)]
	if is_routed(u):
		s += " [color=#b02000][b]와해 — 달아나는 중[/b][/color]"
	elif m < low():
		s += " [color=#a06000](공·방 약화)[/color]"
	return s
