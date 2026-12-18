class_name Forecast
extends RefCounted
## 전투 예측 (순수 계산 — 난수·상태 변화 없음). battle._damage_ex 도 raw_damage() 위에 난수(0.85~1.15)만 얹는다.
## preview(b, a, t, from): a 가 from 칸에서 t 를 칠 때 피해 범위·기대값, 필살 확률, 반격(선제 반격), 처치 확률, 포획 확률.

const RAND_LO := 0.85
const RAND_HI := 1.15
const CRIT_BASE := 0.12
const CRIT_MULT := 1.5


## Damage before the dice: combat odds × atk × (1 − def) × fire × 고무 × nature × morale.
static func raw_damage(b: Node, a: Node, t: Node, counter: bool) -> Dictionary:
	var cb := TroopRules.combat(a, t, b, counter)
	var base: float = a.atk * float(cb["mult"]) * (1.0 - float(cb["def"]))
	if b.land.fire.has(t.cell):
		base *= TroopRules.fire_mult(t)              # 등갑병: 불 속에서 두 배
	if a.has_meta("rally"):
		base *= TacticDB.power("rally", "next_attack", 1.25)   # 고무
	var nat = b.get("_nature")
	if nat != null:
		base *= nat.atk_mult(a)                      # 메뚜기떼·폭염
	base *= Morale.atk_mult(a) * Morale.taken_mult(t)
	return {"base": base, "crit": float(cb["crit"])}


static func crit_chance(a: Node, crit_add: float) -> float:
	return clampf(CRIT_BASE + (TacticDB.power("rally", "crit_add", 0.1) if a.has_meta("rally") else 0.0) + crit_add, 0.0, 1.0)


## P(a blow of lo..hi uniform, crit ×1.5 with pc) ≥ hp.
static func kill_prob(hp: int, lo: float, hi: float, pc: float) -> float:
	var f := func(l: float, h: float) -> float:
		if h <= l:
			return 1.0 if h >= hp else 0.0
		return clampf((h - float(hp)) / (h - l), 0.0, 1.0)
	return (1.0 - pc) * f.call(lo, hi) + pc * f.call(lo * CRIT_MULT, hi * CRIT_MULT)


## a attacks t standing at `from` (a.cell when omitted). Cells/metas are put back before returning.
static func preview(b: Node, a: Node, t: Node, from := Vector2i(-9999, -9999), moved := -1) -> Dictionary:
	var sa: Vector2i = a.cell
	var had_moved := a.has_meta("moved")
	var old_moved = a.get_meta("moved", 0)
	if from.x != -9999:
		a.cell = from
	if moved >= 0:
		a.set_meta("moved", int(old_moved) + moved)
	var r := {}
	var dist := BattleGrid.manhattan(a.cell, t.cell)
	var rd := raw_damage(b, a, t, false)
	var pc := crit_chance(a, float(rd["crit"]))
	var lo := maxf(1.0, float(rd["base"]) * RAND_LO)
	var hi := maxf(1.0, float(rd["base"]) * RAND_HI)
	r["min"] = maxi(1, int(round(lo)))
	r["max"] = maxi(1, int(round(hi)))
	r["crit_max"] = maxi(1, int(int(round(hi)) * CRIT_MULT))
	r["expected"] = float(rd["base"]) * (1.0 + pc * (CRIT_MULT - 1.0))
	r["crit"] = pc
	r["kill"] = kill_prob(t.hp, lo, hi, pc)
	var t_range: int = b._range_of(t, t.cell) if b.has_method("_range_of") else int(t.attack_range)
	var can_counter: bool = t.hp > 0 and dist <= t_range and TroopRules.can_attack(t, dist)
	r["first_strike"] = can_counter and TroopRules.first_strike(t, a)
	r["counter_min"] = 0
	r["counter_max"] = 0
	if can_counter:
		var cd := raw_damage(b, t, a, true)
		var cm := TroopRules.counter_mult(t, a)
		r["counter_min"] = maxi(1, int(maxf(1.0, float(cd["base"]) * RAND_LO) * cm))
		r["counter_max"] = maxi(1, int(maxf(1.0, float(cd["base"]) * RAND_HI) * cm))
		r["counter_kill"] = kill_prob(a.hp, float(r["counter_min"]), float(r["counter_max"]), 0.0) * (1.0 - (0.0 if r["first_strike"] else r["kill"]))
	r["can_counter"] = can_counter
	r["capture"] = 0.0
	if a.side == "player" and Capture.eligible(t):
		r["capture"] = Capture.low_prob(t, lo, hi, pc) * Capture.chance(b, a, t)
	a.cell = sa
	if had_moved:
		a.set_meta("moved", old_moved)
	elif a.has_meta("moved"):
		a.remove_meta("moved")
	return r


## Short Korean lines for the panel.
static func lines(a: Node, t: Node, r: Dictionary) -> Array[String]:
	var out: Array[String] = []
	out.append("%s → %s" % [a.display_name, t.display_name])
	out.append("피해 %d~%d (기대 %d) · 필살 %d%%" % [r["min"], r["max"], int(round(float(r["expected"]))), int(round(float(r["crit"]) * 100))])
	if float(r["kill"]) > 0.0:
		out.append("처치 가능 %d%%" % int(round(float(r["kill"]) * 100)))
	else:
		out.append("남는 병력 %d~%d" % [maxi(0, t.hp - int(r["max"])), maxi(0, t.hp - int(r["min"]))])
	if r["can_counter"]:
		out.append("%s %d~%d" % ["선제 반격!" if r["first_strike"] else "반격", r["counter_min"], r["counter_max"]])
	else:
		out.append("반격 없음")
	if float(r["capture"]) > 0.0:
		out.append("포획 가능 %d%%" % int(round(float(r["capture"]) * 100)))
	return out
