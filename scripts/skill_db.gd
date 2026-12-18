class_name SkillDB
extends RefCounted
## 스킬 데이터 (data/skills.json, docs/성장_특성_스킬_장비.md 3장): 패시브(특성과 같은 수정자) · 액티브(전투 명령).
## learnable() 배울 수 있는 스킬, auto_pick() 자동 장착(적 AI·빈 칸 채우기), is_usable() 지금 병과로 쓸 수 있는가.
## 액티브의 실행은 SkillFX, AI 평가는 SkillAI. tactic 이 있는 액티브는 계책(TacticDB) — 장착하면 u.tactics 에 더해진다.

const PATH := "res://data/skills.json"
static var _by: Dictionary = {}
static var _ids: Array = []
static var ablated: Dictionary = {}          # 시뮬 제거 실험: id -> true (스킬·특성·장비 모두 이 표를 본다)


static func load_data() -> void:
	if not _by.is_empty():
		return
	var d: Variant = BattleGrid.read_json(PATH)
	for s in (d.get("skills", []) if d is Dictionary else []):
		_by[String(s["id"])] = s
		_ids.append(String(s["id"]))


static func reload() -> void:
	_by.clear()
	_ids.clear()
	load_data()


static func get_s(id: String) -> Dictionary:
	load_data()
	return _by.get(id, {})


static func has(id: String) -> bool:
	load_data()
	return _by.has(id)


static func ids() -> Array:
	load_data()
	return _ids.duplicate()


static func name_of(id: String) -> String:
	return String(get_s(id).get("name", id))


static func is_active(id: String) -> bool:
	return String(get_s(id).get("type", "")) == "active"


static func is_passive(id: String) -> bool:
	return String(get_s(id).get("type", "")) == "passive"


static func tactic_of(id: String) -> String:
	return String(get_s(id).get("tactic", ""))


## Can a unit of troop class `cls` use this skill (classes list empty = anyone; tactics: anyone who equips it).
static func is_usable(id: String, cls: String) -> bool:
	var c: Array = get_s(id).get("classes", [])
	return c.is_empty() or cls in c


## Does the general meet skill id's learn conditions at glv (mastery raises aptitude)?
static func can_learn(id: String, gid: String, glv: int, mastery: Dictionary = {}) -> bool:
	var s := get_s(id)
	if s.is_empty() or gid == "":
		return false
	var L: Dictionary = s.get("learn", {})
	var own := String(L.get("unique", s.get("owner", "")))
	if own != "" and own != gid:
		return false
	if glv < int(L.get("lv", 1)):
		return false
	var g: Dictionary = TroopRules.gens.get(gid, {})
	for k in L.get("stat", {}):
		if float(g.get(k, 0)) < float(L["stat"][k]):
			return false
	for fam in L.get("apt", {}):
		var a := TroopRules.aptitude_with(gid, String(fam), mastery)
		if TroopRules.APT_ORDER.find(a) < TroopRules.APT_ORDER.find(String(L["apt"][fam])):
			return false
	return true


static func learnable(gid: String, glv: int, mastery: Dictionary = {}) -> Array:
	TroopRules.load_data()
	load_data()
	var out: Array = []
	for id in _ids:
		if can_learn(id, gid, glv, mastery):
			out.append(id)
	return out


## A rough worth of a skill for this general (for auto-equipping): unique actives first, then actives the
## general's troop can use, damage actives for fighters, tactic/status for thinkers, a passive to round off.
static func worth(id: String, gid: String, cls := "") -> float:
	var s := get_s(id)
	if s.is_empty():
		return -99.0
	var g: Dictionary = TroopRules.gens.get(gid, {})
	var war := float(g.get("war", 50))
	var inl := float(g.get("int", 50))
	var v := 1.0
	if String(s.get("owner", "")) != "":
		v += 5.0
	if cls != "" and not is_usable(id, cls):
		return -1.0
	if is_active(id):
		v += 1.0
		var t := tactic_of(id)
		if t != "":
			v += (inl - 70.0) / 15.0 - (2.0 if cls == "strategist" else 0.0)   # 책사 병종은 계책을 늘 가진다
		for e in s.get("effects", []):
			match String(e.get("type", "")):
				"damage":
					v += float(e.get("power", 1.0)) * (war / 80.0) * (1.4 if String(s.get("shape", "")) != "single" else 1.0)
				"status", "area_status":
					v += 0.8 * float(e.get("chance", 1.0)) * (inl / 80.0 if bool(e.get("int_based", false)) else 1.0)
				"heal":
					v += 0.6 + inl / 200.0
				_:
					v += 0.3
		if int(s.get("uses", 0)) == 1:
			v += 0.3
	else:
		v += 0.8 + 0.3 * (s.get("effect", []) as Array).size()
	v += 0.01 * int(s.get("learn", {}).get("lv", 1))       # 늦게 배우는 것이 대개 세다
	return v


## Pick up to n skills from `pool` for gid (keeping `keep`): best first, and (3칸이면) 패시브 하나는 꼭. Deterministic.
static func auto_pick(gid: String, pool: Array, n := 3, keep: Array = [], cls := "") -> Array:
	load_data()
	if cls == "":
		cls = TroopRules.klass(String(TroopRules.gtraits.get(gid, {}).get("troop", "spear")))
	var out: Array = keep.duplicate()
	var cand: Array = pool.filter(func(s): return not s in out and has(s) and not ablated.has(s))
	cand.sort_custom(func(a, b): return worth(a, gid, cls) > worth(b, gid, cls) or (worth(a, gid, cls) == worth(b, gid, cls) and String(a) < String(b)))
	for s in cand:
		if out.size() >= n:
			break
		if worth(s, gid, cls) < 0.0:
			continue
		out.append(s)
	# 패시브 하나는 끼운다 (시뮬: 액티브만 고르면 패시브가 한 번도 쓰이지 않았다) — 마지막 범용 액티브 자리에
	if n >= 3 and not out.any(func(x): return is_passive(x)):
		var pas: Array = cand.filter(func(x): return is_passive(x) and not x in out and worth(x, gid, cls) >= 0.0)
		for i in range(out.size() - 1, -1, -1):
			if pas.is_empty():
				break
			if not out[i] in keep and String(get_s(out[i]).get("owner", "")) == "":
				out[i] = pas[0]
				break
	return out


## Random pick (sims --skills=random): n distinct learnable skills, seeded.
static func random_pick(pool: Array, n: int, rng: RandomNumberGenerator) -> Array:
	var c: Array = pool.filter(func(s): return not ablated.has(s))
	var out: Array = []
	while not c.is_empty() and out.size() < n:
		out.append(c.pop_at(rng.randi_range(0, c.size() - 1)))
	return out


## Cooldown in rounds for unit u (trait/equipment "cooldown" add, at least 0).
static func cooldown_of(id: String, u: Node) -> int:
	var cd := int(get_s(id).get("cooldown", 0))
	if cd <= 0:
		return 0
	return maxi(1, cd + int(TroopRules.sum_mod(u, "cooldown", {}, "add")))


## Rounds until skill id is ready for u (0 = ready) and uses left (-1 = unlimited).
static func ready_in(u: Node, id: String, turn: int) -> int:
	var cd: Dictionary = u.get_meta("skill_cd", {})
	return maxi(0, int(cd.get(id, 0)) - turn)


static func uses_left(u: Node, id: String) -> int:
	var mx := int(get_s(id).get("uses", 0))
	if mx <= 0:
		return -1
	return maxi(0, mx - int(u.get_meta("skill_used", {}).get(id, 0)))


static func can_use(u: Node, id: String, turn: int) -> bool:
	return is_active(id) and tactic_of(id) == "" and ready_in(u, id, turn) == 0 and uses_left(u, id) != 0 \
		and is_usable(id, String(u.get_meta("cls", ""))) and not ablated.has(id)


## Equipped actives (not tactics) of a unit.
static func actives_of(u: Node) -> Array:
	return (u.get_meta("skills", []) as Array).filter(func(s): return is_active(s) and tactic_of(s) == "" and not ablated.has(s))


## One-line description for UI: "강타 — 곁의 적 하나를 … (재사용 2 · 1회)".
static func line(id: String) -> String:
	var s := get_s(id)
	var bits: Array[String] = []
	if is_active(id) and tactic_of(id) == "":
		if int(s.get("cooldown", 0)) > 0:
			bits.append("재사용 %d" % int(s["cooldown"]))
		if int(s.get("uses", 0)) > 0:
			bits.append("전투당 %d회" % int(s["uses"]))
	return "%s — %s%s" % [String(s.get("name", id)), String(s.get("description", "")), (" (%s)" % " · ".join(bits)) if not bits.is_empty() else ""]
