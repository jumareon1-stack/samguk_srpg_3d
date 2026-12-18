class_name Loadout
extends RefCounted
## 부대 편성 자동화 (docs/성장_특성_스킬_장비.md): 스킬 3종·범용 장비를 고른다.
##   적: 장수 성향·병종에 맞게 스킬 자동 장착(난이도별 편성 레벨 growth.json enemy_level), 범용 장비 등급(enemy_gear,
##       두목 +1). 맵 부대 "skills"·"items"·"equip"·"gear"(0~3) 로 덮어쓴다.
##       맵 rules.enemy_gear 가 있으면 그것이 기준 등급(입문 −1, 명장 +1)이고, 이름 없는 부대도 한 등급 낮은 무기·방어구를 든다.
##       맵 부대 "treasures": 그 싸움에서 지니고 나오는 이름난 보물 (제 보물에 앞선다).
##   시뮬: --loadout=none|generic|named|auto, --skills=preset|random|off, --ablate=<스킬·특성·장비 id[,…]>.

static var mode := ""            # 시뮬 아군 장비 (""= 평소: 명부·고유 보물)
static var skills_mode := "preset"
static var seed_n := 1
static var map_gear := -1         # 맵 rules.enemy_gear: 이 전투 적 장비의 기준 등급 (-1 = 안 정함, growth.json enemy_gear)
static var gear_arg := ""         # 시뮬 --enemy_gear=N: 맵의 기준 등급과 맵이 준 보물(treasures)을 무시하고 N 으로
const FAMILY_FOR := {"infantry": "sword", "heavy": "halberd", "polearm": "halberd", "militia": "spear", "cavalry": "lance", "beast": "flail",
	"archer": "bow", "horse_archer": "bow", "crossbow": "xbow", "strategist": "fan", "naval": "dao"}


## Read the sim args (battle._args) once per battle.
static func configure(args: Dictionary) -> void:
	mode = String(args.get("loadout", ""))
	gear_arg = String(args.get("enemy_gear", ""))
	skills_mode = String(args.get("skills", "preset"))
	seed_n = int(args.get("seed", "1"))
	SkillDB.ablated = {}
	for a in String(args.get("ablate", "")).split(",", false):
		for id in ablate_ids(a.strip_edges()):
			SkillDB.ablated[id] = true
	Status.stats = {}


## One --ablate token → ids. Groups: @unique (고유 특성 전부) @generic (범용 특성) @passive @active (범용 액티브)
## @uactive (고유 액티브) @named (명품 장비) @generic_gear (범용 장비); else the id itself.
static func ablate_ids(tok: String) -> Array:
	TroopRules.load_data()
	SkillDB.load_data()
	match tok:
		"@unique", "@generic":
			var k := tok.substr(1)
			return TroopRules.traits.keys().filter(func(t): return String(TroopRules.traits[t].get("kind", "generic")) == k)
		"@passive":
			return SkillDB.ids().filter(func(s): return SkillDB.is_passive(s))
		"@active":
			return SkillDB.ids().filter(func(s): return SkillDB.is_active(s) and String(SkillDB.get_s(s).get("owner", "")) == "")
		"@uactive":
			return SkillDB.ids().filter(func(s): return String(SkillDB.get_s(s).get("owner", "")) != "")
		"@named":
			return TroopRules.items.keys().filter(func(i): return Growth.is_named(String(i)))
		"@generic_gear":
			return TroopRules.items.keys().filter(func(i): return not Growth.is_named(String(i)))
	return [tok]


static func _difficulty() -> String:
	return Difficulty.current() if Difficulty.current() != "" else "normal"


## Skills a unit carries: the map's/roster's "skills" list, else picked for it (enemies at the difficulty's
## loadout level; --skills=random/off for sims).
static func skills_for(u: Node, d: Dictionary, gid: String, cls: String, glv: int) -> Array:
	if skills_mode == "off" and String(u.get("side")) == "player":
		return []
	if d.has("skills") and not (skills_mode == "random" and String(u.get("side")) == "player"):
		return (d["skills"] as Array).filter(func(s): return SkillDB.has(String(s)) and not SkillDB.ablated.has(String(s)))
	if gid == "":
		return []
	var lv := glv
	if String(u.get("side")) == "enemy":
		lv = maxi(glv, int(RulesData.val("growth", "enemy_level." + _difficulty(), 4)))
	var pool := SkillDB.learnable(gid, lv, d.get("mastery", {}))
	var n := int(RulesData.num("growth", "skill_slots", 3))
	if skills_mode == "random" and String(u.get("side")) == "player":
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(gid) + seed_n * 7919
		return SkillDB.random_pick(pool, n, rng)
	return SkillDB.auto_pick(gid, pool, n, [], cls)


## Generic item of a slot for a troop class at grade 1..3 ("" none).
static func generic_for(cls: String, slot: String, grade: int) -> String:
	if grade <= 0:
		return ""
	grade = clampi(grade, 1, 3)
	match slot:
		"weapon":
			return "w_%s_%d" % [String(FAMILY_FOR.get(cls, "sword")), grade]
		"armor":
			if cls in ["archer", "crossbow", "horse_archer", "strategist"]:
				return "a_light_%d" % grade
			if cls in ["heavy", "polearm"]:
				return "a_heavy_%d" % grade
			if cls in ["infantry", "militia", "naval"]:
				return "a_lamellar_%d" % grade
			return "a_leather_%d" % grade
		"accessory":
			if cls in ["cavalry", "horse_archer"]:
				return "x_horse_%d" % grade
			if cls == "strategist":
				return "x_manual_%d" % grade
			return "x_charm_%d" % grade
	return ""


## Fill empty slots of `have` with generic gear of `grade`.
static func fill(have: Array, cls: String, grade: int, slots: Array = Growth.SLOTS) -> Array:
	var ps := Growth.pick_slots(have)
	var eq: Dictionary = ps[0]
	for s in slots:
		if String(eq[s]) == "":
			var g := generic_for(cls, s, grade)
			if TroopRules.items.has(g):
				eq[s] = g
	return Growth.items_of({"equip": eq})


## Enemy equipment: own treasures + generic gear by difficulty (두목 +1, map "gear" overrides).
static func enemy_items(d: Dictionary, gid: String, cls: String, have: Array) -> Array:
	if gear_arg == "" and d.has("treasures"):
		have = Growth.items_of({"equip": Growth.pick_slots((d["treasures"] as Array).filter(func(i): return TroopRules.items.has(String(i))) + have)[0]})
	var base := int(gear_arg) if gear_arg != "" else map_gear
	if base >= 0 and not d.has("gear"):
		var g := base + int({"easy": -1, "hard": 1}.get(_difficulty(), 0))
		if bool(d.get("boss", false)):
			return fill(have, cls, clampi(g + 1, 0, 3))
		if gid != "":
			return fill(have, cls, clampi(g, 0, 3))
		return fill(have, cls, clampi(g - 1, 0, 3), ["weapon", "armor"])
	var grade := int(d.get("gear", int(RulesData.val("growth", "enemy_gear." + _difficulty(), 1)) + (1 if bool(d.get("boss", false)) else 0)))
	if gid == "" and not bool(d.get("boss", false)) and not d.has("gear"):
		return have                               # 이름 없는 부대는 장비 없음 (난이도는 Difficulty 배율로만)
	return fill(have, cls, grade)


## Grade of generic gear for a level (sims: Lv1~4 일반, 5~9 양품, 10~ 명품).
static func grade_for_level(lv: int) -> int:
	return 1 if lv < 5 else (2 if lv < 10 else 3)


## A sim roster entry for gid at level lv according to --loadout.
static func sim_entry(gid: String, lv: int, tier: int, cls: String) -> Dictionary:
	var e := {"tier": tier, "exp": 0, "total": Growth.exp_for_level(lv), "glv": lv, "mastery": {}, "skills_learned": [], "skills_equipped": []}
	var have: Array = []
	match mode:
		"none":
			have = []
		"generic":
			have = fill([], cls, grade_for_level(lv))
		"named":
			have = fill(Growth.pick_slots(Growth.owner_items(gid))[0].values().filter(func(i): return i != ""), cls, grade_for_level(lv))
		"auto":
			have = fill(Growth.pick_slots(Growth.owner_items(gid))[0].values().filter(func(i): return i != ""), cls, int(RulesData.val("growth", "enemy_gear." + _difficulty(), 1)))
		_:
			have = Growth.pick_slots(Growth.owner_items(gid))[0].values().filter(func(i): return i != "")
	e["equip"] = Growth.pick_slots(have)[0]
	if skills_mode != "random" and skills_mode != "off":
		var pool := SkillDB.learnable(gid, lv)
		e["skills_learned"] = pool
		e["skills_equipped"] = SkillDB.auto_pick(gid, pool, int(RulesData.num("growth", "skill_slots", 3)), [], cls)
	return e
