class_name UnitModel
extends RefCounted
## 유닛 에디터의 데이터 모델 (UI 없음 — tests/editor_unit_test.gd 가 직접 쓴다).
##
## 장수 한 명 = 세 파일의 같은 id:
##   data/generals.json        명단·열전·능력치(lead/war/int/pol/cha)·note·basis (원본은 data/generals.db → tools/roster/generals_db.py export)
##   data/generals_stats.json  generals.json 의 id,name,lead,war,int,pol,cha,note,basis 사본 — 저장할 때 함께 맞춘다
##   data/general_traits.json  특성·병과 적성·선호 병종 (tools/assign_traits.py 출력; 맵 전용 장수 8명은 이 파일에만 있다)
##   data/hero_models.json     generals[id] = 모델 덮어쓰기 (문자열 또는 {foot, mounted})
## 병종 = data/troop_types.json 의 '_' 로 시작하지 않는 키, 상성표 = _counter_matrix.
## 레코드는 깊은 복사본으로 주고받고, set_*() 이 원본에 키 순서를 지켜 되돌려 쓴다(모르는 키도 그대로).

const STAT_KEYS := ["lead", "war", "int", "pol", "cha"]
const STAT_NAME := {"lead": "통솔", "war": "무력", "int": "지력", "pol": "정치", "cha": "매력"}
const STATS_COPY := ["id", "name", "lead", "war", "int", "pol", "cha", "note", "basis"]   # generals_stats.json 의 키
const GRADES := ["S", "A", "B", "C", "D"]
const APT_KEYS := ["infantry", "polearm", "archer", "crossbow", "cavalry", "horse_archer", "naval", "strategist"]
const APT_NAME := {"infantry": "보병", "polearm": "장병", "archer": "궁병", "crossbow": "노병", "cavalry": "기병",
	"horse_archer": "기마궁", "naval": "수군", "strategist": "책사"}
const ROLE_NAME := {"L": "군주", "W": "무장", "C": "기병장", "A": "궁장", "N": "수군장", "S": "책사", "P": "문관",
	"F": "여장", "T": "도사", "B": "남만 장수", "E": "환관"}
const AGE_NAME := {"Y": "청년", "M": "장년", "O": "노년"}
const BASIS_GEN := {"history": "정사", "generated": "생성(가상)"}
const BASIS_GT := {"history": "정사", "novel": "연의", "derived": "자동 산출"}
# TroopRules 공식 (docs/병종_특성.md 3.1) — 미리보기용 사본
const APT_MULT := {"S": 1.15, "A": 1.05, "B": 1.0, "C": 0.9, "D": 0.8}
const K_ATK := 3.0
const MELEE := ["infantry", "heavy", "polearm", "cavalry", "naval", "beast", "militia"]
const RANGED := ["archer", "crossbow", "horse_archer"]
const APT_KEY := {"heavy": "infantry", "militia": "infantry", "beast": "cavalry"}

var paths := {
	"generals": "res://data/generals.json",
	"stats": "res://data/generals_stats.json",
	"gtraits": "res://data/general_traits.json",
	"hero": "res://data/hero_models.json",
	"troops": "res://data/troop_types.json",
	"traits": "res://data/traits.json",
	"terrain": "res://data/terrain_types.json",
}
var gens: Array = []
var stats: Array = []
var gtraits: Array = []
var hero: Dictionary = {}
var troops: Dictionary = {}
var traits: Dictionary = {}          # traits.json (읽기 전용)
var terrain: Dictionary = {}         # terrain_types.json (읽기 전용)
var factions: Dictionary = {}        # id -> 한글 이름
var hero_glbs: Array[String] = []    # 모델 덮어쓰기에 쓸 수 있는 값
var dirty := {}                      # 파일 키 -> true
var history := EdCommon.History.new()   # {kind, id, rec} = 바꾸기 전 레코드
var load_error := ""

var _gi := {}      # id -> generals index
var _si := {}
var _ti := {}
var _orig := {}    # "g:<id>" / "t:<id>" / "cm" -> 불러올 때의 레코드 (선택 되돌리기)


func load_all(override := {}) -> bool:
	paths.merge(override, true)
	load_error = ""
	var g: Variant = EdJson.read(paths["generals"])
	var s: Variant = EdJson.read(paths["stats"])
	var t: Variant = EdJson.read(paths["gtraits"])
	var h: Variant = EdJson.read(paths["hero"])
	var tt: Variant = EdJson.read(paths["troops"])
	var tr: Variant = EdJson.read(paths["traits"])
	var te: Variant = EdJson.read(paths["terrain"])
	for pair in [["generals", g, TYPE_ARRAY], ["stats", s, TYPE_ARRAY], ["gtraits", t, TYPE_ARRAY], ["hero", h, TYPE_DICTIONARY],
			["troops", tt, TYPE_DICTIONARY], ["traits", tr, TYPE_DICTIONARY], ["terrain", te, TYPE_DICTIONARY]]:
		if typeof(pair[1]) != pair[2]:
			load_error += "%s 읽기 실패; " % paths[pair[0]]
	if load_error != "":
		return false
	gens = g
	stats = s
	gtraits = t
	hero = h
	troops = tt
	traits = tr
	terrain = te
	_reindex()
	factions = {}
	for k in Portraits.FACTION_NAME:
		factions[k] = Portraits.FACTION_NAME[k]
	hero_glbs.clear()
	for m in hero.get("models", []):
		hero_glbs.append(String(m))
	var dir := DirAccess.open("res://assets/units/heroes")
	if dir:
		for x in dir.get_files():
			var f := x.trim_suffix(".import")               # 빌드에는 .import 만 보인다
			if f.ends_with(".glb") and not hero_glbs.has(f.get_basename()):
				hero_glbs.append(f.get_basename())
	dir = DirAccess.open("res://assets/units")
	if dir:
		for x in dir.get_files():
			var f := x.trim_suffix(".import")
			if f.ends_with(".glb") and not hero_glbs.has(f):
				hero_glbs.append(f)
	dirty.clear()
	history.clear()
	_orig.clear()
	return true


func _reindex() -> void:
	_gi.clear()
	_si.clear()
	_ti.clear()
	for i in gens.size():
		_gi[String(gens[i]["id"])] = i
	for i in stats.size():
		_si[String(stats[i]["id"])] = i
	for i in gtraits.size():
		_ti[String(gtraits[i]["id"])] = i


# ------------------------------------------------------------------ 장수

## 명단 순서 + general_traits 에만 있는 맵 전용 장수.
func general_ids() -> Array[String]:
	var out: Array[String] = []
	for g in gens:
		out.append(String(g["id"]))
	for t in gtraits:
		if not _gi.has(String(t["id"])):
			out.append(String(t["id"]))
	return out


func general_name(id: String) -> String:
	if _gi.has(id):
		return String(gens[_gi[id]].get("name", ""))
	if _ti.has(id):
		return String(gtraits[_ti[id]].get("name", ""))
	return ""


func has_general(id: String) -> bool:
	return _gi.has(id) or _ti.has(id)


## {id, gen: generals.json 항목 ({} = 명단에 없음), gt: general_traits 항목 ({} = 없음), model: 덮어쓰기 또는 null}
func general(id: String) -> Dictionary:
	var hg: Dictionary = hero.get("generals", {})
	return {
		"id": id,
		"gen": (gens[_gi[id]] as Dictionary).duplicate(true) if _gi.has(id) else {},
		"gt": (gtraits[_ti[id]] as Dictionary).duplicate(true) if _ti.has(id) else {},
		"model": (hg[id].duplicate(true) if hg[id] is Dictionary else hg[id]) if hg.has(id) else null,
	}


func set_general(id: String, rec: Dictionary, record_undo := true) -> void:
	var before := general(id)
	if EdJson.same(before, rec):
		return
	if not _orig.has("g:" + id):
		_orig["g:" + id] = before
	if record_undo:
		history.push({"kind": "general", "id": id, "rec": before})
	_write_general(id, rec)


func _write_general(id: String, rec: Dictionary) -> void:
	var gen: Dictionary = rec.get("gen", {})
	var gt: Dictionary = rec.get("gt", {})
	if _gi.has(id) and not gen.is_empty():
		var dst: Dictionary = gens[_gi[id]]
		if not EdJson.same(dst, gen):
			EdJson.assign(dst, gen.duplicate(true))
			dirty["generals"] = true
		if _si.has(id):
			var sd: Dictionary = stats[_si[id]]
			var want := sd.duplicate(true)
			for k in STATS_COPY:
				if gen.has(k):
					want[k] = gen[k]
			if not EdJson.same(sd, want):
				EdJson.assign(sd, want)
				dirty["stats"] = true
	if _ti.has(id) and not gt.is_empty():
		var dt: Dictionary = gtraits[_ti[id]]
		var g2 := gt.duplicate(true)
		if not gen.is_empty() and g2.has("name"):
			g2["name"] = gen.get("name", g2["name"])
		if not EdJson.same(dt, g2):
			EdJson.assign(dt, g2)
			dirty["gtraits"] = true
	var hg: Dictionary = hero.get("generals", {})
	var m: Variant = rec.get("model")
	var empty := m == null or (m is String and String(m) == "")
	if empty:
		if hg.has(id):
			hg.erase(id)
			dirty["hero"] = true
	elif not hg.has(id) or not EdJson.same(hg[id], m):
		hg[id] = m.duplicate(true) if m is Dictionary else m
		hero["generals"] = hg
		dirty["hero"] = true


func revert_general(id: String) -> Dictionary:
	if _orig.has("g:" + id):
		set_general(id, _orig["g:" + id])
	return general(id)


## Hard errors: [[필드, 메시지], ...] — 하나라도 있으면 저장·이동을 막는다.
func validate_general(rec: Dictionary) -> Array:
	var e := []
	var gen: Dictionary = rec.get("gen", {})
	var gt: Dictionary = rec.get("gt", {})
	if not gen.is_empty():
		if String(gen.get("name", "")).strip_edges() == "":
			e.append(["이름", "비어 있음"])
		for k in STAT_KEYS:
			if gen.has(k):
				var v: Variant = gen[k]
				if not (typeof(v) in [TYPE_INT, TYPE_FLOAT]) or float(v) < 1 or float(v) > 100:
					e.append([STAT_NAME[k], "1~100 이어야 함 (%s)" % str(v)])
		if gen.has("faction") and not factions.has(String(gen["faction"])):
			e.append(["세력", "알 수 없는 세력 '%s'" % gen["faction"]])
		if gen.has("role") and not ROLE_NAME.has(String(gen["role"])):
			e.append(["역할", "알 수 없는 역할 '%s'" % gen["role"]])
		if gen.has("age") and not AGE_NAME.has(String(gen["age"])):
			e.append(["나이대", "Y/M/O 중 하나"])
	if not gt.is_empty():
		var apt: Dictionary = gt.get("aptitude", {})
		for k in APT_KEYS:
			if not apt.has(k):
				e.append(["적성 " + APT_NAME[k], "없음"])
			elif not GRADES.has(String(apt[k])):
				e.append(["적성 " + APT_NAME[k], "S/A/B/C/D 중 하나 (%s)" % apt[k]])
		var tid := String(gt.get("troop", ""))
		if not is_troop(tid):
			e.append(["선호 병종", "없는 병종 '%s'" % tid])
		var seen := {}
		var tl: Array = gt.get("traits", [])
		for t in tl:
			if not trait_names().has(String(t)):
				e.append(["특성", "없는 특성 '%s'" % t])
			if seen.has(t):
				e.append(["특성", "중복 '%s'" % t])
			seen[t] = true
		var uq := String(gt.get("unique", ""))
		if uq != "" and String(trait_names().get(uq, {}).get("kind", "")) != "unique":
			e.append(["고유 특성", "kind=unique 특성이 아님 '%s'" % uq])
		if tl.size() > (2 if uq != "" else 3):
			e.append(["특성", "범용 %d칸까지 (고유 장수 2 · 그 밖 3)" % (2 if uq != "" else 3)])
		var gr: Variant = gt.get("grades", {})
		if not (gr is Dictionary):
			e.append(["등급", "{특성: 하/중/상/극}"])
		else:
			for t in gr:
				if not String(gr[t]) in ["하", "중", "상", "극"]:
					e.append(["등급", "%s: 하/중/상/극" % t])
		if gen.is_empty() and String(gt.get("name", "")).strip_edges() == "":
			e.append(["이름", "비어 있음"])
	var m: Variant = rec.get("model")
	if m is String and String(m) != "" and not hero_glbs.has(String(m)):
		e.append(["모델", "없는 모델 '%s'" % m])
	elif m is Dictionary:
		for k in ["foot", "mounted"]:
			if not hero_glbs.has(String(m.get(k, ""))):
				e.append(["모델(%s)" % ("도보" if k == "foot" else "기마"), "없는 모델 '%s'" % m.get(k, "")])
	elif m != null and not (m is String):
		e.append(["모델", "문자열 또는 {foot, mounted}"])
	return e


## Soft issues (shown, not blocking): 편성 조건 불충족 등.
func warnings_general(rec: Dictionary) -> Array:
	var w := []
	var gen: Dictionary = rec.get("gen", {})
	var gt: Dictionary = rec.get("gt", {})
	if gt.is_empty():
		w.append(["특성·적성", "general_traits.json 에 항목 없음"])
		return w
	var tid := String(gt.get("troop", ""))
	if is_troop(tid):
		var rq: Dictionary = troops[tid].get("requires", {})
		var gl: Array = rq.get("generals", [])
		if not gl.has(String(rec["id"])):
			var ra: Dictionary = rq.get("aptitude", {})
			for k in ra:
				if GRADES.find(String(gt.get("aptitude", {}).get(k, "D"))) > GRADES.find(String(ra[k])):
					w.append(["선호 병종", "%s 적성 %s 이상 필요" % [APT_NAME.get(k, k), ra[k]]])
			if bool(rq.get("faction", false)) and not gen.is_empty():
				var fl: Array = troops[tid].get("factions", [])
				if not fl.has(String(gen.get("faction", ""))):
					w.append(["선호 병종", "세력 %s 전용" % ", ".join(fl)])
	return w


# ------------------------------------------------------------------ 참조 목록

func troop_ids() -> Array[String]:
	var out: Array[String] = []
	for k in troops:
		if not String(k).begins_with("_"):
			out.append(String(k))
	return out


func is_troop(id: String) -> bool:
	return id != "" and not id.begins_with("_") and troops.has(id)


func classes() -> Dictionary:
	return troops.get("_classes", {})


func abilities() -> Dictionary:
	return troops.get("_abilities", {})


## id -> trait dict
func trait_names() -> Dictionary:
	var out := {}
	for t in traits.get("traits", []):
		out[String(t["id"])] = t
	return out


func terrain_ids() -> Array[String]:
	var out: Array[String] = []
	for k in terrain:
		if not String(k).begins_with("_"):
			out.append(String(k))
	return out


# ------------------------------------------------------------------ 미리보기 (TroopRules.apply_unit + set_level 공식)

func aptitude_of(rec: Dictionary, cls: String) -> String:
	if cls in ["support", "vip"]:
		return "B"
	var key := String(APT_KEY.get(cls, cls))
	var r := String(rec.get("gt", {}).get("aptitude", {}).get(key, "B"))
	var tn := trait_names()
	for t in rec.get("gt", {}).get("traits", []):
		for ef in tn.get(String(t), {}).get("effect", []):
			if String(ef.get("stat", "")) == "apt_floor" and GRADES.find(r) > GRADES.find(String(ef["value"])):
				r = String(ef["value"])
	return r


## Trait mods that apply with no battle context (same rules as TroopRules._when_ok with ctx {}).
func _static_mod(rec: Dictionary, stat: String, op: String, cls: String, troop: String) -> float:
	var acc := 1.0 if op == "mul" else 0.0
	var tn := trait_names()
	for t in rec.get("gt", {}).get("traits", []):
		for ef in tn.get(String(t), {}).get("effect", []):
			if String(ef.get("stat", "")) != stat or String(ef.get("op", "")) != op:
				continue
			var ok := true
			var w: Dictionary = ef.get("when", {})
			for k in w:
				match k:
					"troop_class":
						ok = ok and (cls in w[k] if w[k] is Array else cls == String(w[k]))
					"troop_id":
						ok = ok and (troop in w[k] if w[k] is Array else troop == String(w[k]))
					"radius", "status", "protect", "allies":
						pass
					"attacking", "defending", "on_water", "no_adjacent_allies":
						ok = ok and not bool(w[k])
					"not_moved":
						ok = ok and bool(w[k])
					"turn_max":
						ok = ok and int(w[k]) >= 1
					_:
						ok = false
			if not ok or not (typeof(ef.get("value")) in [TYPE_INT, TYPE_FLOAT]):
				continue
			if op == "mul":
				acc *= float(ef["value"])
			else:
				acc += float(ef["value"])
	return acc


## {hp, atk, def, move, range_min, range_max, apt, apt_mult, stat} for the general leading `troop` at level lv.
func preview(rec: Dictionary, troop: String, lv: int) -> Dictionary:
	if not is_troop(troop):
		return {}
	var T: Dictionary = troops[troop]
	var S: Dictionary = T.get("stats", {})
	var cls := String(T.get("class", "infantry"))
	var gen: Dictionary = rec.get("gen", {})
	var named := not gen.is_empty()
	var L := float(gen.get("lead", 50))
	var W := float(gen.get("war", 50))
	var I := float(gen.get("int", 50))
	var st := 0.6 + W / 250.0 + L / 500.0
	if cls in RANGED:
		st = 0.6 + L / 250.0 + W / 500.0
	elif cls == "strategist":
		st = 0.6 + I / 250.0 + L / 500.0
	elif cls in ["support", "vip"]:
		st = 0.6 + L / 500.0
	var apt := aptitude_of(rec, cls)
	var hp := int(round(float(S.get("hp", 100)) * ((1.0 + L / 100.0) if named else 1.0)))
	var atk := int(round(K_ATK * float(S.get("atk", 10)) * st * float(APT_MULT.get(apt, 1.0))))
	var mv := int(S.get("move", 4)) + int(_static_mod(rec, "move", "add", cls, troop))
	var rg: Array = S.get("range", [1, 1])
	var rmax := int(rg[1]) + int(_static_mod(rec, "range", "add", cls, troop))
	var df := float(S.get("def", 0.0)) + (L / 1000.0 if named else 0.0)
	var levels: Array = T.get("levels", [])
	lv = clampi(lv, 1, maxi(1, levels.size()))
	var info: Dictionary = levels[lv - 1] if lv - 1 < levels.size() else {}
	var rt := _runtime(rec, troop, lv)       # 실제 TroopRules.apply_unit (고유 특성 배율·특성 등급까지) — 편집 중인 값으로
	return {
		"hp": int(rt.get("hp", maxi(1, int(round(float(hp) * float(info.get("hp", 1.0))))))),
		"atk": int(rt.get("atk", int(round(float(atk) * float(info.get("atk", 1.0)))))),
		"def": float(rt.get("def", df + float(info.get("def", 0.0)))),
		"move": int(rt.get("move", mv + int(info.get("move", 0)))),
		"range_min": int(rg[0]), "range_max": int(rt.get("range", rmax)),
		"apt": apt, "apt_mult": float(APT_MULT.get(apt, 1.0)), "stat": st,
		"atk_trait_mul": _static_mod(rec, "atk", "mul", cls, troop),
		"level_name": String(info.get("name", T.get("name", troop))),
	}


## The game's own numbers for this (edited) record: swaps the record and troop into TroopRules for one apply_unit.
func _runtime(rec: Dictionary, troop_id: String, lv: int) -> Dictionary:
	TroopRules.load_data()
	const PV := "_pv"
	var keep_t: Variant = TroopRules.types.get(troop_id)
	TroopRules.gens[PV] = rec.get("gen", {})
	TroopRules.gtraits[PV] = rec.get("gt", {}) if not (rec.get("gt", {}) as Dictionary).is_empty() else {"id": PV, "traits": []}
	TroopRules.types[troop_id] = troops[troop_id]
	var u := BattleUnit.new()
	u.troop = troop_id
	u.side = "player"
	TroopRules.apply_unit(u, {"general_id": PV, "name": "", "troop": troop_id, "level": lv, "items": []})
	var out := {"hp": u.max_hp, "atk": u.atk, "def": float(u.get_meta("tdef", 0.0)), "move": u.move, "range": u.attack_range}
	u.free()
	TroopRules.gens.erase(PV)
	TroopRules.gtraits.erase(PV)
	if keep_t != null:
		TroopRules.types[troop_id] = keep_t
	else:
		TroopRules.types.erase(troop_id)
	return out


# ------------------------------------------------------------------ 병종

func troop(id: String) -> Dictionary:
	return (troops[id] as Dictionary).duplicate(true) if is_troop(id) else {}


func set_troop(id: String, rec: Dictionary, record_undo := true) -> void:
	var before := troop(id)
	if EdJson.same(before, rec):
		return
	if not _orig.has("t:" + id):
		_orig["t:" + id] = before
	if record_undo:
		history.push({"kind": "troop", "id": id, "rec": before})
	EdJson.assign(troops[id], rec.duplicate(true))
	dirty["troops"] = true


func revert_troop(id: String) -> Dictionary:
	if _orig.has("t:" + id):
		set_troop(id, _orig["t:" + id])
	return troop(id)


## Usage of a troop id (선호 병종, hero_models.by_troop).
func troop_usage(id: String) -> Array[String]:
	var out: Array[String] = []
	for t in gtraits:
		if String(t.get("troop", "")) == id:
			out.append("장수 %s" % t.get("name", t["id"]))
	if hero.get("by_troop", {}).has(id):
		out.append("hero_models.by_troop")
	return out


func validate_troop(rec: Dictionary) -> Array:
	var e := []
	var cl := classes()
	var ab := abilities()
	var tids := terrain_ids()
	if String(rec.get("name", "")).strip_edges() == "":
		e.append(["이름", "비어 있음"])
	if not cl.has(String(rec.get("class", ""))):
		e.append(["병과", "없는 병과 '%s'" % rec.get("class", "")])
	if int(rec.get("tier", 1)) < 1 or int(rec.get("tier", 1)) > 3:
		e.append(["등급", "1~3"])
	var S: Dictionary = rec.get("stats", {})
	_rng(e, "HP", S.get("hp"), 1, 999)
	_rng(e, "공격", S.get("atk"), 1, 50)
	_rng(e, "방어", S.get("def"), 0.0, 0.6)
	_rng(e, "이동", S.get("move"), 0, 12)
	var rg: Variant = S.get("range")
	if not (rg is Array) or (rg as Array).size() != 2 or int(rg[0]) < 0 or int(rg[1]) < int(rg[0]) or int(rg[1]) > 10:
		e.append(["사거리", "[최소, 최대] 0~10, 최소 ≤ 최대"])
	_rng(e, "비용", rec.get("cost", 0), 0, 9999)
	var era: Variant = rec.get("era", [184, 280])
	if not (era is Array) or (era as Array).size() != 2 or int(era[0]) > int(era[1]):
		e.append(["시기", "[시작, 끝] 시작 ≤ 끝"])
	for tk in rec.get("terrain", {}):
		if not tids.has(String(tk)):
			e.append(["지형 " + String(tk), "없는 지형"])
		var tv: Variant = rec["terrain"][tk]
		if not (tv is Dictionary):
			e.append(["지형 " + String(tk), "{cost, pass, atk, def}"])
			continue
		if tv.has("cost"):
			_rng(e, "지형 %s 비용" % tk, tv["cost"], 0, 99)
		if tv.has("atk"):
			_rng(e, "지형 %s 공격" % tk, tv["atk"], 0.0, 3.0)
		if tv.has("def"):
			_rng(e, "지형 %s 방어" % tk, tv["def"], -1.0, 1.0)
		if tv.has("pass") and typeof(tv["pass"]) != TYPE_BOOL:
			e.append(["지형 %s 통행" % tk, "true/false"])
	for wk in rec.get("weather", {}):
		var wv: Variant = rec["weather"][wk]
		if not (wv is Dictionary):
			e.append(["날씨 " + String(wk), "{atk: 배율}"])
		elif wv.has("atk"):
			_rng(e, "날씨 %s 공격" % wk, wv["atk"], 0.0, 3.0)
	for ck in rec.get("vs", {}):
		if not cl.has(String(ck)):
			e.append(["상성 " + String(ck), "없는 병과"])
		_rng(e, "상성 " + String(cl.get(ck, {}).get("name", ck)), rec["vs"][ck], 0.0, 5.0)
	for a in rec.get("abilities", {}):
		if not ab.has(String(a)):
			e.append(["능력", "없는 능력 '%s'" % a])
		elif not (rec["abilities"][a] is Dictionary):
			e.append(["능력 " + String(ab[a].get("name", a)), "파라미터는 {}"])
	var rq: Dictionary = rec.get("requires", {})
	for k in rq.get("aptitude", {}):
		if not APT_KEYS.has(String(k)) or not GRADES.has(String(rq["aptitude"][k])):
			e.append(["편성 조건", "적성 %s:%s" % [k, rq["aptitude"][k]]])
	for gid in rq.get("generals", []):
		if not has_general(String(gid)):
			e.append(["편성 조건", "없는 장수 '%s'" % gid])
	for f in rec.get("factions", []):
		if not factions.has(String(f)):
			e.append(["세력", "없는 세력 '%s'" % f])
	var lvls: Array = rec.get("levels", [])
	var last_exp := -1
	for i in lvls.size():
		var L: Dictionary = lvls[i]
		var nm := "%d단계" % (i + 1)
		if int(L.get("level", i + 1)) != i + 1:
			e.append([nm, "level 값은 %d" % (i + 1)])
		if String(L.get("name", "")).strip_edges() == "":
			e.append([nm + " 이름", "비어 있음"])
		var ex := int(L.get("exp", 0))
		if i == 0 and ex != 0:
			e.append([nm + " 경험치", "1단계는 0"])
		if ex <= last_exp:
			e.append([nm + " 경험치", "앞 단계보다 커야 함"])
		last_exp = ex
		_rng(e, nm + " HP배율", L.get("hp", 1.0), 0.5, 3.0)
		_rng(e, nm + " 공격배율", L.get("atk", 1.0), 0.5, 3.0)
		_rng(e, nm + " 방어", L.get("def", 0.0), -0.5, 0.5)
		_rng(e, nm + " 이동", L.get("move", 0), -3, 3)
		var la: Variant = L.get("abilities", {})
		if not (la is Dictionary):
			e.append([nm + " 능력", "{}"])
		else:
			for a in la:
				if not ab.has(String(a)):
					e.append([nm + " 능력", "없는 능력 '%s'" % a])
				elif la[a] != null and not (la[a] is Dictionary):
					e.append([nm + " 능력", "%s: {} 또는 null" % a])
	return e


static func _rng(e: Array, field: String, v: Variant, lo: float, hi: float) -> void:
	if not (typeof(v) in [TYPE_INT, TYPE_FLOAT]):
		e.append([field, "숫자가 아님"])
	elif float(v) < lo or float(v) > hi:
		e.append([field, "%s~%s (%s)" % [str(lo), str(hi), str(v)]])


# ------------------------------------------------------------------ 상성표

func counter_matrix() -> Dictionary:
	return (troops.get("_counter_matrix", {}) as Dictionary).duplicate(true)


func set_counter_matrix(cm: Dictionary, record_undo := true) -> void:
	var before := counter_matrix()
	if EdJson.same(before, cm):
		return
	if not _orig.has("cm"):
		_orig["cm"] = before
	if record_undo:
		history.push({"kind": "matrix", "id": "_counter_matrix", "rec": before})
	EdJson.assign(troops["_counter_matrix"], cm.duplicate(true))
	dirty["troops"] = true


func revert_counter_matrix() -> Dictionary:
	if _orig.has("cm"):
		set_counter_matrix(_orig["cm"])
	return counter_matrix()


func validate_matrix(cm: Dictionary) -> Array:
	var e := []
	var cl := classes()
	for a in cm:
		if not cl.has(String(a)):
			e.append(["상성 " + String(a), "없는 병과"])
			continue
		for b in cm[a]:
			_rng(e, "상성 %s→%s" % [cl[a].get("name", a), cl.get(b, {}).get("name", b)], cm[a][b], 0.0, 5.0)
	return e


## Troops whose `vs` row differs from the matrix row of their class (정보용).
func vs_differs(id: String) -> Array[String]:
	var out: Array[String] = []
	if not is_troop(id):
		return out
	var T: Dictionary = troops[id]
	var row: Dictionary = troops.get("_counter_matrix", {}).get(String(T.get("class", "")), {})
	for c in row:
		if not is_equal_approx(float(T.get("vs", {}).get(c, 1.0)), float(row[c])):
			out.append(String(c))
	return out


# ------------------------------------------------------------------ undo / save

## Restore the record changed last. Returns {kind, id} of it, or {}.
func undo() -> Dictionary:
	if not history.can_undo():
		return {}
	var ent: Dictionary = history._past.pop_back()
	_apply(ent)
	return {"kind": ent["kind"], "id": ent["id"]}


func _apply(ent: Dictionary) -> void:
	match String(ent["kind"]):
		"general":
			_write_general(String(ent["id"]), ent["rec"])
		"troop":
			EdJson.assign(troops[ent["id"]], (ent["rec"] as Dictionary).duplicate(true))
			dirty["troops"] = true
		"matrix":
			EdJson.assign(troops["_counter_matrix"], (ent["rec"] as Dictionary).duplicate(true))
			dirty["troops"] = true


func is_dirty() -> bool:
	return not dirty.is_empty()


## Write every changed file (atomic, keeps .bak). Returns "" or the error texts. `to` = other paths (tests).
func save(to := {}) -> String:
	var err := ""
	var data := {"generals": gens, "stats": stats, "gtraits": gtraits, "hero": hero, "troops": troops}
	for k in dirty.keys():
		var p := String(to.get(k, paths[k]))
		var r := EdJson.write(p, data[k])
		if r != "":
			err += "%s: %s; " % [p.get_file(), r]
		else:
			dirty.erase(k)
	if err == "":
		_orig.clear()
	return err


## Write all five files to other paths (tests: round-trip without touching the real data).
func save_all_to(to: Dictionary) -> String:
	for k in ["generals", "stats", "gtraits", "hero", "troops"]:
		dirty[k] = true
	return save(to)


## Whole-data validation (tests, and the 검사 button): {errors: [[where, field, msg]], warnings: [...]}
func validate_all() -> Dictionary:
	var errs := []
	var warns := []
	for id in general_ids():
		var r := general(id)
		for x in validate_general(r):
			errs.append([id, x[0], x[1]])
		for x in warnings_general(r):
			warns.append([id, x[0], x[1]])
	for id in troop_ids():
		for x in validate_troop(troop(id)):
			errs.append([id, x[0], x[1]])
		var d := vs_differs(id)
		if not d.is_empty():
			warns.append([id, "상성", "vs 가 상성표(_counter_matrix)와 다름: %s" % ", ".join(d)])
	for x in validate_matrix(counter_matrix()):
		errs.append(["_counter_matrix", x[0], x[1]])
	# generals_stats 가 generals.json 과 어긋남
	for s in stats:
		var id := String(s["id"])
		if not _gi.has(id):
			warns.append([id, "generals_stats", "generals.json 에 없음"])
			continue
		for k in STATS_COPY:
			if not EdJson.same(s.get(k), gens[_gi[id]].get(k)):
				warns.append([id, "generals_stats", "%s 가 generals.json 과 다름" % k])
	for g in gens:
		if not _ti.has(String(g["id"])):
			warns.append([String(g["id"]), "general_traits", "항목 없음"])
	for k in hero.get("generals", {}):
		if not has_general(String(k)):
			warns.append([String(k), "hero_models", "없는 장수 id"])
	return {"errors": errs, "warnings": warns}
