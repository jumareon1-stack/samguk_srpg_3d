class_name Growth
extends RefCounted
## 캠페인 육성 (docs/성장_특성_스킬_장비.md): 장수 명부(roster)가 전투에서 전투로 이어진다.
##   병종 단계(1~3) — 전투 경험치(exp)가 그대로 이어져 효기·표기 같은 단계로 오른다 (TroopRules.gain_exp).
##   장수 레벨(Lv1~) — 전투마다 얻은 경험치의 누계(total)로 오른다.
##     능력치 성장: 장수마다 통솔·무력·지력·정치·매력 성장 등급 S~D (레벨당 +1.6 … +0.4, 소수 누적) — 기본은
##       능력치·나이에서 추정, data/rules/growth.json generals 로 지정. HP·공격은 자란 능력치로 공식에서 다시 계산한다.
##     특성: 상위 장수는 고유 1 + 범용 2, 그 외는 범용 3칸. 범용은 등급 하·중·상·극 (값 배율), Lv 5·10·15 마다 빈 칸에 새
##       범용 특성을 얻거나 가장 낮은 등급이 한 단계 오른다. 고유 특성은 Lv15 에 각성(awaken 효과 추가).
##     병종 숙련: 그 병종 계열로 싸운 경험치가 mastery 에 쌓여 적성이 오른다 (상한 기본 +1, S 는 고유 보유자만).
##     스킬: 조건(레벨·능력·적성·고유)을 채우면 배운다 (SkillDB) — 3종을 골라 장착.
##   장비 — 명부의 equip {weapon, armor, accessory} (예전 저장의 items 목록은 칸으로 옮긴다).
## roster 형식: { gid: {tier, exp, total, glv, equip: {weapon, armor, accessory}, mastery: {계열: 점수},
##                      skills_learned: [], skills_equipped: [최대 3]} }

const MAX_LV := 30
const SURVIVE_BONUS := 30          # 살아남은 장수에게 전투마다 주는 몫
const WIN_BONUS := 60              # 이긴 전투에 나간 장수 모두
const RESERVE_SHARE := 0.6         # 출전하지 않은 명부 장수: 이긴 전투에서 출전자 평균 경험치의 이 비율 (진중 훈련)
const STATS := ["lead", "war", "int", "pol", "cha"]
const STAT_NAME := {"lead": "통솔", "war": "무력", "int": "지력", "pol": "정치", "cha": "매력"}
const GRADES := ["D", "C", "B", "A", "S"]
const TGRADES := ["하", "중", "상", "극"]
const SLOTS := ["weapon", "armor", "accessory"]
const SLOT_NAME := {"weapon": "무기", "armor": "방어구", "accessory": "보물"}


static func _r(path: String, def: float) -> float:
	return RulesData.num("growth", path, def)


static func _spec(gid: String) -> Dictionary:
	var s: Variant = RulesData.val("growth", "generals." + gid, {})
	return s if s is Dictionary else {}


# ------------------------------------------------------------------ 능력치 성장

## Growth grade S..D of one stat: the general's own (growth.json generals.<id>.grow) or derived from the stat and age.
static func grade_of(gid: String, stat: String) -> String:
	var own: Variant = _spec(gid).get("grow", {}).get(stat, null)
	if own != null:
		return String(own)
	TroopRules.load_data()
	var g: Dictionary = TroopRules.gens.get(gid, {})
	var v := float(g.get(stat, 50))
	var gr := "D"
	for e in RulesData.list("growth", "grade_by_stat", [[90, "S"], [80, "A"], [65, "B"], [50, "C"], [0, "D"]]):
		if v >= float(e[0]):
			gr = String(e[1])
			break
	var am := int(RulesData.val("growth", "age_mod." + String(g.get("age", "M")), 0))
	if stat in ["int", "pol"]:
		am = -am if am < 0 else 0           # 노장: 지력·정치는 오히려 자란다, 젊은 장수는 그대로
	elif not stat in ["war", "lead"]:
		am = 0
	var i := clampi(GRADES.find(gr) + am, 0, GRADES.size() - 1)
	return GRADES[i]


static func grades(gid: String) -> Dictionary:
	var o := {}
	for s in STATS:
		o[s] = grade_of(gid, s)
	return o


## Stat gain at level glv (fractional; Lv1 = 0).
static func stat_gain(gid: String, stat: String, glv: int) -> float:
	return float(RulesData.val("growth", "rate." + grade_of(gid, stat), 1.0)) * maxf(0, glv - 1)


## All five stats after growth (capped), from the general's base stats.
static func grown_stats(gid: String, glv: int) -> Dictionary:
	TroopRules.load_data()
	var g: Dictionary = TroopRules.gens.get(gid, {})
	var o := {}
	var cap := _r("stat_cap", 120)
	for s in STATS:
		var b := float(g.get(s, 50))
		o[s] = minf(maxf(cap, b), b + (stat_gain(gid, s, glv) if gid != "" else 0.0))
	return o


## HP / attack bonus per level on top of the recomputed formula (부대 숙련; Lv1 → 1.0).
static func hp_lv_mult(glv: int) -> float:
	return 1.0 + _r("hp_lv", 0.015) * maxf(0, glv - 1)


static func atk_lv_mult(glv: int) -> float:
	return 1.0 + _r("atk_lv", 0.012) * maxf(0, glv - 1)


# ------------------------------------------------------------------ 특성 (고유·범용 등급)

## {unique: id|"", awakened: bool, generic: {id: grade}, order: [generic ids]} at level glv.
static func trait_state(gid: String, glv: int) -> Dictionary:
	TroopRules.load_data()
	var gt: Dictionary = TroopRules.gtraits.get(gid, {})
	var uq := String(gt.get("unique", ""))
	if uq != "" and not TroopRules.traits.has(uq):
		uq = ""
	var gen := {}
	var order: Array = []
	var gr0: Dictionary = gt.get("grades", {})
	for t in gt.get("traits", []):
		if TroopRules.traits.has(String(t)):
			order.append(String(t))
			gen[String(t)] = String(gr0.get(t, "중"))
	var out := {"unique": uq, "awakened": uq != "" and glv >= int(_r("unique_awaken", 15)), "generic": gen, "order": order}
	if gid == "":
		return out
	var slots := int(RulesData.val("growth", "slots." + ("top" if uq != "" else "other"), 2 if uq != "" else 3))
	var learn: Array = _spec(gid).get("learn", [])
	var g: Dictionary = TroopRules.gens.get(gid, {})
	for lv in RulesData.list("growth", "trait_levels", [5, 10, 15]):
		if glv < int(lv):
			break
		var got := ""
		if order.size() < slots:
			for e in learn:                      # 장수별 지정
				if int(e[0]) <= int(lv) and not String(e[1]) in order and TroopRules.traits.has(String(e[1])) and String(e[1]) != uq:
					got = String(e[1])
					break
			if got == "":
				got = _derived_pick(g, order + [uq])
		if got != "":
			order.append(got)
			gen[got] = "하" if uq == "" else "중"
		else:                                    # 가장 낮은 등급 한 단계 위로
			var low := ""
			for t in order:
				if TGRADES.find(String(gen[t])) < TGRADES.size() - 1 and (low == "" or TGRADES.find(String(gen[t])) < TGRADES.find(String(gen[low]))):
					low = t
			if low != "":
				gen[low] = TGRADES[TGRADES.find(String(gen[low])) + 1]
	return out


static func _derived_pick(g: Dictionary, own: Array) -> String:
	var keys := STATS.duplicate()
	keys.sort_custom(func(a, b): return float(g.get(a, 0)) > float(g.get(b, 0)))
	var derived: Dictionary = RulesData.val("growth", "derived", {})
	for k in keys:
		for e in derived.get(k, []):
			var t := String(e[1])
			if float(g.get(k, 0)) >= float(e[0]) and not t in own and TroopRules.traits.has(t) \
					and String(TroopRules.traits[t].get("kind", "generic")) == "generic":
				return t
	return ""


static func trait_mult(grade: String) -> float:
	return float(RulesData.val("growth", "trait_grades." + grade, {"하": 0.5, "중": 0.75, "상": 1.0, "극": 1.25}.get(grade, 1.0)))


## Generic traits gained by level (not in the general's starting list) — older callers.
static func awakened(gid: String, glv: int) -> Array:
	var s := trait_state(gid, glv)
	var base: Array = TroopRules.gtraits.get(gid, {}).get("traits", [])
	return (s["order"] as Array).filter(func(t): return not t in base)


## Lines for the level-up notice: new generic traits, grade-ups, unique awakening between two levels.
static func trait_changes(gid: String, old_lv: int, new_lv: int) -> Array:
	var out: Array = []
	if new_lv <= old_lv or gid == "":
		return out
	var a := trait_state(gid, old_lv)
	var b := trait_state(gid, new_lv)
	for t in b["order"]:
		var nm := String(TroopRules.traits.get(t, {}).get("name", t))
		if not a["generic"].has(t):
			out.append("%s(%s) 습득" % [nm, b["generic"][t]])
		elif String(a["generic"][t]) != String(b["generic"][t]):
			out.append("%s %s→%s" % [nm, a["generic"][t], b["generic"][t]])
	if bool(b["awakened"]) and not bool(a["awakened"]):
		out.append("고유 「%s」 각성" % String(TroopRules.traits.get(String(b["unique"]), {}).get("name", "")))
	return out


# ------------------------------------------------------------------ 병종 숙련

## Aptitude steps gained from mastery points (capped by mastered_apt).
static func mastery_steps(pts: float) -> int:
	var n := 0
	for s in RulesData.list("growth", "mastery.steps", [400, 1200]):
		if pts >= float(s):
			n += 1
	return n


## Aptitude after mastery: base +steps, at most base +1, S only with a unique trait.
static func mastered_apt(base: String, steps: int, has_unique: bool) -> String:
	var order: Array = TroopRules.APT_ORDER
	var i := order.find(base)
	if steps <= 0 or i < 0:
		return base
	var top := mini(i + 1, order.size() - (1 if has_unique else 2))
	return order[maxi(i, mini(i + steps, top))]


# ------------------------------------------------------------------ 레벨

## Cumulative exp needed for general level n (Lv2 60, Lv3 180, Lv4 360, Lv5 600 … Lv10 2700).
static func exp_for_level(n: int) -> int:
	return 30 * n * (n - 1)


static func level_for(total: int) -> int:
	var lv := 1
	while lv < MAX_LV and total >= exp_for_level(lv + 1):
		lv += 1
	return lv


# ------------------------------------------------------------------ 명부 항목·장비

static func slot_of(item_id: String) -> String:
	TroopRules.load_data()
	var e: Dictionary = TroopRules.items.get(item_id, {})
	if e.has("slot"):
		return String(e["slot"])
	return {"weapon": "weapon", "armor": "armor"}.get(String(e.get("kind", "")), "accessory")


static func rarity_rank(item_id: String) -> int:
	return ["common", "rare", "epic", "legendary"].find(String(TroopRules.items.get(item_id, {}).get("rarity", "common")))


## True for one-of-a-kind (named) equipment; generic gear (has "grade") can be held many times.
static func is_named(item_id: String) -> bool:
	TroopRules.load_data()
	return not TroopRules.items.get(item_id, {}).has("grade")


## The general's own treasures (items.json owner) not in `taken`, best first.
static func owner_items(gid: String, taken: Array = []) -> Array:
	TroopRules.load_data()
	var its: Array = []
	for i in TroopRules.items_by_owner.get(gid, []):
		if not i in taken:
			its.append(i)
	its.sort_custom(func(a, b): return rarity_rank(a) > rarity_rank(b))
	return its


## Best item per slot from a list (first wins): [{weapon, armor, accessory} ("" = empty), the rest].
static func pick_slots(ids: Array) -> Array:
	var eq := {"weapon": "", "armor": "", "accessory": ""}
	var rest: Array = []
	for i in ids:
		var s := slot_of(String(i))
		if String(eq.get(s, "x")) == "":
			eq[s] = String(i)
		else:
			rest.append(i)
	return [eq, rest]


static func new_entry(gid: String, glv := 1, taken: Array = []) -> Dictionary:
	var ps := pick_slots(owner_items(gid, taken))
	var e := {"tier": 1, "exp": 0, "total": exp_for_level(glv), "glv": glv, "equip": ps[0], "mastery": {},
		"skills_learned": [], "skills_equipped": []}
	refresh_skills(gid, e)
	return e


## Equipped item ids of a roster entry (new equip dict, or an old save's items list).
static func items_of(r: Dictionary) -> Array:
	var out: Array = []
	if r.get("equip") is Dictionary:
		for s in SLOTS:
			var i := String(r["equip"].get(s, ""))
			if i != "":
				out.append(i)
	else:
		out = (r.get("items", []) as Array).duplicate()
	return out


## Old roster entry (items list) → slots; returns the items that did not fit (for the storehouse).
static func migrate(gid: String, r: Dictionary) -> Array:
	var spill: Array = []
	if not (r.get("equip") is Dictionary):
		var ps := pick_slots(r.get("items", []))
		r["equip"] = ps[0]
		spill = ps[1]
	r.erase("items")
	if not (r.get("mastery") is Dictionary):
		r["mastery"] = {}
	for k in ["skills_learned", "skills_equipped"]:
		if not (r.get(k) is Array):
			r[k] = []
	refresh_skills(gid, r)
	return spill


## Learn every skill the general now qualifies for; fill empty skill slots automatically. Returns the new ids.
static func refresh_skills(gid: String, r: Dictionary) -> Array:
	var learned: Array = r.get("skills_learned", [])
	var new_ones: Array = []
	for s in SkillDB.learnable(gid, int(r.get("glv", 1)), r.get("mastery", {})):
		if not s in learned:
			learned.append(s)
			new_ones.append(s)
	r["skills_learned"] = learned
	var eqs: Array = (r.get("skills_equipped", []) as Array).filter(func(s): return s in learned)
	var n := int(_r("skill_slots", 3))
	if eqs.size() < n:
		for s in SkillDB.auto_pick(gid, learned, n, eqs):
			if eqs.size() < n and not s in eqs:
				eqs.append(s)
	r["skills_equipped"] = eqs
	return new_ones


## All item ids held by anyone in the roster.
static func held_items(roster: Dictionary) -> Array:
	var out: Array = []
	for g in roster:
		out.append_array(items_of(roster[g]))
	return out


## Average level of the roster, for late joiners to catch up (the roster average).
static func catch_up_level(roster: Dictionary) -> int:
	if roster.is_empty():
		return 1
	var s := 0
	for g in roster:
		s += int(roster[g].get("glv", 1))
	return maxi(1, int(round(float(s) / roster.size())))


## A map unit dict with the roster's growth laid over it (player side only).
static func apply(d: Dictionary, roster: Dictionary) -> Dictionary:
	if String(d.get("side", "")) != "player" or roster.is_empty():
		return d
	var gid := TroopRules.general_id(d)
	if gid == "" or not roster.has(gid):
		return d
	var r: Dictionary = roster[gid]
	var o := d.duplicate(true)
	o["level"] = maxi(int(d.get("level", 1)), int(r.get("tier", 1)))
	o["exp"] = maxi(int(r.get("exp", 0)), int(TroopRules.level_info(String(d.get("troop", "")), int(o["level"])).get("exp", 0)))
	o["glv"] = int(r.get("glv", 1))
	var mine := items_of(r)
	var taken := {}
	for i in mine:
		taken[slot_of(String(i))] = true
	var its: Array = mine.duplicate()
	for i in (d.get("items", []) as Array):      # 맵이 쥐여 준 장비는 비어 있는 칸에만
		if not taken.has(slot_of(String(i))) and not i in its:
			its.append(i)
			taken[slot_of(String(i))] = true
	o["items"] = its
	o["mastery"] = (r.get("mastery", {}) as Dictionary).duplicate()
	if r.has("skills_equipped"):
		o["skills"] = (r["skills_equipped"] as Array).duplicate()
	return o


## After a battle: write each player general's tier/exp back and add the battle's exp to the level total.
## Returns [[name, old_glv, new_glv, old_tier, new_tier, gained, trait_lines, stat_gains{stat: +x}, new_skill_names, apt_line], …].
static func record(units: Array, roster: Dictionary, won: bool) -> Array:
	var log: Array = []
	for u in units:
		if u.side != "player":
			continue
		var gid := String(u.get_meta("gid", ""))
		if gid == "" or not roster.has(gid):
			continue
		var r: Dictionary = roster[gid]
		var exp_now := int(u.get_meta("exp", 0))
		var gained := maxi(0, exp_now - int(u.get_meta("exp0", exp_now)))
		var fought := gained
		gained += int(round(((SURVIVE_BONUS if u.hp > 0 else 0) + (WIN_BONUS if won else 0)) * Difficulty.exp_mult()))   # 난이도 경험치 배율 (전투 중 경험치는 gain_exp 가 이미 곱했다)
		var old_lv := int(r.get("glv", 1))
		var old_tier := int(r.get("tier", 1))
		r["exp"] = exp_now
		r["tier"] = maxi(old_tier, TroopRules.level_of(u))
		r["total"] = int(r.get("total", 0)) + gained
		r["glv"] = level_for(int(r["total"]))
		# 병종 숙련: 이번 전투에서 그 계열로 싸운 몫
		var fam := TroopRules.apt_key(String(u.get_meta("cls", "")))
		var apt_line := ""
		if fam != "" and fought > 0:
			if not (r.get("mastery") is Dictionary):
				r["mastery"] = {}
			var before := float(r["mastery"].get(fam, 0.0))
			var after := before + fought * _r("mastery.per_exp", 1.0)
			r["mastery"][fam] = after
			if mastery_steps(after) > mastery_steps(before):
				var base := TroopRules.aptitude(gid, String(u.get_meta("cls", "")))
				var now := mastered_apt(base, mastery_steps(after), String(TroopRules.gtraits.get(gid, {}).get("unique", "")) != "")
				if now != base:
					apt_line = "%s 적성 %s→%s" % [String(TroopRules.APT_FAMILY_NAME.get(fam, fam)), base, now]
		var learned := refresh_skills(gid, r)
		log.append([u.display_name, old_lv, int(r["glv"]), old_tier, int(r["tier"]), gained, trait_changes(gid, old_lv, int(r["glv"])),
			_stat_gains(gid, old_lv, int(r["glv"])), learned.map(func(s): return SkillDB.name_of(s)), apt_line])
	# 대기 장수도 이긴 전투에서는 진중 훈련으로 조금 자란다 (늦게 합류한 장수·교대 출전이 뒤처지지 않게)
	if won and not log.is_empty():
		var avg := 0.0
		var seen := {}
		for g in log:
			avg += float(g[5])
		avg /= log.size()
		for u in units:
			seen[String(u.get_meta("gid", ""))] = true
		for gid in roster:
			if seen.has(gid):
				continue
			var r: Dictionary = roster[gid]
			var old := int(r.get("glv", 1))
			r["total"] = int(r.get("total", 0)) + int(avg * RESERVE_SHARE)
			r["glv"] = level_for(int(r["total"]))
			var learned := refresh_skills(gid, r)
			log.append([String(TroopRules.gens.get(gid, {}).get("name", gid)) + "(대기)", old, int(r["glv"]), int(r.get("tier", 1)), int(r.get("tier", 1)),
				int(avg * RESERVE_SHARE), trait_changes(gid, old, int(r["glv"])), _stat_gains(gid, old, int(r["glv"])),
				learned.map(func(s): return SkillDB.name_of(s)), ""])
	return log


## {stat: gain} between two levels (rounded to one decimal).
static func _stat_gains(gid: String, a: int, b: int) -> Dictionary:
	var o := {}
	if b <= a:
		return o
	for s in STATS:
		var d := stat_gain(gid, s, b) - stat_gain(gid, s, a)
		if d >= 0.05:
			o[s] = snappedf(d, 0.1)
	return o


## "통솔 +1.3 무력 +1.6 …" for the notice.
static func gains_text(g: Dictionary) -> String:
	var parts: Array[String] = []
	for s in STATS:
		if g.has(s):
			parts.append("%s +%s" % [STAT_NAME[s], str(g[s])])
	return " ".join(parts)
