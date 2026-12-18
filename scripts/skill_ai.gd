class_name SkillAI
extends RefCounted
## 액티브 스킬 평가 (적 AI 와 아군 자동 전투가 함께 쓴다 — EnemyAI.act / intents). 값의 단위는 "평타 한 번":
## 피해는 이 부대의 가장 좋은 평타 피해에 견준 몫(쓰러뜨리면 +0.6, 두목 +0.4), 상태는 종류별 값 × 확률,
## 회복은 잃은 HP 비율 × 2, 강화는 행동이 남은 아군 수. 스킬 무효(일신시담 등)인 적과 이미 걸린 상태는 0.
## 전투당 한 번 스킬은 큰 판에 아낀다(−0.6). best() 가 USE_AT 이상이고 평타보다 나을 때 쓴다.

const USE_AT := 1.25
const STATUS_V := {"stun": 1.1, "confuse": 0.9, "fear": 0.55, "bind": 0.4, "poison": 0.12, "burning": 0.15, "atk_down": 0.4,
	"def_down": 0.35, "slow": 0.25, "taunt": 0.3, "no_counter": 0.1}
const BUFF_V := {"atk_up": 0.35, "def_up": 0.25, "haste": 0.15}
static var off := false      # 시뮬 비교: --skill_ai=off


## Best plain attack damage u could deal from where it stands (the yardstick).
static func _ref(b: Node, u: Node) -> float:
	var best := 0.0
	var rng: int = b._range_of(u, u.cell) if b.has_method("_range_of") else u.attack_range
	for o in b.units:
		if o.hp > 0 and o.side != u.side:
			var dd := BattleGrid.manhattan(o.cell, u.cell)
			if dd <= rng and TroopRules.can_attack(u, dd):
				best = maxf(best, minf(float(o.hp), Forecast.raw_damage(b, u, o, false)["base"]))
	return best


## Value of skill id aimed at c by u, in plain attacks.
static func value(b: Node, u: Node, id: String, c: Vector2i, ref := -1.0) -> float:
	var s := SkillDB.get_s(id)
	if ref < 0.0:
		ref = _ref(b, u)
	var yard := maxf(ref, u.atk * 0.45)
	var tw := SkillFX.touched(b, u, id, c)
	var foes: Array = (tw[0] as Array).filter(func(t): return not Status.skill_proof(t))
	var friends: Array = tw[1]
	var v := 0.0
	for e in s.get("effects", []):
		var ty := String(e.get("type", ""))
		match ty:
			"damage":
				for t in foes:
					var dm := SkillFX.est_damage(b, u, t, e)
					v += minf(dm, float(t.hp)) / yard
					if dm >= t.hp:
						v += 0.6 + (0.4 if t.is_boss else 0.0)
			"status":
				var st := String(e.get("status", ""))
				if SkillFX.hits_foes(e):
					for t in foes:
						if not Status.has(t, st) and not TroopRules.immune_to(t, st, b.units):
							var sv := float(STATUS_V.get(st, 0.2)) * float(e.get("turns", 1)) ** 0.5
							if st in ["stun", "confuse", "fear"] and t.acted and t.side == "player":
								sv *= 0.9
							v += sv * SkillFX._status_chance(u, t, e) * (1.4 if t.is_boss else 1.0)
				else:
					for t in friends:
						if not Status.has(t, st):
							v += float(BUFF_V.get(st, 0.2)) * (1.0 if not t.acted or t == u else 0.5)
			"area_status":
				v += 0.4 * float(e.get("chance", 1.0)) * (foes.size() + 1)
			"heal":
				for t in friends:
					v += minf(float(e.get("amount", 0.2)), 1.0 - float(t.hp) / maxf(1.0, t.max_hp)) * 2.5
			"self_heal":
				v += minf(float(e.get("amount", 0.2)), 1.0 - float(u.hp) / maxf(1.0, u.max_hp)) * 2.0
			"cleanse":
				for t in friends:
					for st in Status.all(t):
						if bool(Status.DEF.get(st, {}).get("neg", false)):
							v += 0.5
			"morale":
				for t in friends:
					if Morale.get_m(t) < 60.0:
						v += 0.15
			"knockback":
				v += 0.15 * foes.size() + _push_value(b, u, foes, e, yard)
			"pull":
				v += 0.2 * foes.size() + _push_value(b, u, foes, e, yard)
			"self_damage":
				v -= float(e.get("amount", 0.2)) * 2.0 * (1.0 if u.hp > u.max_hp * 0.4 else 3.0)
			"self_status":
				v += 0.2
	if int(s.get("uses", 0)) > 0:
		v -= 0.6 / float(s.get("uses", 1))          # 아껴 둘 한 방
	return v


## 밀려서 부딪히거나 떨어질 피해 (언덕·성벽 위의 적을 아래로 미는 값).
static func _push_value(b: Node, u: Node, foes: Array, e: Dictionary, yard: float) -> float:
	var v := 0.0
	for t in foes:
		var p := SkillFX.push_preview(b, u, t, e)
		v += minf(float(p["fall"] + p["collide"]), float(t.hp)) / yard
	return v


## [value, skill id, target cell] of the best ready active for u from its cell ([0, "", (0,0)] when none).
static func best(b: Node, u: Node) -> Array:
	var out := [0.0, "", Vector2i.ZERO]
	if off or u.hp <= 0 or Status.has(u, "stun") or Status.has(u, "confuse"):
		return out
	var acts := SkillDB.actives_of(u)
	if acts.is_empty():
		return out
	var ref := _ref(b, u)
	for id in acts:
		if not SkillDB.can_use(u, id, int(b.turn)):
			continue
		for c in SkillFX.targets(b, u, id):
			var v := value(b, u, id, c, ref)
			if v > float(out[0]):
				out = [v, id, c]
	return out


## Should u use the skill instead of its plain attack (worth `attack_v` attacks; 1.0 when it has a target)?
static func worth_it(sk: Array, attack_v := 1.0) -> bool:
	return String(sk[1]) != "" and float(sk[0]) >= maxf(USE_AT, attack_v + 0.2)
