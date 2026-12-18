class_name Status
extends RefCounted
## 상태 이상·강화 (docs/성장_특성_스킬_장비.md): 혼란·공포·기절·속박·중독·화상·도발·공격/방어 상승·하락·신속·둔화.
## 부대 meta "status" = {id: {turns, by}}. 라운드: 자기 진영 차례가 시작될 때 중독·화상 피해, 자기 오라(aura_status·
## aura_pulse·round_cleanse) 발동; 상대 진영 차례가 시작될 때 자기 진영 부대의 남은 라운드가 줄어든다(=자기 차례를 한 번
## 겪은 뒤 풀림). 기절·혼란·도발은 행동할 때 status_act 가 처리한다. 수치 효과(공격·방어)는 effects() 로 TroopRules 에 들어간다.
## 특성 효과의 절차(proc): on_hit (연격·관통·흡혈·상태 부여·반사), on_kill (kill_status/kill_fear/kill_morale) 도 여기.

const DEF := {
	"confuse": {"name": "혼란", "neg": true, "col": Color(0.65, 0.4, 0.85)},
	"fear": {"name": "공포", "neg": true, "col": Color(0.5, 0.45, 0.7)},
	"stun": {"name": "기절", "neg": true, "col": Color(0.95, 0.85, 0.3)},
	"bind": {"name": "속박", "neg": true, "col": Color(0.6, 0.5, 0.35)},
	"poison": {"name": "중독", "neg": true, "col": Color(0.4, 0.75, 0.3)},
	"burning": {"name": "화상", "neg": true, "col": Color(0.95, 0.45, 0.2)},
	"taunt": {"name": "도발", "neg": true, "col": Color(0.9, 0.3, 0.3)},
	"atk_down": {"name": "공격↓", "neg": true, "col": Color(0.6, 0.6, 0.8)},
	"def_down": {"name": "방어↓", "neg": true, "col": Color(0.6, 0.6, 0.8)},
	"slow": {"name": "둔화", "neg": true, "col": Color(0.55, 0.6, 0.75)},
	"no_counter": {"name": "반격 불가", "neg": true, "col": Color(0.6, 0.6, 0.6)},
	"atk_up": {"name": "공격↑", "neg": false, "col": Color(0.95, 0.55, 0.25)},
	"def_up": {"name": "방어↑", "neg": false, "col": Color(0.35, 0.6, 0.9)},
	"haste": {"name": "신속", "neg": false, "col": Color(0.4, 0.85, 0.6)},
}
const FX := {
	"atk_up": [{"stat": "atk", "op": "mul", "value": 1.2}], "atk_down": [{"stat": "atk", "op": "mul", "value": 0.8}],
	"fear": [{"stat": "atk", "op": "mul", "value": 0.8}], "def_up": [{"stat": "def", "op": "add", "value": 0.15}],
	"def_down": [{"stat": "def", "op": "add", "value": -0.15}],
}
const DOT := {"poison": 0.08, "burning": 0.10}
static var stats: Dictionary = {}      # 시뮬 집계: "proc:<id>" / "status:<id>" -> {n, dmg}


static func all(u: Node) -> Dictionary:
	return u.get_meta("status", {}) if u.has_meta("status") else {}


static func has(u: Node, id: String) -> bool:
	return all(u).has(id)


static func name_of(id: String) -> String:
	return String(DEF.get(id, {}).get("name", id))


static func effects(u: Node) -> Array:
	var st := all(u)
	if st.is_empty():
		return []
	var out: Array = []
	for id in st:
		for e in FX.get(id, []):
			out.append({"e": e, "m": 1.0, "src": "status:" + String(id)})
	return out


static func _rng(b: Node) -> float:
	var r = b.get("rng") if b != null else null
	return r.randf() if r is RandomNumberGenerator else randf()


static func note(key: String, dmg := 0.0) -> void:
	var s: Dictionary = stats.get(key, {"n": 0, "dmg": 0.0})
	s["n"] = int(s["n"]) + 1
	s["dmg"] = float(s["dmg"]) + dmg
	stats[key] = s


static func _units(b: Node) -> Array:
	return b.units if b != null and b.get("units") != null else []


static func shout(u: Node, text: String, col: Color) -> void:
	if u.is_inside_tree() and u.has_method("shout") and DisplayServer.get_name() != "headless":
		u.shout(text, col)


## Put status id on u for `turns` rounds. Negative statuses roll status_resist and respect immunities
## (immune / aura_immune). Returns true when it took.
static func apply(b: Node, u: Node, id: String, turns: int, by: Node = null, chance := 1.0) -> bool:
	if u == null or u.hp <= 0 or not DEF.has(id) or turns <= 0:
		return false
	if chance < 1.0 and _rng(b) >= chance:
		return false
	var neg: bool = DEF[id]["neg"]
	if neg:
		if TroopRules.immune_to(u, id, _units(b)):
			return false
		var res := TroopRules.sum_mod(u, "status_resist", {}, "add")
		if res > 0.0 and _rng(b) < res:
			shout(u, "저항", Color(0.85, 0.85, 0.9))
			return false
	var st := all(u).duplicate()
	var cur: Dictionary = st.get(id, {})
	st[id] = {"turns": maxi(int(cur.get("turns", 0)), turns), "by": by.id if by != null and by.get("id") != null else ""}
	u.set_meta("status", st)
	_sync_move(u)
	note("status:" + id)
	shout(u, String(DEF[id]["name"]), DEF[id]["col"])
	if b is Node and (b as Node).is_inside_tree():
		Sfx.play("debuff" if neg else "buff", 0.0, 1.0, 0.2)
	if id in ["fear", "confuse"] and b != null:
		Morale.add(b, u, -8.0 if id == "fear" else -5.0)
	_bar(u)
	return true


static func remove(u: Node, id: String) -> void:
	var st := all(u).duplicate()
	if st.erase(id):
		u.set_meta("status", st)
		_sync_move(u)
		_bar(u)


## Remove every negative status; returns how many.
static func cleanse(u: Node) -> int:
	var n := 0
	for id in all(u).keys():
		if bool(DEF.get(id, {}).get("neg", false)):
			remove(u, id)
			n += 1
	return n


static func _bar(u: Node) -> void:
	if u.has_method("_update_bar") and u.get("_plate") != null:
		u._update_bar()


## Movement from statuses: haste +1, slow −1, bind → 0 (kept as a delta on u.move).
static func _sync_move(u: Node) -> void:
	var st := all(u)
	var old := int(u.get_meta("status_move", 0))
	var base: int = u.move - old
	var d := 0
	if st.has("haste"):
		d += 1
	if st.has("slow"):
		d -= 1
	if st.has("bind"):
		d = -base
	d = maxi(d, -base)
	u.move = base + d
	u.set_meta("status_move", d)


## Start of `side`'s phase: its units take poison/burn, its auras fire; the other side's statuses tick down.
static func phase_start(b: Node, side: String) -> void:
	var units := _units(b)
	var turn := int(b.get("turn")) if b.get("turn") != null else 1
	for u in units:
		if u.hp > 0 and u.side != side:
			_tick(u)
	for u in units.duplicate():
		if u.hp <= 0 or u.side != side:
			continue
		for id in DOT:
			if has(u, id):
				var dm := maxi(1, int(u.max_hp * float(DOT[id]) * (TroopRules.fire_mult(u) if id == "burning" else 1.0)))
				dm = mini(dm, u.hp - 1) if id == "poison" else dm       # 중독으로는 죽지 않는다
				if dm > 0:
					var src: Dictionary = {}
					var byid := String(all(u)[id].get("by", ""))
					for o in units:
						if o.get("id") == byid:
							src = {"by": o, "kind": "skill", "tactic": "status:" + id}
					_hit(b, u, dm, src)
					note("dot:" + id, dm)
		if u.hp <= 0:
			continue
		# 라운드 시작 정화
		var rc := TroopRules.sum_mod(u, "round_cleanse", {}, "chance")
		if rc > 0.0 and _rng(b) < rc and cleanse(u) > 0:
			shout(u, "정화", Color(0.8, 0.95, 1.0))
		# 공포 오라 등: 반경 안의 적에게 상태
		for m in TroopRules.mods(u, "aura_status", {}):
			var p: Dictionary = m["e"].get("params", {})
			var r := int(m["e"].get("when", {}).get("radius", p.get("radius", 1)))
			for o in units:
				if o.side != u.side and o.hp > 0 and BattleGrid.manhattan(o.cell, u.cell) <= r:
					if apply(b, o, String(p.get("status", "fear")), int(p.get("turns", 1)), u, float(m["v"])):
						note("proc:aura_status:" + String(m["src"]))
		# 주기 회복·사기 (유비 인덕)
		for m in TroopRules.mods(u, "aura_pulse", {}):
			var p: Dictionary = m["e"].get("params", {})
			if turn % maxi(1, int(p.get("period", 1))) != 0:
				continue
			var heal := float(p.get("heal", 0.0))
			var mor := float(p.get("morale", 0.0))
			var r := int(p.get("radius", 2))
			var healed := 0
			for o in units:
				if o.side == u.side and o.hp > 0 and BattleGrid.manhattan(o.cell, u.cell) <= r:
					if heal > 0.0 and o.hp < o.max_hp:
						var amt := mini(o.max_hp - o.hp, maxi(1, int(o.max_hp * heal)))
						o.hp += amt
						healed += amt
						_bar(o)
					if mor != 0.0:
						Morale.add(b, o, mor)
			if healed > 0:
				note("proc:aura_pulse:" + String(m["src"]), healed)
				shout(u, "회복 +%d" % healed, Color(0.5, 0.9, 0.55))


static func _tick(u: Node) -> void:
	var st := all(u)
	if st.is_empty():
		return
	var nst := {}
	for id in st:
		var t := int(st[id].get("turns", 1)) - 1
		if t > 0:
			nst[id] = {"turns": t, "by": st[id].get("by", "")}
	u.set_meta("status", nst)
	_sync_move(u)
	_bar(u)


static func _hit(b: Node, u: Node, dmg: int, src: Dictionary) -> void:
	var old = b.get("dmg_src") if b != null else null
	if b != null and old != null:
		b.dmg_src = src
	u.take_damage(dmg)
	if b != null and old != null:
		b.dmg_src = {}


## Should an enemy skill/tactic against u be negated (skill_immune, skill_resist incl. allies' aura)?
static func negates_skill(b: Node, u: Node) -> bool:
	if TroopRules.has_flag(u, "skill_immune", {"defending": true}):
		shout(u, "무효", Color(0.9, 0.95, 1.0))
		note("proc:skill_immune")
		return true
	var r := TroopRules.sum_mod(u, "skill_resist", {}, "chance")
	if r > 0.0 and _rng(b) < r:
		shout(u, "반계", Color(0.9, 0.95, 1.0))
		note("proc:skill_resist")
		return true
	return false


## Would u shrug off an enemy skill for sure (for the AI: don't waste skills on it)?
static func skill_proof(u: Node) -> bool:
	return TroopRules.has_flag(u, "skill_immune", {"defending": true})


## A tactic from `by` hit t: inflict effects with when.tactic (귀모·봉추).
static func on_tactic_hit(b: Node, by: Node, t: Node, kind: String) -> void:
	for m in TroopRules.mods(by, "inflict", {"tactic": kind}):
		var w: Dictionary = m["e"].get("when", {})
		if not w.has("tactic"):
			continue
		if apply(b, t, String(w.get("status", "confuse")), int(m["e"].get("params", {}).get("turns", 1)), by, float(m["v"])):
			note("proc:inflict:" + String(m["src"]))


# ------------------------------------------------------------------ 공격 절차 (battle._do_attack 의 갈고리)

## Before damage lands on t: evasion. Returns the damage to deal (0 = evaded).
static func pre_hit(b: Node, a: Node, t: Node, dmg: int) -> int:
	if dmg <= 0:
		return dmg
	var ctx := {"defending": true, "target": a}
	var ev := TroopRules.sum_mod(t, "evade", ctx, "chance")
	if ev > 0.0 and _rng(b) < minf(ev, 0.6):
		shout(t, "회피", Color(0.85, 0.95, 1.0))
		note("proc:evade")
		return 0
	return dmg


## After a's blow of `dmg` on t (counter = a is striking back): lifesteal, status procs, reflect, pierce-through,
## double strike. Awaitable (the second blow animates).
static func on_hit(b: Node, a: Node, t: Node, dmg: int, counter := false) -> void:
	if a.hp <= 0:
		return
	var units := _units(b)
	var ctx := {"attacking": true, "counter": counter, "target": t, "moved": int(a.get_meta("moved", 0)), "turn": int(b.get("turn")) if b.get("turn") != null else 1,
		"phase": String(b._nature.phase) if b.get("_nature") else "day"}
	# 흡혈
	var ls := TroopRules.sum_mod(a, "lifesteal", ctx, "add")
	if ls > 0.0 and dmg > 0 and a.hp < a.max_hp:
		var h := mini(a.max_hp - a.hp, maxi(1, int(dmg * ls)))
		a.hp += h
		_bar(a)
		note("proc:lifesteal", h)
	# 상태 부여
	if t.hp > 0 and dmg > 0:
		for m in TroopRules.mods(a, "inflict", ctx):
			var w: Dictionary = m["e"].get("when", {})
			if w.has("tactic"):
				continue
			if not TroopRules.has_flag(t, "skill_immune", {"defending": true}) and \
					apply(b, t, String(w.get("status", "no_counter")), int(m["e"].get("params", {}).get("turns", 1)), a, float(m["v"])):
				note("proc:inflict:" + String(m["src"]))
	# 반사 (근접)
	if dmg > 0 and BattleGrid.manhattan(a.cell, t.cell) == 1 and t.hp > 0:
		var rf := TroopRules.sum_mod(t, "reflect", {"defending": true, "target": a}, "add")
		if rf > 0.0:
			var rd := maxi(1, int(dmg * rf))
			_hit(b, a, mini(rd, a.hp - 1) if a.hp > 1 else 0, {"by": t, "kind": "attack"})
			note("proc:reflect", rd)
	if counter or a.hp <= 0:
		return
	# 관통: 뒤의 적
	if BattleGrid.manhattan(a.cell, t.cell) == 1:
		for m in TroopRules.mods(a, "pierce_through", ctx):
			if _rng(b) < float(m["v"]):
				var behind: Vector2i = t.cell + (t.cell - a.cell)
				for o in units:
					if o.hp > 0 and o.side != a.side and o.cell == behind:
						var pd := maxi(1, int(dmg * float(m["e"].get("params", {}).get("mult", 0.5))))
						shout(o, "관통", Color(1.0, 0.6, 0.3))
						_hit(b, o, pd, {"by": a, "kind": "attack"})
						note("proc:pierce_through:" + String(m["src"]), pd)
				break
	# 연격
	if t.hp > 0 and b.has_method("_strike"):
		for m in TroopRules.mods(a, "double_strike", ctx):
			if _rng(b) < float(m["v"]):
				var d2 := maxi(1, int(dmg * float(m["e"].get("params", {}).get("mult", 0.6))))
				shout(a, "연격", Color(1.0, 0.75, 0.3))
				note("proc:double_strike:" + String(m["src"]), d2)
				await b._strike(a, t, d2, 0.6)
				break


## t has just fallen to `by`: kill_status (self buff), kill_fear (area fear), kill_morale.
static func on_kill(b: Node, by: Node, t: Node) -> void:
	if by == null or not is_instance_valid(by) or by.hp <= 0 or by.side == t.side:
		return
	for m in TroopRules.mods(by, "kill_status", {}):
		if apply(b, by, String(m["v"]), int(m["e"].get("params", {}).get("turns", 2)), by):
			note("proc:kill_status:" + String(m["src"]))
	for m in TroopRules.mods(by, "kill_fear", {}):
		var p: Dictionary = m["e"].get("params", {})
		for o in _units(b):
			if o.side == t.side and o.hp > 0 and BattleGrid.manhattan(o.cell, t.cell) <= int(p.get("radius", 2)):
				if apply(b, o, "fear", int(p.get("turns", 1)), by, float(m["v"])):
					note("proc:kill_fear:" + String(m["src"]))
	for m in TroopRules.mods(by, "kill_morale", {}):
		var p: Dictionary = m["e"].get("params", {})
		for o in _units(b):
			if o.side == t.side and o.hp > 0 and BattleGrid.manhattan(o.cell, t.cell) <= int(p.get("radius", 2)):
				Morale.add(b, o, -float(m["v"]))


## Can t strike back at a? (fear / no_counter / stun stop it; counter_always lets a melee defender answer.)
static func can_counter(b: Node, a: Node, t: Node, base: bool) -> bool:
	if t.hp <= 0:
		return false
	if has(t, "stun") or has(t, "fear") or has(t, "no_counter"):
		if has(t, "no_counter"):
			remove(t, "no_counter")
		return false
	if not base and BattleGrid.manhattan(a.cell, t.cell) == 1 and TroopRules.has_flag(t, "counter_always", {"defending": true}) \
			and TroopRules.can_attack(t, 1) and String(t.get_meta("cls", "")) != "vip":
		note("proc:counter_always")
		return true
	return base


# ------------------------------------------------------------------ 행동 (기절·혼란·도발)

## Before u acts (enemy turn / AI): stunned units lose the turn, confused ones lash out at whoever is near,
## taunted ones go for the taunter. True when the status used up the turn.
static func status_act(b: Node, u: Node) -> bool:
	if u.hp <= 0:
		return false
	if has(u, "stun"):
		shout(u, "기절", DEF["stun"]["col"])
		return true
	if has(u, "confuse"):
		var cand: Array = []
		for o in _units(b):
			if o != u and o.hp > 0 and BattleGrid.manhattan(o.cell, u.cell) <= int(b._range_of(u, u.cell)) \
					and TroopRules.can_attack(u, BattleGrid.manhattan(o.cell, u.cell)):
				cand.append(o)
		shout(u, "혼란", DEF["confuse"]["col"])
		if not cand.is_empty() and _rng(b) < 0.7:
			var t = cand[int(_rng(b) * cand.size()) % cand.size()]
			note("act:confused_attack")
			await b._do_attack(u, t, false)
		return true
	if has(u, "taunt"):
		var byid := String(all(u)["taunt"].get("by", ""))
		for o in _units(b):
			if o.get("id") == byid and o.hp > 0 and o.side != u.side:
				var reach: Dictionary = b.grid.reachable(u.cell, u.move, {}, b._cost_fn(u))
				var best := Vector2i(-1, -1)
				var bd := 999
				for c in reach:
					var dd := BattleGrid.manhattan(c, o.cell)
					if dd <= b._range_of(u, c) and TroopRules.can_attack(u, dd) and (c == u.cell or b._unit_at(c) == null) and int(reach[c]["cost"]) < bd:
						bd = int(reach[c]["cost"])
						best = c
				if best.x >= 0:
					if best != u.cell:
						await u.walk(b.grid, b.grid.path_to(reach, best))
					note("act:taunted_attack")
					await b._do_attack(u, o, false)
					return true
	return false


# ------------------------------------------------------------------ 표시

## "공포(1) · 중독(2)" for the card.
static func card_text(u: Node) -> String:
	var parts: Array[String] = []
	var st := all(u)
	for id in st:
		var c: Color = DEF.get(id, {}).get("col", Color.WHITE)
		parts.append("[color=#%s]%s(%d)[/color]" % [c.darkened(0.35).to_html(false), name_of(id), int(st[id].get("turns", 1))])
	return " · ".join(parts)


## Short tag for the nameplate: "[공포·중독]".
static func plate_text(u: Node) -> String:
	var st := all(u)
	if st.is_empty():
		return ""
	var n: Array[String] = []
	for id in st:
		n.append(name_of(id))
	return " [" + "·".join(n) + "]"
