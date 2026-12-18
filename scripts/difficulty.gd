class_name Difficulty
extends RefCounted
## 난이도 (입문/보통/명장 …). 캠페인은 Campaign.difficulty 에 두고 저장한다; 단독 전투·시뮬레이션은
## --difficulty=<id> 가 이긴다 (battle.gd → BattleExt.config 가 override 를 건다).
## 수치는 모두 data/rules/difficulty.json 의 levels.<id> (enemy_hp, enemy_atk, player_exp, ai_level, player_rout, name, note);
## 없는 키는 아래 기본값. 효과: 적 HP·공격 배율, 적 AI 수준 ai_level() (EnemyAI 가 읽는다, 전투 meta "ai_level"),
## 아군 경험치 배율, player_rout 이면 아군 부대도 와해한다 (Morale).

const FALLBACK := {
	"easy": {"name": "입문", "note": "적 약화 · 경험치 ×1.25", "enemy_hp": 0.85, "enemy_atk": 0.85, "player_exp": 1.25, "ai_level": 0, "player_rout": false},
	"normal": {"name": "보통", "note": "기본", "enemy_hp": 1.0, "enemy_atk": 1.0, "player_exp": 1.0, "ai_level": 1, "player_rout": false},
	"hard": {"name": "명장", "note": "적 강화 · 아군도 와해", "enemy_hp": 1.12, "enemy_atk": 1.12, "player_exp": 0.9, "ai_level": 2, "player_rout": true},
}
const ALIASES := {"입문": "easy", "0": "easy", "보통": "normal", "1": "normal", "명장": "hard", "2": "hard"}

static var override := ""          # --difficulty (단독 전투·시뮬레이션); "" = 캠페인 설정을 따른다


static func levels() -> Dictionary:
	var lv: Variant = RulesData.val("difficulty", "levels", null)
	return lv if lv is Dictionary and not (lv as Dictionary).is_empty() else FALLBACK


## Level ids in file order (title-screen buttons).
static func ids() -> Array:
	return levels().keys()


static func default_id() -> String:
	var d := String(RulesData.val("difficulty", "default", "normal"))
	return d if levels().has(d) else String(ids()[0])


## A level id from an id / its name / 0,1,2; "" when unknown.
static func normalize(v: String) -> String:
	v = v.strip_edges()
	var L := levels()
	if L.has(v.to_lower()):
		return v.to_lower()
	for id in L:
		if String(L[id].get("name", "")) == v:
			return String(id)
	var a := String(ALIASES.get(v, ""))
	return a if L.has(a) else ""


static func current() -> String:
	if override != "":
		return override
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var cpn = (ml as SceneTree).root.get_node_or_null("Campaign")
		if cpn and cpn.get("difficulty") != null:
			var d := normalize(String(cpn.difficulty))
			if d != "":
				return d
	return default_id()


## One setting of a level (default: the current one): file value → built-in fallback → def.
static func setting(key: String, def: Variant, id := "") -> Variant:
	if id == "":
		id = current()
	var e: Dictionary = levels().get(id, {})
	if e.has(key):
		return e[key]
	return FALLBACK.get(id, {}).get(key, def)


static func label(id := "") -> String:
	return String(setting("name", "보통", id))


static func note(id := "") -> String:
	return String(setting("note", "", id))


static func ai_level() -> int:
	return int(setting("ai_level", 1))


static func exp_mult() -> float:
	return float(setting("player_exp", 1.0))


static func enemy_hp_mult() -> float:
	return float(setting("enemy_hp", 1.0))


static func enemy_atk_mult() -> float:
	return float(setting("enemy_atk", 1.0))


## Player units may rout (와해) only where the level says so (명장).
static func player_rout() -> bool:
	return bool(setting("player_rout", false))


## Enemy HP/ATK scaling, applied once right after TroopRules.apply_unit (through base_* so 병종 승급 keeps it).
static func apply_unit(u: Node) -> void:
	if u.side != "enemy" or u.has_meta("diff_applied"):
		return
	u.set_meta("diff_applied", true)
	var hm := enemy_hp_mult()
	var am := enemy_atk_mult()
	if is_equal_approx(hm, 1.0) and is_equal_approx(am, 1.0):
		return
	u.set_meta("base_hp", maxi(1, int(round(float(u.get_meta("base_hp", u.max_hp)) * hm))))
	u.set_meta("base_atk", maxi(1, int(round(float(u.get_meta("base_atk", u.atk)) * am))))
	TroopRules.set_level(u, TroopRules.level_of(u), true)
	TroopRules._refresh_plate(u)
