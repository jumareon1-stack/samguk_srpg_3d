class_name HeroModels
extends RefCounted
## 장수 모델 선택: data/hero_models.json 의 규칙으로 이름 있는 장수의 glb 를 고른다 (battle.gd _unit_model).
## 모델: tools/blender/build_heroes.py → assets/units/heroes/<id>.glb (창·검방패·궁·극·쌍검·노·우선·대도 /
## 기마 장창·기마궁·방천화극·검). 일반 부대(general=false)와 keep_glb(황건)는 맵의 모델을 그대로 쓴다.

const PATH := "res://data/hero_models.json"
const HERO_DIR := "heroes/"
static var _d: Dictionary = {}


static func data() -> Dictionary:
	if _d.is_empty():
		var v: Variant = BattleGrid.read_json(PATH)
		_d = v if v is Dictionary else {"models": []}
	return _d


## Roster id of a map unit, checked against its display name: map ids like "p0" are reused between
## maps, so an id hit only counts when the roster name matches (or the unit has no name).
static func general_of(d: Dictionary) -> String:
	var gid := TroopRules.general_id(d)
	var nm := String(d.get("name", ""))
	var base := nm.get_slice("(", 0).strip_edges()
	if gid != "" and nm != "":
		var gname := String(TroopRules.gtraits.get(gid, {}).get("name", TroopRules.gens.get(gid, {}).get("name", "")))
		if gname != "" and not nm.begins_with(gname):
			gid = ""
	if gid == "" and base != "":
		gid = String(TroopRules.by_name.get(base, ""))
	return gid


## Model id (e.g. "hero_foot_bow") or a plain glb file name ("unit_guanyu.glb") for a map unit, by the
## rules in data/hero_models.json; "" = not a named general or keeps the map's own model.
static func model_id(d: Dictionary) -> String:
	if not TroopBlock.is_general(d):
		return ""
	var D := data()
	var glb := String(d.get("glb", ""))
	var gid := general_of(d)
	# 황건 모델은 실제 황건 장수(세력 yellow)나 명단에 없는 두목에게만 남긴다 — 화웅·이각·곽사 같은 동탁군은 바꾼다
	if glb in D.get("keep_glb", []) and (gid == "" or String(TroopRules.gens.get(gid, {}).get("faction", "yellow")) == "yellow"):
		return ""
	var sig: Dictionary = D.get("signature", {})
	if sig.has(gid):
		return String(sig[gid])
	var troop := TroopBlock.troop_for(d)
	var gen: Dictionary = D.get("generals", {})
	if gen.has(gid):
		var o: Variant = gen[gid]
		if o is String:
			return _match_mount(String(o), TroopBlock.is_mounted(troop))
		if o is Dictionary:
			return String(o.get("mounted" if TroopBlock.is_mounted(troop) else "foot", o.get("foot", "")))
	var bt: Dictionary = D.get("by_troop", {})
	if bt.has(troop):
		return String(bt[troop])
	var bc: Dictionary = D.get("by_class", {})
	return String(bc.get(TroopRules.klass(troop), D.get("default", "hero_foot_spear")))


## glb path relative to res://assets/units/ for the unit's general model, "" = use the map's own.
static func glb_for(d: Dictionary) -> String:
	var m := model_id(d)
	if m == "" or m.ends_with(".glb"):
		return m
	return HERO_DIR + m + ".glb"


## Same weapon, but on foot when the general leads foot soldiers and mounted when he leads riders
## (조운이 정군산에서 보병을 이끌면 도보 창, 장료가 적벽 배 위면 도보 검).
const MOUNT_PAIR := {"hero_horse_spear": "hero_foot_spear", "hero_horse_bow": "hero_foot_bow",
	"hero_horse_halberd": "hero_foot_halberd", "hero_horse_sword": "hero_foot_sword_shield"}


static func _match_mount(m: String, mounted: bool) -> String:
	if m.ends_with(".glb"):
		return m
	if not mounted and MOUNT_PAIR.has(m):
		return String(MOUNT_PAIR[m])
	if mounted:
		for k in MOUNT_PAIR:
			if MOUNT_PAIR[k] == m:
				return k
	return m
