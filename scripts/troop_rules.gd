class_name TroopRules
extends RefCounted
## 병종·장수 능력치·특성 → 전투 수치. 설계: docs/병종_특성.md, 데이터: data/troop_types.json, data/traits.json,
## data/general_traits.json, data/generals.json. battle.gd 가 부대를 세울 때 apply_unit(), 피해 계산은 damage(),
## 반격 배율 counter_mult(), 이동 비용 move_cost(), 라운드 시작 round_start() 를 부른다.
## 병종 단계(1·2·3단계): map unit "level", set_level(), 경험치 exp_for()/gain_exp() (docs/병종_특성.md 9장).
## 구현한 능력: charge brace shield_wall close_weak volley pierce multi_shot shield_vs_cav first_strike mountain_walk
## ambush_mountain(첫 공격 보너스) steppe cold_hardy stubborn unruly breakthrough naval_fight swim hook_spear fire_weak
## water_resist arrow_resist terrify trample resupply heal_round tactician imperial_presence(아군 오라·인접 적 약화) cannot_attack.
## 수정자 (docs/성장_특성_스킬_장비.md): 특성(고유 + 범용 등급 하×0.5 중×0.75 상×1.0 극×1.25, Lv15 각성)·패시브 스킬·
## 장비 특성/수치·상태(Status)·오라(params.aura)가 모두 fx(u) 한 목록 {e, m, src} 으로 모여 mods()/sum_mod()/has_flag() 로 읽힌다.
## 효과 {stat, op mul|add|set|flag|chance, value, when{}, params{}} — when 조건은 _when_ok, stat 목록은 traits.json _schema.
## 능력치: 기본 × stat_mult(고유) + 레벨 성장(Growth 등급 S~D) + 장비 → HP·공격을 다시 계산 (맵이 정한 hp/atk 는 같은 비율로).
## 장비: items_for (명부 equip 세 칸 / 맵 items / 고유 보물; 적은 Loadout 자동 장비), 맞지 않는 병과는 효과 절반.
## 면역: ranged_immune(combat 배율 0) · skill_immune(filter_damage·Status.negates_skill) · immune(상태) · 결사(last_stand).

const APT := {"S": 1.15, "A": 1.05, "B": 1.0, "C": 0.9, "D": 0.8}
const APT_ORDER := ["D", "C", "B", "A", "S"]
const K_ATK := 3.0
const MELEE := ["infantry", "heavy", "polearm", "cavalry", "naval", "beast", "militia"]
const RANGED := ["archer", "crossbow", "horse_archer"]
const APT_KEY := {"heavy": "infantry", "militia": "infantry", "beast": "cavalry"}
const APT_FAMILY_NAME := {"infantry": "보병", "polearm": "극병", "archer": "궁병", "crossbow": "노병", "cavalry": "기병",
	"horse_archer": "기마궁", "naval": "수군", "strategist": "책사"}
## 장비 bonus 중 수정자로 바뀌는 값 (TroopRules.fx 에 들어간다)
const ITEM_FX := {"evade": ["evade", "chance"], "status_resist": ["status_resist", "add"], "skill_power": ["skill_power", "mul"],
	"fire_taken": ["fire_taken", "mul"], "pierce": ["pierce", "add"]}

static var types: Dictionary = {}
static var traits: Dictionary = {}           # id -> trait
static var gens: Dictionary = {}             # roster id -> generals.json entry
static var gtraits: Dictionary = {}          # roster id -> general_traits entry
static var by_map_id: Dictionary = {}        # map unit id -> roster id
static var by_name: Dictionary = {}          # display name -> roster id
static var items: Dictionary = {}            # item id -> data/items.json entry
static var items_by_owner: Dictionary = {}   # roster id -> [item ids] (각 장수의 고유 보물: 기본 장착)
const ITEM_STATS := ["lead", "war", "int", "pol", "cha"]
static var battle: Node = null               # 지금 전투 (BattleExt.config 가 넣는다): 오라·피해 거르기에 쓴다
static var aura_src: Array = []              # params.aura 효과를 가진 부대 (전투마다 새로)


static func load_data() -> void:
	if not types.is_empty():
		return
	types = BattleGrid.read_json("res://data/troop_types.json")
	var tr: Variant = BattleGrid.read_json("res://data/traits.json")
	var tl: Array = (tr.get("traits", []) if tr is Dictionary else tr)
	for t in tl:
		traits[String(t["id"])] = t
	for g in BattleGrid.read_json("res://data/generals.json"):
		gens[String(g["id"])] = g
		by_name[String(g["name"])] = String(g["id"])
	for g in BattleGrid.read_json("res://data/general_traits.json"):
		var id := String(g["id"])
		gtraits[id] = g
		for m in g.get("map_ids", []):
			by_map_id[String(m)] = id
		if g.has("name") and not by_name.has(String(g["name"])):
			by_name[String(g["name"])] = id
	var it: Variant = BattleGrid.read_json("res://data/items.json")
	for e in (it.get("items", []) if it is Dictionary else []):
		items[String(e["id"])] = e
		var o := String(e.get("owner", ""))
		if o != "":
			if not items_by_owner.has(o):
				items_by_owner[o] = []
			items_by_owner[o].append(String(e["id"]))


## Drop the cached data (editors after saving).
static func reload() -> void:
	types = {}
	traits.clear()
	gens.clear()
	gtraits.clear()
	by_map_id.clear()
	by_name.clear()
	items.clear()
	items_by_owner.clear()
	load_data()


## True when the name is a troop type's name (any level), e.g. "호표기", "효기".
static func is_troop_name(n: String) -> bool:
	load_data()
	for id in types:
		if id.begins_with("_"):
			continue
		var t: Dictionary = types[id]
		if String(t.get("name", "")) == n:
			return true
		for lv in t.get("levels", []):
			if lv is Dictionary and String(lv.get("name", "")) == n:
				return true
	return false


static func troop(id: String) -> Dictionary:
	load_data()
	return types.get(id, types.get("spear", {}))


static func klass(id: String) -> String:
	return String(troop(id).get("class", "infantry"))


## Roster id for a map unit dict (by explicit "general", map id, roster id, or display name).
static func general_id(d: Dictionary) -> String:
	load_data()
	for k in [String(d.get("general_id", "")), String(d.get("id", ""))]:
		if k != "" and gtraits.has(k):
			return k
		if k != "" and by_map_id.has(k):
			return by_map_id[k]
	return String(by_name.get(String(d.get("name", "")), ""))


## Aptitude family of a troop class ("" for support / vip).
static func apt_key(cls: String) -> String:
	if cls in ["support", "vip", ""]:
		return ""
	return String(APT_KEY.get(cls, cls))


## The general's base aptitude for a class (traits' apt_floor applied).
static func aptitude(gid: String, cls: String) -> String:
	if cls in ["support", "vip"] or gid == "":
		return "B"
	var key := apt_key(cls)
	var r := String(gtraits.get(gid, {}).get("aptitude", {}).get(key, "B"))
	for t in trait_ids(gid):   # 용병: every aptitude at least the floor
		for e in traits.get(t, {}).get("effect", []):
			if String(e.get("stat", "")) == "apt_floor" and APT_ORDER.find(r) < APT_ORDER.find(String(e["value"])):
				r = String(e["value"])
	return r


## Aptitude with mastery points (병종 숙련) laid on: family key or class.
static func aptitude_with(gid: String, cls: String, mastery: Dictionary) -> String:
	var base := aptitude(gid, cls)
	var fam := apt_key(cls)
	if fam == "" or mastery.is_empty():
		return base
	return Growth.mastered_apt(base, Growth.mastery_steps(float(mastery.get(fam, 0.0))), String(gtraits.get(gid, {}).get("unique", "")) != "")


## The general's own trait ids: unique first, then generic (starting list).
static func trait_ids(gid: String) -> Array:
	if gid == "":
		return []
	var g: Dictionary = gtraits.get(gid, {})
	var out: Array = []
	if String(g.get("unique", "")) != "":
		out.append(String(g["unique"]))
	for t in g.get("traits", []):
		if not t in out:
			out.append(t)
	return out


## A unit's traits: its general's (unique, generic incl. level-gained), map-given and equipment traits.
static func unit_traits(u: Node) -> Array:
	if u.has_meta("trait_ids"):
		return u.get_meta("trait_ids")
	var out: Array = trait_ids(String(u.get_meta("gid", ""))).duplicate()
	for t in u.get_meta("item_traits", []) + u.get_meta("level_traits", []):
		if not t in out:
			out.append(t)
	return out


## Items a unit carries: the map's "items" list (empty list = none) or "equip" {slot: id}, else its general's
## own treasures (items.json owner — the best one per slot). Unknown ids are skipped.
static func items_for(d: Dictionary, gid: String) -> Array:
	load_data()
	var ids: Array
	if d.has("items"):
		ids = d["items"]
	elif d.get("equip") is Dictionary:
		ids = Growth.items_of({"equip": d["equip"]})
	else:
		var ps := Growth.pick_slots(Growth.owner_items(gid)) if gid != "" else [{}, []]
		ids = Growth.items_of({"equip": ps[0]})
	return ids.filter(func(i): return items.has(String(i)) and not SkillDB.ablated.has(String(i)))


## Does a weapon fit troop class cls (items without "fits" fit anyone)?
static func item_fits(id: String, cls: String) -> bool:
	var f: Array = items.get(id, {}).get("fits", [])
	return f.is_empty() or cls in f


## Sum of item bonuses: {lead, war, ..., hp, atk, def, move, range, crit, …} plus "traits" and "abilities".
## A weapon that does not fit the troop class gives half its numbers (cls "" = no check).
static func item_bonus(ids: Array, cls := "") -> Dictionary:
	var b := {"traits": [], "abilities": {}}
	for i in ids:
		var e: Dictionary = items.get(String(i), {})
		var half := 0.5 if cls != "" and not item_fits(String(i), cls) else 1.0
		for k in e.get("bonus", {}):
			var v := float(e["bonus"][k]) * half
			if k in ["move", "range"]:
				v = float(int(e["bonus"][k])) if half == 1.0 or int(e["bonus"][k]) < 0 else 0.0
			b[k] = float(b.get(k, 0.0)) + v
		for t in e.get("traits", []):
			if not t in b["traits"] and not SkillDB.ablated.has(String(t)):
				b["traits"].append(t)
		for a in e.get("abilities", {}):
			b["abilities"][a] = e["abilities"][a]
	return b


## The unit's base formula for max HP and attack from (grown) stats.
static func _hp_formula(S: Dictionary, L: float, has_gen: bool) -> float:
	return float(S.get("hp", 100)) * ((1.0 + L / 100.0) if has_gen else 1.0)


static func _atk_formula(S: Dictionary, cls: String, st: Dictionary, apt: String) -> float:
	var L := float(st.get("lead", 50))
	var W := float(st.get("war", 50))
	var I := float(st.get("int", 50))
	var stat := 0.6 + W / 250.0 + L / 500.0
	if cls in RANGED:
		stat = 0.6 + L / 250.0 + W / 500.0
	elif cls == "strategist":
		stat = 0.6 + I / 250.0 + L / 500.0
	elif cls in ["support", "vip"]:
		stat = 0.6 + L / 500.0
	return K_ATK * float(S.get("atk", 10)) * stat * float(APT.get(apt, 1.0))


## Fill a BattleUnit's numbers from its general (level growth, traits, skills, equipment) and troop type.
## Map json values (hp/atk/move/range) win when present; hp/atk given by the map are scaled by the same growth ratio.
## d keys read: general_id/id/name, troop, glv, level, exp, items|equip, skills, mastery, traits_add.
static func apply_unit(u: Node, d: Dictionary) -> void:
	load_data()
	var gid := general_id(d)
	var g: Dictionary = gens.get(gid, {})
	var T := troop(u.troop)
	var S: Dictionary = T.get("stats", {})
	var cls := String(T.get("class", "infantry"))
	var glv := maxi(1, int(d.get("glv", 1)))
	u.set_meta("gid", gid)
	u.set_meta("cls", cls)
	u.set_meta("glv", glv)
	# 장비: 맵·명부가 정한 것, 없으면 장수 고유 보물 (적은 Loadout 이 범용 장비를 더한다)
	var eq := items_for(d, gid)
	if String(u.get("side")) == "enemy" and not d.has("items") and not d.has("equip"):
		eq = Loadout.enemy_items(d, gid, cls, eq)
	var ib := item_bonus(eq, cls)
	u.set_meta("items", eq)
	u.set_meta("item_traits", ib["traits"])
	u.set_meta("item_abilities", ib["abilities"])
	u.set_meta("item_crit", float(ib.get("crit", 0.0)))
	# 특성 (고유·범용 등급·레벨로 얻은 것) → 효과 목록
	var ts := Growth.trait_state(gid, glv) if gid != "" else {"unique": "", "awakened": false, "generic": {}, "order": []}
	var lvl_traits: Array = (d.get("traits_add", []) as Array).duplicate()   # 맵이 시나리오로 붙여 주는 특성
	u.set_meta("level_traits", lvl_traits)
	var skills: Array = Loadout.skills_for(u, d, gid, cls, glv)
	u.set_meta("skills", skills)
	_build_fx(u, ts, ib, lvl_traits, skills)
	# 능력치: 기본 × 고유 배율(stat_mult) + 레벨 성장 + 장비
	var base := {}
	var grown := {}
	var gr := Growth.grown_stats(gid, glv) if not g.is_empty() else {}
	for k in ITEM_STATS:
		var v0 := float(g.get(k, 50))
		var sm := _stat_mult(u, k)
		base[k] = v0 + float(ib.get(k, 0.0))
		grown[k] = float(gr.get(k, v0)) * sm + float(ib.get(k, 0.0))
	var apt := aptitude_with(gid, cls, d.get("mastery", {})) if gid != "" else "B"
	u.set_meta("apt", apt)
	u.set_meta("stats", {"lead": grown["lead"], "war": grown["war"], "int": grown["int"], "cha": grown["cha"], "pol": grown["pol"]})
	u.set_meta("stats_base", base)
	var L := float(grown["lead"])
	u.set_meta("tdef", float(S.get("def", 0.0)) + (L / 1000.0 if not g.is_empty() else 0.0) + float(ib.get("def", 0.0)))
	var rg: Array = S.get("range", [1, 1])
	u.set_meta("range_min", int(rg[0]))
	var hp_f := _hp_formula(S, L, not g.is_empty()) * Growth.hp_lv_mult(glv)
	var atk_f := _atk_formula(S, cls, grown, apt) * Growth.atk_lv_mult(glv)
	if not d.has("hp"):
		u.max_hp = int(round(hp_f))
	elif not g.is_empty():      # 맵이 정한 HP: 자란 만큼 같은 비율로
		u.max_hp = int(round(float(d["hp"]) * hp_f / maxf(1.0, _hp_formula(S, float(base["lead"]), true))))
	elif glv > 1:
		u.max_hp = int(round(float(d["hp"]) * Growth.hp_lv_mult(glv)))
	u.hp = u.max_hp
	if not d.has("atk"):
		u.atk = int(round(atk_f))
	elif not g.is_empty():
		u.atk = int(round(float(d["atk"]) * atk_f / maxf(0.01, _atk_formula(S, cls, base, aptitude(gid, cls)))))
	elif glv > 1:
		u.atk = int(round(float(d["atk"]) * Growth.atk_lv_mult(glv)))
	if not d.has("move"):
		u.move = int(S.get("move", 4)) + int(sum_mod(u, "move", {}, "add"))
	if not d.has("range"):
		u.attack_range = int(rg[1]) + int(sum_mod(u, "range", {}, "add"))
	# 장비: HP·공격 배율, 이동·사거리 가산 (맵이 값을 정해 둔 부대에도 얹는다)
	if not eq.is_empty():
		u.max_hp = int(round(u.max_hp * (1.0 + float(ib.get("hp", 0.0)))))
		u.hp = u.max_hp
		u.atk = int(round(u.atk * (1.0 + float(ib.get("atk", 0.0)))))
		u.move += int(ib.get("move", 0.0))
		u.attack_range += int(ib.get("range", 0.0))
	# 병종 단계: 1단계 값을 base_* 로 적어 두고 단계 배율·능력을 얹는다 (docs/병종_특성.md 9장)
	u.set_meta("base_hp", u.max_hp)
	u.set_meta("base_atk", u.atk)
	u.set_meta("base_move", u.move)
	u.set_meta("base_tdef", float(u.get_meta("tdef", 0.0)))
	var lv := clampi(int(d.get("level", 1)), 1, maxi(1, levels(u.troop).size()))
	set_level(u, lv, true)
	u.set_meta("exp", int(d.get("exp", level_info(u.troop, lv).get("exp", 0))))
	u.set_meta("exp0", int(u.get_meta("exp")))     # 전투 시작 때 경험치 (육성 기록: 이번 전투에서 얻은 몫)
	var ab := abilities_of(u)
	if ab.has("resupply"):
		u.set_meta("stock", int(ab["resupply"].get("stock", 5)) )
	if ab.has("tactician") and u.tactics.is_empty():
		u.tactics = TacticDB.ids()
	for s in skills:                                 # 장착한 계책 스킬 → 계책 (숫자키·AI 가 그대로 쓴다)
		var tk := SkillDB.tactic_of(String(s))
		if tk != "" and not tk in u.tactics and TacticDB.get_t(tk).size() > 0:
			u.tactics = u.tactics + [tk]
	_refresh_plate(u)


## Every modifier the unit carries, as [{e: effect, m: grade multiplier, src: id}], plus trait ids for display.
static func _build_fx(u: Node, ts: Dictionary, ib: Dictionary, lvl_traits: Array, skills: Array) -> void:
	var fx: Array = []
	var ids: Array = []
	var add := func(tid: String, list: Array, m: float) -> void:
		if SkillDB.ablated.has(tid):
			return
		for e in list:
			if e is Dictionary:
				fx.append({"e": e, "m": m, "src": tid})
	var uq := String(ts.get("unique", ""))
	if uq != "" and traits.has(uq) and not SkillDB.ablated.has(uq):
		ids.append(uq)
		add.call(uq, traits[uq].get("effect", []), 1.0)
		if bool(ts.get("awakened", false)):
			add.call(uq, traits[uq].get("awaken", []), 1.0)
	for t in ts.get("order", []):
		if traits.has(t) and not t in ids and not SkillDB.ablated.has(t):
			ids.append(t)
			add.call(t, traits[t].get("effect", []), Growth.trait_mult(String(ts["generic"].get(t, "상"))))
	for t in ib.get("traits", []) + lvl_traits:
		if traits.has(t) and not t in ids and not SkillDB.ablated.has(t):
			ids.append(t)
			add.call(t, traits[t].get("effect", []), 1.0)
			if String(traits[t].get("kind", "")) == "unique" and bool(ts.get("awakened", false)):
				add.call(t, traits[t].get("awaken", []), 1.0)
	for s in skills:
		if SkillDB.is_passive(String(s)):
			add.call(String(s), SkillDB.get_s(String(s)).get("effect", []), 1.0)
	for k in ITEM_FX:                                # 장비 수치 중 수정자로 쓰는 것
		if ib.has(k) and float(ib[k]) != 0.0:
			var spec: Array = ITEM_FX[k]
			var v := float(ib[k])
			fx.append({"e": {"stat": spec[0], "op": spec[1], "value": (1.0 + v) if spec[1] == "mul" else v}, "m": 1.0, "src": "item"})
	if ib.has("arrow_taken") and float(ib["arrow_taken"]) != 0.0:
		fx.append({"e": {"stat": "dmg_taken", "op": "mul", "value": 1.0 + float(ib["arrow_taken"]), "when": {"target_class": RANGED}}, "m": 1.0, "src": "item"})
	u.set_meta("fx", fx)
	u.set_meta("trait_ids", ids)
	var auras := fx.filter(func(x): return (x["e"] as Dictionary).get("params", {}).has("aura"))
	if not auras.is_empty():
		u.set_meta("fx_aura", auras)
		if not u in aura_src:
			aura_src.append(u)


## Base-stat multiplier from stat_mult effects (여포 천하무쌍: 무력·통솔 ×1.25).
static func _stat_mult(u: Node, stat: String) -> float:
	var m := 1.0
	for x in u.get_meta("fx", []):
		var e: Dictionary = x["e"]
		if String(e.get("stat", "")) == "stat_mult" and stat in e.get("params", {}).get("stats", []):
			m *= 1.0 + (float(e["value"]) - 1.0) * float(x["m"])
	return m


static func _refresh_plate(u: Node) -> void:
	if u.has_method("_update_bar") and u.get("_plate") != null:
		u._update_bar()


## The unit's abilities: its troop's, with its level's merged over them (per-unit meta, never the shared data).
static func abilities_of(u: Node) -> Dictionary:
	if u.has_meta("abilities"):
		return u.get_meta("abilities")
	return troop(u.troop).get("abilities", {})


static func ability(u: Node, id: String) -> Dictionary:
	var ab := abilities_of(u)
	return ab.get(id, {}) if ab.has(id) else {}


static func has_ability(u: Node, id: String) -> bool:
	return abilities_of(u).has(id)


# ------------------------------------------------------------------ 병종 단계 (levels) and experience

static func levels(kind: String) -> Array:
	return troop(kind).get("levels", [])


## levels[lv-1] of a troop kind ({} when the data has no such level).
static func level_info(kind: String, lv: int) -> Dictionary:
	var L := levels(kind)
	return L[lv - 1] if lv >= 1 and lv <= L.size() else {}


static func level_of(u: Node) -> int:
	return int(u.get_meta("level", 1))


## Level `lv`'s abilities: the base abilities with levels 2..lv merged on in turn (param-wise; null removes).
static func merged_abilities(kind: String, lv: int) -> Dictionary:
	var ab: Dictionary = troop(kind).get("abilities", {}).duplicate(true)
	var L := levels(kind)
	for i in range(1, mini(lv, L.size())):
		var la: Dictionary = L[i].get("abilities", {})
		for id in la:
			if la[id] == null:
				ab.erase(id)
			elif ab.has(id) and ab[id] is Dictionary:
				var m: Dictionary = (ab[id] as Dictionary).duplicate(true)
				m.merge(la[id], true)
				ab[id] = m
			else:
				ab[id] = (la[id] as Dictionary).duplicate(true)
	return ab


## Put u at level lv: HP/ATK from base_* x the level's multipliers, def/move adds, merged abilities.
## Mid-battle (fresh=false) the unit keeps its wounds: HP rises by the gain in max HP.
static func set_level(u: Node, lv: int, fresh := false) -> void:
	var info := level_info(u.troop, lv)
	if info.is_empty():
		lv = 1
	var old_max: int = u.max_hp
	u.set_meta("level", lv)
	u.max_hp = maxi(1, int(round(float(u.get_meta("base_hp", u.max_hp)) * float(info.get("hp", 1.0)))))
	u.atk = int(round(float(u.get_meta("base_atk", u.atk)) * float(info.get("atk", 1.0))))
	u.move = int(u.get_meta("base_move", u.move)) + int(info.get("move", 0))
	u.set_meta("tdef", float(u.get_meta("base_tdef", 0.0)) + float(info.get("def", 0.0)))
	var mab := merged_abilities(u.troop, lv)
	var iab: Dictionary = u.get_meta("item_abilities", {})
	for a in iab:                                # 보물이 주는 능력: 병종 능력 위에 얹는다
		mab[a] = (iab[a] as Dictionary).duplicate(true) if iab[a] is Dictionary else iab[a]
	u.set_meta("abilities", mab)
	if fresh:
		u.hp = u.max_hp
	else:
		u.hp = mini(u.max_hp, u.hp + maxi(0, u.max_hp - old_max))
		var ab := abilities_of(u)
		if ab.has("resupply"):    # the bigger stock of the new level (what was already spent stays spent)
			var was := int(merged_abilities(u.troop, lv - 1).get("resupply", {}).get("stock", 0))
			u.set_meta("stock", int(u.get_meta("stock", 0)) + maxi(0, int(ab["resupply"].get("stock", 0)) - was))


## Experience for dealing `dmg` to t (killed: t fell). Counter strikes give half.
static func exp_for(a: Node, t: Node, dmg: int, killed: bool, counter := false) -> int:
	var e := 8.0 + 32.0 * minf(float(dmg), float(t.max_hp)) / maxf(1.0, float(t.max_hp))
	if killed:
		e += 30.0
	e *= clampf(1.0 + 0.2 * (level_of(t) - level_of(a)), 0.6, 1.4)
	if counter:
		e *= 0.5
	return maxi(1, int(round(e)))


## Add exp; on reaching the next level's threshold the unit is promoted at once ("N단계 승급!" and the
## new look on its troop block). Returns true when it levelled.
static func gain_exp(u: Node, amount: int) -> bool:
	if amount <= 0 or u.hp <= 0:
		return false
	if u.side == "player":
		amount = maxi(1, int(round(amount * Difficulty.exp_mult())))      # 난이도: 입문 1.25 · 보통 1.0 · 명장 0.9
	var L := levels(u.troop)
	var e := int(u.get_meta("exp", 0)) + amount
	u.set_meta("exp", e)
	var lv := level_of(u)
	var to := lv
	while to < L.size() and e >= int(L[to].get("exp", 1 << 30)):
		to += 1
	if to == lv:
		return false
	set_level(u, to)
	_refresh_plate(u)
	var blk = u.get("block")
	if blk != null and is_instance_valid(blk) and blk.has_method("set_level"):
		blk.set_level(to)
	if u.is_inside_tree() and u.has_method("shout"):
		u.shout("%d단계 승급!" % to, Color(1.0, 0.82, 0.25))
	return true


## "exp x/y" toward the next level (or "exp x · 최고" at the top).
static func exp_text(u: Node) -> String:
	var lv := level_of(u)
	var nx := level_info(u.troop, lv + 1)
	if nx.is_empty():
		return "exp %d · 최고" % int(u.get_meta("exp", 0))
	return "exp %d/%d" % [int(u.get_meta("exp", 0)), int(nx.get("exp", 0))]


# ------------------------------------------------------------------ trait modifiers

## ctx: {attacking, defending, counter, target, terrain, target_terrain, weather, phase, turn, first_attack, moved,
##       adj_allies, on_water, tactic, narrow, outnumbered, surrounded, map}
static func _when_ok(u: Node, w: Dictionary, ctx: Dictionary) -> bool:
	for k in w:
		var v = w[k]
		match k:
			"attacking":
				if bool(ctx.get("attacking", false)) != bool(v): return false
			"defending":
				if bool(ctx.get("defending", false)) != bool(v): return false
			"counter":
				if bool(ctx.get("counter", false)) != bool(v): return false
			"troop_class":
				if not _in(String(u.get_meta("cls", "")), v): return false
			"troop_id":
				if not _in(String(u.troop), v): return false
			"target_class":
				var t: Node = ctx.get("target")
				if t == null or not _in(String(t.get_meta("cls", "")), v): return false
			"terrain":
				if not _in(String(ctx.get("terrain", "")), v): return false
			"target_terrain":
				if not _in(String(ctx.get("target_terrain", "")), v): return false
			"weather":
				if not _in(String(ctx.get("weather", "clear")), v): return false
			"phase":
				if not _in(String(ctx.get("phase", "day")), v): return false
			"hp_below":
				if float(u.hp) / maxf(1.0, float(u.max_hp)) >= float(v): return false
			"hp_above":
				if float(u.hp) / maxf(1.0, float(u.max_hp)) < float(v): return false
			"moved_min":
				if int(ctx.get("moved", 0)) < int(v): return false
			"not_moved":
				if (int(ctx.get("moved", 0)) == 0) != bool(v): return false
			"first_attack":
				if bool(u.get_meta("attacked_once", false)) == bool(v): return false
			"turn_max":
				if int(ctx.get("turn", 1)) > int(v): return false
			"on_water":
				if bool(ctx.get("on_water", false)) != bool(v): return false
			"no_adjacent_allies":
				if (int(ctx.get("adj_allies", _adj_allies(u, battle.units) if battle != null else 0)) == 0) != bool(v): return false
			"map":                 # 특정 전장에서만 (예: 조운 일신시담의 무효는 장판파에서만)
				var mid := String(ctx.get("map", ""))
				if mid == "" and battle != null and "map_path" in battle:
					mid = String(battle.map_path).get_file().get_basename()
				if not _in(mid, v): return false
			"tactic":
				if not _in(String(ctx.get("tactic", "")), v): return false
			"narrow":
				if bool(ctx.get("narrow", false)) != bool(v): return false
			"outnumbered":
				if bool(ctx.get("outnumbered", false)) != bool(v): return false
			"target_surrounded":
				if int(ctx.get("surrounded", 0)) < int(v): return false
			"radius", "status", "protect", "allies":
				pass
			_:
				return false      # an unknown condition: don't apply rather than guess
	return true


static func _in(x: String, v) -> bool:
	return x in v if v is Array else x == String(v)


## All modifiers acting on u right now: its own (traits by grade, passives, equipment), its statuses, and
## allies' params.aura effects within reach. [{e, m, src}]
static func fx(u: Node) -> Array:
	var out: Array = u.get_meta("fx", []) if u.has_meta("fx") else _legacy_fx(u)
	var st := Status.effects(u)
	if not st.is_empty():
		out = out + st
	if not aura_src.is_empty():
		var extra: Array = []
		for o in aura_src:
			if not is_instance_valid(o) or o == u or o.hp <= 0 or o.side != u.side or (battle != null and not o.is_inside_tree()):
				continue
			for x in o.get_meta("fx_aura", []):
				if BattleGrid.manhattan(o.cell, u.cell) <= int(x["e"]["params"]["aura"]):
					extra.append(x)
		if not extra.is_empty():
			out = out + extra
	return out


## Units built without apply_unit (tests): traits at full value.
static func _legacy_fx(u: Node) -> Array:
	var out: Array = []
	for t in unit_traits(u):
		for e in traits.get(t, {}).get("effect", []):
			out.append({"e": e, "m": 1.0, "src": t})
	return out


## Effect value scaled by its grade multiplier m: mul → 1+(v−1)·m, add/chance → v·m, set/flag as is.
static func scaled(e: Dictionary, m: float) -> Variant:
	var v = e.get("value", 0.0)
	if m == 1.0 or not (typeof(v) in [TYPE_FLOAT, TYPE_INT]):
		return v
	match String(e.get("op", "")):
		"mul":
			return 1.0 + (float(v) - 1.0) * m
		"add", "chance":
			return float(v) * m
	return v


## Combined modifier for one stat. op "mul" → product (1 if none), "add"/"chance" → sum, "set" → max (or -1).
static func sum_mod(u: Node, stat: String, ctx: Dictionary, op: String) -> float:
	var acc := 1.0 if op == "mul" else (-1.0 if op == "set" else 0.0)
	for x in fx(u):
		var e: Dictionary = x["e"]
		if String(e.get("stat", "")) != stat or String(e.get("op", "")) != op:
			continue
		if not _when_ok(u, e.get("when", {}), ctx):
			continue
		var sv = scaled(e, float(x["m"]))
		var v := float(sv) if typeof(sv) in [TYPE_FLOAT, TYPE_INT] else 0.0
		if op == "mul":
			acc *= v
		elif op == "set":
			acc = maxf(acc, v)
		else:
			acc += v
	return acc


## Effects of `stat` (any op) that apply in ctx: [{e, v (scaled value), src}].
static func mods(u: Node, stat: String, ctx: Dictionary) -> Array:
	var out: Array = []
	for x in fx(u):
		var e: Dictionary = x["e"]
		if String(e.get("stat", "")) == stat and _when_ok(u, e.get("when", {}), ctx):
			out.append({"e": e, "v": scaled(e, float(x["m"])), "src": x["src"]})
	return out


static func has_flag(u: Node, flag: String, ctx: Dictionary) -> bool:
	for x in fx(u):
		var e: Dictionary = x["e"]
		if String(e.get("op", "")) == "flag" and String(e.get("stat", "")) == flag and _when_ok(u, e.get("when", {}), ctx):
			var v = e.get("value", true)
			if v is Array:
				return String(ctx.get("weather", "")) in v or String(ctx.get("tactic", "")) in v
			return bool(v) if typeof(v) == TYPE_BOOL else float(v) != 0.0
	return false


## Flag value as a number (last_stand: times).
static func flag_num(u: Node, flag: String) -> int:
	var n := 0
	for x in fx(u):
		var e: Dictionary = x["e"]
		if String(e.get("op", "")) == "flag" and String(e.get("stat", "")) == flag:
			var v = e.get("value", 1)
			n += (1 if bool(v) else 0) if typeof(v) == TYPE_BOOL else int(v)
	return n


## The best aura of `stat` (aura_atk mul / aura_def add) reaching u from allies (and enemy_aura_atk from foes).
static func aura(u: Node, units: Array, stat: String) -> float:
	var best := 1.0 if stat in ["aura_atk", "enemy_aura_atk"] else 0.0
	for o in units:
		if o == u or o.hp <= 0:
			continue
		var friendly: bool = o.side == u.side
		if (stat == "enemy_aura_atk") == friendly:
			continue
		for x in (o.get_meta("fx", []) if o.has_meta("fx") else _legacy_fx(o)):
			var e: Dictionary = x["e"]
			if String(e.get("stat", "")) != stat:
				continue
			var r := int(e.get("when", {}).get("radius", 2))
			if BattleGrid.manhattan(o.cell, u.cell) > r:
				continue
			var v := float(scaled(e, float(x["m"])))
			if stat == "aura_def":
				best = maxf(best, v)
			elif stat == "aura_atk":
				best = maxf(best, v)
			else:
				best = minf(best, v)
		# 어가: imperial presence from the troop ability
		if has_ability(o, "imperial_presence"):
			var p := ability(o, "imperial_presence")
			var dd := BattleGrid.manhattan(o.cell, u.cell)
			if friendly and dd <= int(p.get("radius", 3)):
				if stat == "aura_atk":
					best = maxf(best, 1.0 + float(p.get("ally_atk", 0.1)))
				elif stat == "aura_def":
					best = maxf(best, float(p.get("ally_def", 0.1)))
			elif not friendly and stat == "enemy_aura_atk" and dd == 1:
				best = minf(best, float(p.get("enemy_adjacent_atk", 0.9)))   # 역적: 천자 곁에서 칼끝이 무뎌진다
	return best


## Statuses u is immune to: its own "immune" set and allies' aura_immune within reach.
static func immune_to(u: Node, status: String, units: Array) -> bool:
	for x in fx(u):
		var e: Dictionary = x["e"]
		if String(e.get("stat", "")) == "immune" and status in (e.get("value", []) if e.get("value") is Array else []):
			return true
	for o in units:
		if o.side != u.side or o.hp <= 0:
			continue
		for x in (o.get_meta("fx", []) if o.has_meta("fx") else _legacy_fx(o)):
			var e: Dictionary = x["e"]
			if String(e.get("stat", "")) == "aura_immune" and e.get("value") is Array and status in e["value"] \
					and BattleGrid.manhattan(o.cell, u.cell) <= int(e.get("when", {}).get("radius", 1)):
				return true
	return false


## Is the cell a narrow pass (2 or fewer passable neighbours)?
static func narrow_at(grid: BattleGrid, c: Vector2i) -> bool:
	var n := 0
	for d in BattleGrid.DIRS:
		if grid.in_bounds(c + d) and grid.passable(c + d):
			n += 1
	return n <= 2


## More foes than friends within 3 cells?
static func outnumbered(u: Node, units: Array) -> bool:
	var f := 0
	var e := 0
	for o in units:
		if o.hp <= 0 or BattleGrid.manhattan(o.cell, u.cell) > 3:
			continue
		if o.side == u.side:
			f += 1
		else:
			e += 1
	return e > f


## Damage filter (BattleUnit.take_damage): enemy tactics against skill-immune units, last stand.
static func filter_damage(u: Node, amount: int) -> int:
	if battle == null or not is_instance_valid(battle) or amount <= 0:
		return amount
	var src = battle.get("dmg_src")
	if src is Dictionary and String(src.get("kind", "")) == "tactic":
		var by = src.get("by")
		if by != null and is_instance_valid(by) and by.side != u.side:
			if Status.negates_skill(battle, u):
				return 0
			Status.on_tactic_hit(battle, by, u, String(src.get("tactic", "")))
	if amount >= u.hp and u.hp > 1:
		var left := flag_num(u, "last_stand") - int(u.get_meta("last_stand_used", 0))
		if left > 0:
			u.set_meta("last_stand_used", int(u.get_meta("last_stand_used", 0)) + 1)
			if u.is_inside_tree() and u.has_method("shout") and DisplayServer.get_name() != "headless":
				u.shout("버팀!", Color(1.0, 0.85, 0.3))
			return u.hp - 1
	return amount


# ------------------------------------------------------------------ combat

## Physical damage multiplier and defence for a → t (before rand and the battle's own extras).
## Returns {mult, def, hits, first_strike_blocked}. b = battle (grid, units, nature, turn).
static func combat(a: Node, t: Node, b: Node, counter := false) -> Dictionary:
	var grid: BattleGrid = b.grid
	var TA := troop(a.troop)
	var ca := String(a.get_meta("cls", klass(a.troop)))
	var ct := String(t.get_meta("cls", klass(t.troop)))
	var dist := BattleGrid.manhattan(a.cell, t.cell)
	var ta := String(grid.tile(a.cell).get("type", ""))
	var tt := String(grid.tile(t.cell).get("type", ""))
	var weather := String(b._nature.weather) if b._nature else "clear"
	var phase := String(b._nature.phase) if b._nature else "day"
	var moved := int(a.get_meta("moved", 0))
	var ctx := {"attacking": true, "target": t, "terrain": ta, "target_terrain": tt, "weather": weather, "phase": phase,
		"turn": int(b.turn), "moved": moved, "on_water": tt in ["river", "sea", "moat"], "adj_allies": _adj_allies(a, b.units),
		"counter": counter, "outnumbered": outnumbered(a, b.units), "surrounded": _adj_allies_of(a.side, t, b.units)}
	var m := float(TA.get("vs", {}).get(ct, 1.0))
	# troop terrain / weather attack factors
	m *= float(TA.get("terrain", {}).get(ta, {}).get("atk", 1.0))
	m *= float(TA.get("weather", {}).get(weather, {}).get("atk", 1.0)) if TA.get("weather", {}).get(weather) is Dictionary else 1.0
	# abilities of the attacker
	if dist == 1 and has_ability(a, "close_weak") and not has_flag(a, "ignore_close_weak", ctx):
		m *= float(ability(a, "close_weak").get("mult", 0.7))
	if not counter and dist == 1 and has_ability(a, "charge"):
		var p := ability(a, "charge")
		if moved >= int(p.get("min_move", 2)) and not ta in p.get("no_charge_terrain", []):
			m *= 1.0 + float(p.get("bonus", 0.3))
	if has_ability(a, "naval_fight"):
		var p := ability(a, "naval_fight")
		if ta in p.get("water_terrains", ["river", "sea", "moat"]) or grid.tile(a.cell).has("flammable"):
			m *= 1.0 + float(p.get("water_atk", 0.25))
		elif not ta in p.get("shore_terrains", []):
			m *= 1.0 + float(p.get("land_atk", -0.15))
	if has_ability(a, "hook_spear") and (ct == "naval" or tt in ["river", "sea", "moat"]):
		m *= 1.0 + float(ability(a, "hook_spear").get("bonus", 0.2))
	if not counter and has_ability(a, "volley") and t.get_meta("shot_round", -1) == int(b.turn):
		m *= 1.0 + float(ability(a, "volley").get("bonus", 0.15))
	if not counter and has_ability(a, "ambush_mountain") and not a.get_meta("attacked_once", false) \
			and ta in ability(a, "ambush_mountain").get("terrains", []):
		m *= 1.0 + float(ability(a, "ambush_mountain").get("first_attack_bonus", 0.3))
	if has_ability(a, "unruly"):
		var p := ability(a, "unruly")
		if float(a.get_meta("stats", {}).get("cha", 50)) < float(p.get("cha_below", 60)):
			m *= float(p.get("atk_mult", 0.9))
	# terrify: enemy beasts near the attacker
	for o in b.units:
		if o.side != a.side and o.hp > 0 and has_ability(o, "terrify"):
			var p := ability(o, "terrify")
			if ca in p.get("classes", []) and BattleGrid.manhattan(o.cell, a.cell) <= int(p.get("radius", 1)):
				m *= float(p.get("atk_mult", 0.8))
				break
	# traits and auras
	m *= sum_mod(a, "atk", ctx, "mul")
	m *= aura(a, b.units, "aura_atk") * aura(a, b.units, "enemy_aura_atk")
	# defender side
	var dctx := ctx.duplicate()
	dctx["attacking"] = false
	dctx["defending"] = true
	dctx["target"] = a
	dctx["terrain"] = tt
	dctx["moved"] = int(t.get_meta("moved", 0))
	dctx["adj_allies"] = _adj_allies(t, b.units)
	dctx["narrow"] = narrow_at(grid, t.cell)
	dctx["outnumbered"] = outnumbered(t, b.units)
	dctx["on_water"] = tt in ["river", "sea", "moat"]
	m *= sum_mod(t, "dmg_taken", dctx, "mul")       # 받는 피해 배율 (등갑: 화살, 장비: 좁은 길 …)
	if ca in RANGED and dist > 1 and has_flag(t, "ranged_immune", dctx):
		m = 0.0                                      # 일신시담: 원거리 무효
	if has_ability(t, "arrow_resist") and ca in ability(t, "arrow_resist").get("classes", []):
		m *= float(ability(t, "arrow_resist").get("mult", 0.75))
	var pierce := float(ability(a, "pierce").get("ignore_def", 0.0)) + sum_mod(a, "pierce", ctx, "add")
	var tdef := float(t.get_meta("tdef", 0.0)) * (1.0 - clampf(pierce, 0.0, 1.0))
	var terr := 0.0 if ca == "strategist" else grid.defense(t.cell)
	var extra := sum_mod(t, "def", dctx, "add") + aura(t, b.units, "aura_def")
	if has_ability(t, "shield_vs_cav") and ca in ability(t, "shield_vs_cav").get("classes", []):
		extra += float(ability(t, "shield_vs_cav").get("def_bonus", 0.15))
	if has_ability(t, "shield_wall") and int(t.get_meta("moved_last", 1)) == 0:
		extra += float(ability(t, "shield_wall").get("def_bonus", 0.1))
	if has_ability(t, "stubborn") and float(t.hp) / maxf(1.0, t.max_hp) < float(ability(t, "stubborn").get("hp_below", 0.5)):
		extra += float(ability(t, "stubborn").get("def_bonus", 0.1))
	var def_total := clampf(tdef + terr + extra, 0.0, 0.75)
	if has_ability(a, "breakthrough") and def_total >= float(ability(a, "breakthrough").get("target_def_min", 0.3)):
		m *= 1.0 + float(ability(a, "breakthrough").get("bonus", 0.2))
	var hits := 1
	var per := 1.0
	if has_ability(a, "multi_shot") and not counter:
		hits = int(ability(a, "multi_shot").get("hits", 2))
		per = float(ability(a, "multi_shot").get("mult", 0.6))
	return {"mult": m * per * hits, "def": def_total, "crit": sum_mod(a, "crit", ctx, "add") + float(a.get_meta("item_crit", 0.0)), "hits": hits}


## Units of `side` next to t (협공).
static func _adj_allies_of(side: String, t: Node, units: Array) -> int:
	var n := 0
	for o in units:
		if o != t and o.side == side and o.hp > 0 and BattleGrid.manhattan(o.cell, t.cell) == 1:
			n += 1
	return n


static func _adj_allies(u: Node, units: Array) -> int:
	var n := 0
	for o in units:
		if o != u and o.side == u.side and o.hp > 0 and BattleGrid.manhattan(o.cell, u.cell) == 1:
			n += 1
	return n


## Can `a` hit `t` at the current distance (min range, cannot_attack)?
static func can_attack(a: Node, dist: int) -> bool:
	if has_ability(a, "cannot_attack") or String(a.get_meta("cls", "")) == "vip":
		return false
	return dist >= int(a.get_meta("range_min", 1))


## Counterattack multiplier when t strikes back at a (default 0.5).
static func counter_mult(t: Node, a: Node) -> float:
	var best := 0.5
	var ca := String(a.get_meta("cls", ""))
	if has_ability(t, "brace") and ca in ability(t, "brace").get("classes", ["cavalry", "horse_archer", "beast"]):
		best = maxf(best, float(ability(t, "brace").get("counter_mult", 0.75)))
	var s := sum_mod(t, "counter_mult", {"defending": true, "target": a}, "set")
	return maxf(best, s)


static func first_strike(t: Node, a: Node) -> bool:
	if has_flag(t, "first_strike", {"defending": true, "target": a}) and BattleGrid.manhattan(t.cell, a.cell) == 1:
		return true
	return has_ability(t, "first_strike") and String(a.get_meta("cls", "")) in ability(t, "first_strike").get("classes", [])


## Fire / water damage taken multipliers (화계·불 칸, 수계·홍수).
static func fire_mult(u: Node) -> float:
	return (float(ability(u, "fire_weak").get("mult", 1.0)) if has_ability(u, "fire_weak") else 1.0) * sum_mod(u, "fire_taken", {}, "mul")


## Tactic power and hit chance by the caster's intellect.
static func tactic_power(u: Node, kind: String) -> float:
	var I := float(u.get_meta("stats", {}).get("int", 75))
	var apt := String(u.get_meta("apt", "B")) if String(u.get_meta("cls", "")) == "strategist" else aptitude(String(u.get_meta("gid", "")), "strategist")
	return (0.4 + I / 125.0) * float(APT.get(apt, 1.0)) * sum_mod(u, "tactic_power", {"tactic": kind}, "mul")


static func tactic_hit(u: Node, t: Node, kind: String) -> float:
	if has_flag(u, "tactic_sure", {"tactic": kind}):
		return 1.0                                   # 와룡·귀재: 필중
	var ia := float(u.get_meta("stats", {}).get("int", 75))
	var it := float(t.get_meta("stats", {}).get("int", 50))
	return clampf(0.6 + (ia - it) / 100.0 + sum_mod(u, "tactic_hit", {"tactic": kind}, "add") - sum_mod(t, "tactic_resist", {}, "add"), 0.1, 0.95)


# ------------------------------------------------------------------ movement

## Move cost of cell c for unit u, or -1 when it cannot enter.
static func move_cost(u: Node, grid: BattleGrid, c: Vector2i, weather := "clear") -> int:
	if not grid.in_bounds(c) or not grid.active.has_point(c):
		return -1
	var tl := grid.tile(c)
	var ty := String(tl.get("type", ""))
	var T := troop(u.troop)
	var tt: Dictionary = T.get("terrain", {}).get(ty, {})
	var passable := bool(tl["pass"])
	if tt.has("pass"):
		passable = bool(tt["pass"]) and (passable or tl.get("structures", []).is_empty())
	var cost := int(tl["cost"])
	if has_ability(u, "swim") and ability(u, "swim").get("costs", {}).has(ty) and tl.get("structures", []).is_empty():
		passable = true
		cost = int(ability(u, "swim")["costs"][ty])
	if not passable:
		return -1
	if tt.has("cost"):
		cost = int(tt["cost"])
	if has_ability(u, "mountain_walk") and ty in ability(u, "mountain_walk").get("terrains", []):
		cost = mini(cost, int(ability(u, "mountain_walk").get("cost", 1)))
	if has_ability(u, "steppe") and ty in ability(u, "steppe").get("terrains", []):
		cost = 1
	if has_ability(u, "cold_hardy") and ty.begins_with("snow"):
		cost = 1
	var ctx := {"terrain": ty, "weather": weather}
	var s := sum_mod(u, "terrain_cost", ctx, "set")
	if s >= 1.0:
		cost = mini(cost, int(s))
	cost += int(sum_mod(u, "terrain_cost", ctx, "add"))
	return maxi(1, cost)


# ------------------------------------------------------------------ round start

## Supply carts heal, healers heal, aura_heal. Returns lines for the message log.
static func round_start(b: Node) -> Array[String]:
	var out: Array[String] = []
	for u in b.units:
		if u.hp <= 0:
			continue
		var heal := sum_mod(u, "heal_round", {"weather": String(b._nature.weather) if b._nature else "clear"}, "add")
		if heal > 0.0 and u.hp < u.max_hp:
			u.hp = mini(u.max_hp, u.hp + maxi(1, int(u.max_hp * heal)))
			u._update_bar()
		if has_ability(u, "resupply") and int(u.get_meta("stock", 0)) > 0:
			var p := ability(u, "resupply")
			var n := 0
			for o in b.units:
				if o != u and o.side == u.side and o.hp > 0 and o.hp < o.max_hp \
						and BattleGrid.manhattan(o.cell, u.cell) <= int(p.get("radius", 1)) and int(u.get_meta("stock", 0)) > n:
					o.hp = mini(o.max_hp, o.hp + maxi(1, int(o.max_hp * float(p.get("heal", 0.08)))))
					o._update_bar()
					n += 1
			if n > 0:
				u.set_meta("stock", int(u.get_meta("stock", 0)) - n)
				out.append("%s 보급: 아군 %d부대 회복 (남은 군량 %d)" % [u.display_name, n, int(u.get_meta("stock", 0))])
				if gain_exp(u, 6 * n):
					out.append("%s %d단계 승급!" % [u.display_name, level_of(u)])
	return out
